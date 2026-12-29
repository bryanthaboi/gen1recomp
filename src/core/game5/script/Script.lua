-- Field scripts live in a/0/5/7. Only the player's completed events are
-- persistent. An active command, including a prompt or battle, belongs to
-- the host's event coroutine until that command actually returns.
local Binary = require("src.import.gen5.Binary")
local commands = require("src.core.game5.script.Commands")
local Common = require("src.core.game5.script.Common")
local Streets = require("src.core.game5.script.Streets")
local DSWorld = require("src.mods.DSWorld")
local Script = {}
Script.__index = Script

function Script:byte()
  local n = self.r.u8(self.pc)
  self.pc = self.pc + 1
  return n
end

function Script:word()
  local n = self.r.u16(self.pc)
  self.pc = self.pc + 2
  return n
end

function Script:relative()
  local displacement = self.r.s32(self.pc)
  self.pc = self.pc + 4
  return self.pc + displacement
end

function Script:jump(target)
  assert(target >= self.base and target <= self.r.size-2, "invalid script destination")
  self.pc = target
end

function Script:call(target)
  assert(#self.calls < 32, "call depth exceeded")
  self.calls[#self.calls+1] = self.pc
  self:jump(target)
end

function Script:push(n)
  assert(#self.stack < 64, "value stack overflow")
  self.stack[#self.stack+1] = n
end

function Script:pop()
  return assert(table.remove(self.stack), "value stack underflow")
end

function Script:read(id)
  if id >= 0x8000 then return self.temp[id] or 0 end
  assert(id >= 0x4000, "invalid variable")
  return self.g.player.vars[id] or 0
end

function Script:write(id,n)
  assert(id >= 0x4000, "invalid variable")
  local vars = id >= 0x8000 and self.temp or self.g.player.vars
  vars[id] = n % 65536
end

function Script:value()
  local id = self:word()
  if id >= 0x4000 then return self:read(id) end
  return id
end

local function execute(self,entry,member,bank)
  self.entry,self.member,self.pc,self.at,self.op=entry,member or self.zone.script,0,0,nil
  self.bank=bank or self.zone.text
  self.temp,self.stack,self.slots,self.calls,self.moves=self.temp or {},{},{},{},{}
  self.spawned=nil
  self.temp[0x8011]=self.object and self.object.id or 0
  self.done,self.base,self.a,self.b,self.result,self.trainer=nil,nil,nil,nil,nil,nil
  local g, p = self.g, self.g.player
  p.flags, p.vars = p.flags or {}, p.vars or {}
  if not member and entry>=2000 then return Common.run(self,entry) end
  self.r = Binary.reader((g.cart or g.field.cart):member("a/0/5/7", self.member))
  local target
  for i=1,4096 do
    self.at = self.pc
    if self.r.u16(self.pc) == 0xfd13 then
      self.base = self.pc + 2
      break
    end
    local offset = self:relative()
    if i == self.entry then target = offset end
  end
  assert(self.base and target, "missing script entry")
  self:jump(target)
  if self.member==154 and entry==11 then
    self.at=target
    require("src.core.game5.script.Musical").prepare(self)
  end
  while self.limit.left>0 do
    self.limit.left=self.limit.left-1
    self.at, self.op = self.pc, nil
    self.op = self:word()
    local command = assert(commands[self.op], "unsupported command")
    command(self)
    if self.done then return end
  end
  error("instruction limit exceeded")
end

function Script:common(member,entry,bank)
  assert(self.depth<8,"common script depth exceeded")
  -- The save prompt has its own scratch variables. Its result (0x8000)
  -- is shared, but 0x8029 may still hold the caller's battle rule.
  local temp=self.temp
  if member==854 and entry==4 then
    temp={}
    for id,n in pairs(self.temp) do if id<0x8020 then temp[id]=n end end
  end
  local child=setmetatable({g=self.g,zone=self.zone,temp=temp,object=self.object,
    depth=self.depth+1,limit=self.limit},Script)
  self.child=child
  execute(child,entry,member,bank)
  if temp~=self.temp then self.temp[0x8000]=temp[0x8000] end
  if child.done and child.result=="lose" then self.done=true end
  self.child=nil
end

-- The companion archive member has six-byte event descriptors. Type 1
-- points to (variable, expected value, entry) records, terminated by zero.
-- Type 3 is separate from fresh entry. Street managers use it on reload.
function Script.resetLocal(p,zone)
  -- Overlay 10 +0x3894 clears flags through decimal 99 and zeroes
  -- (0x401f - 0x4000) words before looking up the type 2 event.
  p.flags,p.vars=p.flags or {},p.vars or {}
  for i=0,99 do p.flags[i]=nil end
  for i=0x4000,0x401e do p.vars[i]=nil end
  if p.services then p.services.stones,p.services.warps,p.services.removed=nil,nil,nil end
  if zone and zone.id==114 and p.services and p.services.objects then
    -- Member 228 entries 4..6 move only the two ends of each rotating
    -- obstacle. Their original coordinates correspond to zero switches.
    local actors=p.services.objects[p.map]
    if actors then
      for _,id in ipairs({3,4,6,7,9,10}) do actors[id]=nil end
    end
  end
  if zone and zone.id==136 and p.services and p.services.objects then
    -- Member 272 e4 moves the guard off (29,48) only before admission.
    -- Discard the temporary e4/e3 positions on a new visit. A reload
    -- within the same visit must retain the player's choice and pose.
    local actors=p.services.objects[p.map]
    local guard=actors and actors[0]
    if guard and guard.dir=="down" and not guard.rail and not guard.cut and not guard.sunk
        and (guard.x==32 and guard.y==46 or (guard.x==30 or guard.x==34) and guard.y==48) then
      actors[0]=nil
    end
  end
  if zone and zone.id==143 and p.services and p.services.objects then
    -- Member 286 e2 moves actor 0 from (15,6) to (15,8) facing down.
    -- Earlier visits could accumulate another two rows per transport.
    local actors=p.services.objects[p.map]
    local leader=actors and actors[0]
    if leader and leader.x==15 and leader.dir=="down" and not leader.rail
        and not leader.cut and not leader.sunk and leader.y>=8 and leader.y%2==0 then
      actors[0]=nil
    end
  end
end

local function enter(self)
  local zone=self.zone
  if self.entry=="init" then
    self.street=false
    if self.fresh~=false then
      if self.g.field.leagueProps then require("src.core.game5.field.LeagueProps").clear(self.g) end
      local p=self.g.player
      Script.resetLocal(p,zone)
      if zone.id==41 then require("src.core.game5.script.Opening").resetRecovery(p) end
      p.returnPoint=require("src.core.game5.field.ReturnPoints").forZone(zone.id) or p.returnPoint
    end
  end
  if not zone.init then return end
  local g=self.g
  if self.entry=="init" then
    require("src.core.game5.script.Opening").restore(g.player)
  end
  local r=Binary.reader((g.cart or g.field.cart):member("a/0/5/7",zone.init))
  local hooks={}
  for at=0,6*16,6 do
    self.at=at
    local kind=r.u16(at)
    if kind==0 then break end
    assert(kind<=4 and not hooks[kind],"unsupported zone event "..kind)
    hooks[kind]=kind==1 and at+6+r.s32(at+2) or r.u16(at+2)
  end
  if self.entry~="condition" then
    if hooks[2] then execute(self,hooks[2]) end
    if hooks[4] then
      self.hook=4
      execute(self,hooks[4])
      self.hook=nil
      if self.afterInit then
        local arrival=self.afterInit
        self.afterInit=nil
        execute(self,arrival)
      end
    end
    -- A warp may land directly on an event rectangle, before the next
    -- player-controlled step. Resolve it after the map's object setup.
    local p=g.player
    local trigger=g.field.triggerAt and g.field:triggerAt(p,p.x,p.y)
    if trigger and not self.arriving then return execute(self,trigger.script) end
  end
  if not hooks[1] then return end
  self.member,self.op,self.entry=zone.init,nil,"init"
  for at=hooks[1],hooks[1]+6*255,6 do
    self.at=at
    local var=r.u16(at)
    if var==0 then return end
    if (g.player.vars[var] or 0)==r.u16(at+2) then
      return execute(self,r.u16(at+4))
    end
  end
  error("unterminated zone events")
end

-- Some events grant items, move actors or set flags before the first
-- unsupported instruction. Rewind to the interaction boundary so retrying
-- cannot duplicate a reward or pass an unfinished objective.
local function copy(t,player)
  local out = {}
  for k,v in pairs(t) do
    -- The adopted mod table is shared with the loader.
    if player and k=="modData" then out[k]=v
    else out[k] = type(v)=="table" and copy(v) or v end
  end
  return out
end

function Script.snapshot(player)
  return copy(player,true)
end

function Script.restore(player,before)
  for k in pairs(player) do player[k]=nil end
  for k,v in pairs(before) do player[k]=v end
end

local function chain(self,fn,entry)
  fn(self,entry)
  if self.afterEvent then
    local nextEvent=self.afterEvent
    self.afterEvent=nil
    execute(self,nextEvent)
  end
  for _=1,8 do
    if not self.target then return end
    local arrival=self.nextEntry
    self.nextEntry,self.arriving=nil,arrival~=nil
    self.fresh=self.zone.id~=self.target.id
    self.zone,self.target,self.object=self.target,nil,nil
    self.at,self.op,self.entry,self.member=0,nil,"init",self.zone.init
    self.temp={}
    enter(self)
    if arrival then execute(self,arrival) end
    if self.roadArrival then require("src.core.game5.script.Road").landed(self) end
  end
  assert(not self.target,"warp depth exceeded")
end

local function run(g, zone, entry, object,fn)
  local self = setmetatable({g=g, zone=zone, member=zone.init, bank=zone.text,
    entry=entry, object=object, at=0,depth=0,limit={left=4096}}, Script)
  local player, before = g.player, Script.snapshot(g.player)
  local motion,prop=g.motion,g.field and g.field.scriptProp
  local camera=g.field and g.field.gateCamera
  local banner,cover,reveal=g.banner,g.cover,g.reveal
  local props=g.field and g.field.leagueProps
  if props then props=copy(props) end
  local suspended=g.gearSuspended
  local ok, err = pcall(chain,self,fn,entry)
  g.gearSuspended=suspended
  g.roadTrack,g.scriptBanner,g.moneyBox,g.balloon=nil,nil,nil,nil
  if g.field then
    g.field.scriptProp,g.field.release=prop,nil
    if g.field.cutin then require("src.core.game5.field.Cutin").release(g) end
  end
  if ok then
    if self.street~=nil then Streets.open(g,self.street or nil) end
    return true
  end
  while self.child do self=self.child end
  local cancelled=type(err)=="table" and err.cancelled
  g.banner,g.cover,g.reveal=banner,cover,reveal
  if g.field then g.field.gateCamera=camera end
  if g.field then g.field.leagueProps=props end
  if g.field and g.field.castleEffect then require("src.core.game5.field.CastleEffect").release(g) end
  if g.cruise then require("src.core.game5.field.Cruise").release(g) end
  if g.field then g.field.subwayTrain,g.field.unseen=nil,nil end
  g.battleTest,g.testResult=nil,nil
  if not self.limit.committed then
    Script.restore(player,before)
    g.motion=motion
  end
  if g.field and g.field.clearAnimation then g.field:clearAnimation() end
  g.speaker, g.textTop, g.walkScene, g.blackHold = nil, nil, nil, nil
  if cancelled then return nil,nil,self.limit.committed end
  local reason = tostring(err):gsub("^.-:%d+: ", "")
  local op = self.op and (" cmd 0x%04X"):format(self.op) or ""
  return nil, ("Zone %s, a/0/5/7 #%s entry %s +0x%X%s: %s"):format(
    tostring(self.zone.id), tostring(self.member), tostring(self.entry), self.at, op, reason),self.limit.committed
end

function Script.clearEvent(g)
  return run(g,g.field:zone(g.player.map),2,nil,require("src.core.game5.script.Clear").home)
end

function Script.run(g,zone,entry,object)
  local context=DSWorld.scriptStarted(g,entry,object and object.dir and object or nil)
  g.scriptObject=object
  local ok,err,committed=run(g,zone,entry,object,execute)
  g.scriptObject=nil
  if g.field then g.field.heldItem=nil end
  DSWorld.scriptEnded(g,context,ok)
  return ok,err,committed
end

function Script.enter(g,zone,fresh,landing)
  return run(g,zone,"init",nil,function(s)
    -- Fly can change the season and travel state during placement.
    -- Include that visit in the snapshot, before resetting map locals.
    if landing then g:place(landing) end
    s.fresh=fresh
    enter(s)
  end)
end

function Script.arrive(g,zone)
  return run(g,zone,"condition",nil,enter)
end

return Script
