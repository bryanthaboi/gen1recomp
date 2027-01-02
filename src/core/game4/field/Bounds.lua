-- Models that lie wholly outside the picture need not be drawn. A box holds
-- a middle and how far it reaches from there, in the units of the model.
local min, max, abs, huge = math.min, math.max, math.abs, math.huge
local Bounds = {}

-- The box around a list of vertices, or nil when there are none.
function Bounds.box(vertices)
  local x0, y0, z0, x1, y1, z1 = huge, huge, huge, -huge, -huge, -huge
  for _, v in ipairs(vertices) do
    local x, y, z = v[1], v[2], v[3]
    x0, y0, z0 = min(x0, x), min(y0, y), min(z0, z)
    x1, y1, z1 = max(x1, x), max(y1, y), max(z1, z)
  end
  if x1 < x0 then return end
  return {(x0+x1)/2, (y0+y1)/2, (z0+z1)/2, (x1-x0)/2, (y1-y0)/2, (z1-z0)/2}
end

-- The box around other boxes.
function Bounds.around(parts)
  local corners = {}
  for _, part in ipairs(parts) do
    local b = part.box
    if b then
      corners[#corners+1] = {b[1]-b[4], b[2]-b[5], b[3]-b[6]}
      corners[#corners+1] = {b[1]+b[4], b[2]+b[5], b[3]+b[6]}
    end
  end
  return Bounds.box(corners)
end

-- Parts that stand still get a box for all of them, and with each one of
-- their own. poses has their vertices after the joints were applied.
function Bounds.set(parts, poses, each)
  for i, pose in ipairs(poses or {}) do parts[i].box = Bounds.box(pose.vertices) end
  parts.box, parts.each = Bounds.around(parts), each
end

-- The edges of the picture in the units that are drawn in, a few pixels wider.
-- The transformation may turn and move the picture. canvas is nil on the
-- screen itself. Nothing where LÖVE can't tell.
local slack = 4
function Bounds.edges(g, canvas)
  if not g.inverseTransformPoint then return end
  local w, h = (canvas or g).getDimensions(canvas)
  local left, top, right, bottom = huge, huge, -huge, -huge
  for i = 0, 3 do
    local x, y = g.inverseTransformPoint(i%2 == 0 and -slack or w+slack, i < 2 and -slack or h+slack)
    if not x then return end
    left, right, top, bottom = min(left, x), max(right, x), min(top, y), max(bottom, y)
  end
  -- The shader moves every vertex by up to half a unit more.
  return left-1, top-1, right+1, bottom+1
end

-- A test for boxes at an offset from the point that the camera looks at, with
-- the numbers of the vertex shader in Scene.lua. Each edge of the picture is a
-- plane through the lens. A box is out of sight behind any one of them.
function Bounds.test(left, top, right, bottom, sin, cos, inv, east, south)
  -- q is 1 minus this.
  local qx, qy, qz = east*cos*inv, sin*inv, south*cos*inv
  -- Across the picture and down it.
  local ax, az = south, -east
  local dx, dy, dz = east*sin, -cos, south*sin
  local planes = {
    {ax + left*qx, left*qy, az + left*qz, -left},
    {-ax - right*qx, -right*qy, -az - right*qz, right},
    {dx + top*qx, dy + top*qy, dz + top*qz, -top},
    {-dx - bottom*qx, -dy - bottom*qy, -dz - bottom*qz, bottom},
  }
  return function(box, x, y, z)
    x, y, z = x + box[1], y + box[2], z + box[3]
    local ex, ey, ez = box[4], box[5], box[6]
    for i = 1, 4 do
      local p = planes[i]
      local a, b, c = p[1], p[2], p[3]
      if a*x + b*y + c*z + p[4] + abs(a)*ex + abs(b)*ey + abs(c)*ez < 0 then return false end
    end
    return true
  end
end

return Bounds
