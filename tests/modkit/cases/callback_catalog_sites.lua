package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local Sites = require("tests.modkit.callback_sites")
local UnifiedCallbacks = require("src.mods.UnifiedCallbacks")
local GameVersion = require("src.core.GameVersion")

local catalog = UnifiedCallbacks.catalog()
local found = Sites.scan("src")

-- Compare static sites with advertised capabilities. Runtime host tests
-- separately check which actions reach each dispatcher.
local DS_VERSIONS = { [4] = "heartgold", [5] = "black" }
for _, surface in ipairs({ "events", "hooks" }) do
  local other = surface == "events" and "hooks" or "events"
  for name, gens in pairs(found[surface]) do
    T.check(catalog[surface][name] ~= nil, surface .. " site " .. name .. " is in the catalog")
    T.check(found[other][name] == nil, name .. " is raised on one surface only")
    for gen = 1, 5 do
      local ok = UnifiedCallbacks.supports(surface, name, gen)
      T.eq(ok, gens[gen] == true, surface .. " " .. name .. " Gen " .. gen .. " support matches its call sites")
    end
    local versions = {}
    for _, version in ipairs(UnifiedCallbacks.nativeVersions(surface, name)) do
      T.check(GameVersion.VERSIONS[version] ~= nil, name .. " lists a real version")
      versions[version] = true
    end
    for gen, version in pairs(DS_VERSIONS) do
      T.eq(UnifiedCallbacks.supports(surface, name, gen, version), gens[gen] == true,
        version .. " " .. name .. " support matches its call sites")
      T.eq(versions[version] == true, gens[gen] == true,
        version .. " " .. name .. " native listing matches its call sites")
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
  T.eq(UnifiedCallbacks.supports("hooks", "battle.style", generation, version), GameVersion.isStandard(version),
    version .. " battle.style support follows standard engines")
  for _, name in ipairs({ "catch.nickname", "catch.party_full" }) do
    T.eq(UnifiedCallbacks.supports("hooks", name, generation, version), true, version .. " supports " .. name)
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

for gen in pairs(DS_VERSIONS) do
  local only = { [gen] = true }
  for _, path in ipairs({
    gen == 5 and "src/core/game5/native/Game.lua" or "src/core/Game4.lua",
    "src/core/game" .. gen .. "/Lifecycle.lua",
    "src/world/game" .. gen .. "/WorldAPI.lua",
    "src/import/gen" .. gen .. "/Cart.lua",
  }) do
    T.same(Sites.generations(path), only, path .. " is specific to Gen " .. gen)
  end
  for _, path in ipairs({ "src/core/Music.lua", "src/render/Renderer.lua", "src/core/StateStack.lua" }) do
    T.eq(Sites.generations(path)[gen], nil, path .. " has no Gen " .. gen .. " call site")
  end
  local probe = Sites.collect("src/core/game" .. gen .. "/Lifecycle.lua",
    'Runtime.emit("game.ready", {})\nRuntime.call("input.step", fn)')
  T.same(probe.events["game.ready"], only, "Gen " .. gen .. " event site stays isolated")
  T.same(probe.hooks["input.step"], only, "Gen " .. gen .. " hook site stays isolated")
end
T.same(Sites.generations("src/mods/DSHost.lua"), { [4] = true, [5] = true }, "DS hooks are shared")
T.same(Sites.generations("src/mods/Gen4Compat.lua"), { [4] = true }, "Gen 4 compatibility stays isolated")
T.finish("callback catalog sites")
