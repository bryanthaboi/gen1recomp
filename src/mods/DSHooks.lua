local DSHost = require("src.mods.DSHost")
local DSRecords = require("src.mods.DSRecords")
local Runtime = require("src.mods.Runtime")
local DSHooks = {}

local function live(game) return game and game.data and DSHost.active(game) end

local function host(b)
  local game = b and b.game
  if game and not b.tutorialMode and b.kind ~= "tutorial" and not (b.tape and b.tape.playing)
      and live(game) then return game end
end

function DSHooks.owner(p)
  local game = DSHost.game()
  if game and game.player == p then return game end
end

function DSHooks.tokens(text, game)
  game = game or DSHost.game()
  local tokens = game and game.data and game.data.tokens
  if not tokens then return text end
  return (text:gsub("{([%a_][%w_]*)}", function(name)
    if not tokens[name] then return nil end
    local ok, value = pcall(tokens[name], game)
    return ok and value ~= nil and tostring(value) or nil
  end))
end

function DSHooks.matchup(attacker, defender)
  local game = DSHost.game()
  local words = game and game.cart and game.cart.words
  return words and words.matchups and words.matchups[attacker * 32 + defender]
end

local function generation(game) return game.mods.generation end
local function named(game, kind, number)
  return number and DSRecords.id(number, kind, generation(game), game.data) or nil
end
local function numbered(game, kind, id)
  if type(id) == "number" then return id end
  return DSRecords.number(id, kind, generation(game), game.data)
end
local function species(game, mon)
  return DSRecords.species(mon, generation(game), game.data)
end
local function kindOf(mon) return mon.species or mon.id end

local function loan(move) return setmetatable({ id = move.id }, { __index = move }) end

local function whole(value, low, high)
  if type(value) ~= "number" or value ~= value then return nil end
  return math.max(low, math.min(high, math.floor(value)))
end

local function dice(b)
  local random = b.random or require("src.core.game5.battle.Random").dice
  return function(low, high)
    if high then return low + random(high - low + 1) - 1 end
    return random(low)
  end
end

local function vanilla(value) return value end

function DSHooks.accuracy(b, user, target, move, roll)
  if not (host(b) and Runtime.wantsHook("battle.accuracy")) then return roll(move) end
  return Runtime.call("battle.accuracy", function(ctx) return roll(ctx.move) end,
    { battle = b, move = loan(move), user = user, target = target, rng = dice(b) }) == true
end

function DSHooks.crit(b, attacker, move, high, roll)
  if not (host(b) and Runtime.wantsHook("battle.crit")) then return roll() end
  return Runtime.call("battle.crit", function() return roll() end,
    { battle = b, attacker = attacker, moveId = move.id, highCrit = high == true, rng = dice(b) }) == true
end

function DSHooks.damage(b, user, target, move, roll)
  if not (host(b) and Runtime.wantsHook("battle.damage")) then return roll(move) end
  local original, critical, factor
  local amount, info = Runtime.call("battle.damage", function(ctx)
    original, critical, factor = roll(ctx.move)
    return original, { crit = critical == true, typeMult = math.floor(factor * 10) }
  end, { battle = b, user = user, target = target, move = loan(move), opts = {}, rng = dice(b) })
  if type(info) == "table" then
    if type(info.crit) == "boolean" then critical = info.crit end
    if type(info.typeMult) == "number" then factor = info.typeMult / 10 end
  end
  return whole(amount, 0, 65535) or original or 0, critical == true, factor or 1
end

function DSHooks.damageDealt(b, user, target, move, damage, critical, factor)
  if not (host(b) and Runtime.wants("battle.damage_dealt")) then return end
  Runtime.emit("battle.damage_dealt", { battle = b, user = user, target = target, move = move,
    damage = damage, crit = critical == true, typeMult = math.floor(factor * 10) })
end

local STATUS = { sleep = "SLP", poison = "PSN", burn = "BRN", freeze = "FRZ",
  paralyze = "PAR", toxic = "TOX", "PAR", "SLP", "FRZ", "BRN", "PSN", "TOX" }
