-- Castelia Gym, one tile below the first honey wall.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
assert(free() and f.zone==29 and f.x==32 and f.z==34)
local function cross(z)
  local x,y=Walk.project(f,32,z)
  assert(x and y>0 and y<192,"tile outside view")
  Walk.tap(host,x,y)
  local pushing,walk=0,0
  for _=1,460 do
    T()
    if has(c.BLACK_EVENT) and r.buttons~=0 then pushing=pushing+1 end
    if not host.route then break end
    walk=walk+1
  end
  F(45)
  print("cross",z,f.x,f.z,pushing,walk)
  S("cross-"..z)
  assert(not host.route and free() and f.x==32 and f.z==z and pushing>50)
end
cross(31)
cross(35)
print("Castelia honey walls passed")
