-- Module routing only applies after an explicit API 3 target is selected.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.modkit")
local Loader = require("src.mods.Loader")
local GameVersion = require("src.core.GameVersion")
local inventory = require("src.core.game4.Inventory")

local entry = [[
  local mod = ...
  local out = mod.exports
  out.gen = mod.generation
  out.try = function(name) return pcall(require, name) end
  out.entryOK, out.entryValue = out.try("src.core.game4.Inventory")
  if mod.generation == 1 then
    mod.world:setFlag("PROBE", true)
    out.snapshot = type(mod.battle.snapshot)
  elseif mod.generation == 4 then
    out.save = mod.game.save
    out.setFlag = function(value) return mod.world:setFlag("mod:visited", value) end
    out.changes = 0
    mod.events:on("flag.changed", function(ev)
      out.changes = out.changes + 1
      out.changed = ev.name
    end)
    out.world = function() return mod.world:current() end
    out.battle = function() return mod.battle:snapshot() end
    out.submit = function(intent) return mod.battle:submit(intent) end
    if mod.supports then
      out.supports = function(kind, name) return mod:supports(kind, name) end
    end
  end
]]

local function boot(version, api, target)
  local fs = T.sdk.memfs({
    ["mods/routing/manifest.json"] = ([=[{"id":"routing","name":"Routing",
      "version":"1.0","entry":"main.lua","api":%d,"games":["%s"],
      "permissions":["engine_internals"]}]=]):format(api, target or "all"),
    ["mods/routing/main.lua"] = entry,
  })
  local loader = Loader.new({ fs = fs, version = version })
  local gen = loader.generation
  loader.game = { save = gen == 4 and function() end or { flags = {} } }
  local data = gen == 3 and T.sdk.gen3Data() or gen == 4 and T.sdk.gen4Data() or {}
  T.check(loader:load(data), "loader boot: " .. tostring(loader.errors[1]))
  return loader
end

local function denied(ok, why, name, generation)
  T.check(not ok and type(why) == "string" and why:find("[routing]", 1, true)
    and why:find(name, 1, true) and why:find("Gen " .. generation .. " game", 1, true),
    name .. " refused by name on Gen " .. generation .. ": " .. tostring(why))
end

local old = GameVersion.get()
T.sdk.captureRuntime()
for gen, version in ipairs({ "red", "gold", "firered" }) do
  local loader = boot(version, 2)
  local probe = loader.exports.routing
  T.eq(probe.gen, gen, "fixture ran on " .. version)
  denied(probe.entryOK, probe.entryValue, "src.core.game4.Inventory", gen)
  for _, name in ipairs({ "src.core.Game4", "src.import.gen4.Cart",
      "src.world.game4.WorldAPI", "src.battle.game4.BattleAPI", "src/core/game4/Profile" }) do
    local ok, why = probe.try(name)
    denied(ok, why, name, gen)
  end
  T.eq(require("src.core.game4.Inventory"), inventory, "engine still sees the loaded module")
  if gen == 1 then
    T.eq(loader.game.save.flags.PROBE, true, "Red world changes the live flag")
    T.eq(probe.snapshot, "function", "Red battle facade resolves")
  end
end

GameVersion.set("heartgold")
T.eq(Loader.apiModule("world"), "src.world.game4.WorldAPI", "active game supplies the world route")
T.eq(Loader.apiModule("battle"), "src.battle.game4.BattleAPI", "active game supplies the battle route")
for _, api in ipairs({ 2, 3 }) do
  local loader = boot(nil, api)
  local mod = loader.mods.routing
  T.eq(mod.state, "wrong_generation", "all never targets HeartGold")
  T.eq(loader.exports.routing, nil, "no entry executed by selection")
end
local previous
for _, target in ipairs({ "heartgold", "gen4" }) do
  local loader = boot(nil, 3, target)
  local probe = assert(loader.exports.routing)
  T.eq(probe.gen, 4, "active game supplies the generation")
  T.eq(probe.save, loader.game.save, "mod.game is the injected HeartGold game")
  T.eq(probe.entryValue, inventory, "same-generation require resolves")
  for _, name in ipairs({ "src.core.Game", "src.world.WorldAPI", "src.battle.BattleAPI",
      "src.core.Game2", "src.battle.gen2.Mon", "src.core.Game3", "src.core.game3.rng" }) do
    local ok, why = probe.try(name)
    denied(ok, why, name, 4)
  end
  T.eq(Loader.apiModule("world", loader.generation, loader.version), "src.world.game4.WorldAPI",
    "API 3 world uses the HeartGold adapter")
  local current, why = probe.world()
  T.eq(current, nil, "no location on the title")
  T.eq(why, "no adventure is open", "the HeartGold reader explains why")

  T.eq(Loader.apiModule("battle", loader.generation, loader.version), "src.battle.game4.BattleAPI",
    "API 3 battle uses the HeartGold adapter")
  local snapshot, reason = probe.battle()
  T.eq(snapshot, nil, "no snapshot on the title")
  T.eq(reason, "no battle", "snapshot explains the missing battle")
  local accepted, message = probe.submit({ kind = "move", slot = 1, id = 1, revision = 1 })
  T.eq(accepted, nil, "no battle intent accepted on the title")
  T.eq(message, "no battle", "submit explains the missing battle")
  T.eq(probe.supports("world", "current"), true, "world read is available")
  T.eq(probe.supports("world", "warpTo"), true, "warps are advertised")
  T.eq(probe.supports("world", "replaceBlock"), false, "no advertised block edits")
  T.eq(probe.supports("battle", "snapshot"), true, "HeartGold exposes battle snapshots")
  T.eq(probe.supports("battle", "submit"), true, "HeartGold accepts supported battle intents")

  local game = loader.game
  game.mods, game.player = loader, {}
  require("src.core.game4.State").adopt(game)
  if previous then
    previous.setFlag(false)
    T.eq(probe.changes, 0, "an older world cannot send flag changes to the current loader")
  end
  T.check(probe.setFlag(true), "mod flag is writable")
  T.check(probe.setFlag(true), "setting the same mod flag again succeeds")
  T.eq(probe.changes, 1, "only a transition emits flag.changed")
  T.eq(probe.changed, "mod.routing.visited", "flag event includes the owner")
  previous = probe
end
GameVersion.set(old)
Loader.endSession()
T.sdk.restoreRuntime()
T.finish("gen4_module_routing")
