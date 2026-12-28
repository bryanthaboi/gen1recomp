-- Viridian Gym: arrows in the floor whirl the player on until a stop tile or
-- an obstacle ends the way. The rules follow pokeheartgold's spin_slide.c and
-- gymmick/viridian.c. Time is counted in field updates from the one in which
-- the player comes to rest on the first arrow.
local Movement = require("src.core.game4.field.Movement")
local Gym = {map=496, stop=77}

local sound = 1623
-- Under each arrow lies a light: a model and its clip.
Gym.arrows = {
  [64]={dir="right",model=6,clip=2}, [65]={dir="left",model=4,clip=0},
  [66]={dir="up",model=7,clip=3}, [67]={dir="down",model=5,clip=1},
}
local archive, shown = "a/2/5/5", 15
-- Updates for a tile. The last of them looks at the tile and what lies ahead.
local stride = 8
local turned = {up="left",left="down",down="right",right="up"}

function Gym.arrow(world, map, x, z)
  local tile = world:tile(map, x, z)
  return tile and tile < 0x8000 and Gym.arrows[tile % 256] or nil
end

-- What a slide does on arriving at a tile: the way it goes on, or nil and the
-- way the player then looks. at has the map, the place and the floor.
function Gym.next(world, p, at, dir)
  local tile = (world:tile(at.map, at.x, at.z) or 0) % 256
  local arrow = Gym.arrows[tile]
  dir = arrow and arrow.dir or dir
  if tile == Gym.stop then return nil, dir end
  local dest = world:step(at.map, at.x, at.z, dir, p.starter, p.liftUp, {y=at.y, travel=p.travel})
  if not dest or dest.warp or dest.jump or dest.map ~= at.map then return nil, dir end
  return dir, dest
end

-- The lights --------------------------------------------------------------
-- One flares up where the player is and burns out by itself, even after the
-- slide. Two can burn at a time, so each has a slot with pictures of its own.
local function flare(game, arrow, x, y, z, late)
  local world = game.world
  local list = world.panels
  if not list then list = {next=1}; world.panels = list end
  list[list.next] = {x=x*16+8, y=y, z=z*16+8, map=game.player.map, born=game.time - late,
    archive=archive, model=arrow.model, clips={arrow.clip}, tag=list.next}
  list.next = list.next % 3 + 1
end

-- The lights that burn now, each with the frame it shows.
function Gym.lights(world, map, time)
  local list, on = world.panels, {}
  if not list then return on end
  for i = 1, 3 do
    local light = list[i]
    if light then
      light.tick = math.floor((time - light.born) * Movement.rate + 1e-6) + 1
      if light.tick > shown or light.map ~= map then list[i] = nil
      elseif light.tick > 0 then on[#on+1] = light end
    end
  end
  return on
end

-- Op 331, on entering the map.
function Gym.reset(world) world.panels, world.heading = nil, nil end

-- The slide ---------------------------------------------------------------
local Slide = {}
Slide.__index = Slide

-- Only the player is held up. No trainer speaks up before the slide is over.
local blind = {sight=function() end, spotted=function() end}

function Gym.slide(game)
  local p = game.player
  local arrow = Gym.arrow(game.world, p.map, p.x, p.z)
  local self = setmetatable({game=game, time=0, tick=0, dir=arrow.dir,
    x=p.x, z=p.z, y=p.y, others=setmetatable({events=blind}, {__index=game})}, Slide)
  game:effect(sound)
  flare(game, arrow, p.x, self:height(p.x, p.z), p.z, 0)
  return self
end

function Slide:height(x, z) return self.game.world:height(self.game.player.map, x, z, self.y) end

-- What happens in one update. n counts from the first of a tile.
function Slide:turn(n)
  local game, p = self.game, self.game.player
  if n == 0 then
    -- The first arrow doesn't look whether its way is free. None is blocked.
    local dest = self.dest or select(2, Gym.next(game.world, p, {map=p.map, x=self.x, z=self.z, y=self.y}, self.dir))
    if type(dest) ~= "table" then self.length = self.tick; return end
    self.dest, p.dir = dest, self.dir
    game.world.heading = dest
  elseif n == stride - 1 then
    local dest = self.dest
    local arrow = Gym.arrow(game.world, dest.map, dest.x, dest.z)
    -- The player is seen a moment behind, and the light flares up there.
    if arrow then
      local part = n / stride
      flare(game, arrow, self.x + (dest.x - self.x)*part, self:height(dest.x, dest.z),
        self.z + (dest.z - self.z)*part, (self.time - self.tick) / Movement.rate)
    end
    local dir, more = Gym.next(game.world, p, dest, self.dir)
    if dir then self.dir, self.ahead = dir, more
    else
      p.dir, self.length = more, self.tick + 1
      if game.audio then game.audio:stopEffect(sound) end
    end
  elseif n % 2 == 0 then p.dir = turned[p.dir] end
end

-- A tile is behind once the next one begins.
function Slide:land()
  local p, dest = self.game.player, self.dest
  self.x, self.z, self.y = dest.x, dest.z, dest.y
  p.x, p.z, p.y, p.liftUp = dest.x, dest.z, dest.y, dest.liftUp
  self.dest, self.ahead = self.ahead, nil
end

function Slide:update(dt)
  local game, p = self.game, self.game.player
  self.time = self.time + dt * Movement.rate
  while not self.length and self.time + 1e-6 >= self.tick + 1 do
    self.tick = self.tick + 1
    local n = (self.tick - 1) % stride
    if n == 0 and self.tick > 1 then self:land() end
    self:turn(n)
  end
  require("src.core.game4.field.Wander").update(self.others, dt)
  if self.length and self.time + 1e-6 >= self.length then
    if self.dest then self:land() end
    game.world.heading = nil
    return true
  end
  -- Drawn in between. The step began with the first update of this tile.
  local dest = self.dest
  if dest then
    local part = math.min(1, (self.time - 1 - math.floor((self.tick - 1) / stride) * stride) / stride)
    p.x, p.z = self.x + (dest.x - self.x)*part, self.z + (dest.z - self.z)*part
  end
  return false
end

return Gym