function DSHooks.statusInflicted(b, target, status, source)
  if not (host(b) and STATUS[status] and Runtime.wants("battle.status_inflicted")) then return end
  Runtime.emit("battle.status_inflicted", { battle = b, target = target,
    status = STATUS[status], source = source })
end

function DSHooks.afflicted(target, status, source)
  local game = DSHost.game()
  local b = game and game.battle
  if b and b.position and b:position(target) then DSHooks.statusInflicted(b, target, status, source) end
end

function DSHooks.first(b, ally, allyMove, foe, foeMove, compare)
  if not (host(b) and Runtime.wantsHook("battle.turn_order")) then return compare() end
  return Runtime.call("battle.turn_order", function() return compare() end,
    ally, loan(allyMove), foe, loan(foeMove), { battle = b, rng = dice(b) }) == true
end

function DSHooks.sort(b, actions, sooner, own)
  if not (host(b) and Runtime.wantsHook("battle.turn_order")) then
    return table.sort(actions, sooner)
  end
  table.sort(actions, sooner)
  local function before(a, c)
    if not (a.move and c.move and a.slot ~= false and c.slot ~= false) or a.shift or c.shift
        or own(a) == own(c) then return sooner(a, c) end
    local ally, foe = own(a) and a or c, own(a) and c or a
    local first = DSHooks.first(b, ally.user or ally.source, ally.move, foe.user or foe.source,
      foe.move, function() return sooner(ally, foe) end)
    return first == (ally == a)
  end
  for i = 2, #actions do
    local at = i
    while at > 1 and before(actions[at], actions[at - 1]) do
      actions[at], actions[at - 1] = actions[at - 1], actions[at]
      at = at - 1
    end
  end
end

function DSHooks.run(b, own, other, attempts, roll)
  if not (host(b) and Runtime.wantsHook("battle.run")) then return roll() end
  return Runtime.call("battle.run", function() return roll() end,
    { battle = b, pSpd = own, eSpd = other, attempts = attempts, rng = dice(b) }) == true
end

function DSHooks.enemyAction(b, mon, choices, choose)
  local game = host(b)
  if not (game and Runtime.wantsHook("battle.enemy_action")) then return choose() end
  local native
  local function public()
    native = choose()
    local move = native.slot and choices[native.slot]
    return { kind = native.kind or "move", slot = native.slot,
      id = move and named(game, "move", move.id) or nil,
      battler = DSRecords.place(mon, generation(game), game.data) }
  end
  local wanted = Runtime.call("battle.enemy_action", public, b)
  native = native or choose()
  if type(wanted) ~= "table" or (wanted.kind or "move") ~= "move" then return native end
  local current = native.slot and choices[native.slot]
  if wanted.slot == native.slot and (wanted.id == nil or wanted.id == named(game, "move", current and current.id)) then
    return native
  end
  for slot, move in pairs(choices) do
    if wanted.id and wanted.id == named(game, "move", move.id)
        or not wanted.id and wanted.slot == slot then
      if native.slot ~= slot then return { kind = "move", slot = slot, changed = true } end
      return native
    end
  end
  if wanted.slot and choices[wanted.slot] and wanted.slot ~= native.slot then
    return { kind = "move", slot = wanted.slot, changed = true }
  end
  return native
end

function DSHooks.catchRate(b, ball, foe, roll)
  local game = host(b)
  if not (game and Runtime.wantsHook("catch.rate")) then return roll(ball) end
  local caught, shakes = Runtime.call("catch.rate", function(id, _, _, opts)
    return roll(numbered(game, "item", id), opts.rateOverride)
  end, ball, foe, species(game, foe), { battle = b, rng = dice(b) })
  return caught == true, whole(shakes, 0, 3) or 0
end

