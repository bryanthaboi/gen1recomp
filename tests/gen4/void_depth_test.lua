-- The VOID FILL under the outdoor map stays below all of its land. The pit of
-- Slowpoke Well in Azalea Town is 32 units deep, and trees stood in it.
-- Set HEARTGOLD_ROM or SOULSILVER_ROM before running.
local Johto = require("tests.gen4.support.johto")
local T = require("tests.harness").suite(Johto.label .. " void fill depth")
local cart = Johto.open()
if not cart then T.finish(); return end

local function noop() end
local function resource()
  return {setPixel=noop,setFilter=noop,setWrap=noop,release=noop,send=noop,setTexture=noop,setVertices=noop}
end
local original = love
love = {graphics={newImage=resource,newQuad=resource,newShader=resource,newMesh=resource},
  image={newImageData=resource}}
local Scene = require("src.core.game4.Scene")
local world = require("src.core.game4.World").new(cart)
world:setPlayer({map=74,sprite=97,flags={},vars={},fieldVersion=2})
local scene = Scene.new(cart,world)

-- How far a cell reaches down and up, in world units.
local function span(cell)
  local box = scene:land(cell).parts.box
  if not box then return end
  local base = (cell.altitude or 0) * 8
  return base + box[2] - box[5], base + box[2] + box[5]
end

local void = world:surroundings(74)
local top, lowest, where, pit, cells = -math.huge, math.huge, nil, nil, 0
for _, at in ipairs(void.models) do
  if at.kind then
    local _, high = span({cx=0,cz=0,area=0,model=at.model})
    top = math.max(top, high or top)
  end
  local cell = world:renderCell(74, at.x*32, at.y*32)
  local low = cell and span(cell)
  if low then
    cells = cells + 1
    if low < lowest then lowest, where = low, cell.map end
    if cell.map == 74 then pit = math.min(pit or low, low) end
  end
end
love = original

T.check(cells > 400, "measured the outdoor map ("..cells.." cells)")
T.eq(pit, -32, "the pit of Slowpoke Well")
T.check(top - Scene.sunken < lowest,
  ("the filler ends at %.1f, below the lowest land at %.1f on map %s"):format(top - Scene.sunken, lowest, tostring(where)))
T.finish()
