-- Cross the two orientations using only adjacent steps on the supplied
-- map. The same coordinate can be part of the log or its underpass.
local path=os.getenv("BLACK_ROM")
if not path then return end
local T=require("tests.harness").suite("Black forest crossing")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(cart)
local p={map="zone:155",stage=5,flags={},vars={}}

local function step(dx,dy,expected)
  local x,y=p.x+dx,p.y+dy
  local kind,_,upper=field:tile(p,x,y)
  T.eq(kind,"floor","walk to "..x..","..y)
  T.eq(upper,expected,"correct plane")
  p.x,p.y,p.upper=x,y,upper
  T.eq(field:tile(p,x,y),"floor","position remains valid")
end

local function cross(x,y,dx,dy)
  p.x,p.y,p.upper=x,y,nil
  for _=1,6 do
    step(dx,dy,true)
    T.eq(field:tile(p,p.x+dy,p.y+dx),"wall","no side exit")
    T.eq(field:tile(p,p.x-dy,p.y-dx),"wall","no opposite side exit")
  end
  step(dx,dy,nil)
end
cross(25,50,0,-1)
cross(25,43,0,1)
cross(15,53,1,0)
cross(22,53,-1,0)

p.x,p.y=24,48
step(1,0,nil)
T.eq(field:tile(p,25,47),"wall","ground cannot turn onto log")
T.eq(field:tile(p,25,49),"wall","ground cannot climb to endpoint")
step(1,0,nil)
step(-1,0,nil)
step(-1,0,nil)
p.upper=true
T.eq(field:tile(p,p.x,p.y),"wall","no upper layer beside log")
p.x,p.y,p.upper=25,46,nil
T.eq(field:tile(p,p.x,p.y),"wall","lower grid still blocks the trunk")
T.finish()
