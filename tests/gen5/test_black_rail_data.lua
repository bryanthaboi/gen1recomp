-- Parse only the two curved maps on this route. No field or save writes.
local T=require("tests.harness")
local Rail=require("src.core.game5.field.RailData")
local Cart=require("src.import.gen5.Cart")
local path=os.getenv("BLACK_ROM")
if not path then print("Black rail data skipped (set BLACK_ROM)") return end
local f=assert(io.open(path,"rb"))
local cart=Cart.open(f:read("*a"))
f:close()
local bridge=assert(Rail.load(cart,249))
local city=assert(Rail.load(cart,28))
T.eq(bridge.count,20,"bridge line count")
T.eq(city.count,6,"city line count")
T.eq(Rail.load(cart,251),nil,"ordinary gate is not a rail map")
T.same(bridge.nodes[0].links,{{rail=0,dir=1,width=1},{rail=13,dir=3,width=4}},"narrowing at the ramp")
T.same(city.nodes[2].links,{{rail=1,dir=2,width=9},{rail=2,dir=4,width=9},
  {rail=0,dir=2,width=9}},"three references at city junction")
T.eq(bridge.lines[13].width,9,"entrance spans nine lanes")
T.eq(bridge.lines[12].width,7,"exit spans seven lanes")
T.eq(bridge.lines[19].length,42,"long bridge span")
T.eq(bridge.lines[13].camera.kind,18,"bridge camera reference")
T.eq(city.lines[2].camera.kind,5,"city camera reference")

local function close(x,y) return math.abs(x-y)<0.00001 end
local function endpoint(data,i,d,node)
  local x,y,z=Rail.point(data,i,d,0)
  T.check(close(x,node.x) and close(y,node.y) and close(z,node.z),"centerline endpoint "..i)
end
for _,data in ipairs({bridge,city}) do
  for i=0,data.count-1 do
    local line=data.lines[i]
    endpoint(data,i,0,data.nodes[line.start])
    endpoint(data,i,line.length,data.nodes[line.finish])
    T.eq(Rail.tile(data,i,line.length,0),nil,"end node is not an extra collision row")
    T.eq(Rail.tile(data,i,0,math.ceil(line.width/2)),nil,"no wrap into next row")
  end
end
T.same({Rail.point(bridge,13,0,1)},{89.3125,2,276.9375},"lane offset across entrance")
T.same({Rail.point(bridge,0,8.5,0)},{103.15625,7.96875,275.9375},"ascending span midpoint")
local x,y,z=Rail.point(bridge,6,12,0)
T.check(x>137 and z<281 and close(y,17.03125),"curved approach with linear elevation")
local xc,yc,zc=Rail.point(city,2,15,0)
T.check(xc>76 and close(yc,0.9375) and zc>47 and zc<49,"city arc bends away from chord")
T.eq(Rail.point(city,2,-1,0),nil,"no extrapolation")

local function cell(data,i,d,lane,attr,flags)
  T.same({Rail.tile(data,i,d,lane)},{attr,flags},"collision "..i.."/"..d.."/"..lane)
end
cell(bridge,13,0,0,1,129)
cell(bridge,13,1,-4,0,128)
cell(bridge,13,7,-4,1,129)
cell(bridge,13,7,-3,0,128)
cell(bridge,12,3,2,0,128)
cell(bridge,12,4,0,1,129)
cell(bridge,19,39,-1,0,128)
cell(city,1,2,-1,1,129)
cell(city,1,3,-1,0,128)
cell(city,4,24,-5,0,128)
T.eq(Rail.tile(city,1,3.5,0),nil,"fractional row")
T.eq(Rail.tile(city,1,0,-10),nil,"negative lane outside width")
T.eq(Rail.tile(bridge,20,0,0),nil,"unknown rail")

-- Corrupt a reference in memory while leaving all section sizes intact.
local archive=cart:archive("a/0/7/9")
local function damaged(stub)
  local data,err=Rail.load(stub,249)
  T.eq(data,nil,"invalid rails cannot be used")
  T.eq(err,"Missing or damaged rail data. Please re-import Black.","recoverable import prompt")
end
damaged({archive=function() error("archive unavailable") end})
local raw=archive.member(11)
local first=32+21*112
for _,offset in ipairs({32,first,first+12,first+16}) do
  local function member(i)
    if i~=11 then return archive.member(i) end
    return raw:sub(1,offset)..string.rep(string.char(255),4)..raw:sub(offset+5)
  end
  damaged({archive=function() return {count=34,member=member} end})
end
T.finish("Black rail data")
