-- Focused tests for the Pokémon League entrance, courtyard, four Elite Four
-- rooms, return point and statue gate (#3244).
-- Synthetic suite runs without BLACK_ROM (CI-safe).
-- Prepared IRBO fixture suite runs when BLACK_ROM points to a verified read-only
-- English Black ROM (clearly separated from earned playthrough progress).
package.path="src/?.lua;src/?/init.lua;tests/?.lua;tests/?/init.lua;"..package.path

local passed,failed=0,0
local function check(ok,msg)
  if ok then
    passed=passed+1
  else
    failed=failed+1
    io.stderr:write("FAIL: "..msg.."\n")
  end
end

local League=require("src.core.game5.field.League")

-- 1. Synthetic checks (no BLACK_ROM required)
check(League.zones.entrance=="zone:136" and League.zones.courtyard=="zone:137","league zone names")
check(League.zones.stairs=="zone:138" and League.zones.center=="zone:146","stairs and center names")
check(#League.rooms==4 and #League.winFlags==4,"four rooms and four win flags")
check(not League.allDefeated(nil) and not League.allDefeated({flags={}}),"allDefeated false when empty")
check(not League.allDefeated({flags={[0x969]=true,[0x96a]=true,[0x96b]=true}}),"allDefeated requires all 4 flags")
check(League.allDefeated({flags={[0x969]=true,[0x96a]=true,[0x96b]=true,[0x96c]=true}}),"allDefeated true with all 4 flags")

local C={}
League.install(C)
check(type(C[0x01a2])=="function" and type(C[0x01a3])=="function"
  and type(C[0x01a4])=="function" and type(C[0x01bb])=="function","League.install registers 0x1a2..0x1a4 and 0x1bb")

local function mockScript(zoneId,words,player,extra)
  local i=0
  local sounds={}
  local g={
    player=player,
    field=extra and extra.field or {},
    audio={effect=function(_,id) sounds[#sounds+1]=id end},
  }
  g.place=extra and extra.place or function(_,dest)
    player.map,player.x,player.y,player.dir=dest.map,dest.x,dest.y,dest.dir
  end
  return {
    zone={id=zoneId},
    g=g,
    sounds=sounds,
    word=function() i=i+1; return words[i] end,
  }
end

-- Test 0x1a2 across all 4 rooms + wrong-zone/wrong-room rejection
for id=1,4 do
  local spec=League.rooms[id]
  local p={map=spec.map,x=15,y=25,dir="up",rail=nil}
  local s=mockScript(spec.zone,{id},p)
  C[0x01a4](mockScript(spec.zone,{id},p))
  C[0x01a3](mockScript(spec.zone,{id},p))
  C[0x01a2](s)
  check(p.x==spec.landX and p.y==spec.landY and p.dir=="up" and p.rail==nil,
    "0x1a2 room "..id.." lands at verified coordinates")
  check(s.g.field.leagueRoom==id,"0x1a2 sets leagueRoom "..id)
end

local badRoomOk=pcall(C[0x01a2],mockScript(140,{2},{map="zone:140",x=15,y=25,dir="up"}))
check(not badRoomOk,"0x1a2 rejects mismatched room id")
local badRangeOk=pcall(C[0x01a2],mockScript(140,{5},{map="zone:140",x=15,y=25,dir="up"}))
check(not badRangeOk,"0x1a2 rejects out-of-range room id")

-- Test 0x1bb refuses descent until all 4 win flags are set, then warps cleanly with SFX 1953
local pGate={map="zone:137",x=31,y=45,dir="up",flags={[0x969]=true,[0x96a]=true,[0x96b]=true}}
local earlyGateOk=pcall(C[0x01bb],mockScript(137,{},pGate))
check(not earlyGateOk,"0x1bb refuses descent with only 3 of 4 wins")
check(pGate.map=="zone:137" and pGate.x==31 and pGate.y==45,"0x1bb leaves player unchanged on refusal")

pGate.flags[0x96c]=true
local placed=nil
local sGate=mockScript(137,{},pGate,{
  field={
    tile=function(_,probe,x,y) return (probe.map=="zone:138" and x==30 and y==83) and "floor" or "wall" end,
    zone=function(_,map) if map=="zone:138" then return {id=138} end end,
  },
  place=function(_,dest)
    placed=dest
    pGate.map,pGate.x,pGate.y,pGate.dir=dest.map,dest.x,dest.y,dest.dir
  end,
})
C[0x01bb](sGate)
check(placed and placed.map=="zone:138" and placed.x==30 and placed.y==83 and placed.dir=="down",
  "0x1bb warps to zone:138 (30,83) down once all 4 flags are earned")
check(#sGate.sounds==1 and sGate.sounds[1]==1953,"0x1bb plays verified SFX 1953")
check(sGate.target and sGate.target.id==138,"0x1bb hands the destination to the script runner")

-- Test 0x1bb rejects blocked landing safely
local pBlk={map="zone:137",x=31,y=45,dir="up",flags={[0x969]=true,[0x96a]=true,[0x96b]=true,[0x96c]=true}}
local blkOk=pcall(C[0x01bb],mockScript(137,{},pBlk,{field={tile=function() return "wall" end}}))
check(not blkOk and pBlk.map=="zone:137","0x1bb refuses blocked zone:138 landing")

-- Test missing rail archive reports clean consumer error
local brokenField={
  cart={archive=function() error("missing a/0/7/9") end},
  zone=function() return {id=137,script=274,init=275} end,
}
local okAvail,errAvail=League.available(brokenField)
check(not okAvail and errAvail==League.missing,"League.available fails cleanly when rail archive is missing")

local romPath=os.getenv("BLACK_ROM")
if not romPath or romPath=="" then
  print(string.format("PASS synthetic %d/%d (set BLACK_ROM for prepared IRBO fixture checks)",passed,passed+failed))
  os.exit(failed==0 and 0 or 1)
end

-- 2. Prepared IRBO fixture checks (read-only ROM, in-memory love_stub, no earned saves touched)
_G.love=require("tests.love_stub")
_G.love.audio=nil
local f=assert(io.open(romPath,"rb"))
local rom=f:read("*a")
f:close()

local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Battle=require("src.core.game5.Battle")
local Profile=require("src.core.game5.Profile")
local cart=assert(Cart.open(rom))
local field=Field.new(cart)
local battle=Battle.new(cart)

local summary,verErr=League.verify(field)
check(summary~=nil,"League.verify passes on IRBO: "..tostring(verErr))
if summary then
  check(summary.entranceBlock==120 and summary.nodes==12 and summary.lines==11
    and summary.joints==4 and summary.rooms==4,"League.verify counts match IRBO")
end

local function makePlayer(map,x,y,dir,rail,flags,vars)
  return {
    map=map,x=x,y=y,dir=dir or "up",rail=rail,
    flags=flags or {},vars=vars or {},
    services={visited={},claimed={},care={},objects={}},
  }
end

local function bfsGrid(map,sx,sy,stepFn)
  local seen={[sx..","..sy]=true}
  local q={{sx,sy}}
  local head=1
  local dirs={"up","down","left","right"}
  while head<=#q do
    local cx,cy=q[head][1],q[head][2]
    head=head+1
    for _,dir in ipairs(dirs) do
      local p=makePlayer(map,cx,cy,dir)
      local kind,nx,ny=stepFn(p,dir)
      if kind=="floor" or kind=="grass" then
        local k=nx..","..ny
        if not seen[k] then
          seen[k]=true
          q[#q+1]={nx,ny}
        end
      end
    end
  end
  return seen,#q
end

-- 2a. Victory Road exit -> zone:136 entrance (64x64 block 120) -> zone:146 Center & zone:137 Courtyard
local seen136,cnt136=bfsGrid("zone:136",32,57,function(p,dir) return field:step(p,dir) end)
check(cnt136>=400,"zone:136 walkable footprint ("..cnt136..")")
check(seen136["31,48"],"zone:136 reaches badge-guard trigger (31,48)")
check(seen136["31,46"] and seen136["18,48"],"zone:136 reaches courtyard door (31,45) and Center door (18,47)")
local wTo137=field:step(makePlayer("zone:136",31,46,"up"),"up")
check(type(wTo137)=="table" and wTo137.map=="zone:137" and wTo137.x==31 and wTo137.y==50 and wTo137.dir=="up",
  "zone:136 warp[1] lands in zone:137 (31,50) up")
local wTo146=field:step(makePlayer("zone:136",18,48,"up"),"up")
check(type(wTo146)=="table" and wTo146.map=="zone:146" and wTo146.x==7 and wTo146.y==18 and wTo146.dir=="up",
  "zone:136 warp[2] lands in zone:146 Center (7,18) up")
local wBack214=field:step(makePlayer("zone:136",32,57,"down"),"down")
check(type(wBack214)=="table" and wBack214.map=="zone:214" and wBack214.rail==60,"zone:136 warp[0] returns to zone:214 rail 60")

-- 2b. zone:146 League Center reachability (Nurse Joy counter + return to zone:136)
local seen146=bfsGrid("zone:146",7,18,function(p,dir) return field:step(p,dir) end)
check(seen146["7,12"],"zone:146 reaches Nurse Joy counter (7,12)")
local wFrom146=field:step(makePlayer("zone:146",7,18,"down"),"down")
check(type(wFrom146)=="table" and wFrom146.map=="zone:136" and wFrom146.x==19 and wFrom146.y==48 and wFrom146.dir=="down",
  "zone:146 warp[0] returns to zone:136 (19,48) down")

-- 2c. zone:137 courtyard grid reachability + blocked south warp[0] + all 4 rail ramps + warps + return landings
local seen137,cnt137=bfsGrid("zone:137",31,50,function(p,dir) return field:step(p,dir) end)
check(cnt137>=150,"zone:137 courtyard walkable footprint ("..cnt137..")")
check(seen137["31,48"],"zone:137 reaches E4 return point (31,48)")
check(seen137["31,45"],"zone:137 reaches central statue sign (31,44) from (31,45)")
local southBlock=League.step(field,makePlayer("zone:137",31,50,"down"),"down")
check(southBlock=="wall","zone:137 south warp[0] (dest=65535) blocks retreating out of courtyard")

local z137=field:zone("zone:137")
for id=1,4 do
  local spec=League.rooms[id]
  check(seen137[spec.joint.x..","..spec.joint.y],"zone:137 reaches attr=163 joint for room "..id)
  -- Board rail ramp going UP from courtyard joint
  local p=makePlayer("zone:137",spec.joint.x,spec.joint.y,"up")
  local kind,rx,ry,rr=League.step(field,p,"up")
  check(kind=="floor" and rr==spec.rail and rx==0 and ry==0,
    "room "..id.." boards rail "..spec.rail.." d=0 from joint ("..spec.joint.x..","..spec.joint.y..")")
  -- Step straight back DOWN off rail onto courtyard grid
  local pRail=makePlayer("zone:137",rx,ry,"down",rr)
  local kBack,bx,by,br=League.step(field,pRail,"down")
  check(kBack=="floor" and br~=nil,"room "..id.." steps back onto joint rail cell")
  local kGrid,gx,gy,gr=League.step(field,makePlayer("zone:137",bx,by,"down",br),"down")
  check(kGrid=="floor" and gr==nil and gx==spec.joint.x and gy==spec.joint.y+1,
    "room "..id.." disembarks rail cleanly back to courtyard grid ("..gx..","..gy..")")

  -- Walk UP ramp to the room warp
  local cur=makePlayer("zone:137",rx,ry,"up",rr)
  local warpHit=nil
  for _=1,8 do
    local k,nx,ny,nr=League.step(field,cur,"up")
    if type(k)=="table" then warpHit=k; break end
    check(k=="floor" and nr==spec.rail,"room "..id.." ramp tile walkable at d="..tostring(nx))
    cur.x,cur.y,cur.rail=nx,ny,nr
  end
  check(warpHit and warpHit.map==spec.map and warpHit.x==15 and warpHit.y==29 and warpHit.dir=="up",
    "room "..id.." rail warp lands in "..spec.map.." (15,29) up")

  -- Confirm world coordinates are finite along ramp
  local wx,wy,wz=League.world(field,cur,cur.x,cur.y,cur.rail)
  check(type(wx)=="number" and type(wy)=="number" and type(wz)=="number" and wy>1,
    "room "..id.." rail world projection rises above courtyard")

  -- Confirm exiting room via warp[0] lands cleanly on zone:137 rail ramp facing down
  local retLanding,retErr=League.landing(field,makePlayer(spec.map,15,29,"down"),z137.warps[spec.anchor])
  check(retLanding and retLanding.map=="zone:137" and retLanding.rail==spec.rail and retLanding.dir=="down",
    "exiting "..spec.map.." lands on zone:137 rail "..spec.rail.." down: "..tostring(retErr))
end

-- Confirm blocked scenery lines (4, 9, 10) cannot be entered or stood on
for _,scenery in ipairs({4,9,10}) do
  check(League.tile(field,makePlayer("zone:137",0,0,"right",scenery),0,0,scenery)=="wall",
    "zone:137 scenery rail "..scenery.." cell 0 is blocked")
end

-- 2d. Four Elite Four rooms: entrance -> trig[1] (15,25) -> 0x1a2 transport -> arena -> leader & return pad
local earnedFlags={}
for id=1,4 do
  local spec=League.rooms[id]
  local seenEnt=bfsGrid(spec.map,15,29,function(p,dir) return field:step(p,dir) end)
  check(seenEnt["15,25"],"room "..id.." entrance (15,29) reaches trig[1] (15,25)")
  check(not seenEnt[spec.returnPad.x..","..spec.returnPad.y],
    "room "..id.." arena separated from entrance before 0x1a2 transport")
  local pRoom=makePlayer(spec.map,15,25,"up")
  local tr=field:triggerAt(pRoom,15,25)
  check(tr and tr.script==2 and tr.var==0x4000 and tr.value==0,"room "..id.." trigger 1 matches Script e2")
  C[0x01a4](mockScript(spec.zone,{id},pRoom))
  C[0x01a2](mockScript(spec.zone,{id},pRoom))
  check(pRoom.x==spec.landX and pRoom.y==spec.landY,"room "..id.." 0x1a2 lands at ("..spec.landX..","..spec.landY..")")
  -- After Script e2 scripted movement (same tile for room 1; +up/right steps for rooms 2..4),
  -- verify arena reaches leader adjacency (rooms 1..3) and return pad (all 4 rooms).
  local seenArena=bfsGrid(spec.map,spec.afterX,spec.afterY,function(p,dir) return field:step(p,dir) end)
  check(seenArena[spec.returnPad.x..","..spec.returnPad.y],
    "room "..id.." arena reaches return pad ("..spec.returnPad.x..","..spec.returnPad.y..")")
  if id<=3 then
    check(seenArena[spec.leader.x..","..(spec.leader.y+1)],
      "room "..id.." arena reaches leader front ("..spec.leader.x..","..(spec.leader.y+1)..")")
  else
    -- Room 4 (Marshal): Script 286 e2 moves Marshal actor 0 down into the ring; verify ring center is open.
    check(seenArena["15,10"],"room 4 arena ring (15,10) is reachable for Marshal")
  end
  -- Return pad trigger activates only when var[0x400a]==555 (after winning e1)
  local pPadOff=makePlayer(spec.map,spec.returnPad.x,spec.returnPad.y,"up")
  check(field:triggerAt(pPadOff,spec.returnPad.x,spec.returnPad.y)==nil,
    "room "..id.." return pad inactive before victory var 0x400a=555")
  local pPadOn=makePlayer(spec.map,spec.returnPad.x,spec.returnPad.y,"up",nil,{[spec.flag]=true},{[0x400a]=555})
  local trRet=field:triggerAt(pPadOn,spec.returnPad.x,spec.returnPad.y)
  check(trRet and trRet.script==3,"room "..id.." return pad activates Script e3 after victory")
  earnedFlags[spec.flag]=true
end

-- 2e. Central statue gate (0x1bb) -> zone:138 Champion Staircase -> zone:144 Champion's Room
local pStatue=makePlayer("zone:137",31,45,"up",nil,earnedFlags)
local signObj=field:objectAt(pStatue,31,44)
check(signObj and signObj.kind=="sign" and signObj.script==1,"zone:137 central statue sign at (31,44)")
local sDescent=mockScript(137,{},pStatue,{field=field})
C[0x01bb](sDescent)
check(pStatue.map=="zone:138" and pStatue.x==30 and pStatue.y==83 and pStatue.dir=="down",
  "0x1bb descends to zone:138 (30,83) down on live IRBO")
local seen138,cnt138=bfsGrid("zone:138",30,83,function(p,dir) return field:step(p,dir) end)
check(cnt138>=2000,"zone:138 staircase walkable footprint ("..cnt138..")")
check(seen138["31,3"] and seen138["32,3"],"zone:138 reaches Champion's Room doorway (31..32,2)")
local wTo144=field:step(makePlayer("zone:138",31,3,"up"),"up")
check(type(wTo144)=="table" and wTo144.map=="zone:144" and wTo144.x==16 and wTo144.y==28 and wTo144.dir=="up",
  "zone:138 warp[0] enters zone:144 Champion's Room (16,28) up")

-- 2f. Safe reload checks on League grid locations via Profile.valid + Persistence (in-memory only)
local Persistence=require("src.core.game5.Persistence")
local SaveData=require("src.core.SaveData")
require("src.core.GameVersion").set("black")
local mon=battle:mon(495,50)
for _,spot in ipairs({
  {map="zone:136",x=31,y=48,dir="up"},
  {map="zone:137",x=31,y=48,dir="up"},
  {map="zone:138",x=30,y=83,dir="down"},
  {map="zone:140",x=15,y=13,dir="up"},
  {map="zone:141",x=15,y=13,dir="up"},
  {map="zone:142",x=15,y=13,dir="up"},
  {map="zone:143",x=15,y=12,dir="up"},
  {map="zone:146",x=7,y=12,dir="up"},
}) do
  local pSave=Profile.new()
  pSave.name,pSave.stage,pSave.starter,pSave.season="HILDA",6,495,1
  pSave.party={mon}
  pSave.seen={["495"]=true}
  pSave.caught={["495"]=true}
  pSave.map,pSave.x,pSave.y,pSave.dir=spot.map,spot.x,spot.y,spot.dir
  local okSave,reason=Profile.valid(pSave,field,battle)
  check(okSave,"Profile.valid accepts safe League spot "..spot.map.." ("..spot.x..","..spot.y.."): "..tostring(reason))
  local sim={player=pSave,field=field,battle=battle}
  check(Persistence.write(sim),"Persistence.write succeeds at "..spot.map)
  local loaded,hasFile=Persistence.read(sim)
  check(hasFile and loaded and loaded.map==spot.map and loaded.x==spot.x and loaded.y==spot.y,
    "Persistence round-trip at "..spot.map.." ("..spot.x..","..spot.y..")")
end
local fn=SaveData.saveFilename("black")
for _,ext in ipairs({"",".tmp",".bak"}) do love.filesystem.remove(fn..ext) end
check(package.loaded["src.core.game5.native.Client"]==nil,"no legacy runtime loaded")

print(string.format("PASS prepared IRBO league %d/%d (z136=%d z137=%d z138=%d tiles, 4/4 rooms + statue -> z144)",
  passed,passed+failed,cnt136,cnt137,cnt138))
os.exit(failed==0 and 0 or 1)
