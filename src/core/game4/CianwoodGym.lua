-- Cianwood Gym: Chuck trains under a waterfall and only talks once the winch
-- above it has shut the water off. Like the script, the picture goes by map
-- variable 0x4000, which every visit clears and Continue keeps.
-- The rules follow pokeheartgold's field/gymmick/cianwood.c.
local Movement = require("src.core.game4.field.Movement")
-- The falls take the clips of a prop that stands nowhere, the winch its own.
local Gym = {map = 139, winch = 0x4000, falls = 173, dry = 174, wheel = 175}

function Gym.reset(p) p.vars[tostring(Gym.winch)] = 0 end
function Gym.isShut(p) return p.map == Gym.map and p.vars[tostring(Gym.winch)] == 1 end

-- Field updates: the camera takes 24 there and 24 back, and the clips have
-- 120 pictures. The task spends an update or two between its parts.
local pan, start, last, back, length = 24, 25, 119, 145, 170
-- From the player towards the falls, in model units.
local east, south = 50, 58

local Turn = {}
Turn.__index = Turn

-- Nothing happens if the water is already off.
function Gym.turn(game)
  local world, p = game.world, game.player
  if Gym.isShut(p) then return end
  -- Its sound stops at once, but the music stays as quiet as beside the falls.
  local audio = game.audio
  if audio and audio.ambient then audio:ambient(false) end
  local self = setmetatable({world=world, x=p.x, z=p.z, y=p.y or world:height(p.map, p.x, p.z), time=0}, Turn)
  world.winch = self
  self:update(0)
  return self
end

function Turn:update(dt)
  self.time = self.time + dt * Movement.rate
  local t = math.floor(self.time + 1e-6)
  if t >= length then
    self.world.winch, self.world.focus = nil, nil
    return true
  end
  self.tick = t >= start and math.min(last, t - start) or nil
  local away = t < back and math.min(1, t / pan) or math.max(0, 1 - (t - back) / pan)
  self.world.focus = {x=self.x + east*away/16, z=self.z + south*away/16, y=self.y, dir="down"}
  return false
end

-- The prop whose clips the falls or the winch show, and which picture of
-- them. Nothing for any other prop, or as long as the water runs.
function Gym.clip(world, prop)
  local source = prop == Gym.falls and Gym.dry or prop == Gym.wheel and prop
  if not source then return end
  local turn = world.winch
  if turn then return turn.tick and source, turn.tick end
  if Gym.isShut(world.player or {}) then return source, last end
end

return Gym
