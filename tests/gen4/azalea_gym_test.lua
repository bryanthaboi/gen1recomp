-- luajit tests/gen4/azalea_gym_test.lua
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/azalea_gym_test.lua
local Gym = require("src.core.game4.AzaleaGym")

-- Every position the player can get to from start, with every place the
-- carriers and levers can be in, using the real rides. Each state keeps the
-- keys that first led to it. from lists the states that lead to a state.
local steps = {{"up",0,-1},{"down",0,1},{"left",-1,0},{"right",1,0}}
local levers = {["4/7"]=0,["11/8"]=0,["11/18"]=0,["2/18"]=1}
local function explore(cart, w, start)
  local data = cart:azaleaRoutes()
  local plates = {} -- the tile that starts each ride, on the side away from the web
  for s = 0, 11 do
    local at = data.stations[s]
    plates[at.x.."/"..(at.z+((s>=3 and s<=5 or s>=9) and 0 or 1))] = s
  end
  local function key(s) return table.concat({s.x,s.z,s.sw,unpack(s.sp)},"/") end
  local function clone(s) return {x=s.x,z=s.z,sw=s.sw,sp={unpack(s.sp)}} end
  local states = {start}
  local index, from, rides = {[key(start)]=1}, {}, 0
  local i = 1
  while states[i] do
    local s = states[i]
    local function reach(n,...)
      local k = key(n)
      if not index[k] then
        states[#states+1]=n; index[k]=#states
        n.prev, n.keys = s, {...}
      end
      local to = index[k]
      from[to] = from[to] or {}
      table.insert(from[to],i)
    end
    for _, d in ipairs(steps) do
      local n = clone(s)
      n.x, n.z = s.x+d[2], s.z+d[3]
      local lever = levers[n.x.."/"..n.z]
      if lever then
        local q = {azaleaGym={spiders=n.sp,switches=n.sw}}
        Gym.flip(q,lever)
        reach({x=s.x,z=s.z,sw=q.azaleaGym.switches,sp=n.sp},d[1],"z")
      end
      if w:canStand(180,n.x,n.z) then
        local stop = plates[n.x.."/"..n.z]
        if stop then
          local q = {x=n.x,z=n.z,azaleaGym={spiders=n.sp,switches=n.sw}}
          local partner = {x=s.x,z=s.z}
          local r = Gym.ride({player=q,follower=partner,cart=cart,world={},effect=function() end,
            audio={stopEffect=function() end}},stop)
          if r then
            rides = rides+1
            repeat until r:update(1/30)
            assert(w:canStand(180,q.x,q.z),"a ride ends on a wall")
            assert(math.abs(partner.x-q.x)+math.abs(partner.z-q.z)==1,"a ride loses the partner")
            n.x, n.z = q.x, q.z
          end
        end
        reach(n,d[1])
      end
    end
    i = i+1
  end
  return states, from, rides
end
-- The route driver plans its way across the webs with this.
if ... == "tests.gen4.azalea_gym_test" then return explore end
local T = require("tests.harness").suite("HeartGold Azalea Gym")

-- Saved state.
local p = {}
T.check(table.concat(Gym.state(p).spiders,",")=="0,1,2,7" and p.azaleaGym.switches==0,"the carriers' first places")
p.azaleaGym = {spiders={4,1,2,7},switches=3}
T.check(Gym.state(p)==p.azaleaGym and p.azaleaGym.spiders[1]==4,"a valid state is kept")
for label, bad in pairs({text="x", empty={}, list={spiders=3,switches=0},
    short={spiders={0,1,2},switches=0}, shared={spiders={1,1,2,7},switches=0},
    outside={spiders={0,1,2,12},switches=0}, part={spiders={0,1,2.5,7},switches=0},
    switches={spiders={0,1,2,7},switches=4}, negative={spiders={0,1,2,7},switches=-1}}) do
  p.azaleaGym = bad
  local s = Gym.state(p)
  T.check(table.concat(s.spiders,",")=="0,1,2,7" and s.switches==0,"damaged state starts over: "..label)
end
Gym.reset(p)
T.eq(Gym.flip(p,1),1561,"lever sound")
T.eq(p.azaleaGym.switches,2,"the second lever is the high bit")
Gym.flip(p,0)
T.eq(p.azaleaGym.switches,3,"the first lever is the low bit")
Gym.flip(p,1)
T.eq(p.azaleaGym.switches,1,"levers move both ways")
T.check(Gym.clip(p,116)==2 and Gym.clip(p,117)==2 and Gym.clip(p,115)==1 and Gym.clip(p,122)==1
  and Gym.clip(p,118)==nil,"webs and plates follow their lever")
T.raises(function() Gym.flip(p,2) end,"Invalid gym switch","only two levers")

-- One ride over an invented web of 3 tiles up, 4 left and 3 up.
local web = {to=5, {x=8,z=20},{x=8,z=17},{x=4,z=17},{x=4,z=14}}
local back = {to=1, unpack(web)}
local routes = {stations={[1]={x=8,z=20},[5]={x=4,z=14}}, rides={[1]={[0]=web},[5]={[0]=back}}}
local log = {}
local function start(stop, x, z, dir)
  local game = {player=p, follower={x=x,z=z+(dir=="up" and 1 or -1)}, world={},
    cart={azaleaRoutes=function() return routes end},
    effect=function(_,id) log[#log+1]=id end,
    audio={stopEffect=function(_,id) log[#log+1]=-id end}}
  p.x, p.z, p.dir = x, z, dir
  return Gym.ride(game,stop), game
end
Gym.reset(p)
T.eq(start(5,4,13,"down"),nil,"no carrier waits at an empty stop")
local ride, game = start(1,8,21,"up")
T.check(game.world.ride==ride and not ride:moving(),"the player steps on first")
local ticks, last, moved = 0, nil, true
local function follow()
  local f = game.follower
  if math.abs(f.x-p.x)+math.abs(f.z-p.z)~=1 or f.facing~=p.dir then moved=false end
  if last and math.abs(p.x-last[1])+math.abs(p.z-last[2])>1/8+1e-9 then moved=false end
  last = {p.x,p.z}
end
repeat
  ticks = ticks+1
  local done = ride:update(1/30)
  if not done then follow() end
  if ticks==14 then T.check(ride:moving() and log[1]==2171,"sets off after 14 updates") end
  if ticks==93 then T.eq(p.azaleaGym.spiders[2],1,"the save changes only on arrival") end
  if ticks==94 then T.check(p.azaleaGym.spiders[2]==5 and log[2]==-2171,"ten tiles take 80 updates") end
until done or ticks > 500
T.eq(ticks,119,"then the bump, a pause and the step off")
T.check(moved,"the player and partner keep a tile apart and never jump")
T.check(p.x==4 and p.z==13 and game.follower.x==4 and game.follower.z==14,"ends in front of the stop")
T.eq(game.world.ride,nil,"the carrier is released")
T.eq(p.frame,nil,"the walking pose ends")
ride, game = start(5,4,13,"down")
while not ride:update(1/60) do end
T.check(p.x==8 and p.z==22 and game.follower.z==21 and p.azaleaGym.spiders[2]==1,"the same web runs back")
ride, game = start(1,8,21,"up")
T.check(ride:update(60) and p.x==4 and p.z==13,"a long frame finishes the ride once")
game.follower = nil
ride = start(5,4,13,"down")
ride.game.follower = nil
T.check(ride:update(60),"a player without a partner can ride")

local rom = os.getenv("HEARTGOLD_ROM")
if rom and rom ~= "" then
  local f = assert(io.open(rom,"rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local World = require("src.core.game4.World")
  local w = World.new(cart)
  w:setPlayer({flags={},fieldVersion=2})
  local states, from, rides = explore(cart,w,{x=9,z=37,sw=0,sp={0,1,2,7}})
  T.check(#states==490 and rides>0,"every reachable state was tried ("..#states..")")
  local function canReach(x,z)
    local seen, stack, count = {}, {}, 0
    for n, s in ipairs(states) do if s.x==x and s.z==z then seen[n]=true; stack[#stack+1]=n end end
    while #stack > 0 do
      count = count+1
      for _, n in ipairs(from[table.remove(stack)] or {}) do
        if not seen[n] then seen[n]=true; stack[#stack+1]=n end
      end
    end
    return count
  end
  T.eq(canReach(9,37),#states,"the exit is always reachable")
  T.eq(canReach(9,6),#states,"Bugsy is always reachable")
  -- Continue at any of them must keep the carriers where they were.
  local kept = true
  for _, s in ipairs(states) do
    local q = {azaleaGym={spiders={unpack(s.sp)},switches=s.sw}}
    local state = Gym.state(q)
    if state~=q.azaleaGym or table.concat(state.spiders,"/")~=table.concat(s.sp,"/") then kept=false end
    if #Gym.stops(cart,q)~=4 then kept=false end
  end
  T.check(kept,"every state is a valid save")
end
T.finish()
