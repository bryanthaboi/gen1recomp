-- Regression test for #2415 / #2424: mod selection boundaries through the real Loader.
-- ROM-free, headless, in-memory only (reuses tests.modkit SDK fixtures).
--
-- Proves:
--   1. Stale forced overrides ({ heartgold = true } or legacy bool) on gated
--      HeartGold (Gen 4) CANNOT execute games:["all"] or games:["red"] mods,
--      and setGen2Forced on HeartGold returns false, false with no options write.
--   2. Explicit gated-only API 1 games:["heartgold"] and games:["gen4"] are
--      refused at discovery (preventing Red fallback and even stale Red force),
--      while omitted/empty games, mixed ["heartgold", "red"], and normal
--      supported controls retain their behavior with real SaveData.newGame effects.
--   3. Normal supported cross-gen forcing (Red-only forced onto Gold) keeps working.
--   4. API 3 can select either DS host explicitly, with independent switches.

package.path = "./?.lua;./?/init.lua;" .. package.path
_G.love = _G.love or require("tests.love_stub")

local T = require("tests.modkit")
local Loader = require("src.mods.Loader")
local Manifest = require("src.mods.Manifest")
local Runtime = require("src.mods.Runtime")
local ModTargets = require("src.mods.ModTargets")
local GameVersion = require("src.core.GameVersion")
local SaveData = require("src.core.SaveData")
local SaveSerializer = require("src.core.SaveSerializer")
local Json = require("src.link.Json")

local function makeMod(id, api, gamesField, targetMoney, gen2compat)
  local mf = { id = id, name = id, version = "1.0.0", api = api, entry = "main.lua" }
  if gamesField ~= nil then mf.games = gamesField end
  mf.gen2compat = gen2compat
  local body = [[
    local mod = ...
    local e = mod.exports
    e.ran = (e.ran or 0) + 1
    e.hookCalls = 0
  ]]
  if targetMoney then
    body = body .. ([[
      mod.hooks:wrap("save.new_game", function(next, save)
        e.hookCalls = e.hookCalls + 1
        local out = next(save)
        if out then out.money = %d end
        return out
      end)
    ]]):format(targetMoney)
  end
  return {
    ["mods/" .. id .. "/manifest.json"] = Json.encode(mf),
    ["mods/" .. id .. "/main.lua"] = body,
  }
end

local function merge(...)
  local out = {}
  for i = 1, select("#", ...) do
    for k, v in pairs(select(i, ...)) do out[k] = v end
  end
  return out
end

local function bootLoader(version, generation, files, optionsTable, extraFn)
  local store = {}
  for k, v in pairs(files) do store[k] = v end
  if optionsTable then
    store["options.lua"] = SaveSerializer.encode(optionsTable)
  end
  local fs = T.sdk.memfs(store)
  fs.remove = function(p) store[p] = nil; return true end
  fs.createDirectory = function() return true end

  local oldFs, oldPortable, oldVer = _G.love.filesystem, SaveData.portableFs, GameVersion.get()
  _G.love.filesystem = fs
  SaveData.portableFs = function() return fs end
  assert(SaveData.persistenceFs() == fs, "gen4_selection_boundaries must stay strictly in memory")
  SaveData.resetSlotState()
  SaveData.invalidateOptionsCache()
  GameVersion.set(version)

  T.sdk.captureRuntime()
  local data = generation >= 4 and {} or T.fixtures.fresh()
  local loader = Loader.new({ fs = fs, generation = generation, version = version })
  loader:load(data)

  local result = {
    loader = loader,
    mods = {},
    errors = loader.errors,
    wantsNewGame = Runtime.wantsHook("save.new_game"),
    newGameMoney = SaveData.newGame().money,
  }
  for id, mod in pairs(loader.mods) do
    local exp = loader.exports[id]
    result.mods[id] = {
      state = mod.state,
      forcedGen2 = mod.forcedGen2 == true,
      isForced = loader:isGen2Forced(id),
      ran = exp and exp.ran or 0,
      hookCalls = exp and exp.hookCalls or 0,
      skipReason = mod.skipReason,
    }
  end
  if extraFn then extraFn(loader, fs, store, result) end

  T.sdk.restoreRuntime()
  _G.love.filesystem = oldFs
  SaveData.portableFs = oldPortable
  SaveData.resetSlotState()
  SaveData.invalidateOptionsCache()
  GameVersion.set(oldVer)
  return result
