-- Celebi takes the player through time: it circles in a light of its own while
-- the picture of the field turns around once and leaves a trail. This is what
-- world.legend is meanwhile.
-- Reference: pokeheartgold's event_cutscene_celebi.c and field_motion_blur.c.
local Maps = require("src.core.game4.Maps")
local ScreenCanvas = require("src.core.ds.ScreenCanvas")
local Movement = require("src.core.game4.field.Movement")
local TimeTravel = {}
TimeTravel.__index = TimeTravel

local celebi = {model=75, clips={76,78,77}, pictures=727}
-- In ticks from the start. A fade needs one more than it has steps.
local flash = 4
local fade = flash+1
local shown = 2*fade
local swirl, turn = shown+30, 180
TimeTravel.white, TimeTravel.whiter = swirl+80, 30 -- both screens fade, and for how long
TimeTravel.length = swirl+2+turn
-- Of 16 parts of a new picture this many are the field, and the rest is what
-- was seen before.
local fresh = 3

function TimeTravel.start(game)
  local p, world = game.player, game.world
  local at = game.follower or p
  world.legend = setmetatable({game=game, time=0, n=0, x=at.x*16+8,
    y=world:height(p.map,at.x,at.z,at.y), z=at.z*16+8}, TimeTravel)
  return world.legend
end

function TimeTravel:stop()
  if self.trail then
    self.trail:release()
    self.trail = nil
  end
  if self.game.world.legend == self then self.game.world.legend = nil end
end

-- The camera's upper side goes once around the way it looks at the field, to
-- the right first. Seen from above at a slant that isn't an even turn.
local function tilt(self)
  local n = self.n-swirl-2
  if n <= 0 or n >= turn then return end
  local camera = Maps.cameras[self.game.world:camera(self.game.player.map)]
  local angle = n/turn*2*math.pi
  return math.atan2(math.sin(angle), math.cos(angle)*math.cos((65536-camera.angle)*math.pi/32768))
end

function TimeTravel:update(dt)
  self.time = self.time+dt*Movement.rate
  self.n = math.floor(self.time+1e-6)
  local follower = self.game.follower
  -- The model takes the place of the partner, which stays away until the
  -- player walks.
  if self.n >= fade and follower then follower.hidden = true end
  self.roll = tilt(self)
end

function TimeTravel:models()
  if self.n < fade then return {} end
  return {{model=celebi.model, clips=celebi.clips, x=self.x, y=self.y, z=self.z,
    tick=math.max(0,math.min(celebi.pictures-1,self.n-shown))}}
end

local function blur(self)
  local g, game = love.graphics, self.game
  local trail = ScreenCanvas.ensure(self.trail,game.modelDpi)
  local first = trail ~= self.trail
  self.trail = trail
  g.push("all")
  g.origin()
  g.setScissor()
  g.setShader()
  g.setDepthMode()
  if first or self.seen ~= self.n then
    self.seen = self.n
    g.setCanvas(self.trail)
    g.setColor(1,1,1,first and 1 or fresh/16)
    g.setBlendMode("alpha")
    g.draw(game.canvas)
  end
  g.pop() -- which goes back to the canvas of the field
  g.push("all")
  g.origin()
  g.setBlendMode("replace","premultiplied")
  g.setColor(1,1,1)
  g.draw(self.trail)
  g.pop()
end

function TimeTravel:overlay()
  if self.n > swirl then blur(self) end
  local light = self.n < fade and math.min(1,self.n/flash) or self.n < shown and 1-math.min(1,(self.n-fade)/flash) or 0
  if light <= 0 then return end
  local g = love.graphics
  g.setColor(1,1,1,light)
  g.rectangle("fill",0,0,256,192)
end

return TimeTravel
