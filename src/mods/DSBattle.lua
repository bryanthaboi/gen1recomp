local DSHooks = require("src.mods.DSHooks")
local DSHost = require("src.mods.DSHost")
local DSMechanics = require("src.mods.DSMechanics")
local DSRecords = require("src.mods.DSRecords")
local DSStatus = require("src.mods.DSStatus")
local Logger = require("src.core.Logger")
local DSBattle = {}
local registry, word = DSMechanics.registry, DSMechanics.word

local function playing(b)
  local game = b and (b.game or DSHost.game())
  if game and not b.duel and not b.tutorialMode and b.kind ~= "tutorial" and DSHooks.live(game) then return game end
end

local nameOf, sideOf, native, texts = DSStatus.name, DSStatus.side, DSStatus.native, DSStatus.texts

function DSBattle.effect(b, move)
  local game = playing(b)
  local id = move and word(game, "moveEffects", move.id)
  local records = id and registry(game, "move_effects")
  local record = records and records[id]
  if type(record) == "table" and type(record.run) == "function" then return record, id, game end
end

function DSBattle.move(game, move)
  local view = DSRecords.move(move, game.mods.generation, game.data)
  view.effect = word(game, "moveEffects", move.id) or view.effect
  return view
end

local STATS = { special = "spAtk", specialAttack = "spAtk", specialDefense = "spDef" }
local KNOWN = { attack = true, defense = true, speed = true, spAtk = true, spDef = true, accuracy = true, evasion = true }
local function landed(ok) return ok and {} or { failed = true } end

local function context(b, game, record, id, port)
  local generation, view = game.mods.generation, DSBattle.move(game, port.move)
  local function number(name)
    if type(name) == "number" then return name end
    local ok, found = pcall(DSRecords.number, name, "move", generation, game.data)
    return ok and found or nil
  end
  return { battle = b, data = game.data, rng = DSHooks.rng(b), record = record, move = view,
    user = DSStatus.view(b, game, port.user), target = DSStatus.view(b, game, port.target),
    moveInst = { id = view.id, pp = 1 }, isCalled = port.called == true,
    field = setmetatable({ weather = b.weather }, { __index = b.field or b }),
    displayName = function(who) return nameOf(b, native(who)) end,
    side = function(who) return who and sideOf(game, native(who)) end,
    say = function(text) port.say(tostring(text)) end,
    sayNext = function(text) port.say(tostring(text)) end,
    drain = function() end,
    anim = function(name)
      local found = number(name)
      if found then port.anim(found) end
    end,
    damage = function(who, amount)
      local mon = native(who)
      local lost = math.min(mon.hp, math.max(0, math.floor(tonumber(amount) or 0)))
      mon.hp = mon.hp - lost
      return lost
    end,
    inflict = function(who, status, opts)
      return DSBattle.inflict(b, game, native(who), status, opts or {}, port)
    end,
    cure = function(who)
      port.cure(native(who))
      DSStatus.cure(native(who))
    end,
    changeStage = function(who, stat, delta)
      stat = STATS[stat] or stat
      if not KNOWN[stat] then error("unknown stat " .. tostring(stat), 0) end
      delta = math.floor(tonumber(delta) or 0)
      return landed(who and delta ~= 0 and port.stage(native(who), stat, delta))
    end,
    computeDamage = function(opts)
      opts = opts or {}
      local kind = opts.moveType
      if type(kind) == "string" then
        for index, name in pairs(DSRecords.rules(generation).types) do if name == kind then kind = index end end
      end
      return port.compute(tonumber(opts.power), tonumber(kind), opts.crit and true or false)
    end,
    accuracyRoll = function() return port.accuracy() end,
    callMove = function(name)
      local found = number(name)
      if not found or found == port.move.id then return landed(false) end
      port.call(found)
      return landed(true)
    end }
end

function DSBattle.run(b, record, id, game, port)
  local ok, result = pcall(record.run, context(b, game, record, id, port))
  if not ok then
    Logger.error("move effect %s failed: %s", tostring(id), tostring(result))
    return true, {}
  end
  return type(result) ~= "table" or result.failed == true, texts(result)
