-- Muted play.lua pair with BLACK_CONTINUE=1 and BLACK_PARTNER set.
-- Use fresh disposable post4 and castelia copies. Friend Code saves both.
local link=require("tests.black.cgear")
local Single=require("src.core.game5.native.Single")
link.start()
F(180)
local zones={f.zone,peer.frame.zone}
local function field(i)
  assert(free() and f.zone==zones[i] and has(c.BLACK_CGEAR),"did not return to C-Gear")
  assert(f.radio_dropped==0 and not has(c.BLACK_MIC_ACTIVE))
end
link.both(field)
link.activity(83,159) -- IR → Friend Code
F(1490)
link.both(function()
  T(0,c.BLACK_DETAILS)
  local tx,rx=core:inspect():match("infrared %d+ (%d+) (%d+)")
  assert(tonumber(tx)>0 and tonumber(rx)>0)
  assert(f.overlay==100 and f.radio_state==0,"Friend Code shutdown failed")
end)
link.touch(111,101,380)
link.both(field)

local function display()
  T(0,c.BLACK_VIDEO)
  assert(f.overlay==172)
  local view=Single.get(host)
  assert(view.layout.base==2)
  return view
end
local function mapped(view,x,y)
  local screen,u,v,action=Single.map(view.layout,x,y)
  assert(screen==2 and u==x and v==y and not action,"Xtransceiver touch displaced")
  return u,v
end
local function open()
  tap(190,122)
  F(151)
  assert(f.overlay==122)
  tap(185,55)
end
-- Keep the second C-Gear in the field until the first is calling.
open()
F(425)
tap(mapped(display(),110,16)) -- first friend
F(60)
tap(mapped(display(),75,179)) -- CALL FRIEND(S)
F(240)
assert(f.radio_state==9,"no outgoing call")
swap()
open()
F(760)
swap()
radio()
assert(f.radio_state==9 and f.radio_children~=0 and peer.frame.radio_state==10)
-- The radio can already be exchanging packets while the portraits and
-- names are still sliding into position. Wait for the settled call.
local function connected()
  for _=1,40 do
    local v=display()
    if v.layout[1] then
      F(90)
      return display()
    end
    F(9)
  end
  error("Xtransceiver did not finish connecting")
end
link.both(function(i)
  local view=connected()
  for j=1,2 do
    local p=assert(view.layout[j],"missing caller name")
    assert(p.screen==1 and p.y==176 and p.dx==40+(j-1)*88 and p.dw==nil)
    local ink=0
    for y=p.y,p.y+p.h-1 do
      for x=p.x,p.x+p.w-1 do
        if view:pixel(1,x,y)>225 then ink=ink+1 end
      end
    end
    assert(ink>15,"empty caller name")
  end
  local x,y=mapped(view,128,146) -- push to talk
  mapped(view,28,66)
  mapped(view,220,66)
  mapped(view,244,180)
  assert(not has(c.BLACK_MIC_ACTIVE) and r.mic_count==0)
  local active,sent,heard=0,f.radio_sent,peer.frame.radio_heard
  for _=1,240 do
    if i==1 then T("A") else T(0,0,x,y) end
    if has(c.BLACK_MIC_ACTIVE) then active=active+1 end
    if active>=30 then break end
  end
  -- The game sends ADPCM packets, waits for playback and hands the
  -- speaker marker back before another player can press talk.
  F(1200)
  print("Xtransceiver silent microphone frames",i,active)
  assert(active>=30 and not has(c.BLACK_MIC_ACTIVE),"push-to-talk failed")
  assert(f.radio_sent>sent and peer.frame.radio_heard>heard)
end)
tap(mapped(display(),244,180))
F(91)
local confirm=display()
assert(#confirm.layout==0 and confirm:pixel(2,128,8)>200,"hidden hang-up message")
tap(mapped(confirm,219,61))
F(190)
swap()
assert(#display().layout==0,"hidden call-ended message")
P("A")
F(310)
swap()
radio()
link.both(field)
print("IR registration, two-way Audio Only call, single-screen names and hang-up passed")
