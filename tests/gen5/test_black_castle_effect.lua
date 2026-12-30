-- Focused unit & prepared IRBO tests for CastleEffect (ov64 0x255..0x258; #4181).
-- Synthetic suite runs without BLACK_ROM (CI-safe).
-- Prepared IRBO suite verifies a/2/1/9 decode, #556 e11 +1ADE exact operands,
-- timing, SFX, interruption/abort restore, GPU release, and missing-archive guard.
package.path="src/?.lua;src/?/init.lua;tests/?.lua;tests/?/init.lua;"..package.path

local passed,failed=0,0
local function check(ok,msg)
  if ok then passed=passed+1
  else failed=failed+1; io.stderr:write("FAIL: "..msg.."\n") end
end

local CastleEffect=require("src.core.game5.field.CastleEffect")

-- 1. Synthetic checks (no BLACK_ROM required)
check(CastleEffect.archive=="a/2/1/9","archive is a/2/1/9")
check(CastleEffect.rate==30 and CastleEffect.burstFrames==46 and CastleEffect.waitFrame==5
  and CastleEffect.awakenFrames==306,"verified ov64 timing constants (30fps, 46f burst, wait f5, 306f awaken)")
check(CastleEffect.sfx.toss==1382 and CastleEffect.sfx.burst==1383,"verified ov64 SFX 1382/1383")
check(CastleEffect.sfx.awaken[1]==2000 and CastleEffect.sfx.awaken[2]==1996
  and CastleEffect.sfx.awaken[3]==1995 and CastleEffect.sfx.awaken[4]==2034,
  "verified ov64 0x23f awaken SFX 2000/1996/1995/2034")
check(type(CastleEffect.awaken)=="function" and type(CastleEffect.flash)=="function",
  "CastleEffect exposes awaken(g) and flash(field,time)")

local okAwBad,errAwBad=CastleEffect.awaken({field={cart={archive=function() error("missing") end}}})
check(not okAwBad and errAwBad==CastleEffect.missing,"awaken returns nil,missing on damaged/absent a/2/1/9")

local C={}
CastleEffect.install(C)
check(type(C[0x0255])=="function" and type(C[0x0256])=="function"
  and type(C[0x0257])=="function" and type(C[0x0258])=="function",
  "CastleEffect.install registers 0x255..0x258")

-- Missing archive fails cleanly with exact consumer message
local badField={cart={archive=function() error("missing a/2/1/9") end}}
local okAvail,errAvail=CastleEffect.available(badField)
check(not okAvail and errAvail==CastleEffect.missing,"missing a/2/1/9 reports clean consumer error")

-- Idempotent release when idle or aborted mid-effect (stops SFX, restores mode, frees GPU handles)
local released,stopped=0,{}
local fakeMesh={release=function() released=released+1 end}
local fakeImg={release=function() released=released+1 end}
local fakeG={
  mode="wipe",since=1.0,duration=0.5,
  audio={stopEffect=function(_,id) stopped[#stopped+1]=id end},
  field={
    castleEffect={phase="toss",sfx=1382,previousMode="script",previousSince=0.2},
    castleEffectScene={castleEffectMeshes={{mesh=fakeMesh}}},
    castleEffectResources={model={set={castleImages={a=fakeImg}}}},
  },
}
CastleEffect.release(fakeG)
check(fakeG.field.castleEffect==nil and fakeG.field.castleEffectScene==nil,"release clears active effect state")
check(fakeG.mode=="script" and fakeG.since==0.2 and fakeG.duration==nil,"release restores interrupted mode & clock")
check(released==2,"release frees cached mesh and pattern image handles")
check(#stopped==1 and stopped[1]==1382,"release stops active SFX on abort")
CastleEffect.release(fakeG)
check(released==2,"release is idempotent on repeat call")

local romPath=os.getenv("BLACK_ROM")
if not romPath or romPath=="" then
  print(string.format("PASS synthetic %d/%d (set BLACK_ROM for prepared IRBO CastleEffect checks)",passed,passed+failed))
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
local cart=assert(Cart.open(rom))
local field=Field.new(cart)

local res,err=CastleEffect.load(field)
check(res~=nil,"CastleEffect.load decodes IRBO a/2/1/9 cleanly: "..tostring(err))
check(res and res.joints.frames==46 and res.color.frames==46 and res.pattern.frames==46,
  "a/2/1/9[7..9] all 46 frames verified")
check(res and res.awaken and res.awaken.joints.frames==306 and res.awaken.color.frames==306
  and res.awaken.uv.frames==306 and res.awaken.pattern.frames==306,
  "a/2/1/9[0..4] all 306 frames verified")

-- Drive exact #556 e11 +0x1ADE sequence in a coroutine:
--   0x255(0, 16, 5, 6, 10, 20) -> 0x256(16, 5, 6) -> 0x258() -> (flash/reveal) -> 0x257()
local sounds,stops={},{}
local g={
  time=10.0,
  mode="script",
  since=9.0,
  field=field,
  player={map="zone:278",x=16,y=14,dir="up",flags={},vars={},services={objects={}}},
  audio={
    effect=function(_,id) sounds[#sounds+1]=id end,
    stopEffect=function(_,id) stops[#stops+1]=id end,
  },
}

local function makeScript(vals)
  local i=0
  return {g=g,value=function() i=i+1; return vals[i] end}
end

local co=coroutine.create(function()
  C[0x0255](makeScript({0,16,5,6,10,20}))
  C[0x0256](makeScript({16,5,6}))
  C[0x0258](makeScript({}))
  -- Simulate white flash + actor 5 reveal taking 0.25s while burst continues playing
  g.time=g.time+0.25
  C[0x0257](makeScript({}))
  return "done"
end)

-- Step 1: 0x255 starts toss (20 frames = 20/30s) and yields
local ok1=coroutine.resume(co)
check(ok1 and coroutine.status(co)=="suspended","0x255 blocks via Scenes.timed")
check(g.mode=="wipe" and math.abs(g.duration-20/30)<1e-6,"0x255 duration is 20/30s")
check(#sounds==1 and sounds[1]==1382,"0x255 plays SFX 1382")
local pStart=CastleEffect.pose(field,10.0)
local pMid=CastleEffect.pose(field,10.0+10/30)
local pEnd=CastleEffect.pose(field,10.0+20/30)
check(pStart and pStart.phase=="toss" and pStart.x==16 and pStart.z==12 and pStart.y==0 and pStart.frame==0,
  "0x255 starts at actor 0 (N at 16,12) frame 0")
check(pMid and math.abs(pMid.x-16)<1e-4 and math.abs(pMid.z-9)<1e-4 and math.abs(pMid.y-60)<1e-4,
  string.format("0x255 midpoint at (16, y=60, z=9), got (%.1f,%.1f,%.1f)",pMid.x,pMid.y,pMid.z))
check(pEnd and math.abs(pEnd.x-16)<1e-4 and math.abs(pEnd.z-6)<1e-4 and math.abs(pEnd.y-40)<1e-4,
  string.format("0x255 end lands at (16, y=40, z=6), got (%.1f,%.1f,%.1f)",pEnd.x,pEnd.y,pEnd.z))

-- Step 2: Advance 20/30s -> 0x255 finishes, 0x256 fires non-blocking, 0x258 yields for 5/30s
g.time=g.time+g.duration
local ok2=coroutine.resume(co)
check(ok2 and coroutine.status(co)=="suspended","0x256 non-blocking -> 0x258 yields for frame 5")
check(#sounds==2 and sounds[2]==1383,"0x256 plays SFX 1383")
check(math.abs(g.duration-5/30)<1e-6,"0x258 waits exactly 5/30s")
local pBurst0=CastleEffect.pose(field,g.time)
check(pBurst0 and pBurst0.phase=="burst" and pBurst0.frame==0 and pBurst0.x==16 and pBurst0.y==40 and pBurst0.z==6,
  "0x256 places burst at (16,40,6) frame 0")

-- Step 3: Advance 5/30s -> 0x258 returns (burst stays active!), script advances 0.25s, 0x257 waits remaining
g.time=g.time+g.duration
local ok3=coroutine.resume(co)
check(ok3 and coroutine.status(co)=="suspended","0x257 waits remaining burst duration")
local pBurstMid=CastleEffect.pose(field,g.time)
check(pBurstMid and pBurstMid.phase=="burst" and pBurstMid.frame>=12,"burst keeps advancing during flash/reveal")
local expectLeft=46/30-5/30-0.25
check(math.abs(g.duration-expectLeft)<1e-6,"0x257 waits exact remaining time to frame 46")

-- Step 4: Advance remaining -> 0x257 completes and releases state cleanly (does NOT stop SFX on normal finish)
g.time=g.time+g.duration
local ok4,ret4=coroutine.resume(co)
check(ok4 and ret4=="done" and coroutine.status(co)=="dead","full 0x255->0x256->0x258->0x257 sequence completes")
check(field.castleEffect==nil and #stops==0,"0x257 clears effect on finish without abruptly stopping finished SFX")

-- Step 5: Verify abort/interruption mid-0x255 cleans up state and stops SFX cleanly
local coAbort=coroutine.create(function() C[0x0255](makeScript({0,16,5,6,10,20})) end)
assert(coroutine.resume(coAbort))
check(field.castleEffect~=nil and g.mode=="wipe","abort fixture entered 0x255 wipe")
CastleEffect.release(g)
check(field.castleEffect==nil and #stops==1 and stops[1]==1382,"abort release clears state and stops active SFX 1382")

-- Step 6: Verify draw dispatch emits transformed mesh & updates alpha/pattern cleanly
local emitted={}
local fakeScene={field=field}
local function stubMeshes(bytes,set,_,joints,color)
  return {
    {material="lambert2",mesh={setTexture=function() end}},
    {material="lambert3",alphaTrack="lambert3",alpha=1,mesh={}},
    {material="lambert4",alphaTrack="lambert4",alpha=1,mesh={}},
  }
end
local lastFrame=nil
local function stubAnimate(_,frame) lastFrame=frame end
local function stubEmit(parts,x,y,z,ang) emitted[#emitted+1]={parts=parts,x=x,y=y,z=z,ang=ang} end
field.castleEffect={phase="burst",x=16,y=40,z=6,frames=46,start=20.0}
CastleEffect.draw(fakeScene,g.player,20.0+20/30,stubMeshes,stubAnimate,stubEmit)
check(#emitted==1 and lastFrame==20 and emitted[1].x==16 and emitted[1].y==40 and emitted[1].z==6,
  "CastleEffect.draw emits frame 20 at (16,40,6)")
check(emitted[1].parts[2].alpha>0.85 and emitted[1].parts[3].alpha>0.9,
  "CastleEffect.draw applies BMA0 color/alpha animation at peak frame 20")
CastleEffect.release(g)

-- Step 7: Verify 0x23f CastleEffect.awaken(g) (#556 e3 +0x5DF) full 306-frame sequence, 4 SFX cues, flash, draw, and abort cleanup
do
  local awSounds,awStops={},{}
  local ga={
    time=50.0,mode="script",since=49.0,field=field,
    player={map="zone:278",x=16,y=14,dir="up",flags={},vars={},services={objects={}}},
    audio={
      effect=function(_,id) awSounds[#awSounds+1]=id end,
      stopEffect=function(_,id) awStops[#awStops+1]=id end,
    },
  }
  local coAw=coroutine.create(function() return CastleEffect.awaken(ga) end)
  local segDurs,totalDur={},0
  for step=1,4 do
    local ok,ret=coroutine.resume(coAw)
    check(ok and coroutine.status(coAw)=="suspended","0x23f awaken segment "..step.." yields in wipe mode ("..tostring(ret)..")")
    check(ga.mode=="wipe","0x23f segment "..step.." uses wipe mode")
    segDurs[step]=ga.duration
    totalDur=totalDur+ga.duration
    ga.time=ga.time+ga.duration
  end
  local okDone,retDone=coroutine.resume(coAw)
  check(okDone and retDone==true and coroutine.status(coAw)=="dead","0x23f awaken completes cleanly returning true")
  check(math.abs(totalDur-306/30)<1e-6,"0x23f total duration is exactly 306/30s (got "..totalDur..")")
  check(#awSounds==4 and awSounds[1]==2000 and awSounds[2]==1996 and awSounds[3]==1995 and awSounds[4]==2034,
    "0x23f plays exact 4 SFX cues 2000,1996,1995,2034")
  check(math.abs(segDurs[1]-108/30)<1e-6 and math.abs(segDurs[2]-23/30)<1e-6
    and math.abs(segDurs[3]-119/30)<1e-6 and math.abs(segDurs[4]-56/30)<1e-6,
    "0x23f cue intervals match frames 0->108->131->250->306")
  check(field.castleEffect==nil and #awStops==0,"0x23f cleans state on finish without stopping finished SFX")

  -- Verify pose, white flash window (f101..f116), draw (BTP0 + BTA0 scroll + BMA0 alpha), and abort cleanup
  local coAwAbort=coroutine.create(function() return CastleEffect.awaken(ga) end)
  assert(coroutine.resume(coAwAbort))
  local t0=ga.time
  local pAw=CastleEffect.pose(field,t0+150/30)
  check(pAw and pAw.phase=="awaken" and pAw.frame==150 and pAw.x==16 and pAw.z==14,
    "0x23f pose tracks player position and frame 150")
  check(CastleEffect.flash(field,t0+100/30)==0 and CastleEffect.flash(field,t0+101/30)==1
    and CastleEffect.flash(field,t0+116/30)==1 and CastleEffect.flash(field,t0+117/30)==0,
    "0x23f flash window active exactly on frames 101..116")
  local awEmitted,awFrame={},nil
  local awScene={field=field}
  local awStubMeshes=function()
    return {
      {material="e_stone_1",mesh={setTexture=function() end}},
      {material="_power1",alphaTrack="_power1",alpha=1,mesh={setTexture=function() end}},
    }
  end
  CastleEffect.draw(awScene,ga.player,t0+150/30,awStubMeshes,function(_,fr) awFrame=fr end,
    function(parts,x,y,z) awEmitted[#awEmitted+1]={parts=parts,x=x,y=y,z=z} end)
  check(#awEmitted==1 and awFrame==150 and awEmitted[1].parts[2].scroll~=nil,
    "0x23f draw updates BTA0 UV scroll and emits awaken mesh at frame 150")
  CastleEffect.release(ga)
  check(field.castleEffect==nil and awScene.castleAwakenMeshes==nil and #awStops==1 and awStops[1]==2000,
    "0x23f abort release clears state, frees awaken meshes, and stops active SFX 2000")
end

print(string.format("PASS prepared IRBO CastleEffect %d/%d (a/2/1/9 + 0x23f + 0x255..0x258 timing/abort/draw)",passed,passed+failed))
os.exit(failed==0 and 0 or 1)