end

local STATUS = { SLP = "sleep", PSN = "poison", BRN = "burn", FRZ = "freeze", PAR = "paralyze", TOX = "toxic" }
function DSBattle.inflict(b, game, mon, status, opts, port)
  if not mon or mon.hp <= 0 then return landed(false) end
  if STATUS[status] then return landed(port.inflict(mon, STATUS[status], opts)) end
  if opts.secondary and port.covered(mon) then return landed(false) end
  return DSStatus.inflict(b, game, mon, status, opts, port.user) or landed(false)
end

local function trainer(b, id)
  local game = id and playing(b)
  if not game then return end
  local class, mods = word(game, "aiClass", id), word(game, "aiMods", id)
  if not (class or mods) then return end
  local records = registry(game, "ai_classes") or {}
  return game, class and records[class], mods or {}, records
end

local function attempt(what, fn, ...)
  local ok, result = pcall(fn, ...)
  if ok then return result end
  Logger.error("ai_classes %s failed: %s", what, tostring(result))
end

local function sight(b, game, user, target)
  return { battle = b, data = game.data, rng = DSHooks.rng(b),
    user = DSStatus.view(b, game, user), target = DSStatus.view(b, game, target) }
end

local uses = setmetatable({}, { __mode = "k" })
function DSBattle.classAction(b, id, mon, o)
  local game, record = trainer(b, id)
  if not record or record.kind ~= nil and record.kind ~= "class" then return nil end
  local spent = uses[b] or setmetatable({}, { __mode = "k" })
  uses[b] = spent
  if (tonumber(record.uses) or 0) <= (spent[mon] or 0) then return nil end
  local roll, action = DSHooks.rng(b)(0, 255), nil
  local function item()
    if not record.item then return nil end
    local ok, number = pcall(DSRecords.number, record.item, "item", game.mods.generation, game.data)
    return ok and number and o.item(number) or nil
  end
  if record.switchChance and roll < record.switchChance then action = o.switch()
  elseif record.onStatus then
    if mon.status or DSStatus.of(mon) then action = item() end
  elseif record.chance and roll >= record.chance then return nil
  elseif record.switch then action = o.switch()
  elseif record.hpBelow then
    if mon.hp < math.floor(mon.maxHp / record.hpBelow) then action = item()
    elseif record.switchBelow and mon.hp < math.floor(mon.maxHp / record.switchBelow) then action = o.switch() end
  else action = item() end
  if action then spent[mon] = (spent[mon] or 0) + 1 end
  return action
end

function DSBattle.brain(b, id, mon, target, moves)
  local game, record = trainer(b, id)
  if not record or record.kind ~= "brain" or type(record.brain) ~= "function" then return nil end
  local view, usable = sight(b, game, mon, target), {}
  view.moves = {}
  for _, row in ipairs(moves) do
    usable[row.slot] = row.usable
    view.moves[#view.moves + 1] = { slot = row.slot, move = DSBattle.move(game, row.move), usable = row.usable }
  end
  local pick = attempt("brain", record.brain, view)
  local slot = type(pick) == "table" and tonumber(pick.slot) or tonumber(pick)
  return slot and usable[slot] and slot or nil
end

function DSBattle.layers(b, id)
  local game, record, mods, records = trainer(b, id)
  local out = {}
  local function add(row)
    if row and type(row.score) == "function" and (row.kind == nil or row.kind == "layer") then out[#out + 1] = row.score end
  end
  for _, name in ipairs(game and mods or {}) do add(records[name]) end
  add(record)
  return out[1] and out or nil, game
end

function DSBattle.score(b, id, mon, target, moves, scores)
  local layers, game = DSBattle.layers(b, id)
  if not layers then return false end
  local view = sight(b, game, mon, target)
  for _, row in ipairs(moves) do
    if row.usable then
      local move = DSBattle.move(game, row.move)
      for _, score in ipairs(layers) do
        scores[row.slot] = tonumber(attempt("score", score, view, move, scores[row.slot])) or scores[row.slot]
      end
    end
  end
  return true
end

return DSBattle
