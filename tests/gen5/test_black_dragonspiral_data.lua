-- Prepared Dragonspiral Tower records. The field owns crossing choices.
local path=os.getenv("BLACK_ROM")
if not path then print("Black Dragonspiral data skipped (set BLACK_ROM)") return end
local T=require("tests.harness")
local Rail=require("src.core.game5.field.RailData")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()

local function floorData(zone,lines)
  T.check(Rail.supports(zone),"rail floor "..zone)
  local data=assert(Rail.load(cart,zone))
  T.eq(data.count,lines,"path count")
  for i=0,lines-1 do
    local line=data.lines[i]
    local node=data.nodes[line.finish]
    local x,y,z=Rail.point(data,i,line.length,0)
    T.check(math.abs(x-node.x)<1e-5 and math.abs(y-node.y)<1e-5
      and math.abs(z-node.z)<1e-5,"line ends at its junction "..i)
  end
  return data
end

local columns=floorData(209,30)
T.same({Rail.point(columns,0,2,0)},{29.5,9.25,16.5},"lower landing")
T.same({Rail.point(columns,4,1,-3)},{2.5,19,13.5},"upper landing")
T.same({Rail.tile(columns,4,1,-4)},{1,129},"blocked edge at exit")
T.same({Rail.tile(columns,4,1,-3)},{0,128},"inner lane")
T.eq(Rail.tile(columns,4,1,-5),nil,"outside edge")
local x,y,z=Rail.point(columns,2,7.5,0)
T.check(math.abs(x-23.221984)<1e-5 and y==11.625 and math.abs(z-8.266157)<1e-5,"rising arc")
T.same({Rail.tile(columns,11,2,0)},{114,1},"right jump")
T.same({Rail.tile(columns,21,2,0)},{115,1},"left jump")
T.same({Rail.tile(columns,16,2,0)},{116,1},"up jump")
T.same({Rail.tile(columns,7,1,0)},{117,1},"down jump")

local rings=floorData(211,59)
T.same({Rail.point(rings,26,0,0)},{15.5,0,29.5},"outer junction")
T.same({Rail.point(rings,3,0,0)},{12.3125,0,3},"exit junction")
T.same({Rail.tile(rings,4,4,0)},{1,129},"blocked warp row")
T.same({Rail.tile(rings,3,0,0)},{0,128},"adjacent landing")
T.same({Rail.tile(rings,45,2,0)},{114,1},"ring jump")
T.eq(Rail.tile(rings,45,2,1),nil,"single lane")
local links=rings.nodes[35].links
T.same(links[2],{dir=4,rail=8,width=0},"first left link")
T.same(links[3],{dir=4,rail=42,width=0},"second left link")
T.finish("Black Dragonspiral data")
