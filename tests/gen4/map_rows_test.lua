-- The map table: every header once, and opening every region at once.
local T=require("tests.harness").suite("HeartGold map rows")
local Maps=require("src.core.game4.Maps")
local count,open=0,0
for id,row in pairs(Maps.all) do
  count=count+1
  T.eq(row.id,id,"id of map "..id)
  T.check(row.name and row.mom and Maps.region[id],"complete row "..id)
  T.check(Maps.cameras[row.camera],"camera of map "..id)
  if Maps[id] then open=open+1 end
  T.eq(Maps[id],Maps.regions[Maps.region[id]].open and row or nil,"open with its region "..id)
end
T.eq(count,518,"every map with land")
T.check(open>=80,"open maps")
T.eq(Maps.regions.unused.open,false,"maps without a way in stay closed")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
for id,row in pairs(Maps.all) do Maps[id]=row end
local world=require("src.core.game4.World").new(cart)
for id in pairs(Maps.all) do
  world:allObjects(id)
  local events,cells=world.events[id],0
  T.check(events and events.warps,"events of map "..id)
  for z=0,33 do for x=0,46 do
    local cell=world:cell(id,x*32,z*32)
    if cell and cell.map==id then cells=cells+1 end
  end end
  T.check(cells>0,"land of map "..id)
end
T.finish()
