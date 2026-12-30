-- Azalea Gym: four Spinarak carriers run along webs between twelve stops,
-- and two switches choose the web they take. The stops and webs come from
-- the player's own ROM through cart:azaleaRoutes(). The rules below follow
-- pokeheartgold's field/gymmick/azalea.c.
local Movement = require("src.core.game4.field.Movement")
local Gym = {map = 180, model = 118}

-- Webs and switch plates, each with the switch that sets its clip.
local bits = {[115]=2, [116]=1, [117]=1, [122]=2}

-- InitAzaleaGym runs on every visit, so leaving always restores the start.
function Gym.reset(p)
  p.azaleaGym = {spiders={0,1,2,7}, switches=0}
  return p.azaleaGym
end

-- The saved state, or a fresh one if a save holds anything unusable.
function Gym.state(p)
  local s = p.azaleaGym
  if type(s) ~= "table" or type(s.spiders) ~= "table"
      or type(s.switches) ~= "number" or s.switches % 1 ~= 0
      or s.switches < 0 or s.switches > 3 then return Gym.reset(p) end
  local used = {}
  for i = 1, 4 do
    local stop = s.spiders[i]
    if type(stop) ~= "number" or stop % 1 ~= 0 or stop < 0 or stop > 11 or used[stop] then
      return Gym.reset(p)
    end
    used[stop] = true
  end
  return s
end

-- Switch 0 moves the lower web and switch 1 the upper one. Returns the
-- sound of the lever.
function Gym.flip(p, switch)
  assert(switch == 0 or switch == 1, "Invalid gym switch")
  local s = Gym.state(p)
  local bit = switch + 1
  s.switches = s.switches + (math.floor(s.switches / bit) % 2 == 1 and -bit or bit)
  return 1561
end

-- Which of a prop's two clips to show, or nil for any other prop.
function Gym.clip(p, prop)
  local bit = bits[prop]
  if bit then return math.floor(Gym.state(p).switches / bit) % 2 + 1 end
end

-- Where the four carriers wait, in tiles.
function Gym.stops(cart, p)
  local list, stations = {}, cart:azaleaRoutes().stations
  for i, stop in ipairs(Gym.state(p).spiders) do list[i] = stations[stop] end
  return list
end

local Ride = {}
Ride.__index = Ride

-- Field updates for each part of the ride. The carrier covers two units
-- per update, the same as walking.
local step, settle, shake, pause = 8, 6, 8, 9

function Gym.ride(game, stop)
  local p = game.player
  local s = Gym.state(p)
  local index
  for i = 1, 4 do
    if s.spiders[i] == stop then index = i end
  end
  if not index then return end
  local data = game.cart:azaleaRoutes()
  local at, web = data.stations[stop], data.rides[stop] and data.rides[stop][s.switches]
  if not at or not web then return end
  -- Both ends share one list, so half the rides run it from the far end.
  local first, last, by = 1, #web, 1
  if web[1].x ~= at.x or web[1].z ~= at.z then first, last, by = #web, 1, -1 end
  local start, finish = web[first], web[last]
  local target = data.stations[web.to]
  assert(start.x == at.x and start.z == at.z and target
    and finish.x == target.x and finish.z == target.z, "Invalid gym web")
  -- The carrier is two tiles long. Riding up, the player stands in front
  -- and the partner behind. Riding down it is the other way round.
  local up = finish.z < start.z
  local self = setmetatable({game=game, state=s, index=index, to=web.to, legs={}, time=0,
    x=start.x, z=start.z, finish=finish, dir=up and "up" or "down", front=up and 0 or 1,
    sway=up and -1 or 1}, Ride)
  local t = step + settle
  for i = first, last - by, by do
    local a, b = web[i], web[i+by]
    local ticks = math.ceil(8 * math.sqrt((b.x-a.x)^2 + (b.z-a.z)^2) - 1e-9)
    self.legs[#self.legs+1] = {a=a, b=b, from=t, ticks=ticks}
    t = t + ticks
  end
  self.arrive = t
  self.leave = t + shake + pause
  self.length = self.leave + step
  game.world.ride = self
  self:place()
  return self
end

-- One step onto or off the carrier, a tile along the riding direction.
function Ride:place()
  local p, f, t = self.game.player, self.game.follower, self.time
  local step1 = math.min(1, t / step) - 1
  local step2 = math.max(0, math.min(1, (t - self.leave) / step))
  local walk = (step1 + step2) * (self.dir == "up" and -1 or 1)
  local tick = t < step and t or t >= self.leave and t - self.leave
  local frame = tick and Movement.pose(tick, step, 1) or nil
  p.x, p.z, p.dir, p.frame = self.x, self.z + self.front + walk, self.dir, frame
  if f then
    f.x, f.z, f.facing, f.frame = self.x, self.z + 1 - self.front + walk, self.dir, frame
  end
end

function Ride:moving()
  return self.time >= step + settle and self.time < self.arrive
end

function Ride:update(dt)
  local game, before = self.game, self.time
  self.time = math.min(self.length, before + dt * Movement.rate)
  local t = self.time
  if before < step + settle and t >= step + settle then game:effect(2171) end
  if before < self.arrive and t >= self.arrive then
    game.audio:stopEffect(2171)
    self.state.spiders[self.index] = self.to
  end
  for _, leg in ipairs(self.legs) do
    if t >= leg.from then
      local f = math.min(1, (t - leg.from) / leg.ticks)
      self.x, self.z = leg.a.x + (leg.b.x - leg.a.x) * f, leg.a.z + (leg.b.z - leg.a.z) * f
    end
  end
  -- The stop knocks the camera back and forth by one unit.
  local bump = t - self.arrive
  self.shake = bump >= 0 and bump < shake and (bump % 4 < 2 and self.sway or 0) or 0
  self:place()
  if t < self.length then return false end
  local p, f = game.player, game.follower
  p.x, p.z, p.frame = self.finish.x, self.finish.z + self.front + (self.dir == "up" and -1 or 1), nil
  if f then
    f.x, f.z = p.x, p.z + (self.dir == "up" and 1 or -1)
    f.facing, f.frame = nil, nil
  end
  game.world.ride = nil
  return true
end

return Gym
