package.path = "./?.lua;./?/init.lua;./tools/save-editor/?.lua;./tools/save-editor/panels/?.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local Unova=require("tests.gen5._unova")
local version=Unova.version
require("src.core.GameVersion").set(version)
local T = require("tests.modkit")
local cart = Unova.cart()
if not cart then print("[skip] set BLACK_ROM") T.finish(Unova.label.." in the save editor") return end
local DSSave = require("src.save_convert.ds.DSSave")
local SaveData = require("src.core.SaveData")
DSSave.setCart(cart)
require("src.box.DS").reset()
local games = require("src.save_convert.ds.BlackSave").games(cart)
local Profile = require("src.core.game5.Profile")
local Identity = require("src.core.game5.Identity")
local Copy = require("src.mods.Merge").deepCopy
math.randomseed(6)

local p = Profile.new(version)
p.name, p.gender, p.trainerId, p.secretId = "Hilda", "girl", 12345, 54321
p.stage, p.starter, p.returnPoint, p.season, p.playtime, p.money = 5, 495, 3, 2, 123456, 777777
p.vars = { [0x4081] = 2, [0x4085] = 1, [0x4078] = 1, [0x4079] = 1, [0x407c] = 1 }
for i, id in ipairs({ 497, 628, 479 }) do
  local mon = Identity.wild(games.battle, p, id, 50, nil, { lead = {} })
  mon.ball, mon.metOn, mon.metLocation, mon.metLevel = 4, { 26, 12, 1 }, 20, 50
  p.party[i] = mon
  p.seen[tostring(id)], p.caught[tostring(id)] = true, true
end
p.boxes = { [1] = { [1] = Identity.wild(games.battle, p, 504, 3, nil, { lead = {} }) } }
p.badges, p.inventory, p.balls, p.potions, p.townMap = { [1] = true }, { [1] = 3 }, 20, 5, true
p.clock = { offset = 0, last = os.time() - 5000 }
p.map, p.x, p.y, p.dir = "town", 772, 736, "down"
p.services = { visited = {}, claimed = {}, objects = {}, care = {} }
p.meta = SaveData.buildMeta()
p.seenLooks, p.seenShinyForms = { ["628"] = 3 }, { ["628"] = 1 }
local ok, why = Profile.valid(p, games.field, games.battle)
T.check(ok, "the starting save is valid: " .. tostring(why))
local path = os.tmpname()
local function write(body) local out = assert(io.open(path, "wb")) out:write(body) out:close() end
local function read() local file = assert(io.open(path, "rb")) local body = file:read("*a") file:close() return body end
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
  local done = fn()
  T.check(done, label .. ": " .. tostring(S.status))
  local fine, bad = D.check(S)
  T.check(fine, label .. " keeps the save valid: " .. tostring(bad))
end
local function refused(label, fn)
  local before = SaveData.encode(S.save)
  T.check(not fn(), label .. " is refused")
  T.eq(SaveData.encode(S.save), before, label .. " changes nothing")
end

