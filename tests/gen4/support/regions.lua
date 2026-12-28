-- What is open and what isn't, for tests of the way out of the known maps.
-- Nothing here names a closed map: a region file opens it and the tests follow.
--
-- To see what opening a region does to a test, without editing its file:
--   HEARTGOLD_OPEN="olivine cianwood" luajit -ltests.gen4.support.regions tests/gen4/world_test.lua
-- HEARTGOLD_OPEN=all opens every map there is.
local Maps=require("src.core.game4.Maps")
local Regions={}

local extra=os.getenv("HEARTGOLD_OPEN")
if extra and extra~="" then
  assert(not package.loaded["src.core.game4.World"],"HEARTGOLD_OPEN comes too late for World")
  for name in extra:gmatch("%S+") do assert(name=="all" or Maps.regions[name],"No region "..name) end
  for id,row in pairs(Maps.all) do
    if (" "..extra.." "):find(" "..Maps.region[id].." ",1,true) or extra=="all" then Maps[id]=row end
  end
end

-- The maps of the first release. Its story and its closed ways are checked
-- one by one, whatever opens later.
function Regions.first(map) return Maps.region[map]=="today" end

local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
-- The map behind a door, or over the edge of a map, open or not.
function Regions.beyond(world,map,x,z,dir)
  local d=delta[dir]
  world:allObjects(map)
  for _,at in ipairs({{x+d[1],z+d[2]},{x,z}}) do
    for _,w in ipairs(world.events[map].warps) do
      if w.x==at[1] and w.z==at[2] then return w.map end
    end
  end
  local cell=world:renderCell(map,x+d[1],z+d[2])
  return cell and cell.map
end

return Regions
