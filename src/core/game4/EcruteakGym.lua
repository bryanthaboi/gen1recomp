-- Ecruteak Gym: a black room in which every trainer on the way to Morty
-- carries a light. Beating them puts it out until the player comes back in.
-- The rules follow pokeheartgold's field/gymmick/ecruteak.c.
local Movement = require("src.core.game4.field.Movement")
-- The light is a map prop. A trainer with one uses sprite 219, one without
-- it sprite 250.
local Gym = {map = 80, model = 128, lit = 219, out = 250}

-- InitEcruteakGym runs on every visit. The four trainers are objects 2-5.
function Gym.reset(p)
  p.ecruteakGym = {out={false,false,false,false}}
  return p.ecruteakGym
end

-- The saved state, or a fresh one if a save holds anything unusable.
function Gym.state(p)
  local s = p.ecruteakGym
  if type(s) ~= "table" or type(s.out) ~= "table" then return Gym.reset(p) end
  for i = 1, 4 do
    if type(s.out[i]) ~= "boolean" then return Gym.reset(p) end
  end
  return s
end

function Gym.isOut(p, id)
  return id >= 2 and id <= 5 and Gym.state(p).out[id-1]
end

-- The size of the light at a trainer, or nil once it is out.
function Gym.light(world, id)
  if id < 2 or id > 5 or Gym.isOut(world.player or {}, id) then return end
  local snuff = world.snuff
  return snuff and snuff.id == id and 1 / snuff.size or 1
end

local Snuff = {}
Snuff.__index = Snuff

-- Half a second after the talk the light goes out in four quick steps.
function Gym.snuff(game, id)
  assert(id >= 2 and id <= 5, "Invalid gym light")
  local self = setmetatable({game=game, state=Gym.state(game.player), id=id, time=0, size=1}, Snuff)
  game.world.snuff = self
  return self
end

function Snuff:update(dt)
  local before = math.floor(self.time)
  self.time = self.time + dt * Movement.rate
  local tick = math.floor(self.time)
  if before < 31 and tick >= 31 then self.game:effect(2308) end
  self.size = math.max(1, math.min(4, tick - 30))
  if tick < 35 then return false end
  self.state.out[self.id-1] = true
  self.game.world.snuff = nil
  return true
end

return Gym
