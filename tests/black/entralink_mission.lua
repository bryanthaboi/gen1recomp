-- Shared steps for the visitor and host saved by entralink.lua.
-- Both profiles must be disposable. Only the cartridge writes the saves.
local link=require("tests.black.cgear")
local Single=require("src.core.game5.native.Single")
local mission={}
assert(peer and os.getenv("BLACK_CONTINUE")=="1")
assert(home:match("/entralink%-") and peer.paths.profile:match("/entralink%-"))

function mission.text()
  T(0,c.BLACK_DETAILS)
  return core:inspect():match("text ([^\n]*)") or ""
end
function mission.expect(s)
  local text=mission.text()
  assert(text:find(s,1,true),"Expected "..s..", saw "..text)
end
function mission.display(screen)
  T(0,c.BLACK_VIDEO)
  local view=Single.get(host)
  assert(view.index==screen,"unexpected automatic LCD")
  return view.layout
end
local function touch(screen,x,y,n)
  local source,u,v,action=Single.map(mission.display(screen),x,y)
  assert(source==2 and not action,"unreachable Entralink control")
  tap(u,v)
  F(n)
end
local function back()
  assert(M(2400,"B",14,free),"still in a conversation")
  F(15)
end
mission.back=back
local function advance(n)
  P("A")
  F(n)
end
function mission.open(hostZone)
  F(790)
  link.both(function(i)
    assert(free() and has(c.BLACK_CGEAR))
    if i==2 and hostZone then assert(f.zone==hostZone)
    else assert(f.zone==62 and f.x==406 and f.z==468) end
  end)
  tap(192,127)
  F(80)
  tap(77,59)
  F(159)
  advance(530)
  back()
  F(70)
  assert(f.zone==279)
  go(49,30)
  F(119,"R")
  for _=1,24 do
    F(55)
    if peer.frame.radio_state==10 and f.radio_children>0 then break end
  end
  F(180)
  assert(f.radio_children>0 and peer.frame.radio_state==10,"no partner")
  F(174,"R")
  F(145)
  advance(99)
  assert(free() and f.x>=64)
  go(95,30)
  F(80,"U")
  F(26)
  advance(94)
  advance(112)
  assert(f.overlay==71)
  touch(2,114,44,148)
  mission.expect("select one of the six missions")
  advance(92)
end
function mission.begin(x,y)
  touch(2,x,y,60)
  local panel=mission.display(2)
  assert(select(4,Single.map(panel,194,12))=="other")
  Single.toggle(host)
  local details=Single.get(host)
  assert(details.index==1 and select(4,Single.map(details.layout,128,96))=="other")
  Single.toggle(host)
  touch(2,121,142,98)
  mission.expect("mission is starting")
  advance(230)
  M(470,"B",14)
  local deadline=os.time()+25
  repeat F(40) until free() or os.time()>=deadline
  assert(free() and f.zone==279,"countdown still active")
  F(62)
end
function mission.warp()
  touch(1,208,42,335)
  assert(free() and f.zone==289)
end
function mission.nimbasa()
  mission.warp()
  assert(peer.frame.zone==62)
  go(406,469)
  F(26)
  advance(217)
end
-- Read only the saved English Black bag, never the live memory of the
-- two workers. MyItem starts at 0x18400 and its medicine pocket at +0x7d8.
function mission.bag(id)
  local saved=assert(io.open(core.paths.profile.."/saves/pokeblack.sav","rb"))
  saved:seek("set",0x18400)
  local bag=saved:read(0x998)
  saved:close()
  for i=1,#bag,4 do
    local a,b,c,d=bag:byte(i,i+3)
    if a+256*b==id then return c+256*d end
  end
  return 0
end
function mission.finish(prize)
  -- The host can still be in the conversation while the result plays.
  swap()
  back()
  swap()
  assert(f.bgm==1324,"mission did not succeed")
  advance(179)
  mission.expect("Pass Orbs received: "..prize..".")
  advance(160)
  mission.expect("Black Lv. went up by 1")
  mission.home(prize)
end
function mission.home(prize,hostZone)
  local before=mission.bag(575)
  F(360)
  assert(f.zone==279)
  back()
  go(31,40)
  F(80,"D")
  F(99)
  P("A A",5,46)
  F(810)
  back()
  local function check(i)
    assert(free() and f.zone==(i==2 and hostZone or 62) and f.radio_dropped==0)
  end
  link.both(function(i)
    check(i)
    save()
  end)
  link.both(function()
    T(0,c.BLACK_LOAD)
    assert(f.save_status==3)
  end)
  F(760)
  link.both(check)
  assert(mission.bag(575)==before+prize,"unexpected Pass Orb balance after reload")
end
return mission
