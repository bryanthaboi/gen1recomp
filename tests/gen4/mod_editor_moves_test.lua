-- The save editor on a Johto save with a mod that adds a move, and with one
-- that stops after adding it.
package.path = "./?.lua;./?/init.lua;./tools/save-editor/?.lua;./tools/save-editor/panels/?.lua;" .. package.path
local cart, bytes = require("tests.gen4.support.johto").open()
if not cart then print("Johto save editor moves test skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local version = cart.version
local T = require("tests.modkit")
love.audio = nil
require("src.core.GameVersion").set(version)
local Cart = require("src.import.gen4.Cart")
local DS = require("src.box.DS")
local DSSave = require("src.save_convert.ds.DSSave")
local MoveList = require("src.core.game4.MoveList")
local SaveData = require("src.core.SaveData")

local ENTRY = [[
  (...).content.moves:register("MOD_KICK", { base = "TACKLE", index = 468, name = "Mod Kick", type = "FIGHTING",
    power = 70, accuracy = 95, pp = 15 })
]]
love.filesystem.write("mods/kick/manifest.json", [[{"id":"kick","name":"Kick","version":"1.0","api":3,"games":["]]
  .. version .. [["],"entry":"main.lua"}]])
local p = require("tests.gen4.support.goldenrod_save")(require("src.core.game4.Actors").male, 155)
p.version, p.meta = version, SaveData.buildMeta()
p.party = { p.party[1] }
local path = os.tmpname()
DSSave.setCart(cart)
local file = assert(io.open(path, "wb"))
file:write(SaveData.encode(assert(DSSave.ready(cart, p, version))))
file:close()

local App, D = require("App"), require("DSOps")
local function open(entry)
  love.filesystem.write("mods/kick/main.lua", entry)
  DSSave.setCart(Cart.open(bytes, version))
  DS.reset()
  App.load(path, { version = version, embedded = true, onClose = function() end })
  return App.getState()
end
local function row(list, id) for _, entry in ipairs(list) do if entry[1] == id then return entry[2] end end end

local S = open(ENTRY)
T.eq(#S.choices.moves, 468, "the new move can be chosen")
T.eq(row(S.choices.moves, 468), "Mod Kick", "by its name")
T.check(D.setMove(S, 1, 468), "it is taught: " .. tostring(S.status))
T.eq(D.facts(S, D.mon(S)).moveDetails[1].name, "Mod Kick", "its name shows")
local ok, reason = pcall(D.setPPUps, S, 1, 3)
T.check(ok, "it takes PP Ups: " .. tostring(reason))
T.eq(D.facts(S, D.mon(S)).moveDetails[1].maxPP, 24, "which count")
App.unload()

S = open(ENTRY .. "\nerror('stop')")
T.eq(MoveList.known(468), false, "a mod that stops leaves no move behind")
T.eq(#S.choices.moves, 467, "nor in the editor")
App.unload()
os.remove(path)
T.finish("gen4 mod editor moves")
