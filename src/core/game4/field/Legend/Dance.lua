-- What stands around the Kimono Girls while they dance: the Clear/Tidal Bell,
-- the camera, and either autumn leaves (HeartGold) or cavern waves (SoulSilver,
-- OV2 0x22518F8..0x22519AC). The Scene moves it on and draws it (world.legend).
-- The script only waits for as long as each part still takes.
local Maps = require("src.core.game4.Maps")
local Movement = require("src.core.game4.field.Movement")
local Bell = require("src.core.game4.field.Legend.Bell")
local Camera = require("src.core.game4.field.Legend.Camera")
local Leaves = require("src.core.game4.field.Legend.Leaves")
local Dance = {}
Dance.__index = Dance

local waveModel, waveClips = 38, {39, 40} -- a/1/7/4 (demo/legend)

local function start(game)
  local p, world = game.player, game.world
  local version = game.cart and game.cart.version
  Dance.stop(game)
  world.legend = setmetatable({game=game, version=version, time=0, n=0,
    camera=Camera.new(Maps.cameras[world:camera(p.map)], version)}, Dance)
  return world.legend
end

function Dance.begin(game)
  local legend, p = start(game), game.player
  legend.bell = Bell.new(p.x*16+8, game.world:height(p.map,p.x,p.z,p.y), p.z*16+8, legend.version)
end

-- LegendCutsceneLugiaArrivesEffectBegin (OV2 0x2251CF0..0x2251DC3): hold the
-- arrival camera (SoulSilver point 4) while Lugia descends after the film.
function Dance.arrive(game)
  start(game).camera:move(4)
end

-- LegendCutsceneLugiaArrivesEffectCameraPan (OV2 0x2251DE8..0x2251E3C).
function Dance.panBack(game)
  local legend = game.world.legend
  if not legend or not legend.camera then return nil end
  legend.camera:restore(30)
  return legend.camera
end

-- The film, or another map, takes everything away.
function Dance.stop(game)
  local world = game.world
  local shown = world.legend
  if shown and shown.leaves then shown.leaves:release() end
  world.legend = nil
end

function Dance:blow(on)
  if self.version == "soulsilver" then
    local p, world = self.game.player, self.game.world
    self.waves = on and {model=waveModel, clips=waveClips, tick=0,
      x=p.x*16+8, y=world:height(p.map,p.x,p.z,p.y), z=p.z*16+8} or nil
    return
  end
  if self.leaves then self.leaves:release() end
  self.leaves = on and Leaves.new(self.game.cart) or nil
end

function Dance:update(dt)
  self.time = self.time+dt*Movement.rate
  while self.n < math.floor(self.time+1e-6) do
    self.n = self.n+1
    if self.bell then self.bell:tick() end
    self.camera:tick()
    if self.leaves then self.leaves:tick() end
    if self.waves then self.waves.tick = self.waves.tick+1 end
  end
end

function Dance:view() return self.camera.view end
function Dance:models()
  local list = self.bell and self.bell:models() or {}
  if self.waves then list[#list+1] = self.waves end
  return list
end
function Dance:overlay() if self.leaves then self.leaves:draw() end end

return Dance
