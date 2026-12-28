-- Module routing is separate from target selection. A normal HeartGold boot
-- must skip the probe; only this fixture calls the skipped sandbox entry.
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
    out.world = function() return mod.world:current() end
    out.battle = function() return mod.battle:snapshot() end
    out.submit = function(intent) return mod.battle:submit(intent) end
    if mod.supports then
      out.supports = function(kind, name) return mod:supports(kind, name) end
    end
  end
]]

local function boot(version, api)
  local fs = T.sdk.memfs({
    ["mods/routing/manifest.json"] = ([=[{"id":"routing","name":"Routing",
      "version":"1.0","entry":"main.lua","api":%d,"games":["all"],
      "permissions":["engine_internals"]}]=]):format(api),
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
  T.eq(mod.state, "wrong_generation", "normal HeartGold discovery stays gated")
  T.eq(loader.exports.routing, nil, "no entry executed by selection")
  loader:_loadMod(mod)
  local probe = loader.exports.routing
  T.eq(probe.gen, 4, "active game supplies the generation")
  T.eq(probe.save, loader.game.save, "mod.game is the injected HeartGold game")
  T.eq(probe.entryValue, inventory, "same-generation require resolves")
  for _, name in ipairs({ "src.core.Game", "src.world.WorldAPI", "src.battle.BattleAPI",
      "src.core.Game2", "src.battle.gen2.Mon", "src.core.Game3", "src.core.game3.rng" }) do
    local ok, why = probe.try(name)
    denied(ok, why, name, 4)
  end
  T.eq(Loader.apiModule("world", loader.generation, loader.version), "src.world.game4.WorldAPI",
    "legacy and unified world use the HeartGold adapter")
  local current, why = probe.world()
  T.eq(current, nil, "no location on the title")
  T.eq(why, "no adventure is open", "the HeartGold reader explains why")

  T.eq(Loader.apiModule("battle", loader.generation, loader.version), "src.battle.game4.BattleAPI",
    "legacy and unified battle use the HeartGold adapter")
  local snapshot, reason = probe.battle()
  T.eq(snapshot, nil, "no snapshot on the title")
  T.eq(reason, "no battle", "snapshot explains the missing battle")
  local accepted, message = probe.submit({ kind = "move", slot = 1, id = 1, revision = 1 })
  T.eq(accepted, nil, "no battle intent accepted on the title")
  T.eq(message, "no battle", "submit explains the missing battle")
  if api == 3 then
    T.eq(probe.supports("world", "current"), true, "world read is available")
    T.eq(probe.supports("world", "warpTo"), false, "no advertised warp support")
    local supported, detail = probe.supports("battle", "snapshot")
    T.eq(supported, false, "no new battle capability surface")
    T.eq(detail, "unsupported surface: battle", "same capability contract as other games")
  end
end
GameVersion.set(old)
Loader.endSession()
T.sdk.restoreRuntime()
T.finish("gen4_module_routing")
