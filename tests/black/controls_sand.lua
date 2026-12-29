-- Isolated Relic Castle entrance, before fighting either Psychic.
-- The test save has Super Repel fourth in the Items pocket.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
assert(free() and f.zone==160 and f.x==24 and f.z==23)
P("X")
F(62)
tap(45,94)
F(166)
assert(f.overlay==70)
tap(191,96)
F(65)
tap(201,109)
F(120)
M(500,"B",14,free)
F(8)
T(0,c.BLACK_DETAILS)
assert(core:inspect():find("used the Super Repel",1,true))
go(19,15)
assert(f.x==19 and f.z==15 and free())
save()

local function aim(x,z,h,run)
  local sx,sy=Walk.project(f,x,z,h)
  Walk.tap(host,sx,sy)
  T(run and "B" or 0)
  local route=assert(host.route)
  assert(route.x==x and route.z==z and route.run==run)
  for _=1,380 do
    if not host.route then break end
    T()
  end
  assert(not host.route)
  if run then
    assert(has(c.BLACK_EVENT) and f.x==18 and f.z==14,"did not run onto the edge")
  else
    F(32)
    assert(f.x==x and f.z==z and f.height==h,"wrong sand tile")
    if h~=-16 then assert(free() and not route.key,"edge treated as a pit") end
  end
end
local function landing()
  F(500)
  assert(free() and f.zone==161 and f.x==15 and f.z==11)
end
aim(16,14,-12,false)
aim(14,16,-4,false)
aim(17,16,-12,false)
S("edge")
aim(16,15,-16,false)
landing()
S("centre")
T(0,c.BLACK_LOAD)
F(380)
assert(free() and f.zone==160 and f.x==19)
aim(16,14,-12,true)
landing()
S("running")
print("Relic Castle edge, centre and B+tap passed")