end

-- ============================================================================
-- 1. Stale forced overrides on gated HeartGold (Gen 4) MUST NOT execute
-- ============================================================================
do
  local hgFiles = merge(
    makeMod("all_mod", 2, { "all" }, 7100),
    makeMod("red_mod", 2, { "red" }, 7200)
  )

  -- 1A: Stale per-version { heartgold = true } force + enabled in options.lua
  local optsPerVer = SaveData.defaultOptions()
  optsPerVer.mods = { all_mod = true, red_mod = true }
  optsPerVer.modsGen2 = {
    all_mod = { heartgold = true },
    red_mod = { heartgold = true },
  }
  local r1 = bootLoader("heartgold", 4, hgFiles, optsPerVer, function(loader, _, store, res)
    local beforeOpts = store["options.lua"]
    local ok, persisted = loader:setGen2Forced("all_mod", true)
    res.setForcedOk = ok
    res.setForcedPersisted = persisted
    res.forcedAfterApi = loader:isGen2Forced("all_mod")
    res.optsUnchanged = (store["options.lua"] == beforeOpts)
  end)
  T.eq(r1.mods.all_mod.state, "wrong_generation", "HG stale per-version force: all_mod gated as wrong_generation")
  T.eq(r1.mods.all_mod.ran, 0, "HG stale per-version force: all_mod entry never runs")
  T.eq(r1.mods.all_mod.forcedGen2, false, "HG stale per-version force: all_mod not forcedGen2")
  T.eq(r1.mods.all_mod.isForced, false, "HG stale per-version force: isGen2Forced(all_mod) is false")
  T.eq(r1.mods.red_mod.state, "wrong_generation", "HG stale per-version force: red_mod gated as wrong_generation")
  T.eq(r1.mods.red_mod.ran, 0, "HG stale per-version force: red_mod entry never runs")
  T.eq(r1.mods.red_mod.forcedGen2, false, "HG stale per-version force: red_mod not forcedGen2")
  T.eq(r1.mods.red_mod.isForced, false, "HG stale per-version force: isGen2Forced(red_mod) is false")
  T.eq(r1.wantsNewGame, false, "HG stale per-version force: zero runtime hooks installed")
  T.eq(r1.newGameMoney, 3000, "HG stale per-version force: SaveData.newGame stays vanilla 3000")
  T.eq(r1.setForcedOk, false, "HG setGen2Forced(all_mod, true) returns false")
  T.eq(r1.setForcedPersisted, false, "HG setGen2Forced(all_mod, true) returns persisted=false")
  T.eq(r1.forcedAfterApi, false, "HG isGen2Forced(all_mod) stays false after setGen2Forced")
  T.eq(r1.optsUnchanged, true, "HG setGen2Forced leaves options.lua unchanged (no write)")

  -- 1B: Legacy boolean modsGen2[id] = true on gated HeartGold
  local optsBool = SaveData.defaultOptions()
  optsBool.mods = { all_mod = true, red_mod = true }
  optsBool.modsGen2 = { all_mod = true, red_mod = true }
  local r1b = bootLoader("heartgold", 4, hgFiles, optsBool)
  T.eq(r1b.mods.all_mod.state, "wrong_generation", "HG stale bool force: all_mod gated off")
  T.eq(r1b.mods.all_mod.ran, 0, "HG stale bool force: all_mod never runs")
  T.eq(r1b.mods.red_mod.state, "wrong_generation", "HG stale bool force: red_mod gated off")
  T.eq(r1b.mods.red_mod.ran, 0, "HG stale bool force: red_mod never runs")
  T.eq(r1b.wantsNewGame, false, "HG stale bool force: zero runtime hooks installed")
end

