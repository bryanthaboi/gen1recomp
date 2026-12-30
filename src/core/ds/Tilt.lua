-- The levels, key and tween are those of src/render/Tilt.lua. That one leans
-- a flat map away from straight above. A DS camera already looks at a slant,
-- so here the same share of what is left above the lowest slant is taken off.
local Engine = require("src.render.Tilt")
local Pipelines = require("src.render.Pipelines")
local Tilt = {}
local lowest, horizon, farthest = math.rad(20), 1.4, 72 * 16

function Tilt.angle()
  return Engine.active() and Engine.angle or 0
end

-- sin and cos of the slant, inv one over the distance to the look-at point and
-- scale the pixels of a 256x192 screen per field unit there. Answers the
-- tilted sin, cos and inv, and the ground in view: units beyond the look-at
-- point, before it and to either side.
function Tilt.lens(sin, cos, inv, scale, angle)
  local slant = math.atan2(sin, cos)
  local floor = math.min(slant, lowest)
  local low = floor + (slant - floor) * (1 - angle / (math.pi / 2))
  local s, c = math.sin(low), math.cos(low)
  -- How much closer the bottom of the screen is than its top.
  local own = 192 * inv * cos / (scale * sin)
  local lean = math.sqrt(own * own + math.tan(angle) ^ 2 / (Engine.FOCAL ^ 2))
  local reach = 2 * (1 - 96 / (scale * s * farthest))
  lean = math.max(own, math.min(lean, horizon, reach))
  local far = math.max(0.25, 1 - lean / 2)
  return s, c, lean * scale * s / (192 * c), 96 / (scale * s * far), 96 / (scale * s * (1 + lean / 2)),
    128 / (scale * far)
end

-- The same, with the ground in view and the camera it came from in one table.
function Tilt.ground(sin, cos, inv, scale, angle)
  local s, c, near, ahead, before, beside = Tilt.lens(sin, cos, inv, scale, angle)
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
