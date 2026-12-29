-- luajit tests/gen4/route_test.lua
local T=require("tests.harness").suite("HeartGold tap to walk")
love=require("tests.love_stub")
local Game=require("src.core.Game4")
local Input=require("src.core.Input")
local Menu=require("src.core.game4.FieldMenu")
local Prefs=require("src.core.game4.Preferences")
local Events=require("src.core.game4.field.Events")
local Route=require("src.core.game4.field.Route")
local Scene=require("src.core.game4.Scene")
local function noop() end

-- A small map. # wall, , tall grass, v ledge going down, = counter,
-- ~ water, D door, M mat that leads out downwards.
local grid={
  "##########",
  "#...#D####",
  "#...#....#",
  "#...#....#",
  "#........#",
  "#.,,,....#",
  "#........#",
  "#vvvvvvvv#",
  "#........#",
  "#...M..~~#",
  "##########",
}
local d={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local tiles={[","]=2,["v"]=59,["="]=128,D=105,M=101,["~"]=16}
local people={}
local function at(x,z) return (grid[z+1] or ""):sub(x+1,x+1) end
local world={}
function world:tile(_,x,z)
  local c=at(x,z)
  if c=="" then return end
  return (tiles[c] or 0)+((c=="#" or c=="=" ) and 0x8000 or 0)
end
function world:cell(_,x,z) return at(x,z)~="" and {map=1} or nil end
local hills={}
function world:height(_,x,z) return hills[math.floor(x+0.5)..","..math.floor(z+0.5)] or 0 end
function world:level() return true end
function world:objects() return people end
function world:roomExits() return {{x=4,z=9,dir="down"}} end
local stairs
function world:leadsOut(_,x,z)
  if x==stairs and z==3 then return true,"left" end
  local c=at(x,z)
  return c=="D" or c=="M",c=="M" and "down" or nil
end
function world:step(_,x,z,dir)
  if x==stairs and z==3 and dir=="left" then return {warp=true,fromX=x,fromZ=z} end
  if at(x,z)=="M" and dir=="down" then return {warp=true,fromX=x,fromZ=z} end
  local tx,tz=x+d[dir][1],z+d[dir][2]
  local c,jump=at(tx,tz),nil
  if c=="v" then
    if dir~="down" then return end
    tz,jump=tz+1,true
    c=at(tx,tz)
  end
  if c=="D" then return dir=="up" and {warp=true,fromX=tx,fromZ=tz} or nil end
  if c=="#" or c=="=" or c=="~" or c=="" then return end
  for _,o in ipairs(people) do if o.x==tx and o.z==tz then return end end
  return {map=1,x=tx,z=tz,y=0,dir=dir,jump=jump}
end

local talked
local function session(x,z)
  local game=Game.new()
  game.world,game.time=world,0
  game.player={map=1,x=x,z=z,y=0,dir="down",playtime=0,settings={1,0,0,0,0,0},flags={},starter=155,party={{species=155}}}
  game.events=setmetatable({game=game,data={background={}}},Events)
  game.scene=setmetatable({world=world,lifting=function() return false end},Scene)
  game.followerVisible=function() return game.follower~=nil end
  -- The standard outdoor camera, looking at the player.
  local pitch=(65536-0xd0e0)*math.pi/32768
  function game.look()
    game.scene.view={x=game.player.x*16+8,y=0,z=game.player.z*16+8,ground=0,near=1,
      sin=math.sin(pitch),cos=math.cos(pitch),inv=1/660,scale=2,tall=1}
  end
  game.look()
  talked=nil
  game.talk=function(self)
    local p=self.player
    talked={x=p.x,z=p.z,dir=p.dir,kind=(self.events:ahead(p))}
  end
  game.walk=function(self,dir)
    local p=self.player
    local s=assert(world:step(1,p.x,p.z,dir),"walked into something")
    p.dir=dir
    if s.warp then self.left={x=s.fromX,z=s.fromZ}; self.route=nil; return end
    p.x,p.z=s.x,s.z
    game.look()
  end
  function game.tapTile(tx,tz,up)
    local px,py,size=game.scene:project(tx*16+8,world:height(1,tx,tz),tz*16+8)
    Route.tap(game,px,py-(up or 0)*size)
  end
  function game.go(limit)
    local n=0
    while game.route and n<(limit or 60) do Route.follow(game); n=n+1; game.time=game.time+0.3 end
    return n
  end
  return game
end
local function stands(game,x,z,name) T.eq(game.player.x..","..game.player.z,x..","..z,name) end

-- A pixel and a place on the ground are the same thing both ways.
local game=session(5,5)
local worst=0
for _,p in ipairs({{0,0,0},{160,0,20},{30,16,150},{90,-16,90}}) do
  local px,py=game.scene:project(p[1],p[2],p[3])
  local x,z=game.scene:unproject(px,py,p[2])
  worst=math.max(worst,math.abs(x-p[1]),math.abs(z-p[3]))
end
T.check(worst<1e-6,"the camera can be turned round")

game=session(1,4)
game.tapTile(6,2); game.go()
stands(game,6,2,"walks around a wall")
T.check(not game.route and not talked,"and stops there")

-- Back from a lower-screen app, the first tap on the map should walk.
game=session(1,4)
game.dualScreen=true
local left,top,scale=Prefs.viewport(true)
local gx,gy=game.scene:project(6*16+8,0,2*16+8)
local wx,wy=left+gx*scale,top+gy*scale
local panel={}
game.menu,game.fieldPanel=panel,true
game:mousepressed(wx,wy,1)
T.check(game.menu==panel and not game.route,"a script's field panel stays open")
local menu=setmetatable({icons={}},Menu)
game.menu,game.fieldPanel=menu,nil
for _,name in ipairs({"panel","options","recomp","saving"}) do
  menu[name]={}
  game:mousepressed(wx,wy,1)
  T.check(game.menu==menu and menu[name] and not game.route,"map taps leave "..name.." alone")
  menu[name]=nil
end
game.pc={}
game:touchpressed(1,wx,wy)
T.check(game.menu==menu and not game.route,"the Trainer Card keeps the menu beneath it")
game.pc=nil
game:mousepressed(wx,wy,1)
T.check(not game.menu and game.route,"one tap closes the field menu and starts a walk")
game.go()
stands(game,6,2,"walks to the tile tapped with the menu open")

game=session(1,5)
game.tapTile(6,4)
local wet=0
for _,n in ipairs(game.route.nodes) do if at(n.x,n.z)=="," then wet=wet+1 end end
T.eq(wet,0,"of two equal ways, takes the one without tall grass")

game=session(3,6)
game.tapTile(3,8); game.go()
stands(game,3,8,"jumps a ledge")
game.look()
game.tapTile(3,4); game.go()
stands(game,3,8,"which only leads down")

-- People, their heads, and signs.
people={{id=1,x=7,z=5,script=10}}
game=session(2,4)
game.tapTile(7,5); game.go()
T.check(talked and talked.kind=="npc","walks up to someone and talks")
stands(game,7,4,"from the tile before")
T.eq(talked.dir,"down","facing them")
game=session(2,4)
game.tapTile(7,5,20)
T.check(game.route and game.route.goal.actor==people[1],"their head counts too")
Route.follow(game)
people[1].x=6
game.go()
T.check(talked and talked.kind=="npc" and math.abs(game.player.x-6)+math.abs(game.player.z-5)==1,
  "follows someone who moves on")
people={}
game=session(1,6)
game.events.data.background={{x=5,z=4,id=3,kind=0,dir=0}}
game.tapTile(5,4); game.go()
T.check(talked and talked.kind=="sign" and talked.dir=="up","reads a sign from the side it faces")
stands(game,5,5,"from below")
game=session(1,6)
game.events.data.background={{x=0,z=4,id=7201,kind=2,dir=4}}
game.tapTile(0,4); game.go()
T.check(not talked,"a hidden item isn't given away")

-- Someone steps into the way.
game=session(1,3)
game.tapTile(6,3)
Route.follow(game)
people={{id=1,x=4,z=4,script=0}}
game.go()
stands(game,6,3,"finds another way")
people={}

-- Doors and mats are used, not stood on.
game=session(8,3)
game.tapTile(5,1); game.go()
T.check(game.left and game.left.x==5 and game.left.z==1,"goes through a door")
game=session(1,8)
game.tapTile(4,9); game.go()
T.check(game.left and game.left.x==4,"leaves over a mat")
game=session(4,9)
game.tapTile(4,10); game.go()
T.check(game.left and game.left.x==4,"or where the arrow of its mat points")
game=session(4,8)
game.tapTile(4,11); game.go()
T.check(game.left and game.left.x==4,"a tap past the edge of the map walks out through the mat")
game=session(1,9)
game.tapTile(6,9); game.go()
stands(game,6,9,"but only walks over one on the way")
T.check(not game.left,"without leaving")

-- Stairs stand on the wall beside their mat.
stairs=5
for _,tile in ipairs({{4,3},{4,2}}) do
  game=session(8,5)
  game.tapTile(tile[1],tile[2]); game.go()
  T.check(game.left and game.left.x==5 and game.left.z==3,"a tap on the stairs takes them")
end
game=session(8,5)
game.tapTile(4,5); game.go()
T.check(not game.left,"but not one on the floor below")
stairs=nil

-- No way there: as near as possible, and a second tap uses what is there.
game=session(4,8)
game.tapTile(7,9); game.go()
T.check(not talked and (game.player.x==6 or game.player.z==8),"walks to the shore")
local px,pz=game.player.x,game.player.z
game.tapTile(7,9)
T.check(talked and not game.route,"the next tap tries the water")
stands(game,px,pz,"without moving")
game=session(5,5)
game.tapTile(5,5)
T.check(talked and not game.route,"a tap on the player is the A button")

-- Raised ground hides what is behind it, people too.
hills={["6,5"]=48,["7,5"]=48,["8,5"]=48}
game=session(2,6)
game.tapTile(7,5)
T.eq(game.route.goal.x..","..game.route.goal.z,"7,5","a tap on a walkway means the walkway")
people={{id=1,x=7,z=3,script=10}}
game=session(2,6)
game.tapTile(7,5)
T.check(not game.route.goal.actor,"not somebody hidden behind it")
people,hills={},{}

-- Tapping a wall doesn't cost the way back up.
game=session(3,6)
game.tapTile(3,10); game.go()
T.check(game.player.z<=6,"a wall below a ledge isn't worth the jump")

-- Tiles that set off a scene, and the holes in Ecruteak Gym.
local function scene(x,z,id) return {id=id,x=x,z=z,x2=x+1,z2=z+1,var=0x4001,value=0} end
local function crosses(x,z)
  for _,n in ipairs(game.route.nodes) do if n.x==x and n.z==z then return true end end
end
game=session(5,4)
game.player.vars={}
game.events.data.tiles={scene(6,4,9)}
game.tapTile(8,4)
T.check(not crosses(6,4),"goes round a tile with a scene")
game.player.vars={["16385"]=1}
game.tapTile(8,4)
T.check(crosses(6,4),"but not once the scene is over")
world.cell=function(_,_,x,z) return at(x,z)~="" and {map=80} or nil end
local step=world.step
world.step=function(...) local s=step(...); if s and s.map then s.map=80 end; return s end
game=session(5,4)
game.player.map,game.player.vars=80,{}
game.events.data.tiles={scene(6,2,3),scene(6,3,3),scene(6,4,3),scene(6,5,3),scene(6,6,3)}
game.tapTile(8,4)
game.go()
stands(game,5,4,"never walks into a hole on the way")
game.tapTile(6,4)
T.check(crosses(6,4),"unless it is what was tapped")
world.step=step
function world:cell(_,x,z) return at(x,z)~="" and {map=1} or nil end

-- The game drops a walk for everything else.
local function busy(name,change)
  game=session(1,4)
  Input:init(true)
  game.audio={advance=noop}
  game.scene.update=noop
  game.events.update=noop
  game.updateMotion=noop
  game.action=noop
  require("src.core.game4.field.Phone").update=noop
  require("src.core.game4.field.Phone").try=noop
  require("src.core.game4.field.Phone").sound=noop
  game.tapTile(6,4)
  game:step(1/60)
  T.check(game.route and game.player.x==2,"walking before "..name)
  change(game)
  game:step(1/60)
  T.check(not game.route,name.." ends the walk")
end
busy("a direction",function() Input:overlayPressed("up") end)
Input:reset()
busy("a button",function() Input:overlayPressed("b") end)
Input:reset()
busy("a message",function(g) g.dialog,g.textTime="Hi",0 end)
busy("a scene",function(g) g.events.thread=true end)
busy("leaving the app",function(g) g:releaseTouches() end)
T.finish()
