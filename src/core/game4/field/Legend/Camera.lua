-- The camera of the scene on the Bell Tower's roof. It jumps between points
-- and glides to others. Reference: legend_cutscene_camera.c and
-- camera_translation.c. A view has the fields of a camera preset, with x, y
-- and z from the player to what it looks at.
local Camera = {}
Camera.__index = Camera

local distance, near, far = 666.922119, 150, 1700
-- sCameraParam_HeartGold and sCameraOffset_HeartGold: left and right of the
-- tower, all of it, and the sky above.
local points = {
  [0]={angle=0xF562, fov=0x5C1, x=-195, y=-148.605, z=-45.19165},
  {angle=0xF562, fov=0x5C1, x=198, y=-148.605, z=-45.19165},
  {angle=0xF762, fov=0xCC1, x=0, y=-35.751708984375, z=-23.0476},
  {angle=0xFBA2, fov=0xCC1, x=0, y=495.6323, z=28.73},
}
-- Where a glide ends and the ticks it takes.
local glides = {[0]={to=0, ticks=200}, {to=3, ticks=20}}

-- preset is the camera of the map, which the scene begins with.
function Camera.new(preset)
  return setmetatable({preset=preset, view={angle=preset.angle, inv=preset.inv, fov=preset.fov,
    near=preset.near, far=preset.far, x=preset.x or 0, y=preset.y or 0, z=preset.z or 0}}, Camera)
end

-- A jump counts from where the map's camera looks, a glide from the player.
function Camera:move(n)
  local at, preset = assert(points[n], "Unknown camera point"), self.preset
  self.view = {angle=at.angle, fov=at.fov, inv=1/distance, near=near, far=far,
    x=at.x+(preset.x or 0), y=at.y+(preset.y or 0), z=at.z+(preset.z or 0)}
end

function Camera:glide(n)
  if self.path then return end
  local how = glides[n] or glides[1]
  self.path = {from=self.view, to=points[how.to], ticks=how.ticks, tick=0}
end

-- The ticks until the camera rests.
function Camera:left()
  return self.path and self.path.ticks-self.path.tick or 0
end

-- ticks is 1, or more to arrive at once.
function Camera:tick(ticks)
  local path = self.path
  if not path then return end
  path.tick = math.min(path.ticks,path.tick+(ticks or 1))
  local from, to, t = path.from, path.to, path.tick/path.ticks
  local function between(key) return from[key]+(to[key]-from[key])*t end
  self.view = {angle=between("angle"), fov=between("fov"), near=from.near, far=from.far,
    inv=1/(1/from.inv+(distance-1/from.inv)*t), x=between("x"), y=between("y"), z=between("z")}
  if path.tick == path.ticks then self.path = nil end
end

return Camera
