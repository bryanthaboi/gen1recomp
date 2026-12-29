-- Focused integrated regression for Party Fly to the League after first-clear Continue (#5672).
-- Reuses #5549 and #5593 evidence without replaying room battles or using private saves:
--   1. Synthetic checks (CI-safe): eligibility refusal & no-owners departure refusal.
--   2. Prepared IRBO Party Fly (menu/Services -> Services.fly(g,136)) after first-clear Continue:
--      lands at zone:136 (19,49) down, runs #272 e4 clearing prior wins 0x969..0x96c, resets
--      stale guard (30,48) -> base (29,48) down, preserves postgame/0x960/40a1, and keeps the
--      zone:137 rematch statue closed without entering Center 146.
--   3. Contrast with Continue (Persistence write+read, no fresh enter): retains valid state,
--      partial/prior wins, and same-visit guard pose.
--   4. Rollback on Fly init failure: returns false,reason, sets g.scriptError, restores departure
--      map/position/season/steps/flags/guard pose/modData identity and valid profile.
package.path="src/?.lua;src/?/init.lua;tests/?.lua;tests/?/init.lua;"..package.path

local passed,failed=0,0
local function check(ok,msg)
  if ok then passed=passed+1
  else failed=failed+1; io.stderr:write("FAIL: "..msg.."\n") end
end

local Services=require("src.core.game5.Services")

-- 1. Synthetic checks (no BLACK_ROM required)
do
  local mockG={
    player={map="zone:136",x=19,y=49,dir="down",stage=5,
      badges={[5]=true},party={{id=495,hp=50,moves={{id=19,pp=15}}}},
      services={visited={[136]=true}}},
    field={
      mapName=function(_,id) return "zone:"..id end,
      zone=function() return {id=136,x=19,y=49,place=44,matrix={}} end,
      tile=function() return "floor" end,
    },
  }
  check(Services.fly(mockG,136)==false,"synthetic: Fly refused when departure zone lacks matrix.owners (incl 136 same-map)")
  mockG.player.services.visited={}
  check(Services.fly(mockG,136)==false,"synthetic: Fly refused for unvisited destination")
end

local romPath=os.getenv("BLACK_ROM")
if not romPath or romPath=="" then
  print(string.format("PASS synthetic %d/%d (set BLACK_ROM for prepared IRBO #5672 League Fly checks)",
    passed,passed+failed))
  os.exit(failed==0 and 0 or 1)
end

-- 2. Prepared IRBO integrated checks (read-only ROM, disposable in-memory Persistence FS)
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
local Persistence=require("src.core.game5.Persistence")
local SaveData=require("src.core.SaveData")
local MenuServices=require("src.core.game5.menu.Services")
local League=require("src.core.game5.field.League")
local Opening=require("src.core.game5.script.Opening")

local memFiles={}
SaveData.persistenceFs=function()
  return {
    getInfo=function(path) return memFiles[path] and {type="file",size=#memFiles[path]} or nil end,
    read=function(path) return memFiles[path] end,
    write=function(path,data) memFiles[path]=data; return true end,
    remove=function(path) memFiles[path]=nil; return true end,
    createDirectory=function() return true end,
  }
end

local cart=assert(Cart.open(rom))
local field=Field.new(cart)
local text=Text.new(cart)
local battle=Battle.new(cart)

local function makePostClearSession()
  local modSentinel={tag="preserve-modData"}
  local p=Profile.new()
  p.name="Hilbert"; p.stage=5; p.starter=495; p.postgame=true; p.credits=1
  local flyer=battle:mon(495,60)
  flyer.moves[1]={id=19,pp=15,maxPp=15} -- HM02 Fly
  p.party={flyer}
  p.seen={["495"]=true}; p.caught={["495"]=true}
  p.badges={[1]=true,[2]=true,[3]=true,[4]=true,[5]=true,[6]=true,[7]=true,[8]=true}
  local town=field:zone("town")
  p.map="town"; p.x=town.x; p.y=town.y; p.dir="down"; p.returnPoint=1
  p.flags={[0x960]=true,[0x969]=true,[0x96a]=true,[0x96b]=true,[0x96c]=true}
  p.vars={[0x40a1]=1,[0x40b6]=6}
  p.services={
    visited={[136]=true,[392]=true},
    claimed={},care={},
    objects={["zone:136"]={[0]={x=30,y=48,dir="down"}}},
  }
  p.modData=modSentinel
  Opening.sync(p)

  local g={
    cart=cart,field=field,battle=battle,player=p,time=0,mode="field",
    season=1,steps=7,lines={},menuChoice=nil,
    text={get=function(_,b,i,st) return text:get(b,i,st) end},
    audio={effect=function() end,fadeMusic=function() end,stopEffect=function() end},
    music=function() end,
    say=function(self,msg) self.lines[#self.lines+1]=msg end,
    ask=function(self,prompt) self.lines[#self.lines+1]=prompt; return true end,
    place=function(self,t)
      self.player.map,self.player.x,self.player.y,self.player.dir=t.map,t.x,t.y,t.dir or self.player.dir
      self.player.rail,self.player.upper,self.player.liftHeight=t.rail,t.upper,t.liftHeight
      self.steps=0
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
      if self.mode=="services" then
        self:resume(self.menuChoice)
      elseif Scenes.active(self.mode) then
        self.time=self.time+1/60
        Scenes.update(self,1/60,true)
      else
        self:resume(true)
      end
    end
    error("event coroutine did not finish")
  end
  return g,p,modSentinel
end

local function guardPos(p)
  for _,a in ipairs(field:actors(p)) do
    if a.id==0 then return a.x,a.y,a.dir end
  end
end

-- 2a. Party Fly menu -> zone:136 after first-clear Continue (without entering Center 146)
do
  memFiles={}
  local g,p=makePostClearSession()
  check(Profile.valid(p,field,battle),"pre-Fly post-clear profile valid")
  local dests=Services.destinations(g)
  local league
  for _,d in ipairs(dests) do if d.zone==136 then league=d; break end end
  check(league~=nil,"League (zone:136) listed in Fly destinations")

  g.menuChoice=league
  g:event(MenuServices.fly)
  check(not g.scriptError,"Party Fly to 136 completes with no scriptError ("..tostring(g.scriptError)..")")
  check(p.map=="zone:136" and p.x==19 and p.y==49 and p.dir=="down",
    string.format("Party Fly lands at zone:136 (19,49 down), got %s (%d,%d %s)",p.map,p.x,p.y,p.dir))
  check(not field:triggerAt(p,19,49),"no trigger on zone:136 Fly landing (19,49)")
  for _,flag in ipairs(League.winFlags) do
    check(not p.flags[flag],"Party Fly runs #272 e4 clearing prior E4 win flag 0x"..string.format("%x",flag))
  end
  check(p.postgame==true and p.credits==1 and p.flags[0x960]==true and p.vars[0x40a1]==1 and p.vars[0x40b6]==6,
    "Party Fly preserves postgame, credits, 0x960, 40a1, and 40b6")
  local gx,gy,gd=guardPos(p)
  check(gx==29 and gy==48 and gd=="down",
    string.format("Party Fly resets stale guard (30,48) -> base (29,48 down), got (%s,%s %s)",
      tostring(gx),tostring(gy),tostring(gd)))
  check(not (p.services.objects["zone:136"] and p.services.objects["zone:136"][0]),
    "stale temporary guard record cleared on Fly arrival")
  check(field:zone("zone:136").fly and not field:zone("zone:137").fly,"Fly leaves the League's grounds and not its hall")
  check(Profile.valid(p,field,battle),"post-Fly profile valid on zone:136")

  -- Enter zone:137 directly from zone:136 WITHOUT entering Center 146 -> rematch gate must stay closed!
  g:event(Story.warp,{map="zone:137",x=31,y=50,dir="up"})
  check(not g.scriptError and p.map=="zone:137","entered zone:137 directly without Center visit")
  check(not League.allDefeated(p),"League.allDefeated is false (0/4 wins) after Fly reset")
  p.x,p.y,p.dir=31,45,"up"
  g.lines={}
  local statueObj=field:objectAt(p,31,44)
  local statueKind=statueObj and statueObj.kind or field:tile(p,31,44)
  g:event(Story.talk,statueKind,31,44)
  check(not g.scriptError and p.map=="zone:137" and p.y==45,
    "rematch statue refuses early descent after Fly (stays on zone:137 y=45)")
end

-- 2b. Contrast with Continue (Persistence write + read, no fresh enter): retains valid state & wins
do
  memFiles={}
  local g,p=makePostClearSession()
  -- Case i: Continue inside zone:137 with 3/4 rematch wins retains wins
  p.map,p.x,p.y,p.dir="zone:137",31,48,"up"
  p.flags[0x96c]=nil
  check(Profile.valid(p,field,battle),"pre-Continue zone:137 3/4-win profile valid")
  local w1,we1=Persistence.write(g,"slot1")
  check(w1==true,"Continue contrast write z137 passes ("..tostring(we1)..")")
  local r1,e1,rec1,le1=Persistence.read(g,"slot1")
  check(r1 and e1 and not rec1 and not le1,"Continue read z137 succeeds")
  check(r1 and r1.map=="zone:137" and r1.flags[0x969] and r1.flags[0x96a] and r1.flags[0x96b] and not r1.flags[0x96c],
    "Continue inside zone:137 retains 3/4 wins without resetting")

  -- Case ii: Continue on zone:136 with same-visit accepted guard pose (30,48 down) & wins retains both
  memFiles={}
  p.map,p.x,p.y,p.dir="zone:136",32,48,"up"
  p.flags[0x96c]=true
  p.services.objects["zone:136"]={[0]={x=30,y=48,dir="down"}}
  check(Profile.valid(p,field,battle),"pre-Continue zone:136 profile valid")
  local w2,we2=Persistence.write(g,"slot1")
  check(w2==true,"Continue contrast write z136 passes ("..tostring(we2)..")")
  local r2,e2,rec2,le2=Persistence.read(g,"slot1")
  check(r2 and e2 and not rec2 and not le2,"Continue read z136 succeeds")
  local cgx,cgy,cgd=guardPos(r2)
  check(r2 and r2.map=="zone:136" and cgx==30 and cgy==48 and cgd=="down" and r2.flags[0x969] and r2.flags[0x96c],
    "Continue on zone:136 retains saved guard pose (30,48) and win flags (no fresh enter)")
end

-- 2c. Rollback on Fly init failure: returns false,reason, sets g.scriptError, restores departure & state
do
  memFiles={}
  local g,p,modSentinel=makePostClearSession()
  local Commands=require("src.core.game5.script.Commands")
  local orig24=Commands[0x24]
  Commands[0x24]=function() error("injected Fly 136 init failure") end
  local flyOk,flyReason
  local okCall=pcall(function()
    g:event(function(game) flyOk,flyReason=Services.fly(game,136) end)
  end)
  Commands[0x24]=orig24
  check(okCall and flyOk==false and flyReason and flyReason:find("injected Fly 136 init failure",1,true)~=nil,
    "failed Fly to 136 returns false,reason ("..tostring(flyReason)..")")
  check(g.scriptError==flyReason,"failed Fly records g.scriptError == reason")
  local town=field:zone("town")
  check(p.map=="town" and p.x==town.x and p.y==town.y and p.dir=="down",
    string.format("failed Fly rolls back to town (%d,%d down), got %s (%d,%d %s)",
      town.x,town.y,p.map,p.x,p.y,p.dir))
  check(g.season==1 and g.steps==7,"failed Fly restores g.season and g.steps")
  check(p.flags[0x969] and p.flags[0x96a] and p.flags[0x96b] and p.flags[0x96c],
    "failed Fly preserves pre-Fly win flags 0x969..0x96c")
  local gRec=p.services.objects["zone:136"] and p.services.objects["zone:136"][0]
  check(gRec and gRec.x==30 and gRec.y==48 and gRec.dir=="down",
    "failed Fly preserves pre-Fly guard record intact")
  check(rawequal(p.modData,modSentinel),"failed Fly preserves modData table identity")
  check(Profile.valid(p,field,battle),"failed Fly leaves profile valid")
end

print(string.format("PASS prepared IRBO #5672 League Fly %d/%d",passed,passed+failed))
os.exit(failed==0 and 0 or 1)
