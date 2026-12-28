-- What stands around the Kimono Girls while they dance: the Clear Bell, the
-- camera and the leaves. The Scene moves it on and draws it (world.legend).
-- The script only waits for as long as each part still takes.
local Maps = require("src.core.game4.Maps")
local Movement = require("src.core.game4.field.Movement")
local Bell = require("src.core.game4.field.Legend.Bell")
local Camera = require("src.core.game4.field.Legend.Camera")
local Leaves = require("src.core.game4.field.Legend.Leaves")
local Dance = {}
Dance.__index = Dance

function Dance.begin(game)
  local p, world = game.player, game.world
  Dance.stop(game)
  world.legend = setmetatable({game=game, time=0, n=0, camera=Camera.new(Maps.cameras[world:camera(p.map)]),
    bell=Bell.new(p.x*16+8, world:height(p.map,p.x,p.z,p.y), p.z*16+8)}, Dance)
end

-- The film, or another map, takes everything away.
function Dance.stop(game)
  local world = game.world
  local shown = world.legend
  if shown and shown.leaves then shown.leaves:release() end
  world.legend = nil
end

function Dance:blow(on)
  if self.leaves then self.leaves:release() end
  self.leaves = on and Leaves.new(self.game.cart) or nil
end

function Dance:update(dt)
  self.time = self.time+dt*Movement.rate
  while self.n < math.floor(self.time+1e-6) do
    self.n = self.n+1
    self.bell:tick()
    self.camera:tick()
    if self.leaves then self.leaves:tick() end
  end
end

function Dance:view() return self.camera.view end
function Dance:models() return self.bell:models() end
function Dance:overlay() if self.leaves then self.leaves:draw() end end

return Dance
