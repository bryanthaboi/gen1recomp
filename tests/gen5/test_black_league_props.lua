-- Focused tests for League room mechanisms in zones 141..143 (kind=8 only; #4731).
-- Synthetic checks run without BLACK_ROM (CI-safe).
-- Prepared IRBO checks verify exact prop lookup, clip frame counts, and distinct
-- script sequences for zones 141 (Caitlin), 142 (Grimsley), and 143 (Marshal).
package.path="src/?.lua;src/?/init.lua;tests/?.lua;tests/?/init.lua;"..package.path

local passed,failed=0,0
local function check(ok,msg)
  if ok then passed=passed+1
  else failed=failed+1; io.stderr:write("FAIL: "..msg.."\n") end
end

local LeagueProps=require("src.core.game5.field.LeagueProps")

-- 1. Synthetic checks (no BLACK_ROM required)
check(LeagueProps.uses(141,8) and LeagueProps.uses(142,8) and LeagueProps.uses(143,8),
  "uses matches zones 141..143 kind=8")
check(not LeagueProps.uses(140,8) and not LeagueProps.uses(141,7) and not LeagueProps.uses(137,8),
  "uses excludes zone 140, kind=7 return pads, and courtyard")
check(LeagueProps.frame(nil,{map="zone:141"},103,13,1.0)==0,"idle prop rests at frame 0")

local mockField={leagueProps={[120]={map="zone:141",id=120,mode="loop",clip=0,frames=601,started=2.0}}}
local fLoop,cLoop=LeagueProps.frame(mockField,{map="zone:141"},120,601,2.0+605/30)
check(fLoop==4 and cLoop==0,"loop wraps cleanly at 30 Hz ("..tostring(fLoop)..")")
check(LeagueProps.frame(mockField,{map="zone:142"},120,601,2.5)==0,"wrong map does not leak active prop")

local romPath=os.getenv("BLACK_ROM")
if not romPath or romPath=="" then
  print(string.format("PASS synthetic %d/%d (set BLACK_ROM for prepared IRBO LeagueProps checks)",passed,passed+failed))
  os.exit(failed==0 and 0 or 1)
end

-- 2. Prepared IRBO fixture checks (read-only ROM, in-memory love_stub)
_G.love=require("tests.love_stub")
_G.love.audio=nil
local f=assert(io.open(romPath,"rb"))
local rom=f:read("*a")
f:close()

local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Binary=require("src.import.gen5.Binary")
local cart=assert(Cart.open(rom))
local field=Field.new(cart)

-- 2a. Verify exact IRBO prop lookups and clip frame counts across zones 141, 142, 143
local expected={
  {141,8,16, 103, 1, 4, {[0]=13}},
  {141,24,16, 120, 1, 1, {[0]=601}},
  {141,16,8, 121, 2, 1, {[0]=13,[1]=13}},
  {142,16,8, 125, 1, 1, {[0]=21}},
  {142,8,16, 128, 2, 1, {[0]=81,[1]=21}},
  {142,24,16, 117, 1, 2, {[0]=691}},
  {143,24,16, 122, 1, 1, {[0]=41}},
}
for _,e in ipairs(expected) do
  local prop=LeagueProps.lookup(field,e[1],8,e[2],e[3])
  check(prop and prop.id==e[4],
    string.format("z%d (%d,%d) resolves id=%d (got %s)",e[1],e[2],e[3],e[4],tostring(prop and prop.id)))
  if prop then
    check(prop.clipCount==e[5] and prop.trackCount==e[6],
      string.format("id=%d clips=%d tracks=%d",e[4],prop.clipCount,prop.trackCount))
    for slot,wantF in pairs(e[7]) do
      check(prop.clips[slot] and prop.clips[slot].frames==wantF,
        string.format("id=%d clip[%d] frames=%s want=%d",e[4],slot,tostring(prop.clips[slot] and prop.clips[slot].frames),wantF))
    end
  end
end

-- Confirm kind=7 return pad is NOT matched by LeagueProps (owned by combat League.lua #4223)
check(LeagueProps.lookup(field,141,7,18,8)==nil,"kind=7 pad excluded from LeagueProps")
check(LeagueProps.lookup(field,141,8,18,8)==nil,"pad coordinates do not falsely match kind=8")

-- Confirm Scene.lua propBank helper LeagueProps.clips decodes all 7 indoor props cleanly
for _,pair in ipairs({{51,{103,120,121}},{52,{117,125,128}},{53,{122}}}) do
  local r=Binary.reader(cart:member("a/2/3/0",pair[1]))
  local count=r.u16(2)/2
  local byId={}
  for i=0,count-1 do
    local at=r.u32(4+i*4)
    byId[r.u16(at)]=at+16
  end
  for _,id in ipairs(pair[2]) do
    local bundle=LeagueProps.clips(r,byId[id],id,true)
    local btpOnly=(id==120 or id==121)
    check(bundle and bundle.leagueClips[0]~=nil and (btpOnly and (bundle.pattern~=nil and bundle.scripted==nil)
      or (not btpOnly and bundle.motion~=nil and bundle.scripted==id)),
      "LeagueProps.clips builds safe bundle for bank "..pair[1].." id "..id)
  end
end

local function makeContext(zoneId)
  local vars={}
  local g={
    time=5.0,
    mode="script",
    since=4.0,
    field=field,
    player={map="zone:"..zoneId,x=15,y=13,dir="up",flags={},vars={},services={objects={}}},
  }
  local s={
    g=g,
    zone={id=zoneId},
    vars=vars,
    write=function(_,dest,val) vars[dest]=val end,
  }
  return g,s
end

-- 2b. Zone 141 (Caitlin) e2 full sequence: two distinct handles (0x8020 id103 + 0x8021 id121 clip 1) + 0x12e loop (id120 & id121)
do
  local g,s=makeContext(141)
  local co=coroutine.create(function()
    local h0=LeagueProps.acquire(s,0x8020,8,8,16)
    check(LeagueProps.hasHandle(s,h0),"z141 h0 registered")
    LeagueProps.play(s,h0,0)
    LeagueProps.hold(s,h0) -- 0x12c holds at frame 0 before 0x1a2
    check(LeagueProps.frame(field,g.player,103,13,g.time+1.0)==0,"z141 0x12c freezes id103 at frame 0")
    -- After 0x1a2: 0x12e(8,24,16) loops id120; 0x129(h0,0) -> 0x12a -> 0x128
    local loopId,loopF=LeagueProps.loop(s,8,24,16)
    check(loopId==120 and loopF==601,"z141 0x12e starts id120 601f loop")
    LeagueProps.play(s,h0,0)
    LeagueProps.wait(s,h0)
    LeagueProps.releaseHandle(s,h0)
    check(not LeagueProps.hasHandle(s,h0),"z141 h0 released after 0x128")
    -- Second handle 0x8021 on id121 (16,8): 0x129(h1, 1) -> 0x12a -> 0x128 -> 0x12e(8,16,8)
    local h1=LeagueProps.acquire(s,0x8021,8,16,8)
    check(h1~=h0,"distinct handle allocated for 0x8021")
    LeagueProps.play(s,h1,1)
    LeagueProps.wait(s,h1)
    LeagueProps.releaseHandle(s,h1)
    local loop2Id,loop2F=LeagueProps.loop(s,8,16,8)
    check(loop2Id==121 and loop2F==13,"z141 0x12e switches id121 to clip 0 13f loop")
    return "ok141"
  end)
  assert(coroutine.resume(co))
  check(math.abs(g.duration-13/30)<1e-6,"z141 id103 0x12a waits 13/30s")
  g.time=g.time+g.duration
  assert(coroutine.resume(co))
  check(LeagueProps.frame(field,g.player,103,13,g.time)==12,"z141 id103 rests at final frame 12")
  check(math.abs(g.duration-13/30)<1e-6,"z141 id121 clip 1 0x12a waits 13/30s")
  g.time=g.time+g.duration
  local ok,ret=coroutine.resume(co)
  check(ok and ret=="ok141","z141 complete sequence passes")
  local f120=LeagueProps.frame(field,g.player,120,601,g.time+5.0)
  check(f120>0,"z141 id120 loop keeps advancing")
  LeagueProps.clear(g)
end

-- 2c. Zone 142 (Grimsley) e2 + e6: id125 (21f once), id128 (81f loop), id117 (0x12b snap end 690)
do
  local g,s=makeContext(142)
  local co=coroutine.create(function()
    local h=LeagueProps.acquire(s,0x8020,8,16,8)
    LeagueProps.play(s,h,0)
    LeagueProps.hold(s,h)
    LeagueProps.play(s,h,0)
    LeagueProps.wait(s,h)
    LeagueProps.releaseHandle(s,h)
    local lId,lF=LeagueProps.loop(s,8,8,16)
    check(lId==128 and lF==81,"z142 0x12e starts id128 81f loop")
    local sId,sEnd=LeagueProps.snapEnd(s,8,24,16)
    check(sId==117 and sEnd==690,"z142 e6 0x12b snaps id117 to end frame 690")
    return "ok142"
  end)
  assert(coroutine.resume(co))
  check(math.abs(g.duration-21/30)<1e-6,"z142 id125 0x12a waits 21/30s")
  g.time=g.time+g.duration
  local ok,ret=coroutine.resume(co)
  check(ok and ret=="ok142","z142 complete sequence passes")
  check(LeagueProps.frame(field,g.player,117,691,g.time+10)==690,"z142 id117 holds at frame 690")
  LeagueProps.clear(g)
end

-- 2d. Zone 143 (Marshal) e2: id122 (24,16) 41f once + hold + abort cleanup check
do
  local g,s=makeContext(143)
  local co=coroutine.create(function()
    local h=LeagueProps.acquire(s,0x8020,8,24,16)
    LeagueProps.play(s,h,0)
    LeagueProps.hold(s,h)
    LeagueProps.play(s,h,0)
    LeagueProps.wait(s,h)
    LeagueProps.releaseHandle(s,h)
    return "ok143"
  end)
  assert(coroutine.resume(co))
  check(math.abs(g.duration-41/30)<1e-6,"z143 id122 0x12a waits 41/30s")
  g.time=g.time+g.duration
  local ok,ret=coroutine.resume(co)
  check(ok and ret=="ok143","z143 complete sequence passes")
  check(LeagueProps.frame(field,g.player,122,41,g.time)==40,"z143 id122 rests at frame 40")
  LeagueProps.clear(g)
  check(field.leagueProps==nil,"LeagueProps.clear cleans active prop state")
end

print(string.format("PASS prepared IRBO LeagueProps %d/%d (z141/142/143 kind=8 lookup, clips, 0x127..0x12e)",
  passed,passed+failed))
os.exit(failed==0 and 0 or 1)
