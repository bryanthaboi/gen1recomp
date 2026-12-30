-- Focused projection and tap tests for Dragonspiral Tower (zones 208, 209, 211; #3955).
-- Synthetic checks run without BLACK_ROM (CI-safe).
-- Prepared IRBO checks run when BLACK_ROM points to a read-only English Black ROM.
package.path="src/?.lua;src/?/init.lua;tests/?.lua;tests/?/init.lua;"..package.path

local passed,failed=0,0
local function check(ok,msg)
  if ok then passed=passed+1
  else failed=failed+1; io.stderr:write("FAIL: "..msg.."\n") end
end

local TowerView=require("src.core.game5.field.TowerView")

-- 1. Synthetic checks (no BLACK_ROM required)
check(TowerView.uses({map="zone:208"}) and not TowerView.uses({map="zone:209"}),"TowerView.uses matches zone:208 only")
check(TowerView.cutaway({map="zone:208"}) and not TowerView.cutaway({map="zone:210"}),"TowerView.cutaway matches zone:208")
check(TowerView.usesRail({map="zone:209"}) and TowerView.usesRail({map="zone:211"})
  and not TowerView.usesRail({map="zone:208"}),"TowerView.usesRail matches 209 and 211")
check(TowerView.isUpper(6,9) and TowerView.isUpper(13,9) and TowerView.isUpper(24,9)
  and TowerView.isUpper(20,17),"isUpper matches host #3702 region")
check(not TowerView.isUpper(5,9) and not TowerView.isUpper(25,9)
  and not TowerView.isUpper(14,17) and not TowerView.isUpper(13,10),"isUpper excludes decks and ground")
check(TowerView.matchesPlane({upper=true},{upper=true})
  and not TowerView.matchesPlane({upper=true},{upper=nil})
  and not TowerView.matchesPlane({upper=false},{upper=true})
  and TowerView.matchesPlane({upper=nil},{upper=true}),"matchesPlane enforces plane equality when specified")

local romPath=os.getenv("BLACK_ROM")
if not romPath or romPath=="" then
  print(string.format("PASS synthetic %d/%d (set BLACK_ROM for prepared IRBO tower projection checks)",passed,passed+failed))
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
local RailCamera=require("src.core.game5.field.RailCamera")
local RailRoute=require("src.core.game5.field.RailRoute")
local cart=assert(Cart.open(rom))
local field=Field.new(cart)

local function p208(x,y,upper,dir)
  return {map="zone:208",x=x,y=y,upper=upper,dir=dir or "up",flags={},vars={},services={objects={}}}
end

-- 2a. Verify exact block 407 surface heights across flat decks, both underpasses, all ramps & actors
local heightChecks={
  -- Ground & underpasses (upper=false)
  {14,22,false,0}, {25,15,false,0}, {13,9,false,0}, {20,9,false,0}, {10,12,false,0}, {22,8,false,0},
  -- Elevated 48u decks & actor[2] west spur (7,19)
  {5,9,false,48}, {3,9,false,48}, {15,9,false,48}, {25,9,false,48},
  {14,16,false,48}, {14,17,false,48}, {19,17,false,48}, {7,19,false,48},
  -- Broken dead-end tip (20,17) on upper
  {20,17,true,21},
  -- South & East column ramps
  {14,21,false,15}, {14,20,false,27}, {14,19,false,43},
  {25,14,false,8}, {25,13,false,23}, {25,12,false,42},
  -- West stairs
  {6,14,false,40}, {7,14,false,24}, {8,14,false,8},
  -- Full continuous y=9 upper bridge (x=6..24, upper=true)
  {6,9,true,52}, {7,9,true,65}, {8,9,true,80},
  {9,9,true,86}, {10,9,true,86}, {11,9,true,86},
  {12,9,true,81}, {13,9,true,66}, {14,9,true,56},
  {15,9,true,48},
  {16,9,true,49}, {17,9,true,58}, {18,9,true,73},
  {19,9,true,86}, {20,9,true,86}, {21,9,true,86},
  {22,9,true,75}, {23,9,true,62}, {24,9,true,50},
}
for _,c in ipairs(heightChecks) do
  local got=TowerView.height(field,p208(c[1],c[2],c[3]),c[1],c[2],c[3])
  check(got==c[4],string.format("z208 (%d,%d,up=%s) height=%s want=%d",c[1],c[2],tostring(c[3]),tostring(got),c[4]))
end

-- Verify smooth cameraHeight interpolation across ramp step and bridge entry
local pStep=p208(24,9,true,"left")
local hMid=TowerView.cameraHeight(field,pStep,{from={x=25,y=9,upper=nil},elapsed=0.5,duration=1.0})
check(hMid==49,"cameraHeight interpolates 48 -> 50 cleanly ("..tostring(hMid)..")")

-- 2b. Round-trip project <-> TowerView.pick on BOTH levels of zone:208 (no wrong-floor hit!)
local function project208(p,tx,ty,upper,hOff)
  local focus=TowerView.cameraHeight(field,p)
  local cx,cy,k,s,c,inv=field:camera(p,p.x,p.y)
  local h=(hOff or 0)+TowerView.height(field,p,tx,ty,upper)-focus
  local z=(ty-cy)*16
  local depth=1-(h*s+z*c)*inv
  assert(depth>0,"behind camera")
  local size=k/depth
  return 128+(tx-cx)*16*size,96+(z*s-h*c)*size,size
end

local function unproject208(p,sx,sy)
  local focus=TowerView.cameraHeight(field,p)
  local cx,cy,k,s,c,inv=field:camera(p,p.x,p.y)
  local hv=(sy-96)/k
  local d=s+hv*c*inv
  local function at(height)
    local z=(hv+height*(c-hv*s*inv))/d
    return cx+(sx-128)*(1-(z*c+height*s)*inv)/(16*k),cy+z/16
  end
  return TowerView.pick(field,p,focus,at)
end

-- Standing on lower ground underpass (13,10, upper=nil):
--   - tapping ground tile (13,9, upper=false) picks (13,9, upper=false)
--   - tapping raised bridge tile (13,9, upper=true) picks (13,9, upper=true) — NOT lower!
local pLow=p208(13,10,nil,"up")
local sxLow,syLow=project208(pLow,13,9,false)
local gxLow,gyLow,upLow=unproject208(pLow,sxLow,syLow)
check(math.floor(gxLow+0.5)==13 and math.floor(gyLow+0.5)==9 and upLow==false,
  string.format("ground tap under arch -> (13,9,upper=false), got (%.1f,%.1f,%s)",gxLow,gyLow,tostring(upLow)))

local sxHi,syHi=project208(pLow,13,9,true)
check(syHi<syLow-20,"upper bridge projects clearly above lower underpass ("..string.format("%.1f vs %.1f",syHi,syLow)..")")
local gxHi,gyHi,upHi=unproject208(pLow,sxHi,syHi)
check(math.floor(gxHi+0.5)==13 and math.floor(gyHi+0.5)==9 and upHi==true,
  string.format("bridge tap from ground -> (13,9,upper=true), got (%.1f,%.1f,%s)",gxHi,gyHi,tostring(upHi)))
check(not TowerView.matchesPlane({upper=upHi},{upper=nil}),
  "wrong-floor check rejects ground node (13,9) for bridge tap")

-- Standing ON upper bridge (20,9, upper=true):
--   - tapping next bridge tile (19,9, upper=true) picks (19,9, upper=true)
--   - tapping ground below (20,10, upper=false) picks (20,10, upper=false) and rejects upper plane match
local pBridge=p208(20,9,true,"left")
local sxB,syB=project208(pBridge,19,9,true)
local gxB,gyB,upB=unproject208(pBridge,sxB,syB)
check(math.floor(gxB+0.5)==19 and math.floor(gyB+0.5)==9 and upB==true,
  string.format("bridge-to-bridge tap -> (19,9,upper=true), got (%.1f,%.1f,%s)",gxB,gyB,tostring(upB)))

local sxDrop,syDrop=project208(pBridge,20,10,false)
local gxDrop,gyDrop,upDrop=unproject208(pBridge,sxDrop,syDrop)
check(math.floor(gxDrop+0.5)==20 and math.floor(gyDrop+0.5)==10 and upDrop==false,
  string.format("ground tap from bridge -> (20,10,upper=false), got (%.1f,%.1f,%s)",gxDrop,gyDrop,tostring(upDrop)))
check(not TowerView.matchesPlane({upper=upDrop},{upper=true}),
  "wrong-floor check rejects bridge node for ground tap")

-- Standing on 48u deck (14,16, upper=nil):
--   - tapping (14,17) picks 48u deck (14,17,false)
--   - (14,15,0u) lies directly behind the 48u cliff face so its screen ray is occluded by the 48u deck
--   - tapping unobstructed 0u ground north of the cliff (14,12) picks (14,12,false)
local pDeck=p208(14,16,nil,"up")
local sxD,syD=project208(pDeck,14,17,false)
local gxD,gyD,upD=unproject208(pDeck,sxD,syD)
check(math.floor(gxD+0.5)==14 and math.floor(gyD+0.5)==17 and upD==false,"48u deck tap picks (14,17,false)")
local sxOcc,syOcc=project208(pDeck,14,15,false)
local gxO,gyO,upO=unproject208(pDeck,sxOcc,syOcc)
check(math.floor(gxO+0.5)==14 and math.floor(gyO+0.5)>=17 and upO==false,
  "occluded cliff foot (14,15) resolves to visible 48u deck in front ("..tostring(math.floor(gyO+0.5))..")")
local sxVis,syVis=project208(pDeck,14,12,false)
local gxV,gyV,upV=unproject208(pDeck,sxVis,syVis)
check(math.floor(gxV+0.5)==14 and math.floor(gyV+0.5)==12 and upV==false,"unobstructed 0u floor beyond cliff picks (14,12,false)")

-- 2c. Verify rail zones 209 and 211 with RailData 2ce9e5a5 + RailCamera + RailRoute.pick/plan
for _,zid in ipairs({209,211}) do
  local info,err=TowerView.verifyRailZone(field,zid)
  check(info~=nil,"verifyRailZone("..zid..") passes: "..tostring(err))
  if info then
    check(info.projectedCells>50,"zone:"..zid.." projected walkable rail cells ("..info.projectedCells..")")
    local pRail={map="zone:"..zid,rail=info.landing.rail,x=info.landing.x,y=info.landing.y,
      dir=info.landing.dir,flags={},vars={},services={objects={}}}
    local gRail={field=field,player=pRail,time=0}
    local cam=RailCamera.frame(field,pRail)
    check(cam~=nil,"zone:"..zid.." RailCamera.frame succeeds at landing")
    -- Tap player's own cell & adjacent reachable cell (when present) and confirm legal target + plan
    local hx,hy=RailCamera.project(cam,pRail.rail,pRail.x,pRail.y,0)
    local selfHit=RailRoute.pick(gRail,hx,hy)
    check(selfHit and selfHit.rail==pRail.rail and selfHit.x==pRail.x and selfHit.y==pRail.y,
      "zone:"..zid.." tap on landing cell resolves to legal rail cell")
    local plan=RailRoute.plan(gRail,selfHit)
    check(plan and not plan.short and #plan.nodes>=1,"zone:"..zid.." RailRoute.plan reaches tapped cell")
    -- Also test a mid-curve rail cell on zone:209 (L02 d=7) and zone:211 (L00 d=10)
    local sampleR,sampleD=zid==209 and 2 or 0,zid==209 and 7 or 10
    local pMid={map="zone:"..zid,rail=sampleR,x=sampleD,y=0,dir="up",flags={},vars={},services={objects={}}}
    local gMid={field=field,player=pMid,time=0}
    local camMid=RailCamera.frame(field,pMid)
    local kStep,nx,ny,nr=field:step(pMid,zid==209 and "up" or "right")
    check(kStep=="floor" and nr==sampleR,"zone:"..zid.." mid-curve step legal")
    local tx,ty=RailCamera.project(camMid,nr,nx,ny,0)
    local midHit=RailRoute.pick(gMid,tx,ty)
    check(midHit and midHit.rail==nr and midHit.x==nx and midHit.y==ny,
      "zone:"..zid.." curved rail tap picks exact legal neighbor ("..tostring(midHit and midHit.x)..","..tostring(midHit and midHit.y)..")")
    local midPlan=RailRoute.plan(gMid,midHit)
    check(midPlan and not midPlan.short and #midPlan.nodes==2,"zone:"..zid.." curved rail plan takes 1 legal step")
  end
end

print(string.format("PASS prepared IRBO tower projection %d/%d (z208 multi-level + z209/z211 rail projection & taps)",
  passed,passed+failed))
os.exit(failed==0 and 0 or 1)
