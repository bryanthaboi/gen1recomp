-- Prepared warp and collision fixtures. The arrival script owns movement
-- from the summit's blocked staging cells onto the playable floor.
local source=os.getenv("BLACK_ROM")
if not source then return end
local T=require("tests.harness").suite("Black mountain doors")
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(cart)
local p={map="zone:136",stage=5,flags={},vars={}}
local room=field:block(field:room(p))
T.same({room.index,room.width,room.height},{120,64,64},"single wide room")
T.eq(field:cell(p,1,1),nil,"no duplicate scene cell")
T.eq(field:gridCell(p,32,57),120,"far quadrant")
T.eq(field:tile(p,32,57),"floor","after arrival")
for y=59,60 do T.eq(field:tile(p,32,y),"wall","script only") end
local exit=field:tile(p,32,58)
T.check(type(exit)=="table" and exit.map=="zone:214","summit return doorway")
T.eq(field:attribute(p,32,57),0,"floor attribute")
T.eq(field:attribute(p,32,60),1,"solid attribute")
T.eq(field:attribute(p,64,57),nil,"beyond east edge")
T.eq(field:attribute(p,32,64),nil,"beyond south edge")
for i,xy in ipairs({{32,57},{32,46},{19,48}}) do
  local t=assert(field:warp(p,136,i-1))
  T.same({t.x,t.y},xy,"inside room doorway "..i)
end
local door=assert(field:warp(p,214,12))
T.same({door.rail,door.x,door.y},{30,7,-5},"one directed step inside the lane")
T.eq(field:tile(door,7,-5),"floor","landing is safe")
T.eq(field:tile(door,5,-6),"wall","no surrounding lane")
T.eq(field:tile({map=door.map,rail=30,x=7,y=-6},7,-6),"wall","outside door cannot be saved")

local start=assert(field:warp(p,223,0))
T.same({start.x,start.y},{14,20},"interior entrance")
for x=3,9 do
  start.x,start.y=x,8
  T.eq(field:tile(start,x,9),"wall","ledge blocks walking")
  T.same({field:ledge(start,x,9)},{"floor",x,10},"south jump "..x)
  start.y=10
  T.eq(field:ledge(start,x,9),nil,"cannot reverse")
end
T.finish()
