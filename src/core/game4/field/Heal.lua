-- The healing machine on a Pokémon Center counter. Poké Balls appear on it
-- one at a time, then they flash together with the monitor on the wall while
-- the recovery music plays. Reference: pokeheartgold's map_prop_anims.c.
local Movement = require("src.core.game4.field.Movement")
local Heal = {machine=36, monitor=37, ball=107}
Heal.__index = Heal

-- gHealingMachineBallOffsets, from the machine in model units.
Heal.offsets = {{-4.5,12,-4.5}, {4.5,12,-4.5}, {-4.5,12,0}, {4.5,12,0}, {-4.5,12,4.5}, {4.5,12,4.5}}
-- PokecenterAnimRun places a ball, counts to 12 and moves on: 14 updates.
local gap = 14
-- The longer of the two clips, a/1/0/6 members 7 (balls) and 8 (monitor).
local length = 73

function Heal.new(game, count)
  local self = setmetatable({game=game, count=math.max(1,math.min(6,count)), balls=0, time=0, tick=-1}, Heal)
  game.world.heal = self
  self:advance()
  return self
end

function Heal:advance()
  self.tick = self.tick + 1
  local at = self.tick - gap*self.count
  if at < 0 and self.tick % gap == 0 then
    self.balls = self.balls + 1
    self.game:effect(1533)
  elseif at == 0 then
    self.flash = 0
    local audio = self.game.audio
    if audio and audio.fanfare then audio:fanfare(1183) else self.game:effect(1183) end
  elseif at > 0 then self.flash = at end
end

function Heal:update(dt)
  self.time = self.time + dt * Movement.rate
  while self.tick < math.floor(self.time + 1e-6) do self:advance() end
  local audio = self.game.audio
  if (self.flash or 0) < length or audio and audio.fanfarePlaying and audio:fanfarePlaying() then return false end
  self.game.world.heal = nil
  return true
end

-- The tick to show of a clip that plays once and then holds its last picture.
function Heal:frame(frames)
  return math.min(self.flash or 0, frames-1)
end

return Heal
