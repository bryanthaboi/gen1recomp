-- People who move by themselves: they look around, spin, wander or walk a
-- round (map_object_movement.c). Runs once per field update while the player is
-- free to walk, never during a script, battle, menu or warp. Whoever is in the
-- middle of a step then stops there, except the people a scene begins with.
-- A person stands on the next tile as soon as a step begins. from is the tile
-- they leave, and walk is how they are drawn in between.
local Movement = require("src.core.game4.field.Movement")
local Wander = {}

local delta = {up={0,-1},down={0,1},left={-1,0},right={1,0}}
local opposite = {up="down",down="up",left="right",right="left"}
local names = {u="up",d="down",l="left",r="right"}
local all = "udlr"

-- What each movement type does. Types 0 and 14 to 17 stand still, 48, 50, 55
-- and 56 follow someone, and 51 to 54 hide until a script calls them.
local looks = {[2]=all,[6]="ul",[7]="ur",[8]="dl",[9]="dr",[10]="udl",[11]="udr",[12]="ulr",[13]="dlr",
  [45]="ud",[46]="lr"}
local strolls = {[3]=all,[4]="ud",[5]="lr"}
local spins = {[18]="uldr",[19]="urdl"}
-- The four sides of a round, and what tells that the third one is done: being
-- back in the column or in the row where it began.
local rounds = {
  [21]="newsx",[22]="ewsnx",[23]="snewz",[24]="wsnez",[25]="wesnx",[26]="wesnx",[27]="snwez",[28]="esnwz",
  [29]="wnsez",[30]="nsewz",[31]="ewnsx",[32]="sewnx",[33]="enswz",[34]="nswez",[35]="wensx",[36]="swenx",
  [37]="nwsez",[38]="senwz",[39]="wsenx",[40]="enwsx",[41]="neswz",[42]="swnez",[43]="wnesx",[44]="eswnx",
}
local compass = {n="up",s="down",w="left",e="right"}
-- A walk is eight updates to a tile. Walking on the spot takes one more.
local stride, onSpot = 8, 9
-- How long someone waits before looking elsewhere or walking on.
local rests = {16,32,48,64}
-- Trainers of types 4 to 6 stop after so many steps to look to both sides or
-- all around, eight updates each way.
local glance = 8
local sideways = {up={"left","right"},left={"up","down"}}
sideways.down,sideways.right = sideways.up,sideways.left
local turning = {[5]=spins[18],[6]=spins[19]}
-- Types 7 and 8 turn round once more with every step.
local whirls = {[7]=spins[18],[8]=spins[19]}

-- What people are up to is not part of the map or the save.
local minds = setmetatable({},{__mode="k"})

