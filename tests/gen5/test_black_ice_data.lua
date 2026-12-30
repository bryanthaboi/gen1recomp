-- Validate the ice geometry without loading a profile or stepping a route.
local path=os.getenv("BLACK_ROM")
if not path then print("Black ice data skipped (set BLACK_ROM)") return end
local T=require("tests.harness")
local Rail=require("src.core.game5.field.RailData")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
T.check(not Rail.supports(114) and not Rail.load(cart,114),"no ordinary rail walking in the Gym")
local data=assert(Rail.ice(cart))
T.eq(data.count,41,"ice line count")
local function close(a,b) return math.abs(a-b)<0.00001 end
local function point(i,d,lane,x,y,z)
  local px,py,pz=Rail.point(data,i,d,lane)
  T.check(close(px,x) and close(py,y) and close(pz,z),"ice position "..i.."/"..d.."/"..lane)
end
for i=0,data.count-1 do
  local line=data.lines[i]
  local a,b=data.nodes[line.start],data.nodes[line.finish]
  point(i,0,0,a.x,a.y,a.z)
  point(i,line.length,0,b.x,b.y,b.z)
  T.eq(Rail.tile(data,i,line.length,0),nil,"no collision beyond end")
end
for lane=-1,1 do
  point(8,3.5,lane,37.5,math.sqrt(13),48.5+lane)
  point(19,3.5,lane,33.5,2+math.sqrt(18),38.5-lane)
  T.same({Rail.tile(data,8,1,lane)},{166,128},"east jump")
  T.same({Rail.tile(data,19,1,lane)},{167,128},"west jump")
end
for _,i in ipairs({29,39}) do
  local line=data.lines[i]
  local a,b=data.nodes[line.start],data.nodes[line.finish]
  local function radius(x,y,z)
    return math.sqrt((x-line.cx)^2+(y-line.cy)^2+(z-line.cz)^2)
  end
  local mid=radius(Rail.point(data,i,line.length/2,0))
  T.check(close(mid,(radius(a.x,a.y,a.z)+radius(b.x,b.y,b.z))/2),"variable radius")
  T.same({Rail.tile(data,i,0,-1)},{1,129},"blocked side lane")
end
T.eq(Rail.point(data,8,0,2),nil,"outside lane bounds")

local function damaged(stub)
  local result,err=Rail.ice(stub)
  T.eq(result,nil,"damaged ice path rejected")
  T.eq(err,"Missing or damaged rail data. Please re-import Black.","recoverable import error")
end
damaged({archive=function() error("unavailable") end})
local archive=cart:archive("a/0/7/9")
local function broken(member,change)
  damaged({archive=function()
    return {count=34,member=function(index)
      local bytes=archive.member(index)
      if member==index then return change(bytes) end
      return bytes
    end}
  end})
end
broken(19,function(s) return s:sub(1,-2) end)
broken(2,function(s)
  -- Move the first jump's center onto the chord. There is no unique arc.
  local r=require("src.import.gen5.Binary").reader(s)
  local transform=r.u32(r.u32(12)+8*72+12)
  local at=r.u32(20)+transform*36+8
  return s:sub(1,at).."\0\0\2\0"..s:sub(at+5)
end)
T.finish("Black ice data")
