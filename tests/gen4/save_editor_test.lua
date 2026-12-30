package.path = "./?.lua;./?/init.lua;./tools/save-editor/?.lua;./tools/save-editor/panels/?.lua;" .. package.path
local Johto = require("tests.gen4.support.johto")
local T = require("tests.harness").suite(Johto.label .. " in the save editor")
local cart = Johto.open()
if not cart then return T.finish() end
love = setmetatable({}, { __index = require("tests.love_stub") })
local version = cart.version
require("src.core.GameVersion").set(version)
local SaveData = require("src.core.SaveData")
local DSSave = require("src.save_convert.ds.DSSave")
local Roster = require("src.core.game4.battle.Roster")
local DS = require("src.box.DS")
DSSave.setCart(cart)
DS.reset()
math.randomseed(11)

local function record(species, level, more)
  local mon = require("src.core.game4.Identity").new(cart, species, math.random)
  mon.species, mon.level, mon.ball, mon.metLocation, mon.metLevel, mon.metDate = species, level, 4, 177, level, "2026-12-01"
  for key, value in pairs(more or {}) do mon[key] = value end
  Roster.store(mon, Roster.mon(cart, mon))
  return mon
end
local p = require("tests.gen4.support.goldenrod_save")(require("src.core.game4.Actors").male, 155)
p.version, p.meta = version, SaveData.buildMeta()
p.party = { p.party[1] }
p.party[#p.party + 1] = record(25, 30, { evs = { 4, 0, 6, 252, 0, 0 } })
p.party[#p.party + 1] = record(479, 40)
p.box = { record(16, 5, { pcSlot = 1 }), record(130, 40, { pcSlot = 33, otId = 777, otSecret = 12, ot = "RED", otGender = 0 }) }
p = assert(DSSave.ready(cart, p, version))
local path = os.tmpname()
local function write(body) local f = assert(io.open(path, "wb")) f:write(body) f:close() end
local function read() local f = assert(io.open(path, "rb")) local body = f:read("*a") f:close() return body end
write(SaveData.encode(p))

local App = require("App")
local D = require("DSOps")
App.load(path, { version = version, embedded = true, onClose = function() end })
local S = App.getState()
T.check(S.allowSave, "opens the save: " .. tostring(S.status))
local original = read()
App.save()
T.eq(read(), original, "saving without an edit leaves the file alone")

local function edit(label, fn)
  local ok = fn()
  T.check(ok, label .. ": " .. tostring(S.status))
  local fine, why = D.check(S)
  T.check(fine, label .. " keeps the save valid: " .. tostring(why))
end
local function refused(label, fn)
  local before = SaveData.encode(S.save)
  T.check(not fn(), label .. " is refused")
  T.eq(SaveData.encode(S.save), before, label .. " changes nothing")
end
local function same(a, b, skip, at, out)
  out = out or {}
  for k, v in pairs(a) do
    if not skip[k] then
      if type(v) == "table" and type(b[k]) == "table" then same(v, b[k], {}, (at or "") .. k .. ".", out)
      elseif v ~= b[k] then out[#out + 1] = (at or "") .. tostring(k) end
    end
  end
  for k in pairs(b) do if a[k] == nil and not skip[k] then out[#out + 1] = (at or "") .. tostring(k) end end
  return table.concat(out, " ")
end
local Copy = require("src.mods.Merge").deepCopy
local Shiny = require("src.core.game4.battle.Shiny")
local Identity = require("src.core.game4.Identity")

D.select(S, { where = "party", index = 2 })
local was = Copy(D.mon(S))
edit("an IV", function() return D.setIv(S, 1, 31) end)
T.eq(D.mon(S).ivs[1], 31, "the IV is set")
T.eq(same(was, D.mon(S), { ivs = true, hp = true, maxHp = true }), "", "an IV changes only itself and HP")
edit("an EV", function() return D.setEv(S, 1, 248) end)
refused("more than 510 EVs", function() return D.setEv(S, 2, 10) end)
edit("a level", function() return D.setLevel(S, 62) end)
T.eq(D.mon(S).maxHp, Roster.mon(cart, D.mon(S)).maxHp, "HP follows the level")
edit("a lower level", function() return D.setLevel(S, 12) end)
T.eq(D.mon(S).metLevel, 12, "it was not met above its level")
edit("experience", function() return D.setExp(S, 60 ^ 3) end)
T.eq(D.mon(S).level, 60, "the level follows experience")
refused("level 101", function() return D.setLevel(S, 101) end)

for nature = 0, 24 do assert(D.setNature(S, nature), S.status) end
was = Copy(D.mon(S))
edit("a nature", function() return D.setNature(S, 3) end)
T.eq(Identity.nature(D.mon(S)), 3, "nature follows the personality number")
T.eq(D.mon(S).gender, was.gender, "gender stays")
T.eq(D.mon(S).pid % 2, was.pid % 2, "so does the ability")
edit("shiny", function() return D.setShiny(S, true) end)
T.check(Shiny.of(S.save, D.mon(S)), "it is shiny for its Trainer")
T.check(D.facts(S, D.mon(S)).shiny, "and shown as shiny")
T.eq(Identity.nature(D.mon(S)), 3, "nature stays when it turns shiny")
edit("a gender", function() return D.setGender(S, 1 - D.mon(S).gender) end)
T.check(Shiny.of(S.save, D.mon(S)), "still shiny")
edit("not shiny", function() return D.setShiny(S, false) end)
T.check(not Shiny.of(S.save, D.mon(S)), "no longer shiny")

edit("a move", function() return D.setMove(S, 1, 57) end)
refused("a known move", function() return D.setMove(S, 2, 57) end)
edit("PP Ups", function() return D.setPPUps(S, 1, 3) end)
T.eq(D.mon(S).pp["57"], 24, "PP grows with them")
refused("too much PP", function() return D.setPP(S, 1, 25) end)
edit("the learnset", function() return D.learnset(S) end)
edit("an item", function() return D.setItem(S, 213) end)
refused("a key item to hold", function() return D.setItem(S, 450) end)
refused("mail to hold", function() return D.setItem(S, 137) end)
edit("a nickname", function() return D.setNickname(S, "Sparky") end)
refused("a long nickname", function() return D.setNickname(S, "Sparkysparky") end)
refused("a letter the game lacks", function() return D.setNickname(S, "日本") end)
edit("friendship", function() return D.set(S, "friendship", 255) end)
edit("a Ball", function() return D.set(S, "ball", 492) end)
refused("a Ball that isn't one", function() return D.set(S, "ball", 17) end)
edit("contest stats", function() return D.set(S, "cute", 200) end)
edit("markings", function() return D.toggleMark(S, 32) end)
edit("a ribbon", function() return D.toggleRibbon(S, "5") end)
edit("Pokérus", function() return D.setPokerus(S, "contagious") end)
edit("a species", function() return D.setSpecies(S, 113) end)
T.eq(D.mon(S).gender, 1, "a Chansey is female")
T.check(S.save.caught["113"], "it is in the Pokédex")
refused("a gender it can't have", function() return D.setGender(S, 0) end)
edit("Giratina", function() return D.setSpecies(S, 487) end)
edit("its orb", function() return D.setItem(S, 112) end)
T.eq(D.mon(S).form, 1, "changes its form")
T.eq(D.formChoices(S, D.mon(S)), nil, "which can't be picked by hand")

D.select(S, { where = "party", index = 3 })
edit("a Rotom form", function() return D.setForm(S, 2) end)
T.eq(D.mon(S).form, 2, "is set")
local learned
for _, id in ipairs(D.mon(S).moves) do learned = learned or id == 56 end
T.check(learned, "with its move")

edit("a new Pokémon", function() return D.add(S, 246) end)
T.eq(D.idOf(D.mon(S)), 246, "is selected")
edit("a deposit", function() return D.deposit(S, 3) end)
T.eq(S.sel.box, 3, "into Box 3")
edit("a boxed level", function() return D.setLevel(S, 55) end)
T.eq(D.mon(S).hp, D.mon(S).maxHp, "stays rested")
S.dsMove = S.sel
edit("a move in the PC", function() return D.place(S, 1, 1) end)
T.eq(D.idOf(D.at(S, { where = "box", box = 3, index = 1 })), 16, "swaps the two")
edit("a copy", function() return D.duplicate(S) end)
edit("a withdrawal", function() return D.withdraw(S) end)
D.release(S)
edit("a release", function() return D.release(S) end)
S.sel = { where = "party", index = 1 }
while #S.save.party > 1 do
  D.select(S, { where = "party", index = 2 })
  D.release(S)
  assert(D.release(S), S.status)
end
D.select(S, { where = "party", index = 1 })
D.release(S)
refused("releasing the last one", function() return D.release(S) end)
T.eq(#S.save.party, 1, "the party keeps one")

edit("a Box name", function() return D.renameBox(S, 2, "EGGS") end)
edit("items", function() return D.setItemCount(S, 50, 999) end)
refused("1000 of them", function() return D.setItemCount(S, 50, 1000) end)
edit("one machine", function() return D.setItemCount(S, 328, 99) end)
refused("two of a key item", function() return D.setItemCount(S, 450, 2) end)
edit("no items", function() return D.setItemCount(S, 50, 0) end)
require("tests.support.ds_owner_checks")(T, D, S, version, edit)
require("tests.support.ds_event_checks")(T, D, S, version, edit)
require("tests.support.ds_map_checks")(T, D, S, version, edit)
for _, row in ipairs(D.trainer(S)) do edit(row.id, function() return D.setTrainer(S, row.id, row.hi) end) end
refused("too much money", function() return D.setTrainer(S, "money", 1000000) end)
local badges = S.save.badges
edit("a badge", function() return D.toggleBadge(S, 16) end)
T.eq(S.save.badges, badges + 1, "is counted")
edit("the whole Pokédex", function() return D.setAllDex(S, "caught") end)
local seen, caught = D.dexCounts(S)
T.eq(seen + caught, 493 * 2, "holds everyone")
edit("one only seen", function() return D.setDex(S, 150, "seen") end)
edit("one unseen", function() return D.setDex(S, 151, "none") end)
refused("forgetting the party", function() return D.setDex(S, D.idOf(S.save.party[1]), "none") end)

local History = require("History")
local latest = SaveData.encode(S.save)
History.undo(S)
T.check(not S.save.caught["151"] == false, "undo brings it back")
History.redo(S)
T.eq(SaveData.encode(S.save), latest, "redo takes it again")
App.save()
T.check(not S.dirty, "writes the file: " .. tostring(S.status))
T.eq(read(), latest, "with the edits")
local bytes, note = DSSave.export(SaveData.decode(read()), version)
T.check(bytes, "and it converts to a cartridge save: " .. tostring(note))

local broken = SaveData.decode(latest)
broken.party[1].level = 200
write(SaveData.encode(broken))
local before = read()
App.reload()
T.check(not D.check(S), "a bad save is reported on opening")
D.setTrainer(S, "money", 5)
App.save()
T.eq(read(), before, "and is never written")
write("return {")
App.reload()
T.check(not S.allowSave, "a file that can't be read opens locked")
broken.version = "black"
write(SaveData.encode(broken))
App.reload()
T.check(not S.allowSave, "so does another game's")
refused("editing it", function() return D.setTrainer(S, "money", 5) end)
os.remove(path)
App.load(path, { version = version, embedded = true, onClose = function() end })
T.check(not App.getState().allowSave, "and a missing file")
T.finish()
