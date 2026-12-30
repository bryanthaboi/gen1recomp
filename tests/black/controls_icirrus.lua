-- Use isolated saves at the entrance and after each trainer battle.
-- All coordinates below are pen pixels on the upper DS screen.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
assert(free() and f.zone==114)

local function aim(sx,sy,x,z,h,wait)
  Walk.tap(host,sx,sy)
  T()
  local route=assert(host.route,"tap missed")
  for _=1,680 do
    if not host.route then break end
    T()
  end
  assert(not host.route,"route did not settle")
  F(wait or 36)
  status()
  assert(free() and f.x==x and f.z==z and f.height==h,"wrong landing")
  return route
end

local function switch(sx,sy,x,z,h,before,after)
  local function present(key)
    T(0,c.BLACK_INSPECT+c.BLACK_PICK)
    return core:inspect():find(" pick "..key.." ",1,true)
  end
  assert(present(before) and not present(after),"wrong initial ramp")
  assert(aim(sx,sy,x,z,h,190).key,"missed switch")
  assert(not present(before) and present(after),"switch did not rotate ramp")
end

local function challenge(sx,sy,x,z)
  Walk.tap(host,sx,sy)
  for _=1,1300 do
    T()
    if not host.route then break end
  end
  F(44)
  status()
  assert(not host.route and has(c.BLACK_EVENT) and f.x==x and f.z==z,"missed trainer")
end

if f.x==18 and f.z==63 then
  aim(112,38,11,58,0,180)
  assert(aim(211,97,22,58,0).ice)
  challenge(143,37,24,57)
elseif f.x==24 and f.z==57 then
  switch(112,47,23,53,0,2147484048,2147484049)
  aim(54,95,22,47,0,180)
  challenge(240,81,23,47)
elseif f.x==23 and f.z==47 then
  aim(246,55,29,47,48)
  aim(194,107,45,47,48,180)
  challenge(159,92,46,47)
elseif f.x==46 and f.z==47 then
  assert(aim(222,115,52,48,48).ice)
  challenge(226,18,55,39)
elseif f.x==55 and f.z==39 then
  switch(205,128,59,41,48,2147484050,2147484051)
  aim(47,126,48,39,48,180)
  aim(13,57,42,38,88)
  aim(44,91,25,38,96,185)
  challenge(95,73,24,37)
elseif f.x==24 and f.z==37 then
  challenge(7,10,14,30)
elseif f.x==14 and f.z==30 then
  switch(146,82,15,29,96,2147484052,2147484054)
  aim(225,58,21,26,96,180)
  aim(71,12,17,19,108)
  challenge(127,23,17,15)
else error("unexpected checkpoint") end
S("landing")
print("Icirrus taps passed")
