-- The save editor on a Johto save with a mod that adds and changes species.
package.path = "./?.lua;./?/init.lua;./tools/save-editor/?.lua;./tools/save-editor/panels/?.lua;" .. package.path
local cart, bytes = require("tests.gen4.support.johto").open()
if not cart then print("Johto save editor mod test skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local version = cart.version
local T = require("tests.modkit")
love.audio = nil
require("src.core.GameVersion").set(version)
local Cart = require("src.import.gen4.Cart")
local DS = require("src.box.DS")
local DSSave = require("src.save_convert.ds.DSSave")
local SaveData = require("src.core.SaveData")
local Species = require("src.core.game4.Species")

local MANIFEST = "mods/dex/manifest.json"
local ENTRY = [[
  local pokemon = (...).content.pokemon
  local function add(id, name, index, dex)
    pokemon:register(id, { base = "CHIKORITA", index = index, dex = dex, name = name, types = { "GRASS" },
      catchRate = 45, baseExp = 62, growthRate = "MEDIUM_SLOW", baseStats = { hp = 45, attack = 45, defense = 55,
      speed = 63, specialAttack = 45, specialDefense = 55 }, abilities = { 65 }, level1Moves = { "TACKLE" },
      learnset = {}, evolutions = {}, tmhm = {}, eggMoves = {} })
  end
  add("MOD_SPROUT", "Sprout", 901, 701)
  add("CHIKORITA_MOD", "Chikorita", 1524, 152)
  pokemon:patch("PIDGEY", { name = "Pidgeot Jr" })
]]
love.filesystem.write("mods/dex/main.lua", ENTRY)
local function mods(on)
  if on then
    love.filesystem.write(MANIFEST, [[{"id":"dex","name":"Dex","version":"1.0","api":3,"games":["]] .. version
      .. [["],"entry":"main.lua"}]])
  else love.filesystem.remove(MANIFEST) end
end

local p = require("tests.gen4.support.goldenrod_save")(require("src.core.game4.Actors").male, 155)
p.version, p.meta = version, SaveData.buildMeta()
p.party = { p.party[1] }
local path = os.tmpname()
local function write(body) local f = assert(io.open(path, "wb")) f:write(body) f:close() end
DSSave.setCart(cart)
write(SaveData.encode(assert(DSSave.ready(cart, p, version))))

local App, D = require("App"), require("DSOps")
local function open(on)
  mods(on)
  DSSave.setCart(Cart.open(bytes, version))
  DS.reset()
  App.load(path, { version = version, embedded = true, onClose = function() end })
  return App.getState()
end
local function row(list, id) for _, entry in ipairs(list) do if entry[1] == id then return entry[2] end end end

-- ------- without a mod
local S = open(false)
T.check(S.allowSave and S.mods == nil, "without a mod the save opens as before")
T.eq(#S.choices.species, 493, "with the cartridge's species")
T.eq(#S.choices.dex, 493, "and its Pokedex")
T.eq(S.catalog.names[16], "PIDGEY", "under their own names")
App.unload()

-- ------- with it
S = open(true)
T.check(S.allowSave and S.mods ~= nil, "with one it opens too: " .. tostring(S.status))
T.eq(#S.choices.species, 495, "the new species can be chosen")
T.eq(row(S.choices.species, 901), "701 Sprout", "by number and name")
T.eq(S.catalog.names[16], "Pidgeot Jr", "a changed name shows")
T.eq(#S.choices.dex, 494, "a regional form shares its base's Pokedex line")
T.check(D.add(S, 901), "one is added to the party: " .. tostring(S.status))
T.eq(D.dexState(S, 901), "caught", "and to the Pokedex")
T.eq(D.facts(S, D.mon(S)).species, "Sprout", "its details show")
T.check(D.add(S, 1524, 2), "a form goes to a Box: " .. tostring(S.status))
T.eq(D.dexState(S, 152), "caught", "its base is caught")
T.check(D.setLevel(S, 20), "its level changes: " .. tostring(S.status))
T.check(D.setSpecies(S, 901), "and its species: " .. tostring(S.status))
T.check(D.setSpecies(S, 1524), "and back")
T.check(D.setAllDex(S, "caught"), "the whole Pokedex: " .. tostring(S.status))
local _, caught = D.dexCounts(S)
T.eq(caught, 494, "is 494")
T.check(D.check(S), "the game takes the save")
T.check(App.save(), "it is written: " .. tostring(S.status))
App.unload()
T.check(not Species.known(901), "closing the editor takes the mod down")

S = open(true)
T.eq(S.save.party[2].species, 901, "it is there when the save is opened again")
T.check(D.check(S), "and still valid")
App.unload()

-- ------- the mod is off again
S = open(false)
T.check(S.allowSave, "without the mod the save still opens: " .. tostring(S.status))
T.check(D.check(S), "as the game would take it: " .. tostring(S.status))
D.select(S, { where = "party", index = 1 })
T.check(D.setLevel(S, 30), "others can be edited: " .. tostring(S.status))
T.check(App.save(), "and written")
T.eq(#S.save.party, 1, "without the mod's Pokemon")
T.eq(#S.save.orphaned.mons, 2, "which wait in the save")
App.unload()
S = open(true)
T.eq(#S.save.box, 2, "with the mod they are in the Boxes")
T.eq(S.save.orphaned, nil, "and wait no more")
T.check(D.check(S), "unharmed")
local kept = SaveData.encode(S.save.box)
App.unload()

-- ------- its entry fails, alone and beside a mod that works
love.filesystem.write("mods/dex/main.lua", ENTRY .. "error('typo')")
for _, other in ipairs({ false, true }) do
  if other then
    love.filesystem.write("mods/moves/main.lua", '(...).content.moves:patch("TACKLE", { power = 50 })')
    love.filesystem.write("mods/moves/manifest.json", [[{"id":"moves","name":"Moves","version":"1.0","api":3,"games":["]]
      .. version .. [["],"entry":"main.lua"}]])
  end
  S = open(true)
  T.eq(S.mods ~= nil, other, "only a mod that works is loaded")
  T.eq(#S.choices.species, 493, "a failed one adds no species")
  T.eq(S.save.orphaned and #S.save.orphaned.mons, 2, "its Pokemon wait: " .. tostring(S.status))
  T.check(D.setTrainer(S, "money", other and 2 or 1), "the save can be edited: " .. tostring(S.status))
  T.check(App.save(), "and written")
  App.unload()
  T.check(not Species.known(901), "nothing is left of it afterwards")
end
love.filesystem.remove("mods/moves/manifest.json")
love.filesystem.write("mods/dex/main.lua", ENTRY)
S = open(true)
T.eq(SaveData.encode(S.save.box), kept, "once it works they are back as they were")
App.unload()
os.remove(path)
T.finish("gen4 mod save editor")
