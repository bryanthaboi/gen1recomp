-- Muted, offline postgame copy in Nuvema Town, C-Gear initially off.
local Single=require("src.core.game5.native.Single")
local function display()
  T(0,c.BLACK_VIDEO)
  return Single.get(host).layout
end
local function mapped(layout,x,y)
  local lcd,sx,sy,action=Single.map(layout,x,y)
  assert(lcd==2 and sx==x and sy==y and not action,
    ("native touch obscured at %d,%d in %d/%d"):format(x,y,f.overlay,f.sub))
  return sx,sy
end
local function touch(x,y,wait)
  local sx,sy=mapped(display(),x,y)
  tap(sx,sy)
  F(wait)
end
local function gear()
  assert(free() and select(4,Single.map(display(),30,180))=="other")
  Single.toggle(host)
  assert(Single.get(host).layout.base==2)
end
local function survey(sub)
  local layout=display()
  assert(f.overlay==217 and f.sub==sub and layout.base==2)
  for y=168,191 do
    for x=216,239 do mapped(layout,x,y) end
    if sub==3 then mapped(layout,159,y) end
  end
  assert(select(4,Single.map(layout,185,180))=="other")
end

F(380)
assert(f.zone==389 and has(c.BLACK_CGEAR))
gear()
touch(224,166,135)
touch(197,58,344)
P("A A A",4,9)
touch(129,45,847)
gear()
touch(34,169,160)
survey(1)
touch(115,118,180)
survey(3)
touch(159,178,180)
survey(3)
touch(219,179,140)
survey(1)
touch(219,179,205)
gear()
touch(106,168,166)
assert(bit.rshift(bit.band(f.flags,c.BLACK_FIELD_MODE_MASK),20)==4)
touch(235,179,184)
gear()
touch(93,108,140)
assert(f.overlay==123)
touch(118,73,173)
mapped(display(),194,76)
touch(195,104,115) -- Decline the save before any login.
touch(218,175,160)
assert(free() and f.zone==389)
print("Survey Radar, Tag Log and Game Sync cancellation mapped correctly")
