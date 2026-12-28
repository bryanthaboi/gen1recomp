-- Two independent post4 copies, both at Nimbasa's Center with C-Gear off.
-- Run in the muted QA container. Check actual LCD choices and the
-- touch-to-map transform without recording or displaying images.
assert(peer and os.getenv("BLACK_CONTINUE")=="1")
assert(home:find("/controls%-") and peer.paths.profile:find("/controls%-"))
local Single=require("src.core.game5.native.Single")
local function display(label,id,lcd)
  T(0,c.BLACK_VIDEO+c.BLACK_DETAILS)
  local view=Single.get(host)
  assert(f.overlay==id and view.index==lcd,label)
  return view.layout
end
local function mapped(layout,x,y)
  local screen,sx,sy,action=Single.map(layout,x,y)
  assert(screen==2 and not action,"unreachable LCD control")
  return sx,sy
end
local function checkMap(label)
  local layout=display(label,21,1)
  assert(bit.band(f.flags,c.BLACK_FIELD_MODE_MASK)==3*2^20)
  assert(Single.map(layout,128,96)==1,"field obscured")
  local sx,sy=mapped(layout,192,185)
  assert(sx==192 and sy==185,"mission timer cropped")
  sx,sy=mapped(layout,208,42)
  assert(sx==128 and sy==128,"Nimbasa hit position")
  return sx,sy
end
local function checkMonolith(label)
  local layout=display(label,71,2)
  assert(select(4,Single.map(layout,194,12))=="other","missing Details")
  Single.toggle(host)
  assert(Single.get(host).index==1)
  Single.toggle(host)
  assert(Single.get(host).index==2)
  return layout
end
local function back()
  assert(M(2400,"B",14,free),"still in conversation")
  F(15)
end
local function advance(n)
  P("A")
  F(n or 110)
end
F(355)
for _=1,2 do
  assert(free() and f.zone==62 and f.x==406 and f.z==468)
  tap(221,171);F(130);tap(211,60);F(340)
  P("A");tap(129,45);F(590)
  swap()
end
F(340)
assert(f.radio_heard>0 and peer.frame.radio_heard>0)
tap(192,127);F(80);tap(77,59);F(159);advance(530);back()
assert(f.zone==279)
checkMap("Own world")
F(80,"U");F(45);advance()
local question=display("Bridge directions",21,1)
assert(has(c.BLACK_FIELD_TEXT) and Single.map(question,195,174)==1)
back()
go(49,30)
F(119,"R")
for _=1,24 do
  F(55)
  if peer.frame.radio_state==10 and f.radio_children>0 then break end
end
F(180)
assert(f.radio_children>0 and peer.frame.radio_state==10,"no partner")
checkMap("Bridge")
F(174,"R");F(145)
display("Connected",21,1)
assert(has(c.BLACK_FIELD_TEXT))
advance(99)
assert(free() and f.x>=64)
go(95,30);F(80,"U");F(26);advance(94);advance(112)
tap(mapped(checkMonolith("Entrée"),114,58))
F(80);advance()
checkMonolith("Mission information")
assert(core:inspect():find("SUPPORT MISSION",1,true))
advance(75)
tap(mapped(checkMonolith("Mission choice"),121,142))
F(80);advance(235)
M(600,"B",14)
local deadline=os.time()+22
repeat F(64) until free() or os.time()>=deadline
assert(free() and f.zone==279,"countdown still active")
F(72)
tap(checkMap("Timed mission"))
F(260)
assert(free() and f.zone==289 and peer.frame.zone==62,"wrong city")
checkMap("Nimbasa")
assert(f.radio_dropped==0 and peer.frame.radio_dropped==0)
print("Entralink, Entrée mission details and mapped Nimbasa touch passed")
