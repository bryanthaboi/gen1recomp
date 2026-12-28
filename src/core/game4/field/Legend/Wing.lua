-- The Rainbow Wing or the Silver Wing glitters above the player while a monk
-- looks at it. Reference: Task_ShowLegendaryWing. The Scene moves it on and
-- draws it (world.legend).
local Movement = require("src.core.game4.field.Movement")
local Wing = {}
Wing.__index = Wing

-- sLegendaryWingModels and its three lists of clips: it comes, glitters for
-- as long as the monk talks, and goes. All of them have 30 pictures.
local kinds = {
  [0]={model=55, {57,56,58}, {59,60,61}, {62,63,64}},
  {model=65, {67,66,68}, {69,70,71}, {72,73,74}},
}
local pictures, sound = 30, 2319
Wing.pictures = pictures

function Wing.show(game, kind)
  local p = game.player
  local self = setmetatable({kind=assert(kinds[kind],"Unknown wing"), part=1, n=0, time=0, tick=0, x=p.x*16+8,
    y=game.world:height(p.map,p.x,p.z,p.y), z=p.z*16+8}, Wing)
  game.world.legend = self
  game:effect(sound)
  return self
end

-- It glitters now, until it may leave.
function Wing:glitter()
  self.part, self.n = 2, 0
end

-- Finishes the clip it is in and goes. Returns the ticks both take.
function Wing:leave()
  self.leaving = true
  return (pictures-self.n)+pictures
end

function Wing:update(dt)
  self.time = self.time+dt*Movement.rate
  while self.tick < math.floor(self.time+1e-6) do
    self.tick, self.n = self.tick+1, self.n+1
    if self.part == 2 and self.n >= pictures then
      self.n = 0
      if self.leaving then self.part = 3 end
    end
  end
end

function Wing:models()
  return {{model=self.kind.model, clips=self.kind[self.part], tick=math.min(self.n,pictures-1),
    x=self.x, y=self.y, z=self.z}}
end

return Wing
