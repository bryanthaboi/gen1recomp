-- Mistralton Gym. Use a checkpoint inside the lobby or after any of
-- the four trainer interruptions along this route. Only screen taps
-- initiate movement, including when a cannon is used from both sides.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
assert(free() and f.zone==108)

local function aim(sx,sy,x,z,height,flight)
  Walk.tap(host,sx,sy)
  assert(host.route,"no route")
  local airborne=false
  for _=1,950 do
    T()
    if has(c.BLACK_CANNON) then airborne=true end
    if not host.route and free() and (not flight or airborne) then break end
  end
  F(35)
  status()
  assert(not host.route and free() and f.x==x and f.z==z and f.height==height,"wrong landing")
  assert(not flight or airborne,"cannon did not fire")
end
local function fire(sx,sy,x,z,height) aim(sx,sy,x,z,height,true) end
if f.x==15 and f.z==40 then
  aim(127,23,15,33,0)
  fire(128,39,15,19,32)
  fire(29,93,3,19,64)
  fire(237,94,21,19,32)
elseif f.x==23 and f.z==18 then
  aim(211,137,26,22,64)
  aim(133,181,26,27,64)
  fire(26,120,10,29,64)
elseif f.x==5 and f.z==28 then
  fire(211,58,10,13,64)
  fire(231,66,25,13,64)
elseif f.x==19 and f.z==13 then
  fire(41,67,5,13,64)
elseif f.x==15 and f.z==6 then
  fire(128,24,15,32,0)
elseif f.x==2 and f.z==6 then
  fire(201,88,5,34,96)
  fire(173,96,26,36,96)
  fire(128,45,26,4,96)
  fire(80,108,15,6,160)
  -- The leader's sprite overlaps the return cannon.
  Walk.tap(host,128,69)
  T()
  assert(host.route and host.route.person)
  for _=1,90 do
    T()
    if has(c.BLACK_EVENT) and not host.route then break end
  end
  assert(has(c.BLACK_EVENT) and not host.route,"failed to talk to Skyla")
  F(65)
else error("use the entrance or a trainer checkpoint") end
S("landing")
print("Mistralton cannon taps passed")
