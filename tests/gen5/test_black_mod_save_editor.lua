-- The save editor on an Unova save with a mod that changes a species.
package.path = "./?.lua;./?/init.lua;./tools/save-editor/?.lua;./tools/save-editor/panels/?.lua;" .. package.path
love = setmetatable({}, { __index = require("tests.love_stub") })
local Unova = require("tests.gen5._unova")
local version = Unova.version
require("src.core.GameVersion").set(version)
local T = require("tests.modkit")
local cart = Unova.cart()
if not cart then print("[skip] set BLACK_ROM") T.finish(Unova.label .. " save editor with mods") return end
local DS = require("src.box.DS")
local SaveData = require("src.core.SaveData")
require("src.save_convert.ds.DSSave").setCart(cart)
DS.reset()
local games = require("src.save_convert.ds.BlackSave").games(cart)
local p = require("src.core.game5.Profile").new(version)
p.name, p.gender, p.trainerId, p.secretId, p.stage, p.starter = "Hilda", "girl", 12345, 54321, 5, 495
p.returnPoint, p.vars = 3, { [0x4081] = 2, [0x4085] = 1, [0x4078] = 1, [0x4079] = 1, [0x407c] = 1 }
p.party[1] = require("src.core.game5.Identity").wild(games.battle, p, 497, 50, nil, { lead = {} })
p.seen["497"], p.caught["497"] = true, true
p.map, p.x, p.y, p.dir = "town", 772, 736, "down"
p.services = { visited = {}, claimed = {}, objects = {}, care = {} }
p.meta = SaveData.buildMeta()
local path = os.tmpname()
local file = assert(io.open(path, "wb")) file:write(SaveData.encode(p)) file:close()

local App, D = require("App"), require("DSOps")
local function open(on)
  if on then
    love.filesystem.write("mods/names/main.lua",
      '(...).content.pokemon:patch("PIDOVE", { name = "Dove", baseStats = { hp = 200 } })')
    love.filesystem.write("mods/names/manifest.json",
      '{"id":"names","name":"Names","version":"1.0","api":3,"games":["' .. version .. '"],"entry":"main.lua"}')
  end
  App.load(path, { version = version, embedded = true, onClose = function() end })
  return App.getState()
end
local S = open(false)
T.check(S.allowSave and S.mods == nil, "without a mod the save opens as before: " .. tostring(S.status))
local plain = S.catalog.names[519]
T.eq(#S.choices.species, 649, "with every species")
App.unload()
S = open(true)
T.check(S.allowSave and S.mods ~= nil, "with one it opens too: " .. tostring(S.status))
T.eq(S.catalog.names[519], "Dove", "the changed name shows")
T.check(plain ~= "Dove", "and is the mod's")
T.check(D.add(S, 519), "one is added: " .. tostring(S.status))
T.check(D.setLevel(S, 50), "and raised: " .. tostring(S.status))
T.check(D.facts(S, D.mon(S)).stats.hp > 250, "with the mod's stats")
T.check(D.check(S), "the game takes the save")
App.unload()
T.eq(require("src.mods.DSHost").game(), nil, "closing takes the mod down")
os.remove(path)
T.finish(Unova.label .. " save editor with mods")
