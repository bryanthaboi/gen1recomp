-- What the camera and the screen do on the way through a door or the mouth of
-- a cave. k counts field ticks.
local Maps = require("src.core.game4.Maps")
local Passage = {}
local floor, min, max = math.floor, math.min, math.max

-- src/field/door_transition.c:112
local paths = {
  [61] = {angle=0xE882, fov=0x5C1, y=93.297607421875, z=-35.983642578125, distance=666.922119140625},
  [224] = {angle=0xE262, fov=0x5C1, y=82.037841796875, z=-57.25927734375, distance=711.922119140625},
}
function Passage.path(id) return paths[id] end

-- src/field/door_transition.c:1004
function Passage.still(map, id)
  if Maps[map].kind == 4 then return id == 63 or id == 162 or id == 197 end
  return id == 124
end

-- src/field/door_transition.c:388
function Passage.closer(k) return 12 * max(0, min(9, k + 1)) end
-- src/field/door_transition.c:404. A fade that runs as a task of its own holds
-- up the other steps until tick `after`.
function Passage.wider(k, after)
  if k < 0 then return 96 end
  return max(0, 80 - 16 * max(0, k - (after or 0)))
end

local function part(from, to, k, length)
  local n = (to - from) * k / length
  return from + (n < 0 and math.ceil(n) or floor(n))
end

-- src/camera_translation.c:65
function Passage.along(base, path, k)
  k = max(0, min(24, k))
  local function fixed(from, to) return part(floor(from * 4096 + 0.5), floor(to * 4096 + 0.5), k, 24) / 4096 end
  return {near=150, far=1110, angle=part(base.angle, path.angle, k, 24), fov=part(base.fov, path.fov, k, 24),
    inv=1 / fixed(1 / base.inv, path.distance), y=fixed(base.y or 0, path.y), z=fixed(base.z or 0, path.z)}
end

function Passage.narrow(base, by)
  if by == 0 then return base end
  local camera = {}
  for key, v in pairs(base) do camera[key] = v end
  if base.ortho then
    camera.ortho = {distance=base.ortho.distance, far=base.ortho.far, fov=base.ortho.fov - by}
  else camera.fov = base.fov - by end
  return camera
end

-- src/field_transition_effects.c:123: the mouth of a cave, seen from either
-- side, and a way out of a building that has no door.
function Passage.leaving(from, to)
  local a, b = Maps[from].kind, Maps[to].kind
  if a == 3 and b < 3 then return "light" end
  if a < 3 and b == 3 then return "circle" end
end
function Passage.arriving(from, to, dir)
  local a, b = Maps[from].kind, Maps[to].kind
  if b > 2 then return end
  return a == 3 and "light" or a == 4 and dir or nil
end

-- src/screen_wipe_effects.c:229 and :946. Calls cover(x, y, width, height) for
-- what is black in DS pixels.
function Passage.wipe(kind, k, cover, x, y, w, h)
  k = max(0, min(6, k))
  x, y, w, h = x or 0, y or 0, w or 256, h or 192
  if kind == "circle" then
    local grown = max(w / 256, h / 192)
    local radius = k == 6 and 0 or floor((32768 - 5461 * k) / 128 * grown)
    for row = y, y + h - 1 do
      local away = math.abs(row - 96)
      local half = away < radius and floor(math.sqrt(radius * radius - away * away)) or 0
      local left = half > 0 and max(x, 128 - half) or x
      local right = min(x + w - 1, left + half * 2)
      if left > x then cover(x, row, left - x, 1) end
      cover(right, row, x + w - right, 1)
    end
  elseif k == 6 then return
  elseif kind == "up" then cover(x, y + h * k / 6, w, h - h * k / 6)
  elseif kind == "down" then cover(x, y, w, h - h * k / 6)
  elseif kind == "left" then
    local right = floor(5440 * k / 128 * w / 256)
    cover(x + right, y, w - right, h)
  elseif kind == "right" then cover(x, y, floor((32640 - 5440 * k) / 128 * w / 256), h) end
end

return Passage
