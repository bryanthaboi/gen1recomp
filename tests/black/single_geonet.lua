-- Castelia Center, unregistered, on a private copy of virtual-chatot.
-- Do not confirm a location or write a save.
assert(os.getenv("BLACK_CONTINUE")=="1")
local Single=require("src.core.game5.native.Single")
local ffi=require("ffi")
local function display()
  T(0,c.BLACK_VIDEO)
  return Single.get(host)
end
local function state(n,advance)
  local function ready() return f.overlay==219 and f.sub==n end
  assert(ready() or M(700,advance and "A" or 0,23,ready),
    ("expected Geonet %d, saw %d/%d"):format(n,f.overlay,f.sub))
  F(15)
  local v=display()
  assert(ready())
  print("Geonet",n,v.index,f.choice_rows,f.choice_count,f.choice_scroll,f.choice_cursor)
  if n==17 then return v.layout end
  assert(v.index==1 and has(c.BLACK_FIELD_CHOICE) and f.choice_rows>0)
  return v.layout
end
local function choose(x,y,target)
  local lcd,sx,sy,action=Single.map(display().layout,x,y)
  assert(lcd==1 and not action)
  Single.choice(host,f,0,sy)
  assert(not host.choiceTap)
  Single.choice(host,f,sx,sy)
  assert(host.choiceTap and host.choiceTap.index==target,
    ("wrong Geonet row at %d,%d in %d,%d %dx%d, expected %d"):format(
      sx,sy,8*f.choice_x,8*f.choice_y,8*f.choice_w,8*f.choice_h,target))
  for _=1,100 do
    local k=Single.choiceKeys(host,f)
    if k==1 then
      assert(f.choice_scroll+f.choice_cursor==target)
      T(1)
      F(8)
      return
    end
    assert(host.choiceTap,"list closed during tap")
    T(k)
  end
  error("cursor did not reach requested row")
end
local function page(layout,x,key)
  local _,_,_,action=Single.map(layout,x,133)
  assert(action==key)
  P(action=="left" and "L" or "R")
end

F(380)
assert(free() and f.zone==41)
obj(24)
F(135)
state(4,true)
choose(177,111,1) -- Register
state(6,true)
choose(214,112,0)
local list=state(9)
page(list,202,"right")
assert(f.choice_scroll+f.choice_cursor==7,"Next")
page(list,54,"left")
assert(f.choice_scroll+f.choice_cursor==0,"Prev")
choose(93,110,6) -- a country with a second list
state(12)
choose(93,35,1)
state(15,true)
choose(214,128,1) -- decline, never register
state(4)
choose(180,96,0)
local globe=state(17)
assert(globe.base==2)
local function pixels()
  return ffi.string(core.bottom+4*256*50,4*256*82)
end
local before=pixels()
local lcd,u,v,action,stroke=Single.map(globe,128,72)
assert(lcd==2 and u==128 and v==96 and not action)
for i=0,36 do
  lcd,u,v=Single.map(globe,128+i,72,stroke)
  assert(lcd==2 and v==96)
  T(0,0,u,v)
end
F(10)
assert(display().index==2 and before~=pixels(),"globe did not rotate")
assert(select(4,Single.map(globe,119,164))=="other")
Single.toggle(host)
assert(Single.get(host).index==1)
assert(select(4,Single.map(Single.get(host).layout,119,164))=="other")
Single.toggle(host)
lcd,u,v=Single.map(Single.get(host).layout,198,134)
assert(lcd==2 and u>=184 and v>=168)
tap(u,v)
state(4)
choose(189,128,2)
assert(M(500,0,20,free) and f.zone==41)
print("Geonet lists, decline, globe drag, area details and Quit passed")