function DSHooks.ballThrown(b, ball, foe, caught, shakes)
  if not (host(b) and Runtime.wants("battle.ball_thrown")) then return end
  Runtime.emit("battle.ball_thrown", { battle = b, ball = ball, mon = foe, caught = caught,
    shakes = shakes, species = kindOf(foe) })
end

function DSHooks.caught(b, mon, ball, isNew, box, slot, destination)
  local game = host(b)
  if not (game and Runtime.wants("pokemon.caught")) then return end
  Runtime.emit("pokemon.caught", { battle = b, game = game, mon = mon, species = kindOf(mon),
    speciesId = kindOf(mon), ball = ball, isNew = isNew, destination = destination or box and "box" or "party",
    box = box, slot = slot })
end

local function yes() return true end
local function no() return false end

function DSHooks.nickname(b, mon, name)
  local game = host(b)
  if not (game and Runtime.wantsHook("catch.nickname")) then return true end
  local verdict = Runtime.call("catch.nickname", yes, mon, { battle = b, name = name, game = game,
    species = named(game, "species", kindOf(mon)), speciesId = kindOf(mon) })
  if verdict == false then return false end
  if type(verdict) ~= "string" then return true end
  verdict = require("src.core.TextClip").clip(verdict, 10)
  return verdict ~= "" and verdict
end

function DSHooks.partyFull(b, mon, name)
  local game = host(b)
  if not (game and Runtime.wantsHook("catch.party_full")) then return false end
  return Runtime.call("catch.party_full", no, { battle = b, mon = mon, name = name, game = game,
    species = named(game, "species", kindOf(mon)), speciesId = kindOf(mon) }) and true or false
end

function DSHooks.experience(b, mon, foe, participants, amount)
  local game = host(b)
  if not (game and Runtime.wantsHook("exp.gain")) then return amount end
  return whole(Runtime.call("exp.gain", function() return amount end, { battle = b, mon = mon,
    defeatedDef = species(game, foe), level = foe.level, isTrainer = b.trainer and true or false,
    participants = participants }), 0, 2000000) or amount
end

