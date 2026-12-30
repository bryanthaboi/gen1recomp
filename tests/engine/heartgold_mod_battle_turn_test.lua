-- #2898: Narrow end-to-end proof that an API 3 mod loaded through normal
-- Game4 startup can observe a real native battle, read a real snapshot,
-- submit one valid move applied once by the engine (PP + HP), and have stale
-- intent replays refused with zero effect. Includes an untargeted control.
package.path = "./?.lua;./?/init.lua;" .. package.path

local bit = require("bit")
local T = require("tests.harness").suite("HeartGold API3 battle turn")
local Session = require("tests.support.heartgold_session")

local MOD_ID = "hg_api3_battle_turn"
local MOD_MANIFEST = ('{"id":"%s","name":"HG API3 Battle Turn","version":"1.0.0",'
  .. '"api":3,"games":["%s"],"entry":"main.lua"}')
local MOD_MAIN = [[
local mod = ...
local out = mod.exports
local battle = mod.battle

out.events = {}
mod.events:on("battle.started", function(ev)
  out.events[#out.events + 1] = {
    event = "battle.started",
    kind = ev.kind,
    double = ev.double,
    species = ev.species,
    speciesId = ev.speciesId,
    level = ev.level,
  }
end)
mod.events:on("battle.turn_started", function(ev)
  local pa = ev.playerAction
  out.events[#out.events + 1] = {
    event = "battle.turn_started",
    turn = ev.turn,
    playerKind = pa and pa.kind,
    playerMove = pa and (pa.id or pa.move),
    playerSlot = pa and pa.slot,
  }
end)
mod.events:on("battle.turn_ended", function(ev)
  out.events[#out.events + 1] = { event = "battle.turn_ended", turn = ev.turn }
end)
mod.events:on("battle.ended", function(ev)
  out.events[#out.events + 1] = { event = "battle.ended", result = ev.result }
end)

out.seen, out.force = {}, {}
local function note(name, pick)
  mod.events:on(name, function(ev) out.seen[#out.seen + 1] = name .. ":" .. tostring(pick(ev)) end)
end
note("battle.damage_dealt", function(ev) return ev.damage .. ":" .. ev.typeMult end)
note("battle.status_inflicted", function(ev) return ev.status end)
note("battle.exp_gained", function(ev) return ev.gained .. ":" .. table.concat(ev.levels, ",") end)
note("battle.ball_thrown", function(ev) return tostring(ev.caught) .. ":" .. ev.shakes end)
note("battle.fainted", function(ev) return ev.species end)
note("pokemon.level_up", function(ev) return ev.prevLevel .. ">" .. ev.level end)
note("pokemon.caught", function(ev) return tostring(ev.isNew) .. ":" .. ev.destination end)
note("flag.changed", function(ev) return tostring(ev.value) end)
for _, name in ipairs({ "battle.damage", "battle.crit", "battle.accuracy", "battle.turn_order",
    "battle.run", "exp.gain", "catch.rate", "battle.enemy_action" }) do
  mod.hooks:wrap(name, function(nextLink, ...)
    local force = out.force[name]
    if force then return force(nextLink, ...) end
    return nextLink(...)
  end)
end

function out.snapshot() return battle:snapshot() end
function out.submit(intent) return battle:submit(intent) end
]]

local function copyTable(v, seen)
  if type(v) ~= "table" then return v end
  seen = seen or {}
  if seen[v] then return seen[v] end
  local out = {}
  seen[v] = out
  for k, val in pairs(v) do out[copyTable(k, seen)] = copyTable(val, seen) end
  return out
end

-- ------- Synthetic battle cartridge (reusing tests/gen4/battle_test.lua fixture
-- stats/moves/learnsets + MAT banks for Ids.of(cart) so CI needs no ROM)
local function u16le(n) return string.char(n % 256, math.floor(n / 256) % 256) end
local function u32le(n)
  return u16le(n % 65536) .. u16le(math.floor(n / 65536) % 65536)
end

local function glyphFor(ch)
  local b = ch:byte()
  if b >= 48 and b <= 57 then return 0x121 + (b - 48) end
  if b >= 65 and b <= 90 then return 0x12b + (b - 65) end
  if b >= 97 and b <= 122 then return 0x145 + (b - 97) end
  if ch == " " then return 0x1de end
  if ch == "'" then return 0x1b3 end
  if ch == "!" then return 0x1ab end
  if ch == "." then return 0x1ae end
  return 0x1de
end

local function encodeMatBank(count, entries)
  local headerSize = 4 + count * 8
  local tableParts = { u16le(count), u16le(0) }
  local dataParts = {}
  local cursor = headerSize
  for index = 0, count - 1 do
    local text = entries[index]
    if text then
      local len = #text + 1
      tableParts[#tableParts + 1] = u32le(cursor) .. u32le(len)
      local codes = {}
      for i = 0, #text - 1 do
        local g = glyphFor(text:sub(i + 1, i + 1))
        local key = ((index + 1) * 596947 + i * 18749) % 65536
        codes[#codes + 1] = u16le(bit.bxor(g, key))
      end
      local endKey = ((index + 1) * 596947 + #text * 18749) % 65536
      codes[#codes + 1] = u16le(bit.bxor(0xffff, endKey))
      dataParts[#dataParts + 1] = table.concat(codes)
      cursor = cursor + len * 2
    else
      tableParts[#tableParts + 1] = u32le(0) .. u32le(0)
    end
  end
  return table.concat(tableParts) .. table.concat(dataParts)
end

local function makeBattleCart()
  local banks = {
    [17]  = encodeMatBank(8, { [6] = "YES", [7] = "NO" }),
    [45]  = encodeMatBank(10, { [9] = "TEXT SPEED" }),
    [196] = encodeMatBank(20, { [4] = "SAVE", [5] = "OPTIONS", [12] = "MENU", [19] = "CONFIRM" }),
    [197] = encodeMatBank(1000, { [979] = "Go!" }),
    [219] = encodeMatBank(50, { [37] = "Boy or girl?", [38] = "Boy", [39] = "Girl", [47] = "YES", [48] = "NO" }),
    [222] = encodeMatBank(537, {}),
    [237] = encodeMatBank(495, { [16] = "Pidgey", [152] = "Chikorita", [494] = "Egg" }),
    [442] = encodeMatBank(20, { [0] = "CONTINUE", [1] = "NEW GAME", [2] = "MYSTERY GIFT", [13] = "PLAYER", [14] = "TIME", [15] = "POKEDEX", [16] = "BADGES" }),
    [719] = encodeMatBank(1, { [0] = "PRESS START" }),
    [750] = encodeMatBank(468, { [33] = "Tackle", [45] = "Growl" }),
    [812] = encodeMatBank(495, {}),
  }
  local growth = {}
  for level = 0, 100 do growth[#growth + 1] = u16le(20 * level) .. u16le(0) end
  local growthTable = table.concat(growth)
  local learnset = u16le(512 + 33) .. u16le(512 + 45) .. u16le(65535)

  local cart = { archive = true }
  function cart:member(path, index)
    if path == "a/0/2/7" then
      return banks[index] or encodeMatBank(1, {})
    elseif path == "a/0/0/2" then
      -- Same stat fixture as tests/gen4/battle_test.lua, with foe HP=80 so one
      -- Tackle leaves the foe alive for post-turn snapshot + stale-intent checks.
      local hp = index == 16 and 80 or 50
      local speed = index == 152 and 100 or 20
      return string.char(hp, 50, 50, speed, 50, 50, 0, 0, 45, 70) .. string.rep("\0", 14)
    elseif path == "a/0/0/3" then
      return growthTable
    elseif path == "a/0/3/3" then
      return learnset
    elseif path == "a/0/1/1" then
      local status = index == 45
      return u16le(status and 18 or 0) .. string.char(status and 2 or 0, status and 0 or 40, 0, 100, 8, 0, 0, 0, 0, 0)
    elseif path == "a/0/1/7" or path == "a/0/0/5" then
      return string.rep("\0", 16)
    elseif path == "a/0/1/0" or path == "a/0/6/1" then
      return ""
    end
    error("unexpected battle cart archive " .. tostring(path) .. " #" .. tostring(index))
  end
  return cart
end

local function bootBattleSession(seedFiles, targeted)
  local files = copyTable(seedFiles)
  files["mods/" .. MOD_ID .. "/manifest.json"] = MOD_MANIFEST:format(MOD_ID, targeted and "gen4" or "all")
  files["mods/" .. MOD_ID .. "/main.lua"] = MOD_MAIN

  local c = Session.start({ canRestart = false, initialFiles = files })

  -- Reload real battle/dialogue/roster modules before c.play("heartgold") so
  -- Game4:load() and ModHost.start() bind to the real modules and synthetic cart
  -- cleanly with zero post-boot reloading.
  local cart = makeBattleCart()
  require("src.import.gen4.Cart").cached = function(version)
    cart.version = version
    return cart
  end
  for _, name in ipairs({
    "src.core.game4.Dialogue",
    "src.core.game4.Inventory",
    "src.core.game4.Identity",
    "src.core.game4.Evolution",
    "src.core.game4.SaveCheck",
    "src.core.game4.State",
    "src.core.game4.Lifecycle",
    "src.core.game4.Title",
    "src.core.Game4",
    "src.mods.gen4.Ids",
    "src.mods.gen4.Records",
    "src.battle.game4.BattleAPI",
  }) do
    package.loaded[name] = nil
  end
  for name in pairs(package.loaded) do
    if name:find("^src%.core%.game4%.battle%.") then package.loaded[name] = nil end
  end
  -- Stub only battle visual/portrait/transition rendering leaves; keep real
  -- Battle, Encounter, Turn, Rules, Roster, Lifecycle, BattleAPI, UnifiedBattle.
  local nop = function() end
  package.loaded["src.core.game4.battle.Transition"] = {
    new = function()
      return { update = function() return true end, draw = nop }
    end,
  }
  package.loaded["src.core.game4.battle.View"] = { draw = nop }
  package.loaded["src.core.game4.battle.Panels"] = { new = function() return {} end }
  package.loaded["src.core.game4.battle.Particles"] = setmetatable({
    bank = function() return { emitters = {} } end,
  }, { __index = function() return nop end })

  local Runtime = require("src.mods.Runtime")
  local g = c.play("heartgold")
  g.world.tile = function() return 0 end
  g.world.weather = function() return 0 end
  g.audio.stopEffect = nop
  g.audio.effect = nop
  g.audio.ambient = nop

  local function waitForChoose()
    for _ = 1, 6000 do
      local b = g.battle
      if not b then return nil end
      if b.phase == "choose" and not b.transition and not b.anim
          and not (b.printer and not b.printer.done) then
        return b
      end
      b:update(0.1)
    end
    error("battle did not reach choose phase")
  end

  return {
    c = c,
    g = g,
    cart = cart,
    Runtime = Runtime,
    waitForChoose = waitForChoose,
    continueGame = function()
      c.enterHgContinueMenu(g)
      T.eq(g.title and g.title.mode, "menu", "reached HeartGold Continue menu")
      g.title.index = 1
      g.title:action(g, "z")
      T.eq(g.title, nil, "Continue entered the field")
    end,
  }
end

-- Seed a valid HeartGold save with a level 5 Chikorita starter + saved enable.
local seedFiles
do
  local init = Session.start({ initialFiles = {} })
  package.loaded["src.core.game4.battle.Roster"] = nil
  package.loaded["src.core.game4.Inventory"] = nil
  package.loaded["src.core.game4.Identity"] = nil
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local slot1 = assert(init.SaveData.createSlot("heartgold"))
  assert(init.SaveData.setActiveSlot("heartgold", slot1))
  local p = Profile.new(0, "GOLD")
  p.fieldVersion = 2
  p.starter = 152
  p.level = 5
  p.canSave, p.optionsButton = true, true
  Profile.prepare(p)
  Roster.prepare(makeBattleCart(), p)
  T.eq(init.SaveData.save(p), true, "seeded Chikorita starter save for battle turn test")

  local opts = init.SaveData.loadOptions()
  init.SaveData.setModEnabled(opts, MOD_ID, true, "heartgold")
  T.check(init.SaveData.saveOptions(opts), "saved enable for API 3 battle fixture")
  seedFiles = copyTable(init.files)
end

-- ------- 1. An enabled games:["all"] mod runs native battle with zero mod callbacks
do
  local untargeted = bootBattleSession(seedFiles, false)
  T.eq(untargeted.g.mods, nil, "untargeted boot mounts no mod loader")
  T.eq(untargeted.Runtime.wants("battle.started"), false, "no battle.started listener on untargeted boot")
  T.eq(untargeted.Runtime.wants("battle.turn_started"), false, "no battle.turn_started listener on untargeted boot")
  T.eq(untargeted.Runtime.wants("battle.turn_ended"), false, "no battle.turn_ended listener on untargeted boot")

  untargeted.continueGame()
  untargeted.g:startBattle(16, 4)
  local b = assert(untargeted.g.battle, "untargeted Game4 started real native battle")
  b.random = function() return 1 end
  untargeted.waitForChoose()
  local ppBefore, foeHpBefore = b.ally.pp["33"], b.foe.hp
  -- Ordinary player turn: field->command->moves->slot1 Tackle.
  untargeted.g:action("z")
  untargeted.g:action("z")
  untargeted.g:action("z")
  untargeted.waitForChoose()
  T.eq(b.turns, 1, "untargeted native battle completed turn 1 normally")
  T.eq(b.ally.pp["33"], ppBefore - 1, "untargeted native battle spent 1 PP on Tackle")
  T.check(b.foe.hp < foeHpBefore, "untargeted native battle damaged foe")
  T.eq(untargeted.g.player.modData, nil, "untargeted battle created no modData")
  T.eq(love.quit(), true, "untargeted battle session quit cleanly")
end

-- ------- 2. Explicit generation target -> real battle -> snapshot -> submit -> verify -> stale replay
do
  local live = bootBattleSession(seedFiles, true)
  local loader = assert(live.g.mods, "Game4:load() started ModHost automatically")
  local probe = assert(loader.exports[MOD_ID],
    "API 3 battle fixture loaded via normal startup: " .. table.concat(loader.errors, " / "))
  T.eq(#loader.errors, 0, "API 3 battle fixture loaded with zero errors")
  T.eq(type(live.g.save), "function", "Game4:save remains callable")

  -- Outside battle: snapshot refuses cleanly.
  local noSnap, noSnapWhy = probe.snapshot()
  T.check(noSnap == nil and noSnapWhy == "no battle", "snapshot outside battle returns no battle")

  live.continueGame()
  local noBattleField, noBattleWhy = probe.snapshot()
  T.check(noBattleField == nil and noBattleWhy == "no battle", "snapshot in field returns no battle")

  -- Start real native wild Pidgey L4 battle from live Game4 instance.
  live.g:startBattle(16, 4)
  local b = assert(live.g.battle, "live Game4 started native wild battle")
  b.random = function() return 1 end

  -- Verify API 3 observed battle.started immediately on Battle:start().
  T.eq(#probe.events, 1, "API 3 observed battle.started once")
  T.same(probe.events[1], {
    event = "battle.started",
    kind = "wild",
    double = false,
    species = "PIDGEY",
    speciesId = 16,
    level = 4,
  }, "API 3 battle.started reports wild PIDGEY level 4")

  -- Advance intro/transition to the first real player command prompt.
  live.waitForChoose()

  -- Read real snapshot at prompt == "menu".
  local snap1, snap1Err = probe.snapshot()
  T.check(type(snap1) == "table", "mod.battle:snapshot() returns live battle table: " .. tostring(snap1Err))
  T.same({ snap1.kind, snap1.double, snap1.prompt, snap1.turn, snap1.player.species, snap1.enemy.species },
    { "wild", false, "menu", 0, "CHIKORITA", "PIDGEY" },
    "snapshot exposes wild CHIKORITA vs PIDGEY at turn 0 menu")
  T.eq(snap1.moves[1].id, "TACKLE", "snapshot slot 1 move is TACKLE")
  T.eq(snap1.moves[1].pp, 8, "snapshot TACKLE starts at 8 PP")
  local foeHpBefore = snap1.enemy.hp
  T.eq(foeHpBefore, b.foe.hp, "snapshot foe HP matches live battle")
  T.check(foeHpBefore > 10, "foe has enough HP to survive one Tackle for post-turn verification")

  -- Step 1: submit Fight menu choice -> moves prompt at new revision.
  local okMenu, menuErr = probe.submit({ id = 1, revision = snap1.revision, kind = "menu", choice = "fight" })
  T.eq(okMenu, true, "submit fight menu choice succeeded: " .. tostring(menuErr))
  local snap2 = assert(probe.snapshot())
  T.eq(snap2.prompt, "moves", "battle advanced to moves prompt")
  T.check(snap2.revision > snap1.revision, "moves prompt has a fresh revision")

  -- Step 2: submit move slot 1 (Tackle) and let the engine resolve turn 1.
  local okMove, moveErr = probe.submit({ id = 2, revision = snap2.revision, kind = "move", slot = 1 })
  T.eq(okMove, true, "submit move slot 1 (Tackle) succeeded: " .. tostring(moveErr))
  live.waitForChoose()

  -- Verify engine applied Tackle ONCE via PP, HP, turn count, and battle events.
  T.eq(b.turns, 1, "engine committed exactly 1 battle turn")
  T.eq(b.ally.pp["33"], 7, "engine decremented TACKLE PP once (8 -> 7)")
  T.check(b.foe.hp < foeHpBefore and b.foe.hp > 0,
    "engine reduced foe HP once (" .. tostring(foeHpBefore) .. " -> " .. tostring(b.foe.hp) .. ")")

  local snap3 = assert(probe.snapshot())
  T.eq(snap3.prompt, "menu", "battle returned to menu prompt for next turn")
  T.eq(snap3.turn, 1, "post-turn snapshot reports turn 1")
  T.eq(snap3.moves[1].pp, 7, "post-turn snapshot reflects 7 PP")
  T.eq(snap3.enemy.hp, b.foe.hp, "post-turn snapshot reflects reduced foe HP")
  T.check(snap3.revision > snap2.revision, "post-turn snapshot has a newer revision")

  T.eq(#probe.events, 3, "API 3 observed battle.started, battle.turn_started, battle.turn_ended")
  T.same(probe.events[2], {
    event = "battle.turn_started",
    turn = 1,
    playerKind = "move",
    playerMove = "TACKLE",
    playerSlot = 1,
  }, "API 3 battle.turn_started recorded committed TACKLE on turn 1")
  T.same(probe.events[3], { event = "battle.turn_ended", turn = 1 },
    "API 3 battle.turn_ended fired once for turn 1")

  -- Step 3: replaying stale intents must be refused and change NOTHING.
  local ppAfter, foeHpAfter, allyHpAfter, eventsAfter = b.ally.pp["33"], b.foe.hp, b.ally.hp, #probe.events

  local repOk, repWhy = probe.submit({ id = 2, revision = snap2.revision, kind = "move", slot = 1 })
  T.check(repOk == nil and repWhy == "replayed intent",
    "exact intent replay refused as replayed intent: " .. tostring(repWhy))

  local staleMoveOk, staleMoveWhy = probe.submit({ id = 3, revision = snap2.revision, kind = "move", slot = 1 })
  T.check(staleMoveOk == nil and staleMoveWhy == "stale battle context",
    "fresh id with stale move revision refused as stale battle context: " .. tostring(staleMoveWhy))

  local staleMenuOk, staleMenuWhy = probe.submit({ id = 4, revision = snap1.revision, kind = "menu", choice = "fight" })
  T.check(staleMenuOk == nil and staleMenuWhy == "stale battle context",
    "fresh id with stale menu revision refused as stale battle context: " .. tostring(staleMenuWhy))

  T.same({ b.turns, b.ally.pp["33"], b.foe.hp, b.ally.hp, b.menu, #probe.events },
    { 1, ppAfter, foeHpAfter, allyHpAfter, "field", eventsAfter },
    "replaying stale intents did not alter turn, PP, HP, menu, or events")

  T.eq(love.quit(), true, "eligible battle session quit cleanly")
end

-- ------- 3. Battle hooks change the outcome and their events report it
do
  local live = bootBattleSession(seedFiles, true)
  local probe = assert(live.g.mods.exports[MOD_ID])
  local force, seen = probe.force, probe.seen
  live.continueGame()
  local Capture = require("src.core.game4.battle.Capture")
  local Ailments = require("src.core.game4.battle.Ailments")
  local State = require("src.core.game4.State")

  T.eq(State.setFlag(live.g, 200, true), true, "flag set")
  T.eq(seen[#seen], "flag.changed:true", "flag.changed reports the new value")
  State.setFlag(live.g, 200, true)
  T.eq(#seen, 1, "setting a set flag reports nothing")

  live.g:startBattle(16, 4)
  local b = assert(live.g.battle)
  b.random = function() return 1 end
  live.waitForChoose()

  T.eq(Ailments.give({ target = b.foe, user = b.ally, battle = b, random = b.random }, "sleep") and "SLP", "SLP", "sleep given")
  T.eq(seen[#seen], "battle.status_inflicted:SLP", "battle.status_inflicted names the status")
  b.foe.status = nil

  force["catch.rate"] = function() return false, 2 end
  T.eq(Capture.roll(b, 4), 2, "catch.rate decides the shakes")
  T.eq(seen[#seen], "battle.ball_thrown:false:2", "battle.ball_thrown reports them")
  force["catch.rate"] = function() return true, 3 end
  T.eq(Capture.roll(b, 4), 4, "catch.rate decides the catch")
  force["battle.run"] = function() return false end
  T.eq(b:_escape(), false, "battle.run decides the escape")

  local order, asked
  force["battle.turn_order"] = function(nextLink, ...) order = nextLink(...) return order end
  force["battle.enemy_action"] = function(nextLink, battle)
    asked = nextLink(battle)
    return { kind = "move", slot = 2 }
  end
  force["battle.damage"] = function(nextLink, ctx)
    local _, info = nextLink(ctx)
    return ctx.user.species == "CHIKORITA" and 7 or 1, info
  end
  local before = b.foe.hp
  for _ = 1, 3 do live.g:action("z") end
  live.waitForChoose()
  T.eq(b.foe.hp, before - 7, "battle.damage decides the damage")
  T.eq(order, true, "battle.turn_order sees the faster side first")
  T.eq(asked and asked.id, "TACKLE", "battle.enemy_action sees the native choice")
  T.eq(b.foe.pp["45"], 7, "battle.enemy_action picks another move")
  local dealt
  for _, row in ipairs(seen) do if row:find("damage_dealt") then dealt = row end end
  T.eq(dealt, "battle.damage_dealt:7:10", "battle.damage_dealt reports what was dealt")

  force["battle.accuracy"] = function() return false end
  before = b.foe.hp
  for _ = 1, 3 do live.g:action("z") end
  live.waitForChoose()
  T.eq(b.foe.hp, before, "battle.accuracy makes the move miss")

  force["battle.accuracy"], force["battle.enemy_action"] = nil, nil
  force["battle.damage"] = function() return 999 end
  force["exp.gain"] = function() return 40 end
  local from = b.player.party[1].level
  for _ = 1, 3 do live.g:action("z") end
  for _ = 1, 6000 do
    if not live.g.battle or seen[#seen]:find("exp_gained") then break end
    b:update(0.1)
    if not b.printer or b.printer.done then live.g:action("z") end
  end
  T.eq(b.player.party[1].level, from + 2, "exp.gain decides the experience")
  local text = table.concat(seen, " ")
  T.check(text:find("battle.fainted:PIDGEY", 1, true), "battle.fainted names the one that fell")
  T.check(text:find("pokemon.level_up:5>6", 1, true) and text:find("pokemon.level_up:6>7", 1, true),
    "pokemon.level_up per level")
  T.check(text:find("battle.exp_gained:40:6,7", 1, true), "battle.exp_gained lists the levels: " .. text)
  T.eq(love.quit(), true, "hook session quit cleanly")
end

Session.restore()
T.finish()
