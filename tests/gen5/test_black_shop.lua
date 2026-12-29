-- BLACK_ROM=/path/to/your.nds luajit tests/gen5/test_black_shop.lua
-- The buying screen: amounts, the Premier Ball, refusals and TMs.
love=require("tests.love_stub")
love.audio=nil
require("src.core.GameVersion").set("black")
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path or path=="" then print("Set BLACK_ROM to check the shop") T.finish("Black shop") return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
require("src.core.Input"):init()
local Inventory=require("src.core.game5.Inventory")
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.opening=nil
g:scene("field")
local p=g.player
p.name,p.stage,p.starter,p.trainerId="Hilbert",6,495,77
p.money,p.inventory=5000,{}
local left
local function keys(list)
  for key in list:gmatch("%S+") do
    if key~="-" then g:press(key) end
    for _=1,key=="-" and 200 or 1 do if g.service then g.service.screen.update(g,1/60) end end
  end
end
local function enter(offer)
  left=nil
  g:event(function() require("src.core.game5.menu.Services").trade(g,offer) left=true end)
end

enter({items={4,17,328}})
local s=g.service
T.eq(s.rows[3],"Hone Claws","a TM is listed by its move")
T.eq(#s.rows,4,"the last row leaves")
keys("a -")
T.eq(s.stage,"amount","the amount follows the question")
T.eq(s.most,25,"the money limits the amount")
keys("down")
T.eq(s.count,25,"down from one turns to the most")
keys("up right")
T.eq(s.count,11,"right adds ten")
keys("a -")
T.check(s.asked and s.lines[2]=="That will be $2200. OK?","total "..tostring(s.lines[2]))
keys("a")
T.eq(p.money,2800,"paid")
T.eq(Inventory.count(p,4),11,"bought")
keys("- a - a -")
T.eq(Inventory.count(p,12),1,"ten Poké Balls bring a Premier Ball")
keys("a")
T.eq(s.stage,"list","back to the list")
keys("down down a -")
T.eq(s.stage,"tell","too expensive")
keys("a")
p.money=450
keys("up a -")
T.check(s.asked and s.last,"money for one asks at once")
keys("b")
T.eq(p.money,450,"NO keeps the money")
p.money=20000
keys("down a - a - a - a")
T.eq(p.inventory[328],1,"bought the TM")
keys("a -")
T.check(s.stage=="tell" and p.money==10000,"one TM is enough")
keys("a b")
T.check(left and not g.service,"B leaves")

local points={points=40}
enter({items={46},prices={[46]=1},points=points})
keys("a - right a - a")
T.eq(points.points,29,"paid with Battle Points")
T.finish("Black shop")