function DSHooks.gained(b, mon, amount, from)
  if not (host(b) and Runtime.wants("battle.exp_gained")) then return end
  local levels = {}
  for level = from + 1, mon.level do levels[#levels + 1] = level end
  Runtime.emit("battle.exp_gained", { battle = b, mon = mon, gained = amount, levels = levels })
end

function DSHooks.flagChanged(p, id, before, after)
  if (before == true) == (after == true) or not (DSHooks.owner(p) and Runtime.wants("flag.changed")) then return end
  Runtime.emit("flag.changed", { name = id, id = id, value = after == true })
end

function DSHooks.leveled(game, mon, previous, learnable)
  if not (live(game) and Runtime.wants("pokemon.level_up")) then return end
  Runtime.emit("pokemon.level_up", { mon = mon, level = mon.level, prevLevel = previous,
    learnable = learnable })
end

function DSHooks.learned(game, mon, move)
  game = game or DSHost.game()
  if not (live(game) and Runtime.wants("pokemon.move_learned")) then return end
  Runtime.emit("pokemon.move_learned", { mon = mon, moveId = move })
end

function DSHooks.evolved(game, mon, from, via)
  if not (live(game) and Runtime.wants("pokemon.evolved")) then return end
  Runtime.emit("pokemon.evolved", { mon = mon, fromSpecies = from, toSpecies = kindOf(mon), via = via })
end

function DSHooks.evolves(game, mon, method, param, target, trigger, check)
  if not (live(game) and Runtime.wantsHook("evolution.check")) then return check() end
  local rules = DSRecords.rules(generation(game))
  local name = rules.evolutions[method] or method
  local row = { method = name, methodId = method, param = param,
    species = named(game, "species", target), speciesId = target }
  if rules.evolutionItems[name] then row.item = named(game, "item", param)
  elseif type(name) == "string" and name:find("^EVO_LEVEL") then row.level = param end
  return Runtime.call("evolution.check", function() return check() end, game, mon, row,
    { kind = trigger }) == true
end

function DSHooks.trainerParty(game, class, id, party)
  if not (live(game) and Runtime.wantsHook("trainer.party")) then return party end
  local out = Runtime.call("trainer.party", function(_, _, list) return list end, class, id, party)
  if type(out) ~= "table" or #out < 1 or #out > 6 then return party end
  return out
end

function DSHooks.gift(game, gift, ctx)
  if not (live(game) and Runtime.wants("pokemon.before_give")) then return gift end
  local event = { ctx = ctx or { game = game }, species = gift.species, level = gift.level, isEgg = gift.isEgg == true }
  Runtime.emit("pokemon.before_give", event)
  local number = event.species and numbered(game, "species", event.species)
  local out = { species = number and named(game, "species", number) and number or gift.species,
    level = gift.isEgg and gift.level or whole(event.level, 1, 100) or gift.level, isEgg = gift.isEgg,
    cancelled = event.cancelled or event.cancel or event.veto or event.species == false }
  if not gift.isEgg then
    local nickname = require("src.core.TextClip").clip(event.nickname, 10)
    out.nickname = nickname ~= "" and nickname or nil
  end
  return out
end

local function sound(enc)
  return type(enc) == "table" and enc.species ~= nil and whole(enc.level, 1, 100) == enc.level
end

function DSHooks.hunting(game)
  return live(game) and (Runtime.wantsHook("encounter.roll") or Runtime.wantsHook("encounter.species"))
end

function DSHooks.encounter(game, mapId, terrain, roll)
  local wantsRoll = live(game) and Runtime.wantsHook("encounter.roll")
  local wantsSpecies = live(game) and Runtime.wantsHook("encounter.species")
  if not (wantsRoll or wantsSpecies) then return roll() end
  local found
  local function native()
    found = { roll() }
    if found[1] then return { species = found[1], level = found[2] } end
  end
  local ctx = { mapId = mapId, terrain = terrain, rng = dice({}) }
  local enc
  if wantsRoll then enc = Runtime.call("encounter.roll", native, {}, ctx) else enc = native() end
  if enc and wantsSpecies then enc = Runtime.call("encounter.species", vanilla, enc, ctx) end
  if not sound(enc) then return nil end
  local number = numbered(game, "species", enc.species)
  if found and found[1] == number then
    found[2] = enc.level
    return unpack(found, 1, 8)
  end
  return number, enc.level
end

local percent = { [48] = true, [52] = true, [56] = true, [65] = true }
local effects, effectIds = require("src.mods.DSHeldEffects"), {}
for id, row in pairs(effects) do effectIds[row[1]] = id end
local function parameterOf(effect, amount) return percent[effect] and math.floor(amount * 256 / 100) or amount end

function DSHooks.held(mon, held, asked)
  if not held or not Runtime.wantsHook("held_item.trigger") then return held end
  local game = DSHost.game()
  local b = game and game.battle
  if not host(b) then return held end
  local row = effects[held.effect]
  local effect, parameter = row and row[1] or "HELD_NONE", parameterOf(held.effect, held.amount)
  local when = effects[asked or held.effect]
  local newEffect, newParameter = Runtime.call("held_item.trigger",
    function(ctx) return ctx.effect, ctx.parameter end,
    { battle = b, mon = mon, item = held.id, effect = effect, parameter = parameter,
      def = { id = held.id, heldEffect = effect, heldParameter = parameter }, trigger = when and when[2] or "check" })
  if type(newEffect) ~= "string" then return nil end
  newParameter = whole(newParameter, 0, 256) or parameter
  if newEffect == effect and newParameter == parameter then return held end
  local id = effectIds[newEffect]
  if not id then return nil end
  return setmetatable({ effect = id, amount = percent[id] and newParameter * 100 / 256 or newParameter },
    { __index = held })
end

function DSHooks.befriended(game, mon, event, from, to)
  if from == to or not (live(game) and Runtime.wants("happiness.changed")) then return end
  Runtime.emit("happiness.changed", { mon = mon, event = event, reason = event == "walk" and "step" or "event",
    delta = to - from, from = from, to = to })
end

local genders = { [0] = "male", [1] = "female", [2] = "genderless", male = 0, female = 1, genderless = 2 }
function DSHooks.gender(kind, level, ratio, personality, gender)
  local game = DSHost.game()
  if not (live(game) and Runtime.wantsHook("gender.roll")) then return gender end
  local out = Runtime.call("gender.roll", function() return genders[gender] end,
    { species = kind, level = level, ratio = ratio, personality = personality,
      def = { id = kind, genderRatio = ratio } })
  return type(out) == "string" and genders[out] or gender
end

function DSHooks.eggCreated(p, egg, mother, father, compatibility)
  if not egg or not live(DSHooks.owner(p)) or not Runtime.wants("breeding.egg_created") then return end
  Runtime.emit("breeding.egg_created", { egg = egg, mother = mother, father = father,
    compatibility = compatibility, stepsToEgg = 0 })
end

function DSHooks.hatched(game, mon, egg, species)
  if not (live(game) and Runtime.wants("egg.hatched")) then return end
  local slot
  for i, member in ipairs(game.player.party) do if member == mon then slot = i end end
  if not slot then return end
  Runtime.emit("egg.hatched", { mon = mon, egg = egg, slot = slot, species = species,
    nickname = mon.nickname ~= "" and mon.nickname or nil })
end

local shares = { [0] = 0, [20] = 51, [70] = 254 }
function DSHooks.compatibility(p, a, b, native, same, step)
  local shared = shares[native] or same and 177 or 128
  local game = DSHooks.owner(p)
  if not (a and b and live(game) and Runtime.wantsHook("breeding.compatibility")) then return native, shared end
  local value = whole(Runtime.call("breeding.compatibility", function() return shared end,
    { data = game.data, mon1 = a, mon2 = b, dayCare = step == true }), 0, 255)
  if not value or value == shared then return native, shared end
  return (value == 0 or value == 255) and 0 or value < 70 and 20 or value < 230 and 50 or 70, value
end

local function shown() return true end

function DSHooks.statusVisible(b)
  if not (host(b) and Runtime.wantsHook("battle.status_hud_visible")) then return true end
  return Runtime.call("battle.status_hud_visible", shown, b) ~= false
end

function DSHooks.bottomVisible(b)
  if not (host(b) and Runtime.wantsHook("battle.bottom_ui_visible")) then return true end
  return Runtime.call("battle.bottom_ui_visible", shown, b) ~= false
end

function DSHooks.markerVisible(b)
  if not (host(b) and Runtime.wantsHook("battle.caught_marker_visible")) then return true end
  return Runtime.call("battle.caught_marker_visible", shown, b) == true
end

function DSHooks.moveGrid(b)
  if not (host(b) and Runtime.wantsHook("battle.move_grid_navigation")) then return true end
  return Runtime.call("battle.move_grid_navigation", shown, b) == true
end

function DSHooks.overlay(b)
  if not (host(b) and Runtime.wantsHook("battle.overlay")) then return end
  love.graphics.push("all")
  local ok, err = pcall(Runtime.call, "battle.overlay", function() end, b)
  love.graphics.pop()
  if not ok then error(err, 0) end
end

function DSHooks.alarm(b, on, apply)
  if not (host(b) and Runtime.wantsHook("battle.low_health_alarm")) then return apply(on) end
  Runtime.call("battle.low_health_alarm", function(ctx) apply(ctx.on == true) end, { on = on, battle = b })
end

function DSHooks.auxiliary(b)
  local game = host(b)
  if not (game and Runtime.wantsHook("battle.menu_auxiliary")) then return false end
  return Runtime.call("battle.menu_auxiliary", function() return false end, game,
    { kind = b.trainer and "trainer" or "wild" }) == true or game.battle ~= b
end

function DSHooks.charges(b, user, target, move, called)
  if not (host(b) and Runtime.wantsHook("battle.charge_required")) then return true end
  return Runtime.call("battle.charge_required", function(ctx) return ctx.charge end,
    { battle = b, user = user, target = target, move = loan(move), charge = true, isCalled = called == true }) ~= false
end

function DSHooks.catchExperience(b)
  if not (host(b) and Runtime.wantsHook("battle.catch_exp")) then return false end
  return Runtime.call("battle.catch_exp", function() return false end, { battle = b }) == true
end

function DSHooks.award(b, foe, party, fought, holders, natural, give)
  if not (host(b) and Runtime.wantsHook("battle.exp_award")) then return natural() end
  local recipients, sharing, alive = {}, {}, {}
  for i, mon in ipairs(party) do
    if fought[i] then recipients[#recipients + 1], alive[#alive + 1] = i, mon end
    if holders[i] then sharing[#sharing + 1] = i end
  end
  Runtime.call("battle.exp_award", natural, { battle = b, participants = #alive, alive = alive,
    recipients = recipients, holders = sharing, halved = #sharing > 0, loser = foe,
    applyShare = function(mon, split, ...)
      local silent = select("#", ...) > 0 and not (...)
      for i, member in ipairs(party) do
        if member == mon then return give(i, whole(split, 1, 65535) or 1, silent) end
      end
    end })
end

function DSHooks.switchOrItem(b, natural)
  local game = host(b)
  if not (game and Runtime.wantsHook("battle.enemy_switch_or_item")) then return natural() end
  local native, public
  local wanted = Runtime.call("battle.enemy_switch_or_item", function()
    native = natural()
    public = native and { kind = native.kind, index = native.index, item = named(game, "item", native.item) }
    return public or false
  end, b)
  if wanted == true then return native end
  if type(wanted) == "table" then
    local out = { kind = wanted.kind, index = whole(wanted.index or wanted.slot, 1, 6) }
    out.item = wanted.item ~= nil and numbered(game, "item", wanted.item) or nil
    if native and out.kind == native.kind and (out.kind == "item" and out.item == native.item
        or out.kind == "switch" and out.index == native.index) then return native end
    return out, native
  end
  return nil, native
end

function DSHooks.residuals(b, weather, turn, members)
  local game = host(b)
  if not (game and Runtime.wantsHook("battle.field_residual")) then return {} end
  local views, places = {}, {}
  for _, mon in ipairs(members) do
    local id = DSRecords.place(mon, generation(game), game.data)
    if id and mon.hp > 0 then
      local side = id % 2 == 0 and "player" or "enemy"
      local kind = species(game, mon)
      local view = { side = side, name = b.label and b:label(mon) or mon.name, hp = mon.hp, maxHp = mon.maxHp,
        types = kind and kind.types and { unpack(kind.types) } or {}, vanished = false, battlerId = id }
      views[id], places[id] = view, mon
      if id < 2 or not views[side] then views[side], places[side] = view, mon end
    end
  end
  if not (views.player and views.enemy) then return {} end
  local rows = Runtime.call("battle.field_residual", function() return {} end,
    { field = { weather = weather, tokens = {} }, battlers = views, turn = turn })
  local out = {}
  for _, row in ipairs(type(rows) == "table" and getmetatable(rows) == nil and rows or {}) do
    if type(row) == "table" and (row.side == "player" or row.side == "enemy") then
      local id = row.battlerId or row.battler
      local mon = places[id == nil and row.side or id]
      if mon and views[id == nil and row.side or id].side == row.side
          and type(row.amount) == "number" and row.amount > 0 and row.amount % 1 == 0 and row.amount < math.huge
          and (row.message == nil or type(row.message) == "string") then
        out[#out + 1] = { mon = mon, amount = row.amount, message = row.message }
      end
    end
  end
  return out
end

DSHooks.host = host
DSHooks.live, DSHooks.numbered, DSHooks.sound, DSHooks.whole = live, numbered, sound, whole

return DSHooks
