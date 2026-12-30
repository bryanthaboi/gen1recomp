-- The upside-down picture of everyone who walks beside water or on a floor that
-- shines. It lies below the surface, which lets it shine through. After
-- pokeheartgold's field_reflection.c and map_object_update.c.
local Reflections = {tile=45}

-- How far the feet are below those of the real one, and whether the picture
-- sways: rivers (16) and ice (32) and puddles do, polished floors don't.
local floor, puddle, water = {depth=14}, {depth=20, sways=true}, {depth=14, sways=true}
local kinds = {[45]=floor, [22]=puddle, [29]=puddle, [16]=water, [32]=water}
Reflections.back = 7

-- Where someone is and is going to. A slide knows its next tile (heading).
local function places(world, a)
  local x, z = math.floor(a.x), math.floor(a.z)
  local x2, z2 = math.ceil(a.x), math.ceil(a.z)
  local to = a.target
  if not to and (x ~= x2 or z ~= z2) then to = world.heading end
  if not to then return {x=x, z=z} end
  return {x=to.x == x and x2 or x, z=to.z == z and z2 or z}, to
end

local around = {{0,1}, {1,0}, {-1,0}, {1,1}, {-1,1}}
-- The surface next to a tile: south of it, and for a very large Pokémon also at
-- its sides.
local function beside(world, map, at, large)
  for i = 1, large and #around or 1 do
    local kind = kinds[(world:tile(at.map or map, at.x + around[i][1], at.z + around[i][2]) or 0) % 256]
    if kind then return kind end
  end
end

-- What mirrors somebody, or nothing. A picture begins with a step to such a
-- surface or beside one, and stays after the step only beside one.
function Reflections.seen(world, map, a)
  if a.y and not a.surf then return end
  local from, to = places(world, a)
  return beside(world, map, from, a.large)
    or to and (kinds[(world:tile(to.map or map, to.x, to.z) or 0) % 256] or beside(world, map, to, a.large)) or nil
end

-- How wide it is after so many updates.
function Reflections.width(kind, tick)
  if not kind.sways then return 1 end
  local phase = tick % 32
  return 1 + (phase < 8 and phase or phase < 24 and 16 - phase or phase - 32) / 64
end

-- Member 35 of a/1/0/3: the picture hangs down from its feet and leans 40
-- degrees towards the camera, so it stays below the floor. The corners are in
-- world units around the feet. sin and cos are those of the camera's pitch.
local down, lean = 24.5137/32, 20.5693/32
function Reflections.corners(width, height, sin, cos)
  local y, z = -down*height*cos + lean*height*sin, down*height*sin + lean*height*cos
  local w = width/2
  return {{w,0,0,1,1}, {-w,0,0,0,1}, {-w,y,z,0,0}, {w,0,0,1,1}, {-w,y,z,0,0}, {w,y,z,1,0}}
end

return Reflections
