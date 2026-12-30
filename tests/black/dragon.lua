-- Isolated Opelucid Gym saves at the entrance and after trainer fights.
-- Trigger a paw from the arrow by walking into it. No puzzle state writes.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
assert(free() and f.zone==121)
local function aim(sx,sy,x,z,h,event)
  Walk.tap(host,sx,sy)
  T()
  local route=assert(host.route,"tap missed")
  for _=1,2900 do
    if not host.route then break end
    T()
  end
  assert(not host.route)
  F(35)
  if event=="paw" then
    assert(route.hop and has(c.BLACK_EVENT),"missed paw")
    for _=1,750 do
      if free() then break end
      T()
    end
    F(12)
  end
  status()
  assert((event=="trainer" and has(c.BLACK_EVENT)) or (event~="trainer" and free()))
  assert(f.x==x and f.z==z and (not h or f.height==h),"unexpected landing")
  return route
end
if f.x==27 and f.z==50 then
  aim(128,18,27,43,0)
  aim(112,35,27,39,0,"trainer")
elseif f.x==27 and f.z==39 then
  aim(240,96,33,39,0)
  aim(211,186,37,44,0)
  aim(243,96,43,44,8)
  aim(114,23,1,0,1)
  aim(175,29,0,0,4)
  assert(aim(208,57,52,29,0).ledge)
  aim(127,23,53,24,0,"trainer")
elseif f.x==53 and f.z==24 then
  aim(40,59,47,22,-16,"paw")
  aim(30,99,0,0,18)
  aim(13,88,34,22,0,"trainer")
elseif f.x==34 and f.z==22 then
  aim(165,88,37,22,-16,"paw")
  aim(210,98,41,22,0)
  aim(146,15,1,0,8)
  aim(127,10,2,0,10)
  aim(127,10,7,0,10)
  aim(240,15,50,0,96)
  aim(191,185,53,5,96)
  aim(129,185,53,10,96)
  aim(128,185,53,15,96)
  aim(128,185,53,19,96,"trainer")
elseif f.x==53 and f.z==19 then
  aim(13,115,47,20,96)
  aim(11,97,40,20,96)
  aim(128,184,40,25,96)
  aim(16,131,34,27,104)
  aim(109,91,32,27,80,"paw")
  aim(30,99,0,0,52)
  aim(13,88,0,0,41,"trainer")
elseif f.x==0 and f.z==0 and f.height==41 then
  aim(10,109,25,34,96)
  aim(13,96,19,34,96)
  aim(159,5,22,27,80,"paw")
  aim(68,157,24,9,0,"trainer")
elseif f.x==24 and f.z==9 then
  aim(127,185,24,14,0)
  aim(127,185,24,19,0)
  aim(127,185,24,24,0)
  aim(50,188,20,29,0)
  aim(89,88,17,29,-16,"paw")
elseif f.x==17 and f.z==29 then
  -- The second jump requires circling back up to the same arrow.
  aim(149,77,17,29,-16,"paw")
  aim(31,96,1,0,26)
  aim(13,77,3,29,0,"trainer")
elseif f.x==3 and f.z==29 then
  aim(191,77,7,29,-16,"paw")
  aim(220,95,0,0,34)
  aim(127,179,1,0,27)
  aim(127,179,1,0,28)
  aim(127,179,7,0,32)
  aim(127,153,3,0,29)
  aim(231,156,17,51,96)
  aim(242,71,24,49,96)
  aim(216,24,0,0,77)
  aim(169,29,0,0,40)
  aim(224,149,36,41,96)
  aim(221,91,39,41,96,"trainer")
elseif f.x==39 and f.z==41 then
  aim(143,16,40,34,96)
  aim(23,5,32,27,80,"paw")
  aim(34,8,0,0,44)
  aim(127,10,2,0,46)
  aim(127,10,7,0,46)
  aim(127,10,27,5,192)
  aim(127,40,27,3,192,"trainer")
  T(0,c.BLACK_DETAILS)
  assert(core:inspect():find("Leader, Drayden",1,true))
else error("unexpected checkpoint") end
S("landing")
print("Opelucid taps passed")
