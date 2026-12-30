-- Host waits in a real encounter on Route 16. The normal and Entralink
-- versions of the grass share the same coordinates.
local mission=require("tests.black.entralink_mission")
local Single=require("src.core.game5.native.Single")
local function command()
  return f.battle_screen==1 and f.battle_busy==0
end
local function hit(x,y)
  T(0,c.BLACK_VIDEO)
  local lcd,u,v,action=Single.map(Single.get(host).layout,x,y)
  assert(lcd==2 and not action)
  tap(u,v)
end
F(380)
swap()
assert(free() and f.zone==62)
obj(2,false)
F(470)
assert(f.zone==92)
obj(0,false)
F(460)
assert(f.zone==383)
swap()
mission.open(383)
swap()
go(473,437)
F(25)
local x,z
for i=1,28 do
  if not free() then break end
  go(474,i%2==1 and 431 or 434)
  x,z=f.x,f.z
  F(25)
end
assert(x and M(1700,"A",16,command) and f.battle_wild~=0,"no Route 16 encounter")
print("Route 16 encounter",x,z)
swap()
mission.begin(192,56) -- rescue a player in battle
mission.warp()
obj(1,false)
F(331)
assert(f.zone==314)
go(x,z+1)
F(20)
F(1,"U")
F(8)
P("A")
F(217)
mission.expect("HP Restoring Power")
mission.display(1)
for _=1,30 do
  if f.bgm==1324 then break end
  P("A",4,24)
end
mission.expect("Restored")
assert(f.bgm==1324)
-- The power can be sent while Fight is still open. Keep the host in
-- that menu until the visitor sees the result, then escape normally.
for _=1,10 do
  P("A")
  F(150)
  if mission.text():find("Black Lv. went up by ",1,true) then break end
end
mission.expect("Black Lv. went up by ")
swap()
assert(command())
hit(158,176)
assert(M(1200,"B",14,free),"still in a wild battle")
assert(f.zone==383)
swap()
mission.home(5,383)
print("Entralink Route 16 rescue, five orbs and both players' reloads passed")
