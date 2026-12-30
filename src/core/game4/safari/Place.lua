-- Where an object of the Safari Zone fits in front of the player, and which
-- one is there already (field/safari_zone_placement.c).
local Zone = require("src.core.game4.safari.Zone")
local Place = {}
local delta = {up={0,-1},down={0,1},left={-1,0},right={1,0}}
local land = {[0]=true,[33]=true,[164]=true} -- plain ground, sand and mud
local water = {}
for _, kind in ipairs({16, 17, 18, 19, 20, 21, 25, 42, 80, 81, 82, 83, 115, 120, 124}) do water[kind] = true end
local object = 35

-- The height of the ground, or nil where there is none.
local function ground(world, x, z, y)
  local height = world:height(Zone.map, x, z, y)
  local cell = world:cell(Zone.map, x, z)
  if not cell then return end
  local px, pz = x%32*16+8-256, z%32*16+8-256
  for _, s in ipairs(world.terrain[cell.model].plates) do
    if px >= s.left and px <= s.right and pz >= s.top and pz <= s.bottom then return height end
  end
end

local function fits(world, x, z, wet)
  local tile = world:tile(Zone.map, x, z)
  return tile ~= nil and tile < 0x8000 and (wet and water or land)[tile%256] == true
end

-- The six numbers that say which way to look for more room.
local function offset(world, i)
  local n = Zone.data(world.cart).offsets.u8(i)
  return n < 128 and n or n-256
end

local function free(world, p, x, z, wet)
  return fits(world, x, z, wet) and ground(world, x, z, p.y) == p.y
end

-- Each answers with the tile of the lower left corner, or nil.
local function tall(world, p, x, z, wet)
  local dir = p.dir
  if dir == "up" or dir == "down" then
    local step = offset(world, dir == "up" and 2 or 3)
    if free(world, p, x, z+step, wet) and free(world, p, x, z+2*step, wet) then
      return x, dir == "up" and z-1 or z+2
    end
    return
  end
  x = x+offset(world, dir == "left" and 2 or 3)
  if not free(world, p, x, z, wet) then return end
  for i = 0, 1 do
    if free(world, p, x, z+offset(world, 2+i), wet) then return x, z+i end
  end
end

local function wide(world, p, x, z, wet)
  local dir = p.dir
  if dir == "up" or dir == "down" then
    z = z+offset(world, dir == "up" and 0 or 1)
    if not free(world, p, x, z, wet) then return end
    for i = 0, 1 do
      if free(world, p, x-offset(world, i), z, wet) then return x-i, z end
    end
    return
  end
  local start = dir == "left" and x-2 or x+1
  if free(world, p, start, z, wet) and free(world, p, start+1, z, wet) then return start, z end
end

local function square(world, p, x, z, wet)
  local dir = p.dir
  if dir == "up" or dir == "down" then
    if not tall(world, p, x, z, wet) then return end
    for i = 0, 1 do
      if tall(world, p, x+offset(world, 4+i), z, wet) then return x-i, dir == "up" and z-1 or z+2 end
    end
    return
  end
  if not wide(world, p, x, z, wet) then return end
  for i = 0, 1 do
    if wide(world, p, x, z-offset(world, 4+i), wet) then return dir == "left" and x-2 or x+1, z+i end
  end
end

local function surfing(p) return p.travel == "surf" end
local function ahead(p)
  local d = delta[p.dir]
  return p.x+d[1], p.z+d[2]
end

-- Whether A in front of p asks about an object there, or about one to take away.
function Place.script(world, p)
  if p.map ~= Zone.map or not Zone.active(p) then return end
  local _, own = Zone.places(p)
  if not own then return end
  local x, z = ahead(p)
  local tile = world:tile(p.map, x, z)
  if Zone.unlocked(p) > 0 and x >= 32 and x < 128 and z >= 32 and z < 96 and fits(world, x, z, surfing(p)) then
    local here = ground(world, p.x, p.z, p.y or 0)
    if here and ground(world, x, z, p.y or 0) == here then return 8800 end
  end
  if tile and tile%256 == object then return 8801 end
end

-- CheckSafariObjectPlacement. 0: go on, 1: the area is full, 2: nothing for the
-- water yet, 3: no room on it.
function Place.check(world, p)
  local place = Zone.places(p)[Zone.index(p.x, p.z)+1]
  if #place.objects >= Zone.full then return 1 end
  if not surfing(p) then return 0 end
  if not Zone.waterUnlocked(p) then return 2 end
  return square(world, p, p.x, p.z, true) and 0 or 3
end

-- What the screen that offers the objects has to know: the area, and by width
-- and height the lower left corner of each that has room. The cartridge keeps
-- how high it is in a byte, so what is put on the sea (8 below) is far too high.
function Place.spots(world, p)
  local wet = surfing(p)
  p.y = p.y or world:height(p.map, p.x, p.z)
  local x, z = ahead(p)
  local spots = {area=Zone.index(p.x, p.z)+1, wet=wet, y=math.floor(p.y)%256}
  local function set(name, a, b) if a then spots[name] = {x=a, z=b} end end
  set("1x1", x, z)
  set("1x2", tall(world, p, p.x, p.z, wet))
  set("2x1", wide(world, p, p.x, p.z, wet))
  set("2x2", square(world, p, p.x, p.z, wet))
  return spots
end

-- GetFacingSafariObject: the object's id and its place in the list from 0.
function Place.facing(world, p)
  local x, z = ahead(p)
  local place = p.safari.sets[1][Zone.index(x, z)+1]
  x, z = x%32, z%32
  for i, o in ipairs(place.objects) do
    local shape = Zone.object(world.cart, o.id)
    if x >= o.x and z <= o.z and x < o.x+shape.width and z > o.z-shape.height then return o.id, i-1 end
  end
  return 255, 0
end

function Place.remove(world, p, index)
  local x, z = ahead(p)
  table.remove(p.safari.sets[1][Zone.index(x, z)+1].objects, index+1)
  Zone.arrange(world, p)
end

return Place
