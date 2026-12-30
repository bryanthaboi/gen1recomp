-- Fresh paired Castelia Center saves facing the Union Room reception.
-- Set BLACK_UNION_SPIN=1 for Spin Trade, with an Egg in each sixth slot.
local UNION_SPIN=UNION_SPIN or os.getenv("BLACK_UNION_SPIN")=="1"
local Single=require("src.core.game5.native.Single")
local both=require("tests.black.cgear").both
local function text()
  T(0,c.BLACK_DETAILS)
  return core:inspect():match("text ([^\n]*)") or ""
end
local function expect(s)
  local t=text()
  assert(t:find(s,1,true),"Expected "..s..", saw "..t)
end
local function target(name)
  T(0,c.BLACK_INSPECT)
  local id=core:inspect():match("object (%d+) [^\n]- "..name.."\n")
  assert(id,"missing "..name)
  obj(tonumber(id))
  F(20)
end
local function view()
  T(0,c.BLACK_VIDEO)
  return Single.get{native=core}
end
local function touch(x,y,wait)
  local lcd,u,v,action=Single.map(view().layout,x,y)
  assert(lcd==2 and u==x and v==y and not action,"hidden touch control")
  tap(u,v)
  F(wait or 0)
end

F(355)
both(function()
  assert(f.zone==41)
  target("receptionist, Union Room")
  M(1100)
  F(340)
  assert(f.zone==422)
end)
F(520)
target("HILBERT")
F(320)
swap()
F(112)
expect("has contacted you")
P("A A A",4,40)
F(50)
swap()
F(32)
expect("something you wanted to do")
P("A",4,32)
F(87)
assert(f.choice_count==6)
P(UNION_SPIN and "D D D D A" or "D D D A")
F(190)
swap()
expect(UNION_SPIN and "Spin Trade" or "draw something")
P("A A",4,43)
F(36)
swap()
F(450)
if UNION_SPIN then
  assert(f.overlay==137 and peer.frame.overlay==137)
  expect("When the group is ready")
  assert(select(4,Single.map(view().layout,54,170))=="a")
  swap()
  assert(select(4,Single.map(view().layout,54,170))=="b")
  swap()
  P("A")
  F(175)
  expect("Is this group OK?")
  local layout=view().layout
  assert(select(4,Single.map(layout,201,110))=="a")
  assert(select(4,Single.map(layout,201,128))=="b")
  P("A")
  F(330)
  both(function() touch(176,115) end)
  F(128)
  both(function() touch(193,133) end)
  F(470)
  both(function()
    local lcd,x,y=Single.map(view().layout,224,160)
    assert(lcd==2 and x==128 and y==96,"hidden spinner")
    tap(x,y)
  end)
  F(100)
else
  assert(f.overlay==23 and peer.frame.overlay==23)
  touch(60,171)
  touch(49,6)
  local layout=view().layout
  local stroke
  for x=50,156,2 do
    local lcd,u,v,action,p=Single.map(layout,x,96,stroke)
    assert(lcd==2 and not action)
    stroke=p
    T(0,0,u,v)
  end
  F(580)
  both(function()
    local r,g,b=view():pixel(2,67,96)
    assert(r>200 and g<70 and b<70,"missing shared red stroke")
  end)
  touch(224,175,100)
  expect("stop drawing")
  touch(196,67,220)
  expect("group will be disbanded")
  touch(192,69)
end

-- A client can briefly reach the field and then lose the connection.
-- Let the return settle without pressing A on a communication error.
for _=1,140 do
  if f.zone==422 and peer.frame.zone==422 then break end
  F(24)
end
F(550)
radio()
both(function()
  if f.zone~=422 or not free() then status();D("^text") end
  assert(f.zone==422 and free(),"failed to return to the Union Room")
  assert(f.radio_dropped==0)
end)
print(UNION_SPIN and "Spin Trade returned both players" or "Draw returned both players")