-- ============================================================================
-- 2. Explicit gated-only API 1 games:["heartgold"] / ["gen4"] MUST NOT fall
--    back onto Red (even with stale Red force), while omitted/empty/mixed and
--    API 2 refusals retain their contracts
-- ============================================================================
do
  -- 2A: API 1 explicit heartgold & gen4 on Red (with stale Red force too) must not load or run
  local explicitHgFiles = merge(
    makeMod("api1_hg", 1, { "heartgold" }, 7301),
    makeMod("api1_gen4", 1, { "gen4" }, 7302)
  )
  local staleRedForce = SaveData.defaultOptions()
  staleRedForce.mods = { api1_hg = true, api1_gen4 = true }
  staleRedForce.modsGen2 = { api1_hg = { red = true }, api1_gen4 = { red = true } }
  local r2a = bootLoader("red", 1, explicitHgFiles, staleRedForce)
  T.eq(r2a.mods.api1_hg, nil, "Red: API 1 games:['heartgold'] refused at discovery (absent from loader.mods)")
  T.eq(r2a.mods.api1_gen4, nil, "Red: API 1 games:['gen4'] refused at discovery (absent from loader.mods)")
  T.eq(r2a.wantsNewGame, false, "Red: gated-only API 1 mods install zero hooks")
  T.eq(r2a.newGameMoney, 3000, "Red: SaveData.newGame stays vanilla 3000")

  -- 2B: API 1 omitted games, empty games={}, and mixed ["heartgold", "red"] retain their behavior
  local rOmit = bootLoader("red", 1, makeMod("api1_omitted", 1, nil, 6111), SaveData.defaultOptions())
  T.eq(rOmit.mods.api1_omitted.state, "loaded", "Red: API 1 omitted games keeps legacy Gen 1 fallback")
  T.eq(rOmit.mods.api1_omitted.ran, 1, "Red: API 1 omitted games executes entry")
  T.eq(rOmit.mods.api1_omitted.hookCalls, 1, "Red: API 1 omitted games hook exercised")
  T.eq(rOmit.newGameMoney, 6111, "Red: API 1 omitted games produces real SaveData.newGame effect")

  local rEmpty = bootLoader("red", 1, makeMod("api1_empty", 1, {}, 6222), SaveData.defaultOptions())
  T.eq(rEmpty.mods.api1_empty.state, "loaded", "Red: API 1 empty games={} keeps legacy fallback")
  T.eq(rEmpty.mods.api1_empty.ran, 1, "Red: API 1 empty games={} executes entry")
  T.eq(rEmpty.newGameMoney, 6222, "Red: API 1 empty games={} produces real effect")

  local rMixed = bootLoader("red", 1, makeMod("api1_mixed", 1, { "heartgold", "red" }, 6333), SaveData.defaultOptions())
  T.eq(rMixed.mods.api1_mixed.state, "loaded", "Red: API 1 mixed ['heartgold','red'] keeps valid red target")
  T.eq(rMixed.mods.api1_mixed.ran, 1, "Red: API 1 mixed ['heartgold','red'] executes entry")
  T.eq(rMixed.newGameMoney, 6333, "Red: API 1 mixed ['heartgold','red'] produces real effect")

  -- 2C: API 2 explicit heartgold & gen4 remain refused at manifest validation on Red
  local api2HgFiles = merge(
    makeMod("api2_hg", 2, { "heartgold" }, 7401),
    makeMod("api2_gen4", 2, { "gen4" }, 7402)
  )
  local r2c = bootLoader("red", 1, api2HgFiles, SaveData.defaultOptions())
  T.eq(r2c.mods.api2_hg, nil, "Red: API 2 games:['heartgold'] ignored at discovery")
  T.eq(r2c.mods.api2_gen4, nil, "Red: API 2 games:['gen4'] ignored at discovery")
  T.eq(pcall(Manifest.validate, { id = "api2_hg", name = "h", version = "1.0.0", api = 2, entry = "main.lua", games = { "heartgold" } }), false,
    "Manifest.validate refuses API 2 games:['heartgold']")
  T.eq(pcall(Manifest.validate, { id = "api2_gen4", name = "g", version = "1.0.0", api = 2, entry = "main.lua", games = { "gen4" } }), false,
    "Manifest.validate refuses API 2 games:['gen4']")
  T.eq(r2c.wantsNewGame, false, "Red: refused API 2 mods install zero hooks")
  T.eq(r2c.newGameMoney, 3000, "Red: refused API 2 mods leave SaveData.newGame vanilla 3000")
end