D.select(S, { where = "party", index = 2 })
local was = Copy(D.mon(S))
edit("an IV", function() return D.setIv(S, 1, 31) end)
T.eq(D.mon(S).iv, 31, "the old HP value follows")
edit("an EV", function() return D.setEv(S, 1, 252) end)
edit("a second EV", function() return D.setEv(S, 4, 252) end)
refused("more than 510 EVs", function() return D.setEv(S, 2, 7) end)
edit("a nature", function() return D.setNature(S, 13) end)
T.eq(D.mon(S).pid, was.pid, "nature has its own place")
edit("shiny", function() return D.setShiny(S, true) end)
T.check(D.mon(S).shiny and Identity.sparkles(Identity.owner(S.save), D.mon(S).pid), "the number says so too")
T.eq(D.mon(S).gender, was.gender, "gender stays")
edit("the second ability", function() return D.setAbility(S, 2) end)
T.eq(math.floor(D.mon(S).pid / 65536) % 2, 1, "the number agrees")
T.check(D.mon(S).shiny, "still shiny")
edit("the hidden ability", function() return D.setAbility(S, 3) end)
T.eq(D.mon(S).abilitySlot, 3, "is set")
edit("not shiny", function() return D.setShiny(S, false) end)
T.eq(D.mon(S).shiny, nil, "no longer shiny")
edit("a level", function() return D.setLevel(S, 77) end)
T.eq(D.mon(S).maxHp, games.data:stat(D.mon(S), 1), "HP follows the level")
edit("experience", function() return D.setExp(S, 1000) end)
refused("level 0", function() return D.setLevel(S, 0) end)
edit("a move", function() return D.setMove(S, 1, 94) end)
edit("PP Ups", function() return D.setPPUps(S, 1, 3) end)
T.eq(D.mon(S).moves[1].pp, 16, "PP grows with them")
refused("too much PP", function() return D.setPP(S, 1, 17) end)
edit("the learnset", function() return D.learnset(S) end)
edit("an item", function() return D.setItem(S, 234) end)
refused("a machine to hold", function() return D.setItem(S, 328) end)
edit("a nickname", function() return D.setNickname(S, "Hawk") end)
refused("a long nickname", function() return D.setNickname(S, "Hawkhawkhawk") end)
edit("a ribbon", function() return D.toggleRibbon(S, "7") end)
edit("Pokérus", function() return D.setPokerus(S, "cured") end)
edit("a Ball", function() return D.set(S, "ball", 1) end)
edit("a species", function() return D.setSpecies(S, 599) end)
T.eq(D.mon(S).gender, nil, "a Klink has no gender")
edit("HP", function() return D.setHp(S, 1) end)
edit("a full heal", function() return D.heal(S) end)

D.select(S, { where = "party", index = 3 })
edit("a Rotom form", function() return D.setForm(S, 3) end)
T.eq(D.mon(S).form, 3, "is set")
local learned
for _, move in ipairs(D.mon(S).moves) do learned = learned or move.id == 59 end
T.check(learned, "with its move")
edit("its first form", function() return D.setForm(S, 0) end)
for _, move in ipairs(D.mon(S).moves) do T.check(move.id ~= 59, "the move goes with the form") end

edit("a new Pokémon", function() return D.add(S, 633, 24) end)
T.eq(S.sel.box, 24, "in Box 24")
S.dsMove = S.sel
edit("a move in the PC", function() return D.place(S, 1, 1) end)
T.eq(D.idOf(D.at(S, { where = "box", box = 24, index = 1 })), 504, "swaps the two")
edit("a copy", function() return D.duplicate(S) end)
edit("a withdrawal", function() return D.withdraw(S) end)
edit("a deposit", function() return D.deposit(S, 5) end)
D.release(S)
edit("a release", function() return D.release(S) end)
edit("a Box name", function() return D.renameBox(S, 2, "Eggs") end)

edit("Balls", function() return D.setItemCount(S, 4, 999) end)
T.eq(S.save.balls, 999, "are counted where the battles look")
edit("items", function() return D.setItemCount(S, 50, 5) end)
edit("a machine", function() return D.setItemCount(S, 330, 1) end)
refused("two of it", function() return D.setItemCount(S, 330, 2) end)
refused("losing the Xtransceiver", function() return D.setItemCount(S, 626, 0) end)
require("tests.support.ds_owner_checks")(T, D, S, version, edit)
require("tests.support.ds_event_checks")(T, D, S, version, edit)
require("tests.support.ds_map_checks")(T, D, S, version, edit)
for _, row in ipairs(D.trainer(S)) do edit(row.id, function() return D.setTrainer(S, row.id, row.hi) end) end
refused("too much money", function() return D.setTrainer(S, "money", 10000000) end)
edit("a badge", function() return D.toggleBadge(S, 8) end)
edit("one unseen", function() return D.setDex(S, 628, "none") end)
T.check(not S.save.seenLooks["628"] and not S.save.seenShinyForms["628"], "with all that was known about it")
edit("the whole Pokédex", function() return D.setAllDex(S, "caught") end)

local latest = SaveData.encode(S.save)
App.save()
T.check(not S.dirty, "writes the file: " .. tostring(S.status))
T.eq(read(), latest, "with the edits")
local bytes, note = DSSave.export(SaveData.decode(read()), version)
T.check(bytes, "and it converts to a cartridge save: " .. tostring(note))
os.remove(path)
T.finish(Unova.label.." in the save editor")
