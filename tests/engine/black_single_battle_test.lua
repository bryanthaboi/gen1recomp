-- Real viewport, battle controls and command coroutine. The choice receiver
-- records inputs without needing a cartridge, battle art or graphics device.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black single-screen battle")
local Game=require("src.core.Game5")
local Battle=require("src.core.game5.Battle")
local Controls=require("src.core.game5.battle.Controls")
local view=require("src.core.game4.Preferences")
local game=Game.new()
-- The two item records supply the Bag pocket and battle pocket flags.
local b=Battle.new({items={[4]={pocket=0,battle=1},[17]={pocket=1,battle=4}}})
game.mode,game.menu,game.battle,game.dualScreen="battle",{},b,false
b.view={controls=Controls.new({}, {})}
b.p={balls=2,potions=1,inventory={},stage=0,party={}}
b.stages={}
local answers={}
local function layout(mode,count,format)
  b.format,b.canShift,b.picks=format or 0,count==5,nil
  b.script=coroutine.create(function()
    while true do
      local selected=b:choose(mode,count)
      answers[#answers+1]=selected or "back"
    end
  end)
  assert(coroutine.resume(b.script))
end
love.graphics.getDimensions=function() return 873,711 end
local function point(x,y)
  local left,top,s=view.viewport(game.dualScreen)
  return left+2*s*(x+.25),top+2*s*(y+.25)
end
local function tap(x,y,expected)
  local n=#answers
  local u,v=point(x,y)
  game:touchpressed(1,u,v)
  game:touchreleased(1,u,v)
  local label=("%s at %d,%d"):format(b.mode,x,y)
  T.eq(answers[n+1],expected,label)
  T.eq(#answers,n+(expected and 1 or 0),label.." command count")
end

layout("commands",4)
tap(128,127,nil)
tap(0,128,1)
tap(255,159,1)
tap(84,160,2)
tap(85,160,4)
tap(170,191,4)
tap(171,160,3)
tap(255,191,3)
b:press("right")
T.check(b.showCursor and b.cursor==3,"keyboard cursor highlights the Pokémon command")
tap(170,160,4)
T.check(not b.showCursor,"touch clears the keyboard bracket")
tap(171,160,3)

-- Dragging across a seam after the first command cannot press the next one.
local n=#answers
game:touchpressed(2,point(84,160))
layout("moves",4)
game:touchmoved(2,point(255,191))
game:touchreleased(2,point(255,191))
T.check(#answers==n+1 and answers[n+1]==2,"one command per stroke")
tap(128,127,"back")
tap(214,4,"back")
tap(255,35,"back")
tap(127,159,1)
tap(128,159,2)
tap(127,160,3)
tap(128,160,4)
layout("moves",2)
tap(128,160,nil)

layout("commands",4,1)
tap(69,159,nil)
tap(69,176,1)
tap(70,176,2)
tap(137,176,2)
tap(138,176,4)
tap(181,176,4)
tap(182,176,3)
layout("commands",4,2)
tap(181,140,nil)
tap(255,160,3)
layout("moves",5,2)
tap(0,96,5)
tap(59,125,5)
tap(60,125,"back")
layout("target",3,2)
b.picks,b.allies,b.lanes={{},{},{}},{},{}
for i,foe in ipairs(b.picks) do b.lanes[foe]=4-i end
tap(87,150,1)
tap(88,150,2)
tap(170,150,3)

layout("bag",2)
tap(0,8,nil)
T.eq(b.sack.pocket,1,"HP and PP pocket")
tap(0,8,nil)
T.eq(b.sack.item,17,"Potion details")
tap(8,152,17)
tap(128,55,nil)
T.eq(b.sack.pocket,3,"Poké Balls pocket")
tap(0,8,nil)
T.eq(b.sack.item,4,"Poké Ball details")
tap(8,152,4)
tap(220,170,"back")
for i=1,6 do b.p.party[i]={hp=1} end
layout("party",6)
tap(64,20,nil)
tap(128,82,1)
tap(192,127,nil)
tap(128,82,6)
tap(236,175,"back")

game.dualScreen=true
layout("moves",5,2)
tap(0,192+152,nil)
b.age=(b.age or 0)+1
tap(0,192+152,5)
layout("commands",4,2)
tap(128,96,nil)
tap(128,192+10,nil)
tap(128,192+96,1)
tap(79,192+144,2)
tap(80,192+144,nil)
tap(128,192+152,4)
tap(176,192+144,3)
layout("moves",4)
tap(128,192+80,4)
tap(218,192+160,"back")
T.finish()
