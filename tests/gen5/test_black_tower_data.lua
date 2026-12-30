-- Prepared geometry check only. Stair movement and warp destinations
-- are exercised by the mixed-map field tests.
local path=os.getenv("BLACK_ROM")
if not path then print("Black tower data skipped (set BLACK_ROM)") return end
local T=require("tests.harness")
local Rail=require("src.core.game5.field.RailData")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()

local function stairs(zone,order,dir,x,z,edge,height)
  T.check(Rail.supports(zone),"tower floor "..zone)
  local data=assert(Rail.load(cart,zone))
  T.eq(data.count,#order,"line count")
  local base=order[1]
  T.same({Rail.tile(data,base,1,0)},{163,128},"transfer to landing")
  T.same({Rail.point(data,base,1,0)},{x,0,z},"landing center")
  T.same({Rail.tile(data,base,1,-1)},{1,129},"no transfer from side")
  local last
  for _,rail in ipairs(order) do
    local line=data.lines[rail]
    T.eq(line.dir,dir,"ascent direction")
    if last then T.eq(line.start,last,"connected staircase") end
    last=line.finish
    local a,b=data.nodes[line.start],data.nodes[line.finish]
    local _,mid=Rail.point(data,rail,line.length/2,0)
    T.eq(mid,(a.y+b.y)/2,"vertical interpolation")
    T.check(b.y>=a.y,"ascending span")
  end
  T.eq(data.nodes[last].y,height,"top height in tiles")
  local top=order[#order]
  for lane=-1,1 do
    local _,flags=Rail.tile(data,top,edge-1,lane)
    T.eq(flags%2,0,"walkable below warp")
    T.same({Rail.tile(data,top,edge,lane)},{1,129},"blocked warp row")
  end
end
stairs(338,{1,0},4,14.5,25.5,23,14)
stairs(339,{2,1,0},2,15.5,8.5,8,12)
stairs(340,{2,1,0},4,16.5,22.5,8,10.625)
stairs(341,{1,0,2},2,14.5,10.5,7,12)
T.check(not Rail.supports(342) and not Rail.load(cart,342),"roof is ordinary grid")
T.finish("Black tower data")
