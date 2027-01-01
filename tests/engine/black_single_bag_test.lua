-- The Bag on one screen, without a cartridge. Every session has to be able to
-- open it on any item before another screen has made the shared buttons.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black single-screen Bag")
local Art=require("src.core.game4.UiArt")
local image=love.graphics.newCanvas(8,8)
Art.screen=function() return image end
Art.tiles=function() return image end
Art.cell=function() return function() end end
local Buttons=require("src.core.game5.menu.Buttons")
local drawn
function Buttons:draw(text) drawn[text]=true end
local Inventory=require("src.core.game5.Inventory")
Inventory.icon=function() return 0,0 end
local View=require("src.core.game5.View")
local Game=require("src.core.Game5")

local USE,TRASH,CLOSE="17:31","3:1","9:66"
local function open(items,pick)
  local g=Game.new()
  g.mode,g.background,g.menu,g.dualScreen="bag","field",{},false
  g.cart={items={[4]={pocket=0},[17]={pocket=1,hp=20,pp=0,cure=0},[450]={pocket=4}}}
  g.player={balls=5,potions=1,inventory={[450]=1},stage=0,party={},gender="boy"}
  g.text={get=function(_,bank,line) return bank..":"..line end}
  g.font={draw=function() end,width=function() return 0 end}
  g.small,g.items,g.cursor,g.bagPick=g.font,items,1,pick
  drawn={}
  return pcall(View.draw,g)
end
local function check(name,items,use,trash,pick)
  local ok,err=open(items,pick)
  T.check(ok,name.." opens: "..tostring(err))
  T.eq(drawn[pick and "3:5" or USE] or false,use,name.." use button")
  T.eq(drawn[TRASH] or false,trash,name.." trash button")
  T.check(drawn[CLOSE],name.." close button")
end
check("a Poké Ball",{4},false,true)
check("a Potion",{17},true,true)
check("a Key Item",{450},true,false)
check("an empty Bag",{},false,false)
check("a Poké Ball to sell",{4},true,false,"sell")
T.finish()
