-- The Dowsing Machine, dark caves with Flash, and X for the menu.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then return T.finish("Black Dowsing Machine and Flash") end
love=require("tests.love_stub")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Apps=require("src.core.game5.Apps")
local Dark=require("src.core.game5.field.Dark")
local Dowsing=require("src.core.game5.field.Dowsing")
local Moves=require("src.core.game5.field.Moves")
local Persistence=require("src.core.game5.Persistence")
local Rewards=require("src.core.game5.script.Rewards")
local Services=require("src.core.game5.Services")
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.opening=nil
g:scene("field")
local p,field=g.player,g.field
p.stage,p.starter,p.name,p.season=5,495,"Test",1
g.season=1
p.services={visited={},claimed={},care={},objects={}}
p.party={g.battle:mon(497,50,20)}
local sounds={}
g.audio.effect=function(_,id) sounds[#sounds+1]=id end
g.audio.effectPlaying=function() return false end
local function tick(n) for _=1,n do g:update(1/60) end end
local function heard(id)
  for _,sound in ipairs(sounds) do if sound==id then return true end end
  return false
end

-- A hidden item in the open, with nothing else hidden close to it.
local map,hidden
for id=0,426 do
  local name=field:mapName(id)
  local zone=field:zone(name)
  for _,sign in ipairs(zone and zone.signs or {}) do
    if not hidden and sign.script>=8000 and sign.script<=8176 then
      p.map,p.x,p.y=name,sign.x,sign.y+1
      local _,owner=field:gridCell(p,sign.x,sign.y)
      local alone=owner==id
      for _,other in ipairs(zone.signs) do
        if other~=sign and other.script>=8000 and other.script<=8176
          and math.abs(other.x-sign.x)<40 and math.abs(other.y-sign.y)<40 then alone=false end
      end
      if alone then map,hidden=name,sign end
    end
  end
  if hidden then break end
end
T.check(hidden~=nil,"a hidden item to look for")
local flag=Rewards.hiddenFlag(cart,hidden.script)
p.flags[flag]=nil
local function stand(dx,dy)
  g:place({map=map,x=hidden.x+dx,y=hidden.y+dy,dir="up"})
  g.motion=nil
end

stand(0,0)
Apps.useItem(g,471)
tick(4)
T.check(g.dowsing~=nil,"the machine is on")
T.eq(g.dowsing.sign,8,"on top of the item")
T.check(heard(0x760) and heard(0x762),"it pings")
local function sign(dx,dy)
  p.x,p.y=hidden.x+dx,hidden.y+dy
  return (Dowsing.find(g,g.dowsing))
end
T.eq(sign(0,8),0,"item to the north")
T.eq(sign(0,-8),1,"item to the south")
T.eq(sign(10,0),2,"item to the west")
T.eq(sign(-10,0),3,"item to the east")
T.eq(sign(0,60),9,"nothing in range")
p.flags[flag]=true
T.eq(sign(0,0),9,"an item already taken")
p.flags[flag]=nil
stand(0,0)
g:press("start")
T.check(g.dowsing==nil and g.mode=="field" and heard(0x556),"Start turns it off first")
Apps.useItem(g,471)
Dowsing.tap(g,100,100)
T.check(g.dowsing~=nil,"a touch on the panel")
Dowsing.tap(g,240,180)
T.check(g.dowsing==nil,"a touch on the cross")

-- X opens the menu and closes it.
local GamepadMap=require("src.core.GamepadMap")
local x
for _,button in ipairs({"x","y"}) do if GamepadMap.mapLauncherButton(button)=="x" then x=button end end
tick(4)
g:gamepadpressed(nil,x)
tick(2)
T.eq(g.mode,"menu","X opens the menu")
g:gamepadreleased(nil,x)
tick(30)
g:gamepadpressed(nil,x)
tick(2)
T.eq(g.mode,"field","X closes the menu")
g:gamepadreleased(nil,x)

-- The Bag leads back to the menu it was opened from.
tick(10)
g:press("start")
g:menuAction(2)
tick(30)
T.eq(g.mode,"bag","the menu opens the Bag")
g:press("b")
tick(60)
T.eq(g.mode,"menu","and the Bag closes to the menu")
for _,choice in ipairs({3,7}) do
  g:menuAction(choice)
  tick(60)
  T.eq(g.mode,"services","the menu opens entry "..choice)
  g:press("b")
  tick(2)
  T.check(g.cover~=nil and g.service~=nil,"the page is still there to fade out")
  tick(60)
  T.check(g.mode=="menu" and g.service==nil,"and leads back to the menu")
end
g:press("start")
tick(10)

-- Flash.
local cave
for id=0,426 do
  local name=field:mapName(id)
  if field:zone(name) and Dark.uses(field,{map=name}) then cave=name break end
end
T.check(cave~=nil,"a dark cave")
local warp=field:zone(cave).warps[0]
local stood
for y=warp.y-4,warp.y+4 do
  for x=warp.x-4,warp.x+4 do
    p.map,p.x,p.y=cave,x,y
    if not stood and field:tile(p,x,y)=="floor" then stood={map=cave,x=x,y=y,dir="up"} end
  end
end
g:place(stood)
Dark.arrive(g)
local small=Dark.radius(field,p,g.time)
T.check(small>0 and small<field.dark.radius*4,"only a small circle is lit")
local mon=p.party[1]
mon.moves={{id=148,pp=1}}
local said={}
g.say=function(_,text) said[#said+1]=text end
g.ask=function() return true end
g:event(function() Moves.use(g,148,mon,function() end) end)
for _=1,2000 do if not g.script then break end tick(1) end
T.check(not g.script,"Flash ends")
tick(60)
T.check(Dark.lit(p) and heard(0x767),"Flash lights the cave")
T.check(Dark.radius(field,p,g.time)>small*3,"the circle grows")
T.check(Persistence.write(g),"saves in the lit cave")
T.eq(assert(Persistence.read(g)).services.flash,true,"and it stays lit")
g.field.flash=nil
T.check(Dark.radius(field,p,g.time)>small*3,"at full size after a restart")
g:place({map=map,x=hidden.x,y=hidden.y,dir="up"})
Services.visit(g)
T.check(not Dark.lit(p),"leaving puts the light out")
T.eq(Dark.radius(field,p,g.time),0,"no circle outside")
T.finish("Black Dowsing Machine and Flash")
