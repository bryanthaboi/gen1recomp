-- Isolated prepared-fixture verification for Opelucid Gym (zone:121, #2297).
-- Runs synthetic contract checks without BLACK_ROM, and full read-only IRBO
-- traversal, wrong-direction, exit, safe reload, and reset checks when
-- BLACK_ROM is set. Uses in-memory love_stub only (no private save writes).
love=require("tests.love_stub")
love.audio=nil

local bit=require("bit")
local Dragons=require("src.core.game5.field.Dragons")
local DragonView=require("src.core.game5.field.DragonView")
local passed=0

local function check(cond,msg)
  if not cond then error("FAIL: "..tostring(msg),2) end
  passed=passed+1
end

local function fails(fn,pattern)
  local ok,err=pcall(fn)
  check(not ok,"expected error matching "..tostring(pattern))
  if pattern then check(tostring(err):find(pattern,1,true),"unexpected error: "..tostring(err)) end
end

-- =========================================================================
-- 1. Synthetic checks (no BLACK_ROM required)
-- =========================================================================
local init=Dragons.initial()
check(init[0].state==3 and init[0].side0==0 and init[0].side1==1,"initial D0=(0,1)->3")
check(init[1].state==1 and init[1].side0==1 and init[1].side1==1,"initial D1=(1,1)->1")
check(init[2].state==2 and init[2].side0==1 and init[2].side1==0,"initial D2=(1,0)->2")

-- Validate persistence validator (absent old state + valid + invalid forms)
check(Dragons.valid(nil),"absent old dragon state is valid")
check(Dragons.valid(init),"initial dragon state is valid")
check(not Dragons.valid("bad"),"non-table rejected")
check(not Dragons.valid({[0]={state=0,side0=0,side1=0}}),"incomplete table rejected")
check(not Dragons.valid({
  [0]={state=0,side0=0,side1=1}, -- inconsistent state vs toggles
  [1]={state=1,side0=1,side1=1},
  [2]={state=2,side0=1,side1=0},
}),"mismatched dragon state rejected")
check(not Dragons.valid({
  [0]={state=3,side0=0,side1=1},
  [1]={state=1,side0=1,side1=1},
  [2]={state=2,side0=1,side1=0},
  [3]={state=0,side0=0,side1=0},
}),"extra dragon entry rejected")

-- Transition matrix (ov46 +0xb04)
check(Dragons.transition(0,2)==2 and Dragons.transition(0,3)==0,"state 0 transitions")
check(Dragons.transition(1,2)==6 and Dragons.transition(1,3)==4,"state 1 transitions")
check(Dragons.transition(2,0)==3 and Dragons.transition(2,1)==7,"state 2 transitions")
check(Dragons.transition(3,0)==1 and Dragons.transition(3,1)==5,"state 3 transitions")
check(Dragons.transition(0,1)==nil and Dragons.transition(2,3)==nil,"disallowed direct transitions")

-- Single source of truth: fallback reads must NEVER mutate p or create p._dragons
local pureP={map="zone:121",x=27,y=49,dir="up",flags={},vars={}}
check(Dragons.state(pureP,0)==3 and Dragons.state(pureP,1)==1 and Dragons.state(pureP,2)==2,"fallback read returns ov37 initial")
check(pureP._dragons==nil and pureP.services==nil,"fallback read does not mutate player or attach shadow state")

-- Blocked rail lines per state (ov46 +0xd70 / +0x9b8)
local sp={map="zone:121",x=27,y=49,dir="up",flags={},vars={}}
Dragons.reset(sp)
check(sp._dragons==nil and sp.services and sp.services.dragons~=nil,"reset writes single source of truth p.services.dragons")
local blk=Dragons.blocked(sp)
check(not blk[0x1e] and not blk[0x41] and blk[0x20] and blk[0x1d] and blk[0x1f] and blk[0x49],"D0 state 3 rail mask")
check(blk[0x0a] and blk[0x0d] and blk[0x0b] and blk[0x46] and blk[0x0c] and blk[0x47],"D1 state 1 blocks all 6 lines")
check(not blk[0x31] and not blk[0x43] and blk[0x2e] and blk[0x2f] and blk[0x30] and blk[0x4a],"D2 state 2 rail mask")

-- Foreground hide predicate (ov46 +0xa18)
check(Dragons.foregroundHidden(27,0,49),"entrance ground hides foreground upper dragon")
check(not Dragons.foregroundHidden(27,6,49),"upper bridge does not hide foreground")
check(not Dragons.foregroundHidden(12,0,39),"west side x<16 does not hide foreground")
check(not Dragons.foregroundHidden(27,0,22),"north side z<30 does not hide foreground")

-- Command installation & synthetic rollback/error tests
local C={}
Dragons.install(C)
for _,op in ipairs({0x196,0x197,0x198,0x199,0x19a}) do
  check(type(C[op])=="function","installed command 0x"..string.format("%x",op))
end

local function mockScript(g,zoneId,words,values)
  local wi,vi=0,0
  return {
    g=g,zone={id=zoneId},
    word=function() wi=wi+1; return words[wi] end,
    value=function() vi=vi+1; return values[vi] end,
  }
end

local sfxLog={}
local fakeField={
  dragonData={nodes={},lines={},count=82,joints={[false]={},[true]={}},jointLayer={},actorPlanes={}},
  dragonResources={},
  cell=function() return 1 end,
  block=function()
    return {
      grid=0,upper=0,
      r={
        u16=function(o) return (o%8==6) and 0x80 or 0 end,
      },
    }
  end,
}
local fakeG={
  player={map="zone:121",x=48,y=22,dir="left",flags={},vars={}},
  field=fakeField,
  time=1,
  audio={effect=function(_,id) sfxLog[#sfxLog+1]=id end},
}
-- Wrong zone rejected
fails(function() C[0x196](mockScript(fakeG,120,{},{})) end,"unsupported dragon init")
fails(function() C[0x197](mockScript(fakeG,120,{0,0},{})) end,"invalid dragon switch")
fails(function() C[0x198](mockScript(fakeG,121,{1},{})) end,"invalid dragon hop")
fails(function() C[0x19a](mockScript(fakeG,121,{},{3,0})) end,"invalid dragon arm")
fails(function() C[0x199](mockScript(fakeG,121,{},{3})) end,"invalid dragon head")
-- Wrong hop direction at D1-R (48,22 expects dir=2 left, not dir=3 right)
fails(function() C[0x198](mockScript(fakeG,121,{3},{})) end,"not at matching dragon switch trigger")

-- Interruption/error rollback during 0x198: Scenes.timed fails when called outside coroutine
local beforeX=fakeG.player.x
fails(function() C[0x198](mockScript(fakeG,121,{2},{})) end)
check(fakeG.player.x==beforeX,"0x198 rollback preserves player x on interruption")
check(fakeField.dragonMotion==nil,"0x198 rollback clears transient dragonMotion")

-- Execute full 0x196 -> 0x198 -> 0x197 -> 0x19a -> 0x199 inside coroutine
-- verifying live dragonMotion + dragonAnim (switch -> arm -> head) + clean teardown
sfxLog={}
local co=coroutine.create(function()
  C[0x196](mockScript(fakeG,121,{},{}))
  C[0x198](mockScript(fakeG,121,{2},{}))
  C[0x197](mockScript(fakeG,121,{1,1},{}))
  C[0x19a](mockScript(fakeG,121,{},{1,1}))
  C[0x199](mockScript(fakeG,121,{},{1}))
end)
local ok,err=coroutine.resume(co)
check(ok,err)
check(fakeField.dragonMotion~=nil,"dragonMotion active during 0x198 hop")
local sample=Dragons.motion(fakeField,fakeG.time+4/60)
check(sample and sample.x<48 and sample.x>47 and sample.dir=="left","Dragons.motion interpolates hop")
ok,err=coroutine.resume(co)
check(ok,err)
check(fakeField.dragonMotion==nil and fakeField.dragonAnim and fakeField.dragonAnim.kind=="switch","0x197 switch animation active")
ok,err=coroutine.resume(co)
check(ok,err)
check(fakeField.dragonAnim and fakeField.dragonAnim.kind=="arm" and fakeField.dragonAnim.value==0,"0x19a arm animation active before commit")
ok,err=coroutine.resume(co)
check(ok,err)
check(fakeField.dragonAnim and fakeField.dragonAnim.kind=="head" and fakeField.dragonAnim.clip==6,"0x199 head animation active (clip 6 for 1->2)")
ok,err=coroutine.resume(co)
check(ok,err)
check(coroutine.status(co)=="dead","script coroutine finished cleanly")
check(fakeField.dragonMotion==nil and fakeField.dragonAnim==nil,"transient motion & anim cleared after script")
check(fakeG.player.x==47 and fakeG.player.y==22,"0x198 landed player on D1-R switch pad (47,22)")
check(Dragons.state(fakeG.player,1)==2,"D1 transitioned 1->2 after D1-R toggle")
check(sfxLog[1]==1374 and sfxLog[2]==1747 and sfxLog[3]==1747 and sfxLog[4]==1788 and sfxLog[5]==1789 and sfxLog[6]==1748 and sfxLog[7]==1753,"exact verified SFX sequence")

-- Reset restores initial states
Dragons.reset(fakeG.player,fakeField)
check(Dragons.state(fakeG.player,0)==3 and Dragons.state(fakeG.player,1)==1 and Dragons.state(fakeG.player,2)==2,"reset restores ov37 initial states")

-- DragonView synthetic missing-cache & prop/foreground-hide checks
local missingField={
  dragonData=fakeField.dragonData,
  cart={archive=function() error("missing a/1/6/2") end},
}
local missingRes,missingErr=DragonView.load(missingField)
check(missingRes==nil and missingErr==Dragons.missing,"DragonView.load fails cleanly on missing a/1/6/2")
local availOk,availErr=Dragons.available(missingField)
check(availOk==nil and availErr==Dragons.missing,"Dragons.available enforces a/1/6/2 consistently with DragonView.load")
local entranceProps=DragonView.props(fakeField,{map="zone:121",x=27,y=49,dir="up"},0)
check(#entranceProps==10,"entrance ground hides upper dragon 2 + arch (10 props visible)")
check(DragonView.actorHidden(fakeField,{map="zone:121",x=27,y=49,dir="up"},{id=4}),"actor 4 hidden from entrance ground")
check(not DragonView.actorHidden(fakeField,{map="zone:121",x=27,y=49,dir="up"},{id=8}),"guide actor 8 stays visible at entrance")
local northProps=DragonView.props(fakeField,{map="zone:121",x=27,y=22,dir="up"},0)
check(#northProps==16,"all 16 props visible once z<30")
check(northProps[1].id==0 and math.abs(northProps[1].angle-math.pi)<1e-6 and northProps[1].clip==4 and northProps[1].frame==80,"D0 head rotated 180 deg, state 3 clip 4")
check(northProps[6].id==5 and northProps[6].angle==0 and northProps[6].clip==9 and northProps[6].frame==80,"D1 head unrotated, state 1 clip 9")
check(northProps[11].id==10 and northProps[11].angle==0 and northProps[11].clip==6 and northProps[11].frame==80,"D2 head unrotated, state 2 clip 6")
check(northProps[16].id==15 and northProps[16].model==3 and northProps[16].clip==18,"prop 15 upper arch model 3 + BTA 18")

check(package.loaded["src.core.game5.native.Client"]==nil,"no legacy runtime loaded")

-- =========================================================================
-- 2. Prepared fixture IRBO cartridge checks (read-only BLACK_ROM)
-- =========================================================================
local romPath=os.getenv("BLACK_ROM")
if not romPath or romPath=="" then
  print(string.format("PASS synthetic %d/%d (set BLACK_ROM for prepared IRBO fixture checks)",passed,passed))
  return
end

local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Battle=require("src.core.game5.Battle")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local SaveData=require("src.core.SaveData")
check(SaveData.persistenceFs()==love.filesystem,"in-memory persistence filesystem guard")

local f=assert(io.open(romPath,"rb"))
local rom=f:read("*a"); f:close()
local cart=assert(Cart.open(rom))
local field=Field.new(cart)
local battle=Battle.new(cart)

local summary,verr=Dragons.verify(field)
check(summary,verr)
check(summary.nodes==85 and summary.lines==82 and summary.switches==6 and summary.joints==21,"verified IRBO zone 121 structure")

-- World coordinate projection valid across all 82 lines (straight + curved arcs)
local data=assert(Dragons.load(field))
local wp={map="zone:121",x=0,y=0,dir="up"}
for lid=0,data.count-1 do
  local ln=data.lines[lid]
  for d=0,ln.length do
    local wx,wy,wz=Dragons.world(field,wp,d,0,lid)
    check(wx==wx and wy==wy and wz==wz,"finite world coords on rail "..lid.." d="..d)
  end
end

-- Wrong-direction, cliff, blocked-rail, and plane-isolation checks
local function probe(x,y,rail,upper,states)
  local p={map="zone:121",x=x,y=y,rail=rail,upper=upper or nil,dir="up",flags={[620]=true},vars={}}
  Dragons.setState(p,states or Dragons.initial())
  return p
end

-- Cannot climb back up any of the 6 one-way switch cliffs
check(Dragons.step(field,probe(7,29),"left")=="wall","cannot climb D0-L cliff (7,29)->(6,29)")
check(Dragons.step(field,probe(17,29),"right")=="wall","cannot climb D0-R cliff (17,29)->(18,29)")
check(Dragons.step(field,probe(37,22),"left")=="wall","cannot climb D1-L cliff (37,22)->(36,22)")
check(Dragons.step(field,probe(47,22),"right")=="wall","cannot climb D1-R cliff (47,22)->(48,22)")
check(Dragons.step(field,probe(22,27,nil,true),"left")=="wall","cannot climb D2-L cliff U(22,27)->(21,27)")
check(Dragons.step(field,probe(32,27,nil,true),"right")=="wall","cannot climb D2-R cliff U(32,27)->(33,27)")

-- Cannot climb Drayden's 12-tile cliff from ground or staircase
check(Dragons.step(field,probe(24,5),"right")=="wall","cannot climb Drayden west cliff (24,5)->(25,5)")
check(Dragons.step(field,probe(27,7),"up")=="wall","cannot climb Drayden south cliff from stairs (27,7)->(27,6)")

-- Plane isolation: ground (29,49) cannot board upper Dragon 2 tail L50; upper (29,49) can
check(Dragons.step(field,probe(29,49,nil,false),"right")=="wall","ground (29,49) cannot board upper rail L50")
local k50,x50,_,r50=Dragons.step(field,probe(29,49,nil,true),"right")
check(k50=="floor" and r50==50 and x50==0,"upper (29,49) boards L50")

-- Ledge directions (wrong direction refused, right direction jumps 2 tiles)
check(Dragons.step(field,probe(52,29),"left")=="wall","cannot jump 0x72 ledge (51,29) leftward")
local lk,lx,ly,_,_,_,lhop=Dragons.step(field,probe(50,29),"right")
check(lk=="floor" and lx==52 and ly==29 and lhop,"jumps 0x72 ledge (51,29) rightward")
check(Dragons.step(field,probe(18,7),"left")=="wall","cannot jump 0x72 ledge (17,7) leftward")
check(Dragons.step(field,probe(40,27,nil,true),"down")=="wall","cannot jump 0x74 ledge U(40,28) downward")
local uk,ux,uy,_,_,uu,uhop=Dragons.step(field,probe(40,29,nil,true),"up")
check(uk=="floor" and ux==40 and uy==27 and uu==true and uhop,"jumps 0x74 ledge U(40,28) upward")
-- Rail ledges: L06 (0x75 down), L69 (0x74 up), L78 (0x75 down)
check(Dragons.step(field,probe(1,0,6),"up")=="wall","cannot jump L06 0x75 rail ledge upward")
local dk,dx,_,dr,_,_,dhop=Dragons.step(field,probe(0,0,7),"down")
check(dk=="floor" and dr==6 and dx==1 and dhop,"jumps L06 0x75 rail ledge downward")
check(Dragons.step(field,probe(0,0,69),"down")=="wall","cannot jump L69 0x74 rail ledge downward")
local pk,px,_,pr,_,_,phop=Dragons.step(field,probe(0,0,26),"up")
check(pk=="floor" and pr==69 and px==0 and phop,"jumps L69 0x74 rail ledge upward")
check(Dragons.step(field,probe(1,0,78),"up")=="wall","cannot jump L78 0x75 rail ledge upward")

-- Blocked dragon lines refused in initial state (D1 state=1 blocks L10/L11/L12 from L09 d=1)
for _,dir in ipairs({"up","left","right"}) do
  check(Dragons.step(field,probe(1,0,9),"up")=="wall","D1 state=1 blocks L09->L10")
  check(Dragons.step(field,probe(1,0,9),dir)=="wall","D1 state=1 blocks "..dir.." at n10")
end

-- Exit warp blocked by zone:120 actor 0 (405,145) before flag 620, open once flag 620 set
local pLocked=probe(27,49)
pLocked.flags={}
check(Dragons.step(field,pLocked,"down")=="wall","exit warp blocked while zone:120 door actor flag 620 is unset")
local exitTarget=Dragons.step(field,probe(27,49),"down")
check(type(exitTarget)=="table" and exitTarget.map=="zone:120" and exitTarget.x==405 and exitTarget.y==145,"exit warp reaches zone:120 (405,145) once flag 620 is set")

-- Return warp behind Drayden (27,0) -> (26,45) facing down
local retTarget=Dragons.step(field,probe(27,1),"up")
check(type(retTarget)=="table" and retTarget.map=="zone:121" and retTarget.x==26 and retTarget.y==46 and retTarget.dir=="down","return warp (27,0) lands at (26,46) facing down")

-- Full BFS using real Dragons.step + real Dragons.install command sequence!
local function maskOf(st)
  return st[0].side0 + st[0].side1*2 + st[1].side0*4 + st[1].side1*8 + st[2].side0*16 + st[2].side1*32
end
local function stateFromMask(m)
  local function mk(a,b) return {side0=a,side1=b,state=(a==0) and (b==0 and 0 or 3) or (b==0 and 2 or 1)} end
  return {
    [0]=mk(bit.band(m,1),bit.rshift(bit.band(m,2),1)),
    [1]=mk(bit.rshift(bit.band(m,4),2),bit.rshift(bit.band(m,8),3)),
    [2]=mk(bit.rshift(bit.band(m,16),4),bit.rshift(bit.band(m,32),5)),
  }
end
local function runSwitchCommands(p,sw)
  local g={player=p,field=field,time=0,audio={effect=function() end}}
  local c=coroutine.create(function()
    C[0x198](mockScript(g,121,{sw.dir},{}))
    C[0x197](mockScript(g,121,{sw.dragon,sw.side},{}))
    C[0x19a](mockScript(g,121,{},{sw.dragon,sw.side}))
    C[0x199](mockScript(g,121,{},{sw.dragon}))
  end)
  while coroutine.status(c)~="dead" do
    assert(coroutine.resume(c))
  end
end

local initM=maskOf(Dragons.initial())
local function keyOf(x,y,rail,upper,m)
  if rail~=nil then return string.format("R:%d:%d:%d",rail,x,m) end
  return string.format("%s:%d:%d:%d",upper and "U" or "G",x,y,m)
end
local queue={{x=27,y=49,rail=nil,upper=false,m=initM,swCount=0}}
local vis={[keyOf(27,49,nil,false,initM)]=true}
local head=1
local reachedActors,reachedSwitches={},{}
local draydenNoSwitch,reachedReturn,reachedExit=false,false,false
local dirs={"up","right","down","left"}
local dVec={{0,-1},{1,0},{0,1},{-1,0}}
local stateCache={}
for m=0,63 do stateCache[m]=stateFromMask(m) end
local z121=field:zone("zone:121")
local actorPos={}
for _,a in ipairs(z121.list) do
  if a.id~=9 then
    local info=Dragons.actorPlane(field,a.id)
    actorPos[(info.upper and "U:" or "G:")..a.x..","..a.y]={id=a.id,height=info.height}
  end
end

while head<=#queue do
  local cur=queue[head]; head=head+1
  local p={map="zone:121",x=cur.x,y=cur.y,rail=cur.rail,upper=cur.upper or nil,dir="up",flags={[620]=true},vars={}}
  Dragons.setState(p,stateCache[cur.m])
  if cur.rail==nil then
    local pInfo=cur.upper and "U:" or "G:"
    for i=1,4 do
      local ax,ay=cur.x+dVec[i][1],cur.y+dVec[i][2]
      local a=actorPos[pInfo..ax..","..ay]
      if a and not reachedActors[a.id] then
        local k=Dragons.step(field,p,dirs[i])
        if k=="actor" then
          reachedActors[a.id]={swCount=cur.swCount,m=cur.m}
          if a.id==4 and cur.swCount==0 then draydenNoSwitch=true end
        end
      end
    end
  end
  for i=1,4 do
    local k,nx,ny,nr,_,nu=Dragons.step(field,p,dirs[i])
    if type(k)=="table" then
      if k.map=="zone:120" then reachedExit=true
      elseif k.map=="zone:121" and k.x==26 and k.y==46 then reachedReturn=true end
    elseif k=="floor" then
      local nm,nSw=cur.m,cur.swCount
      local np={map="zone:121",x=nx,y=ny,rail=nr,upper=nu or nil,dir=dirs[i],flags={[620]=true},vars={}}
      local sw=Dragons.switchAt(np)
      if sw then
        reachedSwitches[sw.script]=true
        Dragons.setState(np,stateCache[cur.m])
        runSwitchCommands(np,sw)
        nx,ny=np.x,np.y
        nm=maskOf(Dragons.getState(np))
        nSw=nSw+1
      end
      local key=keyOf(nx,ny,nr,nu==true,nm)
      if not vis[key] then
        vis[key]=true
        queue[#queue+1]={x=nx,y=ny,rail=nr,upper=nu==true,m=nm,swCount=nSw}
      end
    end
  end
end

check(not draydenNoSwitch,"Drayden (actor 4) cannot be reached without flipping switches")
for sc=3,8 do check(reachedSwitches[sc],"switch script "..sc.." reachable via live Dragons.step") end
for id=0,8 do check(reachedActors[id]~=nil,"actor "..id.." reachable via live Dragons.step") end
check(reachedReturn,"return warp (27,0)->(26,46) reachable from Drayden platform")
check(reachedExit,"exit warp (26..28,50)->zone:120 reachable")

-- Safe Save/Continue + Reload + Reset check (in-memory Persistence only!)
require("src.core.GameVersion").set("black")
local function makeSaved(x,y)
  local p=Profile.new()
  p.name="HILBERT"
  p.stage=6
  p.starter=495
  p.season=1
  p.party={battle:mon(495,50)}
  p.caught["495"],p.seen["495"]=true,true
  p.map="zone:121"
  p.x,p.y,p.dir=x,y,"up"
  p.flags[620]=true
  return p
end

for _,pos in ipairs({{27,49},{26,46},{27,3},{7,29},{37,22}}) do
  local p=makeSaved(pos[1],pos[2])
  local sim={player=p,field=field,battle=battle}
  check(Profile.valid(p,field,battle),"Profile.valid accepts ground zone:121 ("..pos[1]..","..pos[2]..")")
  check(Persistence.write(sim),"Persistence.write succeeds at ("..pos[1]..","..pos[2]..")")
  local loaded,hasFile=Persistence.read(sim)
  check(hasFile and loaded and loaded.map=="zone:121" and loaded.x==pos[1] and loaded.y==pos[2],"Persistence round-trip at ("..pos[1]..","..pos[2]..")")
end

-- Exit to zone:120 and re-enter zone:121 via Gym door (405,144), verifying 0x196 reset
local pExit=makeSaved(27,49)
Dragons.setState(pExit,stateFromMask(0))
local exitStep=Dragons.step(field,pExit,"down")
check(type(exitStep)=="table" and exitStep.map=="zone:120" and exitStep.x==405 and exitStep.y==145,"exit to Opelucid City (zone:120)")
pExit.map,pExit.x,pExit.y,pExit.dir=exitStep.map,exitStep.x,exitStep.y,exitStep.dir
local reEnter=field:tile(pExit,405,144)
check(type(reEnter)=="table" and reEnter.map=="zone:121" and reEnter.x==27 and reEnter.y==49,"re-enter zone:121 at (27,49) via Gym door")
pExit.map,pExit.x,pExit.y,pExit.dir=reEnter.map,reEnter.x,reEnter.y,reEnter.dir
C[0x196](mockScript({player=pExit,field=field,time=0,audio={effect=function() end}},121,{},{}))
check(Dragons.state(pExit,0)==3 and Dragons.state(pExit,1)==1 and Dragons.state(pExit,2)==2,"re-entry 0x196 resets dragons to ov37 initial (3,1,2)")

-- Upper-plane and active-rail tile validation + blocked-rail rejection
local solved=stateFromMask(0) -- all dragons state=0
local pUpper=probe(42,1,nil,true,solved)
check(Dragons.tile(field,pUpper,42,1)=="floor","Dragons.tile validates upper walkway U(42,1)")
local pRail=probe(5,0,47,false,solved)
check(Dragons.tile(field,pRail,5,0,47)=="floor","Dragons.tile validates active rail L47 d=5")
local pBlockedRail=probe(5,0,47,false,Dragons.initial())
check(Dragons.tile(field,pBlockedRail,5,0,47)=="wall","Dragons.tile rejects blocked rail L47 in initial state")
Dragons.reset(pRail,field)
check(Dragons.state(pRail,0)==3 and Dragons.state(pRail,1)==1 and Dragons.state(pRail,2)==2,"reset restores initial states")

-- Plane-aware objectAt & attribute checks
check(Dragons.objectAt(field,probe(27,3),27,2).id==4,"objectAt finds Drayden from Drayden platform (27,3)")
check(Dragons.objectAt(field,probe(24,5),27,2)==nil,"objectAt ignores actors on different height band")
check(Dragons.objectAt(field,probe(53,19,nil,true),52,19).id==5,"objectAt finds upper trainer 5 from upper walkway")
check(Dragons.objectAt(field,probe(53,19,nil,false),52,19)==nil,"objectAt hides upper trainer 5 from ground plane")
check(Dragons.attribute(field,probe(29,49,nil,true),29,49)==163,"attribute reads upper plane joint 163")
check(Dragons.attribute(field,probe(29,49,nil,false),29,49)==0,"attribute reads ground plane 0 at (29,49)")
check(Dragons.attribute(field,probe(1,0,14),1,0)==163,"attribute reads rail cell 163 on L14 d=1")

-- Clean disposable in-memory save slots
local fn=SaveData.saveFilename("black")
for _,ext in ipairs({"",".tmp",".bak"}) do love.filesystem.remove(fn..ext) end

-- DragonView IRBO a/1/6/2 decode & draw dispatch check (prepared fixture)
local viewRes,viewErr=DragonView.load(field)
check(viewRes,viewErr)
for i=0,18 do check(viewRes[i]~=nil,"a/1/6/2 member "..i.." decoded") end
local drawn={}
local fakeScene={field=field}
local function stubMeshes(bytes,set,_,anim) return {{mesh={setTexture=function() end},bytes=bytes,set=set,anim=anim}} end
local function stubAnimate(parts,frame,clip) parts.lastFrame,parts.lastClip=frame,clip end
local function stubDraw(parts,x,y,z,angle) drawn[#drawn+1]={parts=parts,x=x,y=y,z=z,angle=angle} end
DragonView.draw(fakeScene,probe(27,49),0.5,stubMeshes,stubAnimate,stubDraw)
check(#drawn==10,"DragonView.draw emits 10 props at entrance (upper dragon hidden)")
drawn={}
DragonView.draw(fakeScene,probe(42,1,nil,true,solved),1.0,stubMeshes,stubAnimate,stubDraw)
check(#drawn==16,"DragonView.draw emits all 16 props on upper walkway")
check(drawn[1].angle==math.pi and drawn[1].parts.lastClip==viewRes[5] and drawn[1].parts.lastFrame==80,"solved D0 uses clip 5 frame 80 with pi yaw")
check(drawn[6].angle==0 and drawn[6].parts.lastClip==viewRes[5],"solved D1 uses clip 5")
check(drawn[11].angle==0 and drawn[11].parts.lastClip==viewRes[5],"solved D2 uses clip 5")
check(drawn[16].parts.lastClip==viewRes[18] and drawn[16].parts.lastFrame==30,"upper arch BTA0 advances at 30 fps")
-- Live switch/arm/head animation sampling
field.dragonAnim={kind="switch",dragon=1,side=1,start=1.0}
drawn={}
DragonView.draw(fakeScene,probe(42,1,nil,true,solved),1.5,stubMeshes,stubAnimate,stubDraw)
check(fakeScene.dragonMeshes[9].patternKey=="gym08_b.2|gym08_b.2_pl","switch BTP0 swaps to pressed frame at t+0.5s")
field.dragonAnim=nil

check(package.loaded["src.core.game5.native.Client"]==nil,"no legacy runtime loaded after IRBO checks")

print(string.format("PASS prepared IRBO eighth gym %d/%d (visited=%d states, 6/6 switches, 9/9 actors incl Drayden)",passed,passed,#queue))
