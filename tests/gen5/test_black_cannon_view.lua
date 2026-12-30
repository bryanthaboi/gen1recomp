local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then print("Set BLACK_ROM to check cannon projection") return end
local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Route=require("src.core.game5.field.Route")
local Cannons=require("src.core.game5.field.Cannons")
local View=require("src.core.game5.field.CannonView")
local file=assert(io.open(path,"rb"))
local field=Field.new(Cart.open(file:read("*a")))
file:close()
local p={map="zone:108",stage=5,dir="up",flags={},vars={}}
local g={field=field,player=p,time=0,mode="field"}
local resources=assert(View.load(field))
for _,tag in ipairs({"BCA0","BMA0","TEX0"}) do
  local bad=Cart.new(function(name)
    local bytes=field.cart.read(name)
    if name=="a/1/2/1" then return (bytes:gsub(tag,"????",1)) end
    return bytes
  end)
  local ok,err=View.available(Field.new(bad))
  T.check(not ok and err==View.missing,"damaged "..tag.." refused")
end

-- Each prepared start is independent. Check the original tap points,
-- including a tie between two approaches and a trainer in front of C9.
function g:walk(dir)
  local shot=Cannons.at(p,dir)
  if shot then self.fired=shot.id return end
  local kind,x,y=field:step(p,dir)
  assert(kind=="floor")
  p.x,p.y,p.dir=x,y,dir
end
function g:interact() self.talk=p.dir end
for _,row in ipairs({
  {15,40,127,23,nil,15,33},{15,33,128,39,9},{15,19,29,93,12},{3,19,237,94,11},
  {23,18,211,137,nil,26,22},{26,22,133,181,nil,26,27},{26,27,26,120,13},
  {5,28,211,58,14},{10,13,231,66,16},{19,13,41,67,17},{15,6,128,24,22},
  {2,6,201,88,18},{5,34,173,96,19},{26,36,128,45,20},{26,4,80,108,21},
}) do
  p.x,p.y,g.fired,g.talk=row[1],row[2],nil,nil
  Route.tap(g,row[3],row[4])
  local route=assert(g.route)
  for _=1,#route.nodes do Route.update(g,1/60) end
  T.check(not g.route and not g.talk and g.fired==row[5] and
    (g.fired or p.x==row[6] and p.y==row[7]),"tap "..row[3]..","..row[4])
end
p.x,p.y,g.fired=15,6,nil
Route.tap(g,128,69)
Route.update(g,1/60)
T.check(g.talk=="up" and not g.fired,"leader before return cannon")
for _,shot in ipairs(Cannons.launches) do
  p.x,p.y=shot.entryX,shot.entryY
  local state={id=shot.id,cannon=shot.cannon,started=10,phase="load"}
  field.cannonFlight=state
  local x,y,h=View.frame(field,p,p.x,p.y,10)
  T.check(x==p.x and y==p.y and h==View.height(field,p,x,y),"entry "..shot.id)
  state.phase="flight"
  local curve=resources.curves[shot.id]
  local index=math.floor(curve.count/2)
  local sample=curve[index]
  local t=10+(shot.loadTicks+index)/30
  local lift,frame
  x,y,h,lift,frame=View.frame(field,p,p.x,p.y,t)
  T.check(math.abs(x-sample[1])<0.001 and math.abs(y-sample[2])<0.001 and math.abs(h-sample[3])<0.001
    and lift==0 and frame<resources[curve.bca].frames,"sampled flight "..shot.id)
  state.phase="land"
  x,y,h,lift=View.frame(field,p,p.x,p.y,10+shot.duration)
  T.check(x==shot.landX and y==shot.landY and h==View.height(field,p,x,y) and lift==0
    and p.x==shot.entryX and p.y==shot.entryY,"visual landing only "..shot.id)
end
T.finish("Black cannon view")
