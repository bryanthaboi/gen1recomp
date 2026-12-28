-- The ground of one land block, as rectangular plates (BDHC, field/bdhc.c).
-- Coordinates are DS model units from the middle of the block. Plates may lie
-- over each other, which is how a bridge has a path below it.
local Terrain = {}
Terrain.__index = Terrain

function Terrain.plates(r)
  local start = 20 + r.u16(18) + r.u32(0) + r.u32(4) + r.u32(8)
  assert(r.sub(start, 4) == "BDHC", "Missing terrain heights")
  local points = start + 16
  local normals = points + r.u16(start + 4) * 8
  local constants = normals + r.u16(start + 6) * 12
  local plates = constants + r.u16(start + 8) * 4
  local function value(p) return r.s32(p) / 4096 end
  local list = {}
  for i = 0, r.u16(start + 10) - 1 do
    local p = plates + i * 8
    local a, b = points + r.u16(p) * 8, points + r.u16(p + 2) * 8
    local n = normals + r.u16(p + 4) * 12
    local x1, z1, x2, z2 = value(a), value(a + 4), value(b), value(b + 4)
    if value(n + 4) ~= 0 then
      list[#list + 1] = {
        left = math.min(x1, x2), top = math.min(z1, z2),
        right = math.max(x1, x2), bottom = math.max(z1, z2),
        nx = value(n), ny = value(n + 4), nz = value(n + 8),
        d = value(constants + r.u16(p + 6) * 4),
      }
    end
  end
  return list
end

function Terrain.new(plates)
  return setmetatable({plates = plates, tiles = {}}, Terrain)
end

-- The plates that touch one tile. Actors ask for their height every frame.
local function around(self, x, z)
  local column, row = math.floor(x / 16), math.floor(z / 16)
  local key = column + row * 64
  local list = self.tiles[key]
  if not list then
    list = {}
    for _, s in ipairs(self.plates) do
      if s.left <= column * 16 + 16 and s.right >= column * 16
          and s.top <= row * 16 + 16 and s.bottom >= row * 16 then list[#list + 1] = s end
    end
    self.tiles[key] = list
  end
  return list
end

-- Solve each plate's plane at (x, z) and take the one closest to y
-- (BDHC_HEIGHT_NEAREST). Ground without a plate is at zero.
function Terrain:height(x, z, y)
  local best, gap = 0, math.huge
  for _, s in ipairs(around(self, x, z)) do
    if x >= s.left and x <= s.right and z >= s.top and z <= s.bottom then
      local h = -(s.d + s.nx * x + s.nz * z) / s.ny
      if math.abs(h - y) < gap then best, gap = h, math.abs(h - y) end
    end
  end
  return best
end

return Terrain
