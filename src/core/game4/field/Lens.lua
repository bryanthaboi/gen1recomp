-- What the DS makes of the numbers of a camera (camera.c).
local Lens = {}

local function round(n) return math.floor(n + 0.5) end

-- src/camera.c:20: both angles are cut down to an index of the sine table, so
-- the camera stands a little off the angle that it was given.
function Lens.placed(camera)
  local down, up = math.floor(camera.angle / 16) * math.pi / 2048, math.floor((65536 - camera.angle) / 16) * math.pi / 2048
  local sin, cos = math.sin(up), math.cos(down)
  local far = math.sqrt(sin * sin + cos * cos)
  return sin / far, cos / far, camera.inv / far
end

-- src/camera.c:272: the entries of the orthographic matrix are so small that
-- their 12 bits count. Answers the width of a unit in pixels, and its height
-- as a part of that.
function Lens.flat(ortho)
  local at = math.floor(ortho.fov / 16) * math.pi / 2048
  local tan = round(round(math.sin(at) * 4096) * 4096 / round(math.cos(at) * 4096))
  local high = round(tan * round(ortho.distance * 4096) / 4096)
  local wide = round(high * round(4096 * 4 / 3) / 4096)
  local x, y = round(4096 * 4096 / wide) / 32, round(4096 * 4096 / high) * 96 / 4096
  return x, y / x
end

-- The same for a camera with a perspective. Its height is one.
function Lens.scale(base)
  if base.ortho then return Lens.flat(base.ortho) end
  return 96 * base.inv / math.tan(math.floor(base.fov / 16) * math.pi / 2048), 1
end

return Lens
