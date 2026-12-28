-- Use BLACK_CONTINUE=1 with an isolated checkpoint at the middle of
-- Driftveil Drawbridge or inside Cold Storage before the first ice sheet.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
assert(free(),"expected a quiet field")

local function aim(x,z,h,offset)
  local sx,sy=Walk.project(f,x,z,h)
  sy=sy-(offset or 0)
  assert(sx>=0 and sx<256 and sy>=0 and sy<192,"tap was off-screen")
  Walk.tap(host,sx,sy)
  T()
  local route=assert(host.route,"tap missed")
  for _=1,680 do
    if not host.route then break end
    T()
  end
  assert(not host.route,"route did not settle")
  F(35)
  return route
end

if f.zone==253 then
  go(207,50)
  local gate=aim(212,50)
  assert(gate.key and gate.z==50 and not gate.use,"missed south edge of seven-tile gate")
  F(155)
  assert(free() and f.zone==329 and f.z==433)
  assert(aim(329,433,4).key)
  F(166)
  assert(free() and f.zone==253)
  go(205,48)
  T(0,c.BLACK_INSPECT+c.BLACK_PICK)
  local x,z,key
  for tx,tz,id in core:inspect():gmatch("object %d+ 2 (%d+) (%d+) %d+ pick (%d+)") do
    if math.abs(tonumber(tx)-f.x)<=6 then x,z,key=tx,tz,id break end
  end
  assert(x,"bridge walker missing")
  local target=aim(tonumber(x),tonumber(z),nil,14)
  assert(target.person and target.key==tonumber(key))
  assert(has(c.BLACK_EVENT),"walker did not respond")
  S("walker")
  print("Driftveil gates and walker passed")
else
  assert(f.zone==192,"use Cold Storage")
  go(8,25)
  assert(f.x==8 and f.z==25)
  local function slide(x,z,landingX,landingZ)
    local route=aim(x,z)
    assert(route.ice and free() and f.x==landingX and f.z==landingZ,"wrong ice landing")
  end
  slide(8,20,8,15)
  slide(8,19,8,24)
  slide(8,20,8,15)
  slide(10,15,12,15)
  S("ice")
  print("Cold Storage ice taps passed")
end
