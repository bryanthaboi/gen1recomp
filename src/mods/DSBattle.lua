local DSHooks = require("src.mods.DSHooks")
local DSHost = require("src.mods.DSHost")
local DSMechanics = require("src.mods.DSMechanics")
local DSRecords = require("src.mods.DSRecords")
local Logger = require("src.core.Logger")
local DSBattle = {}
local registry, word = DSMechanics.registry, DSMechanics.word

local function playing(b)
  local game = b and (b.game or DSHost.game())
  if game and not b.tutorialMode and b.kind ~= "tutorial" and DSHooks.live(game) then return game end
end

local function nameOf(b, mon) return b.label and b:label(mon) or mon.name end
local function sideOf(game, mon)
  return (select(2, DSRecords.place(mon, game.mods.generation, game.data)))
end

local views = setmetatable({}, { __mode = "k" })
local natives = setmetatable({}, { __mode = "k" })
function DSBattle.view(b, game, mon)
  if not mon then return nil end
  local list = views[b] or setmetatable({}, { __mode = "k" })
  views[b] = list
  if not list[mon] then
    local extra = { mon = function() return mon end, name = function() return nameOf(b, mon) end,
      side = function() return sideOf(game, mon) end }
    list[mon] = setmetatable({}, { __newindex = mon, __index = function(_, key)
      if extra[key] then return extra[key]() end
      return mon[key]
    end })
    natives[list[mon]] = mon
  end
  return list[mon]
end
local function native(who) return who and (natives[who] or who) end

local function texts(rows)
  local out = {}
  for i, text in ipairs(type(rows) == "table" and rows or {}) do out[i] = tostring(text) end
  return out
end

function DSBattle.effect(b, move)
  local game = playing(b)
  local id = move and word(game, "moveEffects", move.id)
  local records = id and registry(game, "move_effects")
  local record = records and records[id]
  if type(record) == "table" and type(record.run) == "function" then return record, id, game end
end

local STATS = { special = "spAtk", specialAttack = "spAtk", specialDefense = "spDef" }
local KNOWN = { attack = true, defense = true, speed = true, spAtk = true, spDef = true, accuracy = true, evasion = true }
local function landed(ok) return ok and {} or { failed = true } end

local function context(b, game, record, id, port)
  local generation, view = game.mods.generation, DSRecords.move(port.move, game.mods.generation, game.data)
  view.effect = id
  local function number(name)
    if type(name) == "number" then return name end
    local ok, found = pcall(DSRecords.number, name, "move", generation, game.data)
    return ok and found or nil
  end
  return { battle = b, data = game.data, rng = DSHooks.rng(b), record = record, move = view,
    user = DSBattle.view(b, game, port.user), target = DSBattle.view(b, game, port.target),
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
    cure = function(who) port.cure(native(who)) end,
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
function DSBattle.inflict(_, _, mon, status, opts, port)
  if not mon or mon.hp <= 0 then return landed(false) end
  return landed(STATUS[status] and port.inflict(mon, STATUS[status], opts))
end

return DSBattle
