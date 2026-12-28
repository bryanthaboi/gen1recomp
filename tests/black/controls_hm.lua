-- Use a copy of a save on the north bank of Route 6 with Surf and
-- Repel active, or in Mistralton Cave before the first boulder.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
assert(free())

local function aim(x,y)
  Walk.tap(host,x,y)
  T()
  local route=assert(host.route,"tap missed")
  for _=1,680 do
    if not host.route then break end
    T()
  end
  assert(not host.route,"input held after tap")
  F(45)
  return route
end

local function confirm(move)
  assert(has(c.BLACK_EVENT))
  T(0,c.BLACK_DETAILS)
  assert(core:inspect():lower():find(move),"expected "..move.." prompt")
  S(move)
  assert(auto(1300))
  F(20)
end

if f.zone==331 then
  assert(f.x==128 and f.z==357)
  aim(128,142)
  confirm("surf")
  assert(free() and f.x==128 and f.z==359 and f.height==-8)
  aim(232,99)
  assert(free() and f.x>128 and f.z==359 and f.height==-8)
  obj(1,false)
  F(100)
  assert(free() and f.x==150 and f.height==0)
  assert(aim(240,110).key)
  F(155)
  assert(free() and f.zone==333)
  print("Surf taps and landing passed")
else
  assert(f.zone==333 and f.x==2 and f.z==6)
  go(2,14)
  local key=assert(aim(146,92).key)
  confirm("strength")
  local function push(sx,sy,x,z)
    local route=aim(sx,sy)
    assert(route.key==key and route.hop,"expected a push")
    F(100)
    assert(free())
    T(0,c.BLACK_INSPECT+c.BLACK_PICK)
    local listing=core:inspect()
    if x then
      assert(listing:find(" 6 "..x.." "..z.." 0 pick "..key.." ",1,true),"wrong boulder position")
    else
      assert(not listing:find(" pick "..key.." ",1,true),"sunken boulder still blocks taps")
    end
  end
  push(146,92,4,14)
  go(3,14)
  push(146,92,5,14)
  go(5,13)
  push(138,106,5,15)
  go(5,14)
  push(138,106)
  aim(128,130)
  assert(free() and f.x==5 and f.z==16)
  print("Strength taps and hole crossing passed")
end