-- ============================================================================
-- 3. Supported controls — explicit Red, games:["all"] on Red, and Red-only
--    forced onto supported Gold ALL execute with real return-path effects
-- ============================================================================
do
  local rRed = bootLoader("red", 1, makeMod("red_explicit", 2, { "red" }, 8111), SaveData.defaultOptions())
  T.eq(rRed.mods.red_explicit.state, "loaded", "Red explicit control loads")
  T.eq(rRed.mods.red_explicit.ran, 1, "Red explicit control executes")
  T.eq(rRed.mods.red_explicit.hookCalls, 1, "Red explicit control hook fires")
  T.eq(rRed.newGameMoney, 8111, "Red explicit control changes SaveData.newGame money 3000->8111")

  local rAll = bootLoader("red", 1, makeMod("all_ctrl", 2, { "all" }, 8222), SaveData.defaultOptions())
  T.eq(rAll.mods.all_ctrl.state, "loaded", "Red games:['all'] control loads")
  T.eq(rAll.mods.all_ctrl.ran, 1, "Red games:['all'] control executes")
  T.eq(rAll.mods.all_ctrl.hookCalls, 1, "Red games:['all'] control hook fires")
  T.eq(rAll.newGameMoney, 8222, "Red games:['all'] control changes SaveData.newGame money 3000->8222")

  -- Supported cross-gen forcing (Red-only forced onto Gold) remains intact
  local goldOpts = SaveData.defaultOptions()
  goldOpts.mods = { red_forced = true }
  goldOpts.modsGen2 = { red_forced = { gold = true } }
  local rGold = bootLoader("gold", 2, makeMod("red_forced", 2, { "red" }, 8333), goldOpts)
  T.eq(rGold.mods.red_forced.state, "loaded", "Gold supported force control loads")
  T.eq(rGold.mods.red_forced.forcedGen2, true, "Gold supported force control marks forcedGen2")
  T.eq(rGold.mods.red_forced.ran, 1, "Gold supported force control executes")
  T.eq(rGold.mods.red_forced.hookCalls, 1, "Gold supported force control hook fires")
  T.eq(rGold.newGameMoney, 8333, "Gold supported force control changes SaveData.newGame money 3000->8333")

  T.eq(GameVersion.isStandard("heartgold"), false, "HeartGold stays non-standard")
  T.eq(ModTargets.runsHere({ games = { "all" } }, "heartgold", 4, true), false,
    "ModTargets.runsHere stays false on HeartGold even when forced")
end

-- Selection and entry execution only. The DS host tests exercise gameplay.
for _, version in ipairs({ "heartgold", "black" }) do
  local generation = GameVersion.generation(version)
  local other = version == "heartgold" and "black" or "heartgold"
  local files = merge(
    makeMod("explicit", 3, { version }),
    makeMod("disabled", 3, { "gen4", "gen5" }),
    makeMod("generation", 3, { "gen" .. generation }),
    makeMod("sibling", 3, { other }),
    makeMod("wildcard", 3, { "all" }),
    makeMod("omitted", 3, nil),
    makeMod("legacy", 3, nil, nil, true)
  )
  local opts = SaveData.defaultOptions()
  opts.modsByVersion = { [version] = { disabled = false }, [other] = { disabled = true } }
  opts.modsGen2 = { legacy = true, sibling = { [version] = true }, wildcard = { [version] = true } }
  local result = bootLoader(version, generation, files, opts, function(loader, _, store)
    local before = store["options.lua"]
    local allowed, persisted = loader:setGen2Forced("wildcard", true)
    T.eq(allowed, false, version .. " refuses a new override")
    T.eq(persisted, false, version .. " refuses to persist an override")
    T.eq(store["options.lua"], before, version .. " leaves saved switches untouched")
  end)
  for _, id in ipairs({ "explicit", "generation" }) do
    T.eq(result.mods[id].state, "loaded", version .. " accepts " .. id)
    T.eq(result.mods[id].ran, 1, version .. " executes " .. id .. " exactly once")
  end
  T.eq(result.mods.disabled.state, "disabled", version .. " respects its own switch")
  for _, id in ipairs({ "wildcard", "sibling", "omitted", "legacy" }) do
    T.eq(result.mods[id].state, "wrong_generation", version .. " rejects " .. id)
    T.eq(result.mods[id].ran, 0, version .. " skips " .. id .. " entry")
    T.eq(result.mods[id].isForced, false, version .. " ignores stale overrides for " .. id)
  end
end

T.finish("gen4_selection_boundaries")
