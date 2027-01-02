-- Black and White: people and Pokémon move by themselves (issue 3283).
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness").suite("Black idle actors")
local Field = require("src.core.game5.Field")
local Idle = require("src.core.game5.field.Idle")

-- An open floor of 20 by 20 tiles, with the real actor list and collision.
local function world(actors)
  local zone = {id=400,actors={},list={},warps={},signs={},triggers={},stages={},warpCount=0}
  for i,a in ipairs(actors) do
    local actor = {id=i-1,kind="actor",model=1,texture=1,movement=0,sight=0,trainer=0,flag=0,script=1,
      dir="down",x=10,y=10,lift=0,rangeX=2,rangeY=2}
    for key,value in pairs(a) do actor[key] = value end
    zone.actors[actor.id],zone.list[i] = actor,actor
  end
  local field = setmetatable({solids={}},Field)
  function field:zone() return zone end
  function field:tile(_,x,y)
    local object = self:objectAt(self.owner,x,y)
    if object then return object.kind end
    return x>=0 and y>=0 and x<20 and y<20 and "floor" or "wall"
  end
  local p = {map="zone:400",stage=9,x=0,y=0,dir="down",flags={},vars={},party={{hp=10},{hp=10}}}
  field.owner = p
  return {field=field,player=p,time=0},zone
end

local function run(g,seconds,each)
  for _ = 1,seconds*30 do
    g.time = g.time+1/30
    local seen = Idle.update(g,1/30)
    if seen then return seen end
    if each then each() end
  end
end
local function first(g) return g.field:actors(g.player)[1] end

-- Each kind uses its own dice, so the walk is the same in every run.
local seed = 7
Idle.random = function(n)
  seed = seed*48271%2147483647
  return seed%n+1
end

local g = world({{}})
run(g,20)
T.eq(first(g).dir..first(g).x..first(g).y,"down1010","type 0 stands still")

g = world({{movement=2}})
local seen = {}
run(g,60,function() seen[first(g).dir] = true end)
T.check(seen.up and seen.down and seen.left and seen.right,"looks every way")
T.eq(first(g).x..","..first(g).y,"10,10","without a step")

g = world({{movement=46}})
seen = {}
run(g,60,function() seen[first(g).dir] = true end)
T.check(seen.left and seen.right and not seen.up,"looks to both sides only")

local zone
g,zone = world({{movement=3}})
local places,far = 0,false
local last = "10,10"
local sliding = false
run(g,120,function()
  local a = first(g)
  if a.x..","..a.y~=last then
    places,last = places+1,a.x..","..a.y
    local drawn = g.field:cast(g.player,g.time)[1]
    sliding = sliding or drawn.x%1~=0 or drawn.y%1~=0 or g.field:striding(g.player,0,g.time)~=nil
  end
  far = far or math.abs(a.x-10)>2 or math.abs(a.y-10)>2
end)
T.check(places>5,"strolls around")
T.check(sliding,"with steps, not jumps")
T.check(not far,"never leaves the range of the event")
T.eq(zone.list[1].x..","..zone.list[1].y,"10,10","the event itself is untouched")

-- Shut in by the player on the only open side.
g = world({{movement=5,x=1,y=0,rangeX=1},{x=3,y=0}})
g.player.x,g.player.y = 2,0
run(g,60,function() T.check(first(g).x<=1,"never walks into the player") end)

g = world({{movement=20,dir="right",rangeX=3,rangeY=0}})
local reach,home = 10,false
run(g,20,function()
  reach = math.max(reach,first(g).x)
  home = home or reach==13 and first(g).x==10
end)
T.eq(reach,13,"walks to the end of the range")
T.check(home,"and back")

-- A script that moves someone wins, and they go on from there.
g,zone = world({{movement=3}})
run(g,30)
g.player.services = {objects={["zone:400"]={[0]={x=15,y=15,dir="up"}}}}
T.eq(first(g).x..","..first(g).y,"15,15","a script's place replaces the stroll")
run(g,30)
T.check(math.abs(first(g).x-15)<=2 and math.abs(first(g).y-15)<=2,"the stroll goes on there")

-- Loading a save puts a stroller back home, maybe onto the player.
g = world({{movement=3}})
g.player.x,g.player.y = 10,10
g.field.idle = false
T.eq(#g.field:actors(g.player),0,"home of a stroller stays a valid place to save")
g.field.idle = nil
run(g,1/30)
T.check(first(g).x~=10 or first(g).y~=10,"who then steps aside")

-- A trainer who turns finds the player without a step by the player.
g = world({{movement=2,trainer=1,script=3005,sight=5,dir="up"}})
g.player.x,g.player.y = 13,10
local found = run(g,60)
T.check(found and found.dir=="right" and found.distance==3,"a trainer who turns spots the player")

g = world({{movement=15,trainer=1,script=3005,sight=5,dir="down"},{movement=2,x=3,y=3}})
g.player.x,g.player.y = 10,12
T.eq(run(g,30),nil,"a trainer who stands still waits for a step")

g = world({{movement=3}})
g.field.animation = {map="zone:400",stage=9,list={}}
run(g,10)
T.eq(g.field.idle,nil,"a scene keeps everyone in place")
T.finish()
