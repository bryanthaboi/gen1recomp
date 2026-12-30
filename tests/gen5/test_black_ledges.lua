local path=os.getenv("BLACK_ROM")
if not path then return end
local T=require("tests.harness").suite("Black forest ledges")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(cart)
local p={map="zone:155",stage=5,flags={},vars={}}

local function check(x,y,dx)
  p.x,p.y=x-dx,y
  T.eq(field:tile(p,x,y),"wall","ledge cannot be used as a tile")
  local kind,lx,ly=field:ledge(p,x,y)
  T.eq(kind,"floor","walk from high side")
  T.eq(lx,x+dx,"land beyond the ledge")
  T.eq(ly,y,"same row")
  T.eq(p.x,x-dx,"query leaves player in place")
  local objectAt=field.objectAt
  function field:objectAt(player,tx,ty)
    if tx==lx and ty==ly then return {kind="actor"} end
    return objectAt(self,player,tx,ty)
  end
  T.eq(field:ledge(p,x,y),nil,"occupied landing")
  field.objectAt=objectAt
  p.x=lx
  T.eq(field:ledge(p,x,y),nil,"no reverse jump")
  p.x,p.y=x,y-1
  T.eq(field:ledge(p,x,y),nil,"no sideways jump")
  p.x,p.y=x,y
  T.eq(field:tile(p,x,y),"wall","no intermediate save")
end
check(64,35,1)
check(47,55,-1)
p.x,p.y=25,48
T.eq(field:ledge(p,25,47),nil,"ordinary wall remains blocked")
T.finish()
