-- Victory Road's outer slope is a rail-only map. Inspect the records
-- separately from the slide commands and their landing logic.
local path=os.getenv("BLACK_ROM")
if not path then print("Black slope data skipped (set BLACK_ROM)") return end
local T=require("tests.harness")
local Rail=require("src.core.game5.field.RailData")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
T.check(Rail.supports(214),"slope uses rail coordinates")
local data=assert(Rail.load(cart,214))
T.eq(data.count,65,"slope line count")
local function close(x,y) return math.abs(x-y)<0.00001 end
for i=0,data.count-1 do
  local line=data.lines[i]
  T.eq(line.dir,2,"distance increases to the right")
  local start,finish=data.nodes[line.start],data.nodes[line.finish]
  local x,y,z=Rail.point(data,i,0,0)
  T.check(close(x,start.x) and close(y,start.y) and close(z,start.z),"start "..i)
  x,y,z=Rail.point(data,i,line.length,0)
  T.check(close(x,finish.x) and close(y,finish.y) and close(z,finish.z),"finish "..i)
end
T.same({Rail.point(data,0,5,1)},{31.5,0.5,57.5},"positive lane faces south")
T.same({Rail.point(data,61,3,0)},{38.28125,30.1875,-1.53125},"signed summit coordinates")
local x,y,z=Rail.point(data,9,4.5,0)
T.check(close(x,11.756433) and close(y,0.501903) and close(z,53.523453),"three-dimensional bend")
T.eq(Rail.tile(data,9,0,-12),nil,"outside widest line")
T.same({Rail.tile(data,0,1,-2)},{114,1},"west obstruction")
T.same({Rail.tile(data,0,10,1)},{115,1},"east obstruction")
T.same({Rail.tile(data,15,1,2)},{160,128},"slope edge")
T.same({Rail.tile(data,27,6,2)},{161,4},"second slope attribute")

local archive=cart:archive("a/0/7/9")
for _,bad in ipairs({9,26}) do
  local function member(i)
    local raw=archive.member(i)
    if i==bad then return raw:sub(1,-2) end
    return raw
  end
  local result,err=Rail.load({archive=function() return {count=34,member=member} end},214)
  T.eq(result,nil,"truncated slope member")
  T.eq(err,"Missing or damaged rail data. Please re-import Black.","recoverable import error")
end
T.finish("Black slope data")
