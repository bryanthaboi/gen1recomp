-- The curtains of the Striaton Gym (issue 3283).
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("Black Gym curtains")
local Curtains=require("src.core.game5.field.Curtains")
local clip={frames=81}
local field={curtainModels={drapes={[0]={clip=clip},{clip=clip},{clip=clip}}}}
local p={map="zone:7",vars={[0x4082]=1}}
local g={time=2,player=p,field=field}
local function frames(time)
  return table.concat({Curtains.frame(field,p,0,time),Curtains.frame(field,p,1,time),Curtains.frame(field,p,2,time)},",")
end
T.eq(frames(2),"0,0,0","all closed at the start")
local co=coroutine.create(function() Curtains.open(g,0) end)
T.check(coroutine.resume(co),"opens")
T.eq(frames(3),"30,0,0","one frame every 30th of a second")
T.eq(frames(9),"80,0,0","stops on the last frame")
T.eq(coroutine.status(co),"suspended","the script waits")
g.time=2+81/30
T.check(coroutine.resume(co) and coroutine.status(co)=="dead","the script goes on")
field.curtainMask=1
T.eq(frames(9),"80,0,0","stays open")
field.curtainMask,p.vars[0x4082]=nil,3
T.eq(frames(9),"80,80,0","open again after loading a save")
local old={time=0,field={cart={archive=function() error("missing") end}}}
Curtains.open(old,0)
T.eq(Curtains.load(old.field),nil,"an older import goes without")
T.finish()
