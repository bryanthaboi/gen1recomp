-- The same mod as API 2 and as API 3: rows of other mods in the START menu,
-- a list of its own handed to next(), and Gold's fishing chances.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local Loader = require("src.mods.Loader")
local Runtime = require("src.mods.Runtime")
local GameVersion = require("src.core.GameVersion")
local originalVersion = GameVersion.get()

local function boot(version, generation, mods)
  local files = {}
  for id, mod in pairs(mods) do
    files["mods/" .. id .. "/manifest.json"] = ('{"id":"%s","name":"%s","version":"1.0.0","api":%d,'
      .. '"games":["all"],"entry":"main.lua"}'):format(id, id, mod.api)
    files["mods/" .. id .. "/main.lua"] = mod.body
  end
  GameVersion.set(version)
  T.sdk.captureRuntime()
  local data = generation == 3 and T.sdk.gen3Data()
    or { pokemon = {}, moves = {}, items = {}, maps = {}, text = {}, trainers = {}, encounters = {} }
  if generation < 3 then
    for i, id in ipairs({ "MAGIKARP", "KRABBY", "CORSOLA" }) do data.pokemon[id] = { id = id, name = id, dex = i } end
  end
  local loader = Loader.new({ fs = T.sdk.memfs(files), generation = generation, version = version, dev = true })
  loader.game = { data = data, generation = generation, phase = "field" }
  loader:load(data)
  T.eq(#loader.errors, 0, version .. " loads: " .. tostring(loader.errors[1]))
  return loader
end

local ROW = [[
local mod = ...
for _, menu in ipairs({ "ui.start_menu.items", "ui.party.submenu" }) do
  mod.hooks:wrap(menu, function(next, game, rows, ...)
    rows = next(game, rows, ...)
    rows[#rows + 1] = { id = "row", label = "ROW", onSelect = function(...) mod.exports.args = { n = select("#", ...), ... } end }
    return rows
  end, -10)
end
]]
local PASS = [[
local mod = ...
for _, menu in ipairs({ "ui.start_menu.items", "ui.party.submenu" }) do
  mod.hooks:wrap(menu, function(next, ...) return next(...) end)
end
]]
local TABLES = [[
local mod = ...
mod.hooks:wrap("encounter.roll", function(next, tables, ctx)
  return next({ grass = { rate = 99, slots = { { level = 50 } } } }, ctx)
end)
]]
local FISH = [[
local mod = ...
mod.hooks:wrap("encounter.fishing", function(next, rod, map, list)
  local rows = {}
  for i, row in ipairs(list.old or list) do rows[i] = { species = row.species, level = row.level, chance = row.chance } end
  rows[1].species = "CORSOLA"
  return next(rod, map, list.old and { old = rows } or rows)
end)
]]

for _, version in ipairs({ "red", "gold", "firered" }) do
  local generation = GameVersion.generation(version)
  boot(version, generation, {})
  for _, hook in ipairs({ "ui.start_menu.items", "encounter.roll", "encounter.fishing" }) do
    local given = {}
    T.eq(Runtime.wantsHook(hook), false, version .. " no mod: nobody wants " .. hook)
    T.check(Runtime.call(hook, function(list) return list end, given) == given, version .. " no mod: " .. hook .. " is the game's")
  end
  T.sdk.restoreRuntime()
  for api = 2, 3 do
    local name = version .. " api " .. api .. ": "
    local loader = boot(version, generation, { a_row = { api = 2, body = ROW }, b_pass = { api = api, body = PASS } })
    for _, menu in ipairs({ "ui.start_menu.items", "ui.party.submenu" }) do
      local party = menu == "ui.party.submenu"
      local mon = { species = generation == 3 and 129 or "MAGIKARP", level = 5, hp = 9, moves = {} }
      local first, second = party and mon or loader.game, party and loader.game or {}
      local rows = Runtime.call(menu, function(_, list) return list end, loader.game, {}, party and mon or nil, {})
      rows[1].onSelect(first, second)
      local args = loader.exports.a_row.args or {}
      T.check(args.n == 2 and args[1] == first and args[2] == second,
        name .. menu .. ": another mod's row gets what the game gave it")
    end
    T.sdk.restoreRuntime()

    loader = boot(version, generation, { tables = { api = api, body = TABLES } })
    local own, seen = { grass = { rate = 10, slots = { { level = 3 } } }, water = { rate = 5 } }, nil
    Runtime.call("encounter.roll", function(tables) seen = tables end, own, {})
    T.eq(seen.grass.rate, 99, name .. "next() gets the mod's own table")
    T.eq(own.grass.rate, 10, name .. "and the game's stays")
    T.eq(seen.grass.slots[1].level, 50, name .. "deep in too")
    T.eq(own.grass.slots[1].level, 3, name .. "both ways")
    T.eq(own.water and own.water.rate, 5, name .. "with all it had")
    T.sdk.restoreRuntime()
  end
end

-- a row added before next() is still the mod's own
for _, version in ipairs({ "gold", "firered" }) do
  local generation = GameVersion.generation(version)
  local loader = boot(version, generation, { early = { api = 3, body = [[
    local mod = ...
    mod.hooks:wrap("ui.party.submenu", function(next, game, rows, ...)
      rows[#rows + 1] = { id = "row", label = "ROW", onSelect = function(mon) mod.exports.native = mon.native end }
      return next(game, rows, ...)
    end)
  ]] } })
  local mon = { species = generation == 3 and 129 or "MAGIKARP", level = 5, hp = 9, moves = {} }
  local rows = Runtime.call("ui.party.submenu", function(_, list) return list end, loader.game, {}, mon, {})
  rows[1].onSelect(mon, loader.game)
  T.check(loader.exports.early.native ~= nil, version .. ": a row added before next() gets the API 3 view")
  T.sdk.restoreRuntime()
end

-- the cartridge's own chances, which end on 255
for api = 2, 3 do
  boot("gold", 2, { fish = { api = api, body = FISH } })
  local group, seen = { old = { { species = "MAGIKARP", level = 10, chance = 178 },
    { species = "MAGIKARP", level = 10, chance = 216 }, { species = "KRABBY", level = 10, chance = 255 } } }, nil
  Runtime.call("encounter.fishing", function(_, _, list) seen = list.old end, "old", "MAP", group, {})
  T.eq(seen[1].species, "CORSOLA", "gold api " .. api .. ": the mod's fish")
  T.eq(table.concat({ seen[1].chance, seen[2].chance, seen[3].chance }, " "), "178 216 255",
    "gold api " .. api .. ": at the cartridge's chances")
  T.sdk.restoreRuntime()
end
GameVersion.set(originalVersion)
T.finish("unified_hook_parity")
