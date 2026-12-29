-- The light of Olivine Lighthouse: 459. Ampharos lights up again: rays turn
-- around the lens faster and faster until everything is white, and the room is
-- brighter afterwards. Reference: pokeheartgold's script_field_effects.c.
local Movement = require("src.core.game4.field.Movement")
local Stage = require("src.core.game4.field.Stage")
local Light = {}
Light.__index = Light

local ray, blaze = 2187, 2188
-- The ticks of each ray of sound. From 60 on each is a semitone higher.
local rays = {[0]=0,[30]=0,[50]=0,[60]=1,[70]=2,[80]=3}
-- The fade begins, is white, brings the picture back and is over.
local fade, white, back, over = 90, 90+48, 90+48+61, 90+48+61+18

function Light:advance()
  local game, n = self.game, self.tick
  if rays[n] then
    game:effect(ray,2^(rays[n]/12))
    if n==50 then game:effect(blaze) end
  end
  if n==fade then game.shade = {time=0,length=48/Movement.rate,out=true,white=true}
  elseif n==back then
    Stage.light(game,true)
    game.shade = {time=0,length=18/Movement.rate,white=true}
  end
  -- world.beam is the tick of the rays that the Scene draws.
  game.world.beam = n<white and n+1 or nil
end

function Light:update(dt)
  self.time = self.time+dt*Movement.rate
  -- The first update only loads the model.
  while self.tick < math.min(over,math.floor(self.time+1e-6)-1) do
    self.tick = self.tick+1
    self:advance()
  end
  return self.tick >= over
end

return {ops={
  [459]={"LighthouseLightUp","",run=function(s)
    s:flush()
    coroutine.yield("task",setmetatable({game=s.game,time=0,tick=-1},Light))
  end},
}}
