-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/route_maps_test.lua
-- Tap to walk on the real maps, through the real camera and field scripts.
local T=require("tests.harness").suite("HeartGold taps on real maps")
love=require("tests.love_stub")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Game=require("src.core.Game4")
local Maps=require("src.core.game4.Maps")
local Profile=require("src.core.game4.Profile")
local Route=require("src.core.game4.field.Route")
local Scene=require("src.core.game4.Scene")
local World=require("src.core.game4.World")
local function noop() end
local world=World.new(cart,function(a,b) return b or a or 100 end)
local dialogue=require("src.core.game4.Dialogue").new(cart)
local font=require("src.core.game4.Font").new(cart)
local hud=require("src.core.game4.Hud").new(cart,font)

local function start(map,x,z,setup)
  local p=Profile.new(0,"Ethan")
  p.starter,p.dex,p.delivered,p.eggReturned,p.towerCleared,p.shoes=155,true,true,true,true,true
  p.trainers=setmetatable({},{__index=function() return true end})
  p.party,p.fieldVersion={},2
  p.map,p.x,p.z=map,x,z
  local game=Game.new()
  game.input:init(true)
  game.audio=setmetatable({},{__index=function() return noop end})
  game.cart,game.world,game.dialogue,game.font,game.hud,game.player=cart,world,dialogue,font,hud,p
  game.scene=setmetatable({world=world},Scene)
  game:place()
  if setup then setup(p); game:place() end
  -- Only the walk is under test. Drop what the map does on arrival.
  game.events.thread,game.events.checkFrame,game.events.task,game.dialog,game.fade=nil,nil,nil,nil,nil
  game.pages={}
  p.map,p.x,p.z=map,x,z
  p.y=map~=135 and world:height(map,x,z) or nil
  local scene=game.scene
  -- The camera of Scene:draw.
  local function look()
    local hero=game:cast()[1]
    local base=Maps.cameras[world:camera(p.map)]
    local pitch=(65536-base.angle)*math.pi/32768
    local focal=base.fov and 96*base.inv/math.tan(base.fov*math.pi/32768) or 1
    local y=hero.y or scene:height(p.map,hero.x,hero.z,hero.floor)
    scene.view={x=hero.x*16+8,y=y+(base.y or 0),z=hero.z*16+8+(base.z or 0),sin=math.sin(pitch),
      cos=math.cos(pitch),inv=base.inv,near=base.near,ground=y,scale=2*focal}
  end
  look()
  function game.settle()
    for _=1,2000 do
      game:step(1/60); look()
      if not game.route and not game.motion and not scene:lifting() and not game.fade then return end
    end
    error("still walking")
  end
  function game.tapTile(tx,tz)
    local px,py=scene:project(tx*16+8,scene:height(p.map,tx,tz,scene.view.ground),tz*16+8)
    Route.tap(game,px,py)
  end
  return game,p
end

-- The lift of Violet Gym goes up and comes back down.
local game,p=start(135,15,23,function(p) p.flags["739"],p.liftUp=true,false end)
game.tapTile(15,20); game.settle()
T.check(p.liftUp,"rides the lift up")
game.tapTile(15,18); game.settle()
T.eq(p.x..","..p.z,"15,18","walks off upstairs")
game.tapTile(15,20); game.settle()
T.check(not p.liftUp,"and rides it down again")

-- Steep steps lead to this door. The friend waits on it until flag 418.
game,p=start(60,688,396,function(p) p.flags["418"]=true end)
game.tapTile(688,392); game.settle()
T.eq(p.map,62,"up the steps into Elm's Home")

-- The walkways of Goldenrod Gym, tapped from the floor below.
for _,tile in ipairs({{8,22},{10,24}}) do
  game,p=start(137,6,25)
  game.tapTile(tile[1],tile[2])
  local goal=game.route and game.route.goal
  T.eq(goal and goal.x..","..goal.z,tile[1]..","..tile[2],"a walkway of Goldenrod Gym")
end

-- The safe path through Morty's Gym. No way between two of its tiles falls in.
local function gym(p) p.vars[tostring(0x4079)],p.flags[tostring(0x247)]=2,true end
local traps,safe={},{}
game,p=start(80,16,46,gym)
for _,ev in ipairs(game.events.data.tiles) do
  if ev.id==3 then
    for z=ev.z,ev.z2-1 do for x=ev.x,ev.x2-1 do traps[x..","..z]=true end end
  end
end
T.check(next(traps),"the gym has holes")
local queue,seen={{x=16,z=46}},{["16,46"]=true}
for _,at in ipairs(queue) do
  safe[#safe+1]=at
  for _,dir in ipairs({"up","down","left","right"}) do
    local s=world:step(80,at.x,at.z,dir,155,nil,{y=world:height(80,at.x,at.z)})
    local id=s and not s.warp and s.x..","..s.z
    if id and not seen[id] and not traps[id] then seen[id]=true; queue[#queue+1]={x=s.x,z=s.z} end
  end
end
local fell,short=0,0
for i=1,#safe do
  local a,b=safe[i],safe[(i*37)%#safe+1]
  local plan=Route.plan(game,{map=80,x=a.x,z=a.z,y=world:height(80,a.x,a.z)},{map=80,x=b.x,z=b.z})
  for _,n in ipairs(plan.nodes) do if traps[n.x..","..n.z] then fell=fell+1; break end end
  if plan.short then short=short+1 end
end
T.check(#safe>40,"with a path between them")
T.eq(fell,0,"which taps keep to")
T.eq(short,0,"and which leads everywhere")

-- A sign on the far side of a border between two maps.
game,p=start(67,574,397)
game.tapTile(581,397)
T.check(game.route and game.route.goal.use,"a sign on the next map can be used")
game.settle()
T.check(game.dialog or game.events.thread,"and is read on arriving")
T.eq(p.map,33,"over there")

-- Route 31 Gate. The west ramp runs off the map, while the east ramp
-- extends over unused tiles behind the wall. Both belong to their exits.
local function gate(p) p.vars[tostring(0x4132)]=1 end -- already met the friend
for _,tap in ipairs({
  {79,180,73,510,269}, {64,225,73,510,269}, {36,192,73,510,269},
  {465,180,35,519,269}, {480,225,35,519,269}, {500,212,35,519,269},
}) do
  game,p=start(97,5,7,gate)
  Route.tap(game,tap[1],tap[2])
  game.settle()
  T.same({p.map,p.x,p.z},{tap[3],tap[4],tap[5]},"through the gate from pixel "..tap[1]..","..tap[2])
end
game,p=start(97,5,7,gate)
for _,tap in ipairs({{125,165,1,6},{420,215,10,8}}) do
  local goal=Route.pick(game,tap[1],tap[2])
  T.check(goal and not goal.warp and goal.x==tap[3] and goal.z==tap[4],"floor beside the ramp stays walkable")
end
for _,tap in ipairs({{0,192},{64,100},{480,270}}) do
  local goal=Route.pick(game,tap[1],tap[2])
  T.check(not goal or not goal.warp,"distant void at "..tap[1]..","..tap[2].." does not trigger an exit")
end

-- The same gesture beyond the north and south openings of Route 35 Gate.
for _,exit in ipairs({{4,0,39},{10,14,76}}) do
  game,p=start(101,5,exit[1])
  local x,y=game.scene:project(5*16+8,p.y,exit[2]*16+8)
  Route.tap(game,x,y)
  game.settle()
  T.eq(p.map,exit[3],"through the gate toward map "..exit[3])
end
T.finish()
