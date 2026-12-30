-- Validate the stored actor reference independently of the player's map.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check plaza actor saves") return end
local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Services=require("src.core.game5.Services")
local file=assert(io.open(path,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local field=Field.new(cart)
local actors=field:zone("zone:30").actors
local poses={}
local p={map="zone:31",services={care={},claimed={},visited={},objects={["zone:30"]=poses}}}
for id=0,3 do
  local a=actors[id]
  T.check(a.rail==nil,"grid actor "..id)
  poses[id]={x=a.x,y=a.y,dir=a.dir}
end
local missing=Field.new(Cart.new(function(name)
  assert(name~=Cart.rails,"missing rail data")
  return cart.read(name)
end))
T.check(Services.valid(p,nil,missing),"grid actors do not depend on rail data")
local a=actors[4]
T.check(a.rail==13 and a.x==3 and a.y==-1 and a.dir=="down","original rail actor")
local pose={x=3,y=-1,dir="down"}
poses[4]=pose
T.check(Services.valid(p,nil,field),"inherited rail on mixed map")
pose.rail=13
T.check(Services.valid(p,nil,field),"explicit rail on mixed map")
local valid,reason=Services.valid(p,nil,missing)
T.check(not valid and reason=="rail","missing rail data reported")
pose.rail=1
T.check(not Services.valid(p,nil,field),"wrong line")
pose.rail,pose.x,pose.y=nil,4,0
T.check(not Services.valid(p,nil,field),"positive lane still checks distance")
pose.x,pose.y=3,-6
T.check(not Services.valid(p,nil,field),"lane outside line width")
pose.y=-1
for id=0,3 do
  local grid=poses[id]
  grid.y=-1
  T.check(not Services.valid(p,nil,field),"grid actor rejects signed lane "..id)
  grid.y,grid.x=actors[id].y,-1
  T.check(not Services.valid(p,nil,field),"grid actor rejects negative x "..id)
  grid.x,grid.rail=actors[id].x,13
  T.check(not Services.valid(p,nil,field),"grid actor rejects explicit rail "..id)
  grid.rail=nil
end
T.check(Services.valid(p,nil,field),"restored mixed poses")
T.finish("Black plaza actors")
