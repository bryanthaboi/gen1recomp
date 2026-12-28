package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local Sites = require("tests.modkit.callback_sites")
local UnifiedCallbacks = require("src.mods.UnifiedCallbacks")
local GameVersion = require("src.core.GameVersion")

local catalog = UnifiedCallbacks.catalog()
local found = Sites.scan("src")

-- #2427 / #2638 / #2788 / #2964 / #3300 gated Gen 4 lifecycle sites: literal
-- Runtime sites in src/core/game4/Lifecycle.lua may exist while HeartGold mod
-- targeting and public UnifiedCallbacks.supports(..., 4) remain closed.
local GATED_GEN4_LIFECYCLE = {
  events = {
    ["save.created"]            = "src/core/game4/Lifecycle.lua",
    ["save.loading"]            = "src/core/game4/Lifecycle.lua",
    ["save.loaded"]             = "src/core/game4/Lifecycle.lua",
    ["save.writing"]            = "src/core/game4/Lifecycle.lua",
    ["world.stepped"]           = "src/core/game4/Lifecycle.lua",
    ["world.interacted"]        = "src/core/game4/Lifecycle.lua",
    ["map.entered"]             = "src/core/game4/Lifecycle.lua",
    ["map.exited"]              = "src/core/game4/Lifecycle.lua",
    ["map.reloaded"]            = "src/core/game4/Lifecycle.lua",
    ["player.warped"]           = "src/core/game4/Lifecycle.lua",
    ["battle.started"]          = "src/core/game4/Lifecycle.lua",
    ["battle.turn_started"]     = "src/core/game4/Lifecycle.lua",
    ["battle.turn_ended"]       = "src/core/game4/Lifecycle.lua",
    ["battle.ended"]            = "src/core/game4/Lifecycle.lua",
    ["battle.move_used"]        = "src/core/game4/Lifecycle.lua",
    ["battle.fainted"]          = "src/core/game4/Lifecycle.lua",
    ["battle.battler_switched"] = "src/core/game4/Lifecycle.lua",
    ["battle.ball_thrown"]      = "src/core/game4/Lifecycle.lua",
    ["pokemon.caught"]          = "src/core/game4/Lifecycle.lua",
  },
  hooks = {
    ["save.new_game"] = "src/core/game4/Lifecycle.lua",
    ["save.write"]    = "src/core/game4/Lifecycle.lua",
  },
}

local function onlyFromPath(surface, name, allowedPath)
  local byPath = found.files and found.files[surface] and found.files[surface][name] or {}
  local sawGen4 = false
  for path in pairs(byPath) do
    if Sites.generations(path)[4] then
      if path ~= allowedPath then return false end
      sawGen4 = true
    end
  end
  return sawGen4
end

for _, surface in ipairs({ "events", "hooks" }) do
  local other = surface == "events" and "hooks" or "events"
  for name, gens in pairs(found[surface]) do
    T.check(catalog[surface][name] ~= nil, surface .. " site " .. name .. " is in the catalog")
    T.check(found[other][name] == nil, name .. " is raised on one surface only")
    for gen = 1, 3 do
      local ok = UnifiedCallbacks.supports(surface, name, gen)
      T.eq(ok, gens[gen] == true, surface .. " " .. name .. " Gen " .. gen .. " support matches its call sites")
    end
    local gatedPath = GATED_GEN4_LIFECYCLE[surface][name]
    if gatedPath and gens[4] == true then
      T.eq(onlyFromPath(surface, name, gatedPath), true,
        surface .. " " .. name .. " gated Gen 4 site comes only from " .. gatedPath)
      T.eq(UnifiedCallbacks.supports(surface, name, 4), false,
        surface .. " " .. name .. " Gen 4 supports stays false while HG gate closed")
      T.eq(UnifiedCallbacks.supports(surface, name, 4, "heartgold"), false,
        surface .. " " .. name .. " heartgold supports stays false while HG gate closed")
    else
      local ok = UnifiedCallbacks.supports(surface, name, 4)
      T.eq(ok, gens[4] == true, surface .. " " .. name .. " Gen 4 support matches its call sites")
    end
  end
  for name in pairs(catalog[surface]) do
    T.check(found[surface][name] ~= nil, surface .. " catalog name " .. name .. " has a call site")
  end
