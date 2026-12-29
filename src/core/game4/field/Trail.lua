-- The camera's height follows the player's six field ticks late, so slopes
-- and stairs lift the player on the screen first.
-- src/field/field_camera.c:233, src/camera.c:65
local Movement = require("src.core.game4.field.Movement")
local Trail = {}
Trail.__index = Trail
local late = 6

function Trail.new() return setmetatable({}, Trail) end

-- direct is for ladders. src/field_transition_effects.c:222
function Trail:height(time, x, y, z, direct)
  local last = self[#self]
  if direct or not last or time < last.time or time - last.time > 1
    or math.abs(x - self.x) > 2 or math.abs(z - self.z) > 2 then
    for i = #self, 1, -1 do self[i] = nil end
    last = nil
  end
  self.x, self.z = x, z
  if last and last.time == time then last.y = y
  else self[#self + 1] = {time=time, y=y} end
  local at = time - late / Movement.rate
  while self[2] and self[2].time <= at do table.remove(self, 1) end
  local a, b = self[1], self[2]
  if not b or a.time >= at then return a.y end
  return a.y + (b.y - a.y) * (at - a.time) / (b.time - a.time)
end

return Trail
