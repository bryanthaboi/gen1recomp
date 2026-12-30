-- Focused integrated regression for League re-entry after final battle loss (#5549).
-- Verifies zone:136 (#272) + zone:146 (Center exit) + common trigger 2000 (#854 e1):
--   1. Synthetic check (CI-safe): Script.resetLocal clears only temporary guard poses on fresh zone:136.
--   2. Prepared IRBO first visit (40a1=0): #272 e4 moves actor 0 to (32,46), leaving (29,48) vacant;
--      stepping east (28,48)->(29,48) runs trigger 2000 (#854 e1) cleanly.
--   3. Natural #272 e3 accept (40a1=1, actor 0 -> 30,48) + same-map reload retains actor 0 at (30,48).
--   4. Post-loss Center 146 exit (40b6=5, 40a1=1, 40a2=2, flag 0xb9) -> fresh 136 (19,48):
--      actor 0 resets to base (29,48) down, 400a=111, east onto (29,48) blocked by guard (no e2000),
--      talking runs #272 e1, neighboring #272 e5 at (32,48) refuses with 141.7 and preserves earned state,
--      and legitimate onward path (146 Plasma Grunt when flag 0xb9 set; open 32,48->137 when unset) holds.
--   5. Failed fresh entry into zone:136 cleanly rolls back player position, vars, and guard pose.
package.path="src/?.lua;src/?/init.lua;tests/?.lua;tests/?/init.lua;"..package.path

local passed,failed=0,0
local function check(ok,msg)
  if ok then passed=passed+1
  else failed=failed+1; io.stderr:write("FAIL: "..msg.."\n") end
end

local Script=require("src.core.game5.script.Script")

-- 1. Synthetic checks (no BLACK_ROM required)
for _,pos in ipairs({{32,46},{30,48},{34,48}}) do
  local p={map="zone:136",flags={},vars={[0x400a]=111},services={objects={["zone:136"]={[0]={x=pos[1],y=pos[2],dir="down"}}}}}
  Script.resetLocal(p,{id=136})
  check(p.services.objects["zone:136"][0]==nil,
    string.format("resetLocal clears temporary guard pose (%d,%d down)",pos[1],pos[2]))
end
do
  -- Distinct pose (not temporary e4/e3) must be preserved
  local p={map="zone:136",flags={},vars={},services={objects={["zone:136"]={[0]={x=25,y=48,dir="down"}}}}}
  Script.resetLocal(p,{id=136})
  check(p.services.objects["zone:136"][0] and p.services.objects["zone:136"][0].x==25,
    "resetLocal preserves distinct non-temporary guard pose")
end

local romPath=os.getenv("BLACK_ROM")
if not romPath or romPath=="" then
  print(string.format("PASS synthetic %d/%d (set BLACK_ROM for prepared IRBO #5549 League re-entry checks)",
    passed,passed+failed))
  os.exit(failed==0 and 0 or 1)
end

-- 2. Prepared IRBO integrated checks (read-only ROM, disposable in-memory state)
_G.love=require("tests.love_stub")
_G.love.audio=nil
local fh=assert(io.open(romPath,"rb"))
local rom=fh:read("*a")
fh:close()

local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Text=require("src.core.game5.Text")
local Battle=require("src.core.game5.Battle")
local Story=require("src.core.game5.Story")
local Scenes=require("src.core.game5.Scenes")
local Profile=require("src.core.game5.Profile")
local Opening=require("src.core.game5.script.Opening")

local cart=assert(Cart.open(rom))
local field=Field.new(cart)
local text=Text.new(cart)
local battle=Battle.new(cart)

local function makeSession()
  local p=Profile.new()
  p.name="Hilbert"; p.stage=5; p.starter=495; p.party={battle:mon(495,55)}
  p.seen={["495"]=true}; p.caught={["495"]=true}
  p.map="zone:146"; p.x=7; p.y=12; p.dir="down"; p.returnPoint=12
  Opening.sync(p)
  local g={
    cart=cart,field=field,battle=battle,player=p,time=0,mode="field",
    lines={},answer=true,
    text={get=function(_,b,i,st) return text:get(b,i,st) end},
    audio={effect=function() end,fadeMusic=function() end,stopEffect=function() end},
    music=function() end,
    say=function(self,msg) self.lines[#self.lines+1]=msg end,
    ask=function(self,prompt)
      self.lines[#self.lines+1]=prompt
      return self.answer
    end,
    place=function(self,t)
      self.player.map,self.player.x,self.player.y,self.player.dir=t.map,t.x,t.y,t.dir or self.player.dir
      self.player.rail,self.player.upper,self.player.liftHeight=t.rail,t.upper,t.liftHeight
    end,
    scene=function(self,m) self.mode=m end,
  }
  function g:resume(answer)
    local ok,err=coroutine.resume(self.script,answer)
    if not ok then self.script=nil; error(err,0) end
    if coroutine.status(self.script)=="dead" then self.script=nil; self.mode="field" end
  end
  function g:event(fn,...)
    local args={...}
    self.script=coroutine.create(function() fn(self,unpack(args)) end)
    self:resume()
    for _=1,320 do
      if not self.script then return end
      if Scenes.active(self.mode) then
        self.time=self.time+1/60
        Scenes.update(self,1/60,true)
      else
        self:resume(self.answer)
      end
    end
    error("event coroutine did not finish")
  end
  return g,p
end

local function guardPos(p)
  for _,a in ipairs(field:actors(p)) do
    if a.id==0 then return a.x,a.y,a.dir end
  end
end

-- 2a. First visit (40a1=0, flag 0xb9 unset): #272 e4 vacates (29,48) -> east step runs trigger 2000 (#854 e1) cleanly
do
  local g,p=makeSession()
  g:event(Story.warp,{map="zone:136",x=19,y=48,dir="down"})
  check(not g.scriptError,"first visit fresh 136 init succeeds ("..tostring(g.scriptError)..")")
  local gx,gy,gd=guardPos(p)
  check(gx==32 and gy==46 and gd=="down",
    string.format("first visit #272 e4 moves guard to (32,46 down), got (%s,%s %s)",tostring(gx),tostring(gy),tostring(gd)))
  check(field:tile(p,29,48)=="floor","first visit leaves (29,48) vacant floor")

  -- Walk east (28,48) -> (29,48): triggers explicit common script 2000 (#854 e1) cleanly
  p.x,p.y,p.dir=29,48,"right"
  local stepped=Story.step(g,{x=28,y=48})
  check(stepped and not g.scriptError,"first visit (28,48)->(29,48) runs trigger 2000 (#854 e1) cleanly ("..tostring(g.scriptError)..")")
  check(p.x==29 and p.y==48 and p.vars[0x40a1]==nil,"trigger 2000 keeps player on (29,48) without altering 40a1")

  -- 2b. Natural #272 e3 acceptance at (32,48) + same-map reload retains guard pose at (30,48)
  g.answer=true
  g.lines={}
  p.x,p.y,p.dir=32,48,"up"
  local accepted=Story.step(g,{x=32,y=49})
  check(accepted and not g.scriptError,"natural #272 e3 accept succeeds ("..tostring(g.scriptError)..")")
  check(p.vars[0x40a1]==1,"#272 e3 accept sets 40a1=1")
  local ax,ay,ad=guardPos(p)
  check(ax==30 and ay==48 and ad=="down",
    string.format("#272 e3 accept moves guard to (30,48 down), got (%s,%s %s)",tostring(ax),tostring(ay),tostring(ad)))

  -- Same-map non-fresh reload retains guard at (30,48)
  local okRel,errRel
  g:event(function(game) okRel,errRel=Script.enter(game,field:zone("zone:136"),false) end)
  check(okRel and not errRel,"same-map reload of 136 succeeds ("..tostring(errRel)..")")
  local rx,ry,rd=guardPos(p)
  check(rx==30 and ry==48 and rd=="down",
    string.format("same-map reload retains guard at (30,48 down), got (%s,%s %s)",tostring(rx),tostring(ry),tostring(rd)))

  -- 2c. Post-232-loss state inside League Center 146 (40b6=5, 40a1=1, 40a2=2, flag 0xb9=true)
  -- with stale persisted actor 0 at (30,48 down) from prior e3 acceptance.
  p.map,p.x,p.y,p.dir="zone:146",7,12,"down"
  p.vars[0x40b6]=5
  p.vars[0x40a2]=2
  p.flags[0xb9]=true
  check(Profile.valid(p,field,battle),"pre-exit Center 146 post-loss profile valid")

  -- Confirm legitimate Castle return path actor (Plasma Grunt id=0 at 4,14) is visible in Center 146
  local gruntVisible=false
  for _,a in ipairs(field:actors(p)) do
    if a.id==0 and a.x==4 and a.y==14 then gruntVisible=true end
  end
  check(gruntVisible,"Center 146 Plasma Grunt (id=0 at 4,14) available for onward Castle return")

  -- Actual Center 146 exit to fresh zone:136 (19,48)
  g.lines={}
  g:event(Story.warp,{map="zone:136",x=19,y=48,dir="down"})
  check(not g.scriptError,"fresh exit 146->136 succeeds ("..tostring(g.scriptError)..")")
  check(p.map=="zone:136" and p.x==19 and p.y==48,"exited Center 146 to 136 (19,48)")
  check(p.vars[0x400a]==111 and p.vars[0x40b6]==5 and p.vars[0x40a1]==1 and p.vars[0x40a2]==2 and p.flags[0xb9]==true,
    "fresh 136 sets 400a=111 from flag 0xb9 while preserving 40b6=5 40a1=1 40a2=2")
  local bx,by,bd=guardPos(p)
  check(bx==29 and by==48 and bd=="down",
    string.format("fresh 136 resets stale guard to base (29,48 down), got (%s,%s %s)",tostring(bx),tostring(by),tostring(bd)))
  check(not (p.services.objects["zone:136"] and p.services.objects["zone:136"][0]),
    "stale temporary guard record cleared on fresh 136 entry")

  -- East check from (28,48) toward (29,48): guard occupies (29,48), blocking walk (no e2000 trigger)
  p.x,p.y,p.dir=28,48,"right"
  local stepKind=field:step(p,"right")
  check(stepKind=="actor","east (28,48)->(29,48) blocked by guard actor on (29,48) (got "..tostring(stepKind)..")")
  local obj=field:objectAt(p,29,48)
  check(obj and obj.id==0 and obj.script==1,"facing east at (28,48) targets guard actor 0 (#272 e1)")
  g.lines={}
  g:event(Story.talk,stepKind,29,48)
  check(not g.scriptError and #g.lines>=1,"talking to guard at (29,48) runs #272 e1 cleanly ("..tostring(g.scriptError)..")")

  -- Neighboring #272 e5 at (32,48) with 400a=111 refuses League entry cleanly and preserves earned state
  g.lines={}
  p.x,p.y,p.dir=32,48,"up"
  local trig5=Story.step(g,{x=32,y=49})
  check(trig5 and not g.scriptError,"neighboring #272 e5 at (32,48) runs cleanly ("..tostring(g.scriptError)..")")
  check(p.x==32 and p.y==49,"#272 e5 steps player south back to (32,49)")
  check(g.lines[1] and g.lines[1]:find("may not enter",1,true)~=nil,"#272 e5 shows 141.7 League-closed message")
  check(p.vars[0x40b6]==5 and p.vars[0x40a1]==1 and p.vars[0x40a2]==2 and p.vars[0x400a]==111 and p.flags[0xb9]==true,
    "#272 e5 preserves earned state")
  check(Profile.valid(p,field,battle),"post-e5 profile remains valid")

  -- Also confirm pre-Castle League re-entry (flag 0xb9 unset, 40a1=1) leaves (32,48) open toward courtyard warp (31,45)
  p.map,p.x,p.y="zone:146",7,12
  p.flags[0xb9]=nil
  g:event(Story.warp,{map="zone:136",x=19,y=48,dir="down"})
  check(not g.scriptError and p.vars[0x400a]==nil,"pre-Castle fresh 136 leaves 400a unset")
  p.x,p.y,p.dir=32,48,"up"
  check(not field:triggerAt(p,32,48) and field:tile(p,31,45)~="wall",
    "pre-Castle 40a1=1 leaves (32,48) trigger-free for onward path to courtyard warp (31,45)")
end

-- 2d. Clean rollback on failed fresh entry into zone:136 (restores map, pos, vars, and prior guard pose)
do
  local g,p=makeSession()
  p.map,p.x,p.y,p.dir="zone:146",7,12,"down"
  p.vars[0x40b6]=5; p.vars[0x40a1]=1; p.vars[0x40a2]=2; p.flags[0xb9]=true
  p.services={visited={},claimed={},care={},objects={["zone:136"]={[0]={x=30,y=48,dir="down"}}}}
  local Commands=require("src.core.game5.script.Commands")
  local orig24=Commands[0x24]
  Commands[0x24]=function() error("injected #272 e4 failure") end
  local okCall=pcall(function()
    g:event(Story.warp,{map="zone:136",x=19,y=48,dir="down"})
  end)
  Commands[0x24]=orig24
  check(okCall and g.scriptError and g.scriptError:find("injected #272 e4 failure",1,true)~=nil,
    "injected fresh 136 init failure surfaces scriptError cleanly")
  check(p.map=="zone:146" and p.x==7 and p.y==12 and p.dir=="down",
    string.format("failed fresh 136 rolls back to Center 146 (7,12 down), got %s (%d,%d %s)",p.map,p.x,p.y,p.dir))
  check(p.vars[0x400a]==nil and p.vars[0x40b6]==5 and p.vars[0x40a1]==1 and p.vars[0x40a2]==2 and p.flags[0xb9]==true,
    "failed fresh 136 preserves pre-warp vars & flags")
  local gRec=p.services.objects["zone:136"] and p.services.objects["zone:136"][0]
  check(gRec and gRec.x==30 and gRec.y==48 and gRec.dir=="down",
    "failed fresh 136 rolls back guard pose intact")
  check(Profile.valid(p,field,battle),"failed fresh 136 leaves profile valid")
end

print(string.format("PASS prepared IRBO #5549 League re-entry %d/%d",passed,passed+failed))
os.exit(failed==0 and 0 or 1)
