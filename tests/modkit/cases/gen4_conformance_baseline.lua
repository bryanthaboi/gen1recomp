-- First runnable mod API conformance baseline for HeartGold (#2300 / #538).
-- ROM-free, headless, in-memory only.
--
-- Covers:
--   1. Real exercised mod effects in existing supported games (Red Gen 1
--      save.new_game and FireRed Gen 3 battle.style), proving registration,
--      execution, argument validity, and observable return-path game effect.
--   2. Gate-off HeartGold (Gen 4) control proving production mod targeting
--      stays closed, UnifiedCallbacks rejects Gen 4, Loader gates games:["all"]
--      as wrong_generation with 0 hooks active, and Sdk.gen4Data aligns with
--      tests/gen4/support/route33_save.lua.
--   3. Negative fixtures proving stubs / dead registrations / throwing hooks
--      and silent no-op hooks NEVER count as working conformance.
--   4. Gen 4 scanner isolation checks (Sites.generations & Sites.collect).

package.path = "./?.lua;./?/init.lua;" .. package.path
_G.love = _G.love or require("tests.love_stub")

local T = require("tests.modkit")
local Runtime = require("src.mods.Runtime")
local ModTargets = require("src.mods.ModTargets")
local UnifiedCallbacks = require("src.mods.UnifiedCallbacks")
local GameVersion = require("src.core.GameVersion")
local SaveData = require("src.core.SaveData")
local Sites = require("tests.modkit.callback_sites")

-- Strict conformance verifier: explicitly separates registration, execution,
-- runtime errors, and observable game effect so stubs never count as working.
local function verifyConformance(trace)
  if (trace.registered or 0) <= 0 then
    return false, "never_registered"
  end
  if (trace.executed or 0) <= 0 then
    return false, "registered_not_exercised"
  end
  if (trace.errors or 0) > 0 then
    return false, "runtime_errors"
  end
  if trace.effectChanged ~= true then
    return false, "no_observable_effect"
  end
  return true, "ok"
end

-- Shared games:["all"] API 2 fixture with one real Gen 1 effect (save.new_game)
-- and one real Gen 3 effect (battle.style).
local ALL_GAME_FIXTURE = {
  ["mods/conf_probe/manifest.json"] = [[{"id":"conf_probe","name":"Conformance Probe",
    "version":"1.0.0","api":2,"games":["all"],"entry":"main.lua"}]],
  ["mods/conf_probe/main.lua"] = [[
    local mod = ...
    local e = mod.exports
    e.registered = 0
    e.newGameCalls = 0
    e.styleCalls = 0

    mod.hooks:wrap("save.new_game", function(next, save)
      e.newGameCalls = e.newGameCalls + 1
      local out = next(save)
      e.sawSaveTable = type(out) == "table"
      e.vanillaMoney = out and out.money
      if out then out.money = 7777 end
      return out
    end)
    e.registered = e.registered + 1

    mod.hooks:wrap("battle.style", function(next, battle)
      e.styleCalls = e.styleCalls + 1
      e.sawBattle = battle
      e.vanillaStyle = next(battle)
      return "set"
    end)
    e.registered = e.registered + 1
  ]],
}

-- ============================================================================
-- 1. Real exercised effects in existing supported games (Red Gen 1 & FireRed Gen 3)
-- ============================================================================
do
  local savedVersion = GameVersion.get()
  GameVersion.set("red")

  local vanillaRun = T.sdk.loadNone({ generation = 1, version = "red" })
  local vanillaSave = SaveData.newGame()
  T.eq(vanillaSave.money, 3000, "Red vanilla SaveData.newGame starts with 3000 money")
  vanillaRun.release()

  local run = T.sdk.loadMods({ "mods/conf_probe" },
    { fs = T.sdk.memfs(ALL_GAME_FIXTURE), generation = 1, version = "red" })
  T.eq(#run.errors, 0, "Red all-game conformance probe loads clean")
  local exp = run.loader.exports.conf_probe
  T.eq(exp.registered, 2, "Red probe registered both hooks")
  T.eq(exp.newGameCalls, 0, "Red probe not yet executed before host trigger")

  local moddedSave = SaveData.newGame()
  T.eq(exp.newGameCalls, 1, "Red save.new_game executed exactly once")
  T.eq(exp.sawSaveTable, true, "Red save.new_game received valid save table")
  T.eq(exp.vanillaMoney, 3000, "Red save.new_game vanilla chain returned 3000")
  T.eq(moddedSave.money, 7777, "Red save.new_game return-path effect changed money 3000->7777")
  local ok, why = verifyConformance({
    registered = exp.registered,
    executed = exp.newGameCalls,
    errors = #Runtime.errors,
    effectChanged = moddedSave.money ~= vanillaSave.money and moddedSave.money == 7777,
  })
  T.eq(ok, true, "Red real effect passes strict conformance gate (" .. why .. ")")
  run.release()
  GameVersion.set(savedVersion)
end

do
  local Battle = require("src.core.game3.battle.init")
  local savedRuntime = package.loaded["src.core.game3.runtime"]
  local session = { version = "firered", options = { battleStyle = 0 } }
  package.loaded["src.core.game3.runtime"] = { getSession = function() return session end }
  local st = { session = session }

  local vanillaRun = T.sdk.loadNone({ generation = 3, version = "firered", data = T.sdk.gen3Data() })
  T.eq(Battle.battleStyle(st), "shift", "FireRed vanilla battleStyle reads SHIFT")
  vanillaRun.release()

  local run = T.sdk.loadMods({ "mods/conf_probe" }, {
    fs = T.sdk.memfs(ALL_GAME_FIXTURE),
    generation = 3,
    version = "firered",
    data = T.sdk.gen3Data(),
  })
  T.eq(#run.errors, 0, "FireRed all-game conformance probe loads clean")
  local exp = run.loader.exports.conf_probe
  local styled = Battle.battleStyle(st)
  T.eq(exp.styleCalls, 1, "FireRed battle.style executed exactly once")
  T.check(exp.sawBattle == st, "FireRed battle.style received the active battle state")
  T.eq(exp.vanillaStyle, "shift", "FireRed battle.style vanilla chain returned shift")
  T.eq(styled, "set", "FireRed battle.style return-path effect changed shift->set")
  T.eq(session.options.battleStyle, 0, "FireRed saved option remains untouched")
  local ok, why = verifyConformance({
    registered = exp.registered,
    executed = exp.styleCalls,
    errors = #Runtime.errors,
    effectChanged = styled == "set",
  })
  T.eq(ok, true, "FireRed real effect passes strict conformance gate (" .. why .. ")")
  run.release()
  package.loaded["src.core.game3.runtime"] = savedRuntime
end

-- ============================================================================
-- 2. Gate-off HeartGold (Gen 4) control — production mod targeting stays closed
-- ============================================================================
do
  local manifest = { id = "conf_probe", games = ModTargets.normalize({ "all" }) }
  T.eq(GameVersion.generation("heartgold"), 4, "HeartGold is generation 4")
  T.eq(GameVersion.isStandard("heartgold"), false, "HeartGold stays outside standard mod targets")
  T.eq(ModTargets.supports(manifest, "heartgold"), false, "games:['all'] does not target HeartGold while gated off")
  T.eq(ModTargets.runsHere(manifest, "heartgold", 4, false), false, "HeartGold runsHere is false")
  T.eq(ModTargets.runsHere(manifest, "heartgold", 4, true), false, "even forced=true cannot open gated HeartGold targeting")

  for _, pair in ipairs({
    { "hooks", "save.new_game" },
    { "hooks", "battle.style" },
    { "hooks", "core.update" },
    { "events", "game.ready" },
  }) do
    local sup, reason = UnifiedCallbacks.supports(pair[1], pair[2], 4, "heartgold")
    T.eq(sup, false, "UnifiedCallbacks refuses Gen 4 " .. pair[1] .. "/" .. pair[2])
    T.check(type(reason) == "string" and #reason > 0, "UnifiedCallbacks gives explicit refusal reason for Gen 4")
  end

  local gen4Data = T.sdk.gen4Data()
  T.eq(gen4Data.version, "heartgold", "Sdk.gen4Data exposes synthetic HeartGold fixture")
  T.eq(gen4Data.save.map, 37, "Sdk.gen4Data aligns with Route 33 fixture")

  local run = T.sdk.loadMods({ "mods/conf_probe" }, {
    fs = T.sdk.memfs(ALL_GAME_FIXTURE),
    generation = 4,
    version = "heartgold",
    data = gen4Data,
  })
  T.eq(#run.errors, 0, "HeartGold gate-off load produces zero fatal errors")
  local modEntry = run.loader.mods.conf_probe
  T.check(modEntry ~= nil, "HeartGold loader discovered conf_probe")
  T.eq(modEntry and modEntry.state, "wrong_generation", "HeartGold gates games:['all'] off as wrong_generation")
  T.eq(run.loader.exports.conf_probe, nil, "HeartGold gate-off never executes mod entry chunk")
  T.eq(Runtime.wantsHook("save.new_game"), false, "HeartGold gate-off installs no save.new_game hook")
  T.eq(Runtime.wantsHook("battle.style"), false, "HeartGold gate-off installs no battle.style hook")
  run.release()
end

-- ============================================================================
-- 3. Negative fixtures — registration without execution, throwing hook/listener,
--    and silent no-op stub MUST NEVER count as working conformance
-- ============================================================================
do
  -- 3A: Registration without execution (dead hook & dead event listener)
  local DEAD_FIXTURE = {
    ["mods/dead_reg/manifest.json"] = [[{"id":"dead_reg","name":"Dead Reg",
      "version":"1.0.0","api":2,"games":["red"],"entry":"main.lua"}]],
    ["mods/dead_reg/main.lua"] = [[
      local mod = ...
      local e = mod.exports
      e.registered, e.executed = 0, 0
      mod.hooks:wrap("battle.style", function(next, b)
        e.executed = e.executed + 1
        return "set"
      end)
      e.registered = e.registered + 1
      mod.events:on("game.ready", function()
        e.executed = e.executed + 1
      end)
      e.registered = e.registered + 1
    ]],
  }
  local run = T.sdk.loadMods({ "mods/dead_reg" },
    { fs = T.sdk.memfs(DEAD_FIXTURE), generation = 1, version = "red" })
  T.eq(#run.errors, 0, "negative dead-registration fixture loads with 0 load errors")
  T.eq(Runtime.wantsHook("battle.style"), true, "hook registration alone flips wantsHook=true")
  T.eq(Runtime.wants("game.ready"), true, "event registration alone flips wants=true")
  local exp = run.loader.exports.dead_reg
  T.eq(exp.registered, 2, "both callbacks registered")
  T.eq(exp.executed, 0, "neither callback ever executed")
  local ok, why = verifyConformance({
    registered = exp.registered,
    executed = exp.executed,
    errors = #Runtime.errors,
    effectChanged = false,
  })
  T.eq(ok, false, "registration without execution MUST fail conformance")
  T.eq(why, "registered_not_exercised", "failure explicitly names registered_not_exercised")
  run.release()
end

do
  -- 3B: Throwing hook & throwing event listener (errors attributed, vanilla preserved, conformance rejected)
  local savedVersion = GameVersion.get()
  GameVersion.set("red")
  local THROW_FIXTURE = {
    ["mods/throw_probe/manifest.json"] = [[{"id":"throw_probe","name":"Throw Probe",
      "version":"1.0.0","api":2,"games":["red"],"entry":"main.lua"}]],
    ["mods/throw_probe/main.lua"] = [[
      local mod = ...
      local e = mod.exports
      e.registered, e.executed = 0, 0
      mod.hooks:wrap("save.new_game", function()
        e.executed = e.executed + 1
        error("deliberate hook failure")
      end)
      e.registered = e.registered + 1
      mod.events:on("save.created", function()
        e.executed = e.executed + 1
        error("deliberate listener failure")
      end)
      e.registered = e.registered + 1
    ]],
  }
  local run = T.sdk.loadMods({ "mods/throw_probe" },
    { fs = T.sdk.memfs(THROW_FIXTURE), generation = 1, version = "red" })
  local Logger = require("src.core.Logger")
  local origWarn, origErr = Logger.warn, Logger.error
  local logged = {}
  Logger.warn = function(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
  Logger.error = function(fmt, ...) logged[#logged + 1] = string.format(fmt, ...) end
  local exp = run.loader.exports.throw_probe
  local save = SaveData.newGame()
  Runtime.emit("save.created", { save = save })
  Logger.warn, Logger.error = origWarn, origErr
  T.eq(exp.executed, 2, "throwing hook and listener were both reached")
  T.eq(save.money, 3000, "throwing hook falls back cleanly to vanilla 3000 money")
  T.eq(#logged, 2, "both runtime failures logged with mod attribution")
  T.check(logged[1] and logged[1]:find("[throw_probe] hook save.new_game failed", 1, true) ~= nil,
    "hook failure attributed to throw_probe")
  T.check(logged[2] and logged[2]:find("[throw_probe] event save.created", 1, true) ~= nil,
    "listener failure attributed to throw_probe")
  local ok, why = verifyConformance({
    registered = exp.registered,
    executed = exp.executed,
    errors = #logged,
    effectChanged = save.money ~= 3000,
  })
  T.eq(ok, false, "throwing callbacks MUST fail conformance")
  T.eq(why, "runtime_errors", "failure explicitly names runtime_errors")
  run.release()
  GameVersion.set(savedVersion)
end

do
  -- 3C: Silent no-op stub (executes without error, produces no game effect)
  local savedVersion = GameVersion.get()
  GameVersion.set("red")
  local NOOP_FIXTURE = {
    ["mods/noop_stub/manifest.json"] = [[{"id":"noop_stub","name":"No-Op Stub",
      "version":"1.0.0","api":2,"games":["red"],"entry":"main.lua"}]],
    ["mods/noop_stub/main.lua"] = [[
      local mod = ...
      local e = mod.exports
      e.registered, e.executed = 1, 0
      mod.hooks:wrap("save.new_game", function(next, save)
        e.executed = e.executed + 1
        return next(save)
      end)
    ]],
  }
  local run = T.sdk.loadMods({ "mods/noop_stub" },
    { fs = T.sdk.memfs(NOOP_FIXTURE), generation = 1, version = "red" })
  local exp = run.loader.exports.noop_stub
  local save = SaveData.newGame()
  T.eq(exp.executed, 1, "no-op stub executed")
  T.eq(save.money, 3000, "no-op stub left vanilla value unchanged")
  local ok, why = verifyConformance({
    registered = exp.registered,
    executed = exp.executed,
    errors = #Runtime.errors,
    effectChanged = save.money ~= 3000,
  })
  T.eq(ok, false, "silent no-op stub MUST fail conformance")
  T.eq(why, "no_observable_effect", "failure explicitly names no_observable_effect")
  run.release()
  GameVersion.set(savedVersion)
end

-- ============================================================================
-- 4. Scanner Gen 4 isolation proof (Sites.generations & Sites.collect)
-- ============================================================================
do
  local probe = Sites.collect("src/core/Game4.lua",
    'Runtime.emit("game.ready", {})\nRuntime.call("save.new_game", fn)')
  T.eq(probe.events["game.ready"][4], true, "scanner attributes Game4.lua event to Gen 4")
  T.eq(probe.events["game.ready"][1], nil, "scanner does not misattribute Game4.lua to Gen 1")
  T.eq(probe.hooks["save.new_game"][4], true, "scanner attributes Game4.lua hook to Gen 4")
  T.eq(probe.hooks["save.new_game"][3], nil, "scanner does not misattribute Game4.lua to Gen 3")
end

T.finish("gen4_conformance_baseline")
