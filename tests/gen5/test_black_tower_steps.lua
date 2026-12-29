-- Prepared approaches to the four spiral stairs, without running events.
local source=os.getenv("BLACK_ROM")
if not source then return end
local T=require("tests.harness").suite("Black tower stairs")
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Field=require("src.core.game5.Field")
local field=Field.new(cart)
local p={stage=5,flags={},vars={}}

local function step(dir)
  local kind,x,y,rail,err,upper=field:step(p,dir)
  if type(kind)=="table" then
    p.map,p.x,p.y,p.rail=kind.map,kind.x,kind.y,kind.rail
  else
    assert(kind=="floor" and not upper,("%s %s %d,%d %s: %s"):format(
      p.map,tostring(p.rail),p.x,p.y,dir,err or tostring(kind)))
    p.x,p.y,p.rail=x,y,rail
  end
  T.eq(field:tile(p,p.x,p.y),"floor","legal landing "..p.map)
end

local function stairs(zone,x,y,dir,first,last,distance,landingX,landingY)
  local reverse=dir=="left" and "right" or "left"
  local dx=dir=="left" and -1 or 1
  local map=field:mapName(zone)
  p.map,p.x,p.y,p.rail=map,x-dx,y,nil
  T.check(field:supportsRail(map) and not field:isRailMap(map),"mixed floor "..zone)
  step(dir)
  T.check(not p.rail and field:attribute(p,x,y)==163,"approach stays on grid")
  step(dir)
  T.check(p.rail==first and p.x==0 and p.y==0,"enter middle lane")
  T.eq(field:tile(p,p.x,2),"wall","outside stair width")
  for _=1,distance do step(dir) end
  T.check(p.map==field:mapName(zone+1) and not p.rail and p.x==landingX and p.y==landingY,
    "upper floor at "..(zone+1))
  step(reverse)
  local warp=field:zone(map).warps[1]
  T.check(p.map==map and p.rail==last and p.x==warp.x-1 and p.y==0,"reverse inside warp")
  for _=1,distance do step(reverse) end
  T.check(p.rail~=nil and field:attribute(p,p.x,p.y)==163,"return joint stays on stairs")
  step(reverse)
  T.check(p.map==map and not p.rail and p.x==x-dx and p.y==y,"return to grid")
end
stairs(338,14,25,"left",0,0,23,16,23)
stairs(339,15,8,"right",1,0,20,16,9)
stairs(340,16,22,"left",1,0,17,15,21)
stairs(341,14,10,"right",0,2,17,22,15)
T.check(not field:supportsRail("zone:342"),"roof uses the grid")

local stale=Field.new(setmetatable({archive=function(_,path)
  assert(path~="a/0/7/9")
  return cart:archive(path)
end},{__index=cart}))
p.map,p.x,p.y="zone:338",14,25
local kind,_,_,_,err=stale:step(p,"left")
T.check(kind=="wall" and err=="Missing or damaged rail data. Please re-import Black.","missing stair data")
T.eq(stale:tile(p,p.x,p.y),"floor","approach stays safe")
T.finish()
