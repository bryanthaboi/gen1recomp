-- Prepared recovery lookups only. No battle, warp or campaign save.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black return points")
local ReturnPoints=require("src.core.game5.field.ReturnPoints")
local Persistence=require("src.core.game5.Persistence")
local Profile=require("src.core.game5.Profile")
local p=Profile.new()
p.name="Test"
local field={}
function field.mapName(_,id)
  if id==390 then return "home" end
  if id==398 then return "zone:398" end
end
function field:tile(probe,x,y)
  assert(probe.x==x and probe.y==y)
  assert(not probe.rail and not probe.upper and not probe.liftHeight)
  return self.kind or "floor"
end
local g={player=p,field=field}
local fs=love.filesystem
local path="saves/black/slot1.lua"
assert(Persistence.write(g,"slot1"))
local old=assert(fs.read(path))
T.same(ReturnPoints.blackout(field,p),{map="home",x=6,y=6,dir="up"},"legacy home")
T.eq(p.returnPoint,nil,"no point inferred from recovery")
p.rail,p.upper,p.liftHeight=0,true,800
p.returnPoint=1
T.same(ReturnPoints.blackout(field,p),{map="home",x=6,y=8,dir="down"},"explicit home")
T.check(p.rail==0 and p.upper and p.liftHeight==800 and p.map=="bedroom","departure state untouched")
for _,bad in ipairs({0,18,1.5,"1",false,14,17,3}) do
  p.returnPoint=bad
  local target,why=ReturnPoints.blackout(field,p)
  T.check(not target and why and p.returnPoint==bad,"no fallback on unresolved point "..tostring(bad))
end
p.returnPoint=2
for _,kind in ipairs({"wall","actor",{map="zone:397"}}) do
  field.kind=kind
  local target,why=ReturnPoints.blackout(field,p)
  T.check(not target and why and p.map=="bedroom","no blocked or redirected landing")
end
T.check(fs.read(path)==old and not fs.getInfo(path..".bak") and not fs.getInfo(path..".tmp"),
  "resolution leaves the good slot alone")

local source=os.getenv("BLACK_ROM")
if not source then return T.finish() end
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
g.field=require("src.core.game5.Field").new(cart)
g.battle=require("src.core.game5.Battle").new(cart)
p=Profile.new()
g.player=p
p.name,p.stage,p.starter="Test",5,495
p.party[1]=g.battle:mon(497,55,20)
-- The exterior zone is a separate field. It cannot register the point.
local rows={{390,389},{398,397},{8,6},{20,16},{41,28},{65,62},{99,96},{109,107},
  {115,113},{122,120},{407,406},{146,136},{413,412},{147,147},{1,0},{425,424},{214,214}}
for point,row in ipairs(rows) do
  p.returnPoint=point
  T.eq(ReturnPoints.forZone(row[2]),nil,"exterior "..point)
  local target=ReturnPoints.blackout(g.field,p)
  if point==14 or point==17 then
    T.check(not target,"no indoor tile "..point)
  else
    T.eq(ReturnPoints.forZone(row[1]),point,"fresh indoor entry "..point)
    local map=point==1 and "home" or "zone:"..row[1]
    T.same(target,{map=map,x=point==1 and 6 or 7,y=point==1 and 8 or 12,dir="down"},
      "indoor recovery "..point)
    p.map,p.x,p.y,p.dir=map,target.x,target.y,target.dir
    T.check(Profile.valid(p,g.field,g.battle),"legal save position "..point)
  end
end
-- Continue itself is not a fresh placement, even on a registered map.
p.returnPoint=nil
assert(Persistence.write(g,"slot2"))
local restored=assert(Persistence.read(g,"slot2"))
T.check(restored.map=="zone:425" and restored.returnPoint==nil,"no inferred point on Continue")

-- A previous visit through the door can leave member 82 entry 6's
-- placement in a save. Only the fresh recovery arrival resets it.
p.returnPoint=5
p.services={visited={},claimed={},care={},objects={["zone:41"]={[10]={x=7,y=12,dir="up"}}}}
require("src.core.game5.Identity").restore(g.battle.data,p)
assert(Persistence.write(g,"slot1"))
local bytes=assert(fs.read(path))
local prior=assert(Persistence.read(g,"slot1"))
local actors=prior.services.objects["zone:41"]
T.same(ReturnPoints.blackout(g.field,prior),{map="zone:41",x=7,y=12,dir="down"},
  "Castelia recovery uses the arrival pose")
T.same(prior,p,"probing does not change the loaded save")
actors[10].dir="left"
T.check(not ReturnPoints.blackout(g.field,prior),"unrelated pose stays solid")
actors[10].dir="up"
for _,actor in ipairs(g.field:actors({map="zone:41",flags=prior.flags})) do
  if actor.id~=10 and actor.kind~="sign" and not actor.hidden then
    actors[actor.id]={x=7,y=12,dir="down"}
    break
  end
end
T.check(not ReturnPoints.blackout(g.field,prior),"another occupant still blocks recovery")
T.check(fs.read(path)==bytes and fs.read(path..".bak")==old and not fs.getInfo(path..".tmp"),
  "recovery probes leave the good slot and backup intact")
T.finish()
