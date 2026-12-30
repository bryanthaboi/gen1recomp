-- src/render/Tilt.lua for a DS camera, which already looks at a slant.
local Engine = require("src.render.Tilt")
local Pipelines = require("src.render.Pipelines")
local Tilt = {}
local lowest, horizon, farthest = math.rad(20), 1.4, 72 * 16

function Tilt.angle()
  return Engine.active() and Engine.angle or 0
end

-- Answers sin, cos, inv, and the units in view ahead, before and beside.
-- across and down are the size of the view in DS pictures.
function Tilt.lens(sin, cos, inv, scale, angle, across, down)
  across, down = across or 1, down or 1
  local slant = math.atan2(sin, cos)
  local floor = math.min(slant, lowest)
  local low = floor + (slant - floor) * (1 - angle / (math.pi / 2))
  local s, c = math.sin(low), math.cos(low)
  local own = 192 * inv * cos / (scale * sin)
  local lean = math.sqrt(own * own + math.tan(angle) ^ 2 / (Engine.FOCAL ^ 2))
  local reach = 2 * (1 - 96 * down / (scale * s * farthest))
  lean = math.max(math.min(own, horizon / down), math.min(lean, horizon / down, reach / down))
  local far = math.max(0.25, 1 - lean * down / 2)
  return s, c, lean * scale * s / (192 * c), 96 * down / (scale * s * far),
    96 * down / (scale * s * (1 + lean * down / 2)), 128 * across / (scale * far)
end

-- Also for a level view so tall or so far out that it would show the horizon.
function Tilt.ground(sin, cos, inv, scale, angle, extent)
  local flat = inv
  local s, c, near, ahead, before, beside = Tilt.lens(sin, cos, inv, scale, angle, extent and extent.x, extent and extent.y)
  if angle <= 0 and near >= flat * 0.999 then return sin, cos, inv end
  return s, c, near, {ahead=ahead, before=before, beside=beside, own={sin, cos, inv}}
end

local function store(options, level)
  if level > 0 and not Pipelines.yieldToTilt(options) then level = 0 end
  Engine.setLevel(level)
  options.tilt = Engine.level
end

function Tilt.cycle(options)
  store(options, (Engine.level + 1) % #Engine.ANGLES_DEG)
  return Engine.levelLabel()
end

function Tilt.step(options, dir)
  store(options, ((tonumber(options.tilt) or 0) + (dir or 1)) % #Engine.ANGLES_DEG)
end

function Tilt.apply(options, caps)
  Engine.applyOptions(options)
  if not caps.tilt then Engine.reset() end
end

Tilt.update, Tilt.reset, Tilt.label = Engine.update, Engine.reset, Engine.levelLabel
return Tilt