end

for _, name in ipairs({ "battle.style", "catch.nickname", "catch.party_full", "transition.style" }) do
  T.check(catalog.hooks[name] ~= nil, name .. " is registrable")
end
T.check(catalog.events["mod.options_changed"] ~= nil, "mod.options_changed is registrable")

for _, version in ipairs(GameVersion.ORDER) do
  local generation = GameVersion.generation(version)
  for _, name in ipairs(UnifiedCallbacks.nativeVersions("hooks", "render.letterbox") or {}) do
    T.eq(GameVersion.generation(name) >= 1, true, "nativeVersions lists real versions")
  end
  for _, name in ipairs({ "battle.style", "catch.nickname", "catch.party_full" }) do
    T.eq(UnifiedCallbacks.supports("hooks", name, generation, version), GameVersion.isStandard(version),
      version .. " " .. name .. " support follows standard engines")
  end
  T.eq(UnifiedCallbacks.supports("events", "pokemon.before_give", generation, version),
    GameVersion.isStandard(version), version .. " pokemon.before_give support follows standard engines")
end
for gen = 1, 3 do
  for _, name in ipairs({ "battle.style", "catch.nickname", "catch.party_full" }) do
    T.eq(found.hooks[name] and found.hooks[name][gen], true, name .. " is called in Gen " .. gen)
  end
  T.eq(found.events["pokemon.before_give"] and found.events["pokemon.before_give"][gen], true,
    "pokemon.before_give is emitted in Gen " .. gen)
end
for _, name in ipairs({ "link.connected", "link.ended", "trade.completed" }) do
  for _, version in ipairs(GameVersion.ORDER) do
    local generation = GameVersion.generation(version)
    T.eq(UnifiedCallbacks.supports("events", name, generation, version) == true,
      generation == 1 or generation == 3,
      version .. " " .. name .. " support follows its Gen 1 and Gen 3 sites")
  end
  T.eq(found.events[name] and found.events[name][2], nil, name .. " has no Gen 2 call site")
end

-- Gen 4 scanner classification: Gen 4 paths map strictly to Gen 4, and
-- unexercised shared Gen 1-3 files are never falsely credited to Gen 4.
for _, path in ipairs({
  "src/core/Game4.lua",
  "src/core/game4/ModHost.lua",
  "src/core/game4/battle/Battle.lua",
  "src/mods/Gen4Compat.lua",
  "src/import/gen4/Cart.lua",
}) do
  local g = Sites.generations(path)
  T.eq(g[4], true, path .. " maps to Gen 4")
  T.eq(g[1] or g[2] or g[3], nil, path .. " does not leak into Gen 1-3")
end
for _, path in ipairs({ "src/core/Music.lua", "src/render/Renderer.lua", "src/core/StateStack.lua" }) do
  T.eq(Sites.generations(path)[4], nil, path .. " is not falsely credited to Gen 4")
end
do
  local probe = Sites.collect("src/core/game4/field/Phone.lua",
    'Runtime.emit("phone.call_received", {})\nRuntime.call("battle.style", fn)')
  T.eq(probe.events["phone.call_received"] and probe.events["phone.call_received"][4], true,
    "Sites.collect tags Gen 4 event site under Gen 4")
  T.eq(probe.events["phone.call_received"] and (probe.events["phone.call_received"][1]
    or probe.events["phone.call_received"][2] or probe.events["phone.call_received"][3]), nil,
    "Sites.collect does not leak Gen 4 event site into Gen 1-3")
  T.eq(probe.hooks["battle.style"] and probe.hooks["battle.style"][4], true,
    "Sites.collect tags Gen 4 hook site under Gen 4")
end
T.finish("callback catalog sites")
