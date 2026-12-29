-- Two live games and a launcher sharing one in-memory filesystem.
love=require("tests.love_stub")
local T=require("tests.harness").suite("White save isolation")
local Game5=require("src.core.Game5")
local Version=require("src.core.GameVersion")
local Save=require("src.core.SaveData")
local Lifecycle=require("src.core.game5.Lifecycle")
local Persistence=require("src.core.game5.Persistence")
local Profile=require("src.core.game5.Profile")
local Session=require("src.core.game5.offline.Session")
local fs=love.filesystem

local function game(version,name,id)
  Version.set(version)
  local g=Game5.new()
  T.eq(g.version,version,"session edition")
  g.cart={version=version}
  g.field={cart=g.cart,tile=function() return "floor" end}
  g.menu={recomp={}}
  g.player=Profile.new(version)
  g.player.name,g.player.trainerId,g.player.cgear=name,id,true
  return g
end

local black=game("black","Hilbert",1)
local white=game("white","Hilda",2)
local path="saves/white/slot1.lua"
T.check(Persistence.write(black,"slot1"),"Black can save while White is selected")
local original=assert(fs.read("saves/black/slot1.lua"))
fs.write("save_black.lua",original)
local player,exists=Persistence.read(white)
T.check(not player and not exists,"White ignores legacy Black save and Black slots")
T.eq(fs.read("save_black.lua"),original,"no migration of legacy Black data")
fs.remove("save_black.lua")
Save.setActiveSlot("black","slot3")
Save.setActiveSlot("white","slot2")
local peer=game("white","Bianca",3)
T.check(Persistence.write(peer),"second White slot")
Save.setActiveSlot("white","slot1")
Version.set("black")
T.check(Persistence.write(white),"White can save while Black is selected")
local first=assert(fs.read(path))
T.eq(Lifecycle.saveView(white).version,"white","mod save view")
T.eq(Persistence.read(white).name,"Hilda","active White profile")
T.eq(Persistence.read(black,"slot1").name,"Hilbert","Black profile unchanged")
T.eq(Save.activeSlot("black"),"slot3","independent active slot")
local session=Session.new(white,white.menu.recomp)
T.same(session:partners(),{"slot2"},"trainer cards only list other White profiles")
T.check(not session:connect("slot3"),"cannot access a Black trainer")
T.eq(session:connect("slot2").name,"Bianca","read White partner")
white.player.money=456
T.check(Persistence.write(white),"second save")
T.eq(fs.read(path..".bak"),first,"backup belongs to White")
fs.write(path,"truncated")
local restored,present,recovered=Persistence.read(white)
T.check(present and recovered and restored.version=="white" and restored.name=="Hilda","recover White backup")
T.eq(fs.read(path),"truncated","recovery is read-only")
fs.write(path,original)
T.check(not Persistence.read(white) and not Persistence.write(white),"protect misplaced Black save even with a White backup")
T.eq(fs.read(path),original,"misplaced save preserved")
fs.write(path,first)
white.field.cart=black.cart
T.check(not Persistence.read(white) and not Persistence.write(white),"reject mismatched field")
white.field.cart=white.cart
white.player=black.player
T.check(not Persistence.write(white),"reject mismatched profile")
T.eq(fs.read(path),first,"White data preserved")
T.eq(fs.read("saves/black/slot1.lua"),original,"Black data preserved")
T.check(not Persistence.importSave(white,{}),"raw cartridge import refused")
T.eq(white.hint,"Import .sav files from the launcher.","import message")
T.check(not Persistence.exportSave(white),"a cartridge export needs the imported ROM")
T.check(white.hint:find("White ROM",1,true),"export message")
white:notice("Missing rail data. Please re-import Black.")
T.eq(white.hint,"Missing rail data. Please re-import White.","resource recovery names the correct game")
local family,order=require("src.online.union.Avatars").family({game="white",gen=5})
T.eq(family,"black:player","shared Gen 5 player frames")
T.same(order,{"white","black"},"prefer the selected cartridge")
T.finish()