-- Dice of their own, so that nobody's whims change a wild encounter.
Wander.random=math.random
local function rest() return rests[Wander.random(4)] end
local function pickDir(list)
  local i=Wander.random(#list)
  return names[list:sub(i,i)]
end
local function after(list,dir)
  local i=list:find(dir:sub(1,1),1,true)%#list+1
  return names[list:sub(i,i)]
end

-- Where the player is, or will be after the step being taken.
local function standing(game)
  local p,m=game.player,game.motion
  return m and m.dest or p
end

local function near(a,b) return not a or not b or math.abs(a-b)<16 end
-- MapObject_IsTileOccupied: the player and the partner behind, who both keep
-- the tile they leave until the step ends.
local function taken(game,x,z,y)
  local p,to,f=game.player,standing(game),game.follower
  return p.x==x and p.z==z and near(p.y,y) or to.x==x and to.z==z and near(to.y,y)
    or f and not f.hidden and f.x==x and f.z==z and near(f.y,y)
end

-- In a dead end the original lets someone walk on the spot before the player
-- for good. Here they turn back, so that nobody is ever shut in.
local function cornered(game,o,dir)
  local p=game.player
  if game.motion or p.x~=o.x+delta[dir][1] or p.z~=o.z+delta[dir][2] then return false end
  for way,d in pairs(delta) do
    if way~=opposite[dir] and game.world:canStand(p.map,p.x+d[1],p.z+d[2],p.liftUp,p) then return false end
  end
  return true
end

-- Whether a step is refused, how high it ends, and whether it leads too far
-- from home.
local function blocked(game,o,dir)
  local d,home=delta[dir],o.home
  local x,z=o.x+d[1],o.z+d[2]
  local far=home.rangeX~=-1 and math.abs(x-home.x)>home.rangeX
    or home.rangeZ~=-1 and math.abs(z-home.z)>home.rangeZ
  local barred,floor=game.world:barred(game.player.map,o,dir)
  return far or barred or taken(game,x,z,floor),floor,far
end

local function begin(game,o,m,dir,floor)
  local facing=dir
  if whirls[o.type] then facing=after(whirls[o.type],o.dir) end
  m.foot=o.dir==facing and m.foot and 3-m.foot or 1
  o.dir=facing
  m.step={dir=dir,time=0,length=floor and stride or onSpot,walks=floor~=nil}
  if not floor then return end
  local d=delta[dir]
  o.from={x=o.x,z=o.z}
  o.x,o.z,o.floor=o.x+d[1],o.z+d[2],floor
  local grass=game.scene and game.scene.grass
  if grass then
    grass:step({map=game.player.map,x=o.x,z=o.z},game.time)
    game.scene.ground:step({map=game.player.map,x=o.from.x,z=o.from.z,y=o.floor},{x=o.x,z=o.z,y=o.floor},game.time,stride)
  end
end

-- One update of a step. Returns true when it is done.
local function advance(o,m)
  local s=m.step
  s.time=s.time+1
  if s.time<s.length then return end
  s.done=true
  if s.walks then m.steps=(m.steps or 0)+1 end
  o.from=nil
  return true
end

-- The picture lies between two updates, so it stays one update behind.
local function draw(o,m,part)
  local s=m.step
  if not s then o.walk=nil;return end
  local v=o.walk
  if not v then
    v=setmetatable({target={}},{__index=o})
    o.walk=v
  end
  local time=math.max(0,s.time-1+part)
  local back=s.walks and 1-math.min(1,time/s.length) or 0
  v.x,v.z=o.x-delta[s.dir][1]*back,o.z-delta[s.dir][2]*back
  v.target.x,v.target.z=o.x,o.z
  v.frame=Movement.pose(time%stride,stride,m.foot)
end

-- MapObject_GetDirectionToNearbyPlayer: a trainer who looks around hears
-- someone run past and turns there, as far as their type of movement allows.
local function noise(game,o,list)
  local motion=game.motion
  if o.type~=1 and o.type~=2 or not motion or motion.ticks~=4 or motion.how or game.player.travel then return end
  local to=motion.dest
  local dx,dz=to.x-o.x,to.z-o.z
  if to.map~=game.player.map or math.abs(dx)>o.range or math.abs(dz)>o.range then return end
  local y=game.world:height(to.map,o.x,o.z,o.floor)
  if math.floor((to.y or y)/8)~=math.floor(y/8) then return end
  local across,along=dx<0 and "left" or dx>0 and "right",dz<0 and "up" or dz>0 and "down"
  local first=across or along or "down"
  if list:find(first:sub(1,1),1,true) then return first end
  if along and list:find(along:sub(1,1),1,true) then return along end
end

local function look(game,o,m,list)
  local dir=noise(game,o,list)
  if dir then o.dir=dir;return end
  m.rest=(m.rest or rest())-1
  if m.rest<=0 then
    m.rest=rest()
    o.dir=pickDir(list)
  end
end

-- An update to stop, a rest, then a step any way that is open. Someone who
-- can't go there still turns that way.
local function stroll(game,o,m,list)
  if not m.ready then m.ready=true;return end
  m.rest=(m.rest or rest())-1
  if m.rest>0 then return end
  m.ready,m.rest=nil,nil
  local dir=pickDir(list)
  local no,floor=blocked(game,o,dir)
  if no then o.dir=dir else begin(game,o,m,dir,floor) end
end

local function spin(game,o,m,list)
  local dir=noise(game,o,all)
  if dir then o.dir,m.wait=dir,0 end
  m.wait=(m.wait or 0)+1
  if m.wait<24 then return end
  o.dir=after(list,o.dir)
  m.wait=1
  o.dir=noise(game,o,all) or o.dir
end

-- Away from home until the end of the range, and back. leg is 1 on the way
-- back. Someone in the way makes them walk on the spot.
local function sway(game,o,m)
  local home=o.home
  if o.leg and o.x==home.x and o.z==home.z then o.leg=nil end
  local dir=o.leg and opposite[home.dir] or home.dir
  local no,floor,far=blocked(game,o,dir)
  if far or no and cornered(game,o,dir) then
    o.leg,dir=not o.leg and 1 or nil,opposite[dir]
    no,floor=blocked(game,o,dir)
  end
  begin(game,o,m,dir,not no and floor or nil)
end

local function round(game,o,m,sides)
  local home,leg=o.home,o.leg or 0
  local x,z=o.x==home.x,o.z==home.z
  if leg==2 and (sides:sub(5)=="x" and x or sides:sub(5)=="z" and z) then leg=3 end
  if leg==3 and x and z then leg=0 end
  local dir=compass[sides:sub(leg+1,leg+1)]
  local no,floor,far=blocked(game,o,dir)
  if far or no and cornered(game,o,dir) then
    leg=(leg+1)%4
    dir=compass[sides:sub(leg+1,leg+1)]
    no,floor=blocked(game,o,dir)
  end
  o.leg=leg>0 and leg or nil
  begin(game,o,m,dir,not no and floor or nil)
end

-- Looks around after so many steps. Returns true while it lasts.
local function survey(o,m)
  if o.type<4 or o.type>6 or not m.steps then return end
  if not m.glances then
    if m.steps<o.param1 or m.step and not m.step.done then return end
    m.glances,m.facing,m.wait=0,o.dir,0
  end
  if m.wait==0 then
    if o.type==4 then
      -- The next time it begins with the side it ended on.
      m.side=m.glances>0 and 3-m.side or m.side or 1
      o.dir=sideways[m.facing][m.side]
    else o.dir=after(turning[o.type],o.dir) end
  end
  m.wait=(m.wait+1)%glance
  if m.wait>0 then return true end
  m.glances=m.glances+1
  if m.glances<4 then return true end
  o.dir,m.glances,m.steps=m.facing,nil,nil
end

local function moves(o)
  local kind=o.movement
  return looks[kind] or strolls[kind] or spins[kind] or kind==20 or rounds[kind]
end

local function mind(o)
  local m=minds[o]
  -- A script can give them something else to do.
  if not m or m.kind~=o.movement then
    m={kind=o.movement}
    minds[o]=m
  end
  return m
end

local function update(game,o)
  local m,kind=mind(o),o.movement
  if m.lone then
    if m.step.done then minds[o],o.walk=nil,nil else advance(o,m) end
    return
  end
  if m.step and m.step.done then m.step=nil end
  if survey(o,m) then return end
  if m.step then advance(o,m);return end
  if looks[kind] then look(game,o,m,looks[kind])
  elseif strolls[kind] then stroll(game,o,m,strolls[kind])
  elseif spins[kind] then spin(game,o,m,spins[kind])
  elseif kind==20 then sway(game,o,m)
  else round(game,o,m,rounds[kind]) end
  if m.step then advance(o,m) end
end

-- Puts someone in the middle of a step on the tile they were going to.
function Wander.settle(o)
  if not o.walk then return end
  o.from,o.walk=nil,nil
  minds[o]=nil
end

function Wander.moving(o) return minds[o]~=nil and minds[o].step~=nil and not minds[o].step.done end

function Wander.step(game,o,dir)
  Wander.settle(o)
  minds[o]=nil
  local _,floor=game.world:barred(game.player.map,o,dir)
  local m=mind(o)
  begin(game,o,m,dir,floor or o.floor)
  m.lone=true
end

function Wander.free(game,o,dir)
  local d=delta[dir]
  local barred,floor=game.world:barred(game.player.map,o,dir)
  return not barred and not taken(game,o.x+d[1],o.z+d[2],floor)
end

function Wander.update(game,dt)
  local p,world,events=game.player,game.world,game.events
  local people={}
  for _,o in ipairs(world:objects(p.map)) do
    -- The boarders of the Day Care only look around and have no home.
    if moves(o) and (o.home or looks[o.movement]) or minds[o] and minds[o].lone then people[#people+1]=o end
  end
  if not people[1] then return end
  local time=(world.wander or 0)+dt*Movement.rate
  while time+1e-6>=1 do
    -- A trainer who sees the player coming stops everybody, and speaks up when
    -- the step ends.
    if game.motion and events:spotted(standing(game)) then return end
    time=math.max(0,time-1)
    for _,o in ipairs(people) do update(game,o) end
    if not game.motion and events:sight() then break end
  end
  world.wander=time
  for _,o in ipairs(people) do if minds[o] or moves(o) then draw(o,mind(o),time) end end
end

-- ScrCmd_LockAll: whoever a scene begins with ends their step before it goes
-- on, and so does the other trainer of a pair.
function Wander.hold(game,...)
  local held={}
  local function add(o) if o and o.walk then held[#held+1]=o end end
  for i=1,select("#",...) do
    local o=select(i,...)
    add(o)
    for _,other in ipairs(o and o.trainer and game.world:objects(game.player.map) or {}) do
      if other~=o and other.trainer==o.trainer then add(other) end
    end
  end
  game.world.held=held[1] and held or nil
end

function Wander.holding(game,dt)
  local world=game.world
  if not world.held then return false end
  local time=(world.wander or 0)+dt*Movement.rate
  while time+1e-6>=1 do
    time=math.max(0,time-1)
    for i=#world.held,1,-1 do
      local o=world.held[i]
      local s=o.walk and mind(o).step
      if not s or s.done then
        Wander.settle(o)
        table.remove(world.held,i)
      else advance(o,mind(o)) end
    end
  end
  world.wander=time
  for _,o in ipairs(world.held) do draw(o,mind(o),time) end
  if world.held[1] then return true end
  world.held=nil
  return false
end

return Wander
