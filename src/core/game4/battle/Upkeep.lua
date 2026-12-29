-- What happens between the actions and after the last one: Pokémon fainting
-- and being replaced, what waits for a newcomer, the end of the turn.
-- These functions belong to every battle (see Encounter.lua).
local Records = require("src.core.game4.Records")
local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Animation = require("src.core.game4.battle.Animation")
local Carry = require("src.core.game4.battle.Carry")
local Entry = require("src.core.game4.battle.Entry")
local Field = require("src.core.game4.battle.Field")
local HeldItems = require("src.core.game4.battle.HeldItems")
local Lifecycle = require("src.core.game4.Lifecycle")
local Panels = require("src.core.game4.battle.Panels")
local Report = require("src.core.game4.battle.Report")
local Residual = require("src.core.game4.battle.Residual")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Show = require("src.core.game4.battle.anim.Show")
local Types = require("src.core.game4.battle.Types")
local Words = require("src.core.game4.battle.Words")
local Upkeep = {}
local floor, max = math.floor, math.max

function Upkeep:_statName(stat) return Rules.statName(self.cart,stat) end
function Upkeep:_line(message,words) return Report.line(self,message,{}) or words end

-- Whether someone can take the place of mon: a trainer's own, each of two
-- has theirs.
function Upkeep:_hasReserve(mon)
  local side,slot=self:position(mon)
  if self:controls(side,slot)=="partner" then return #self:_partnerReserves()>0 end
  if side==1 then return Roster.first(self.player,self:activeSlotSet())~=nil end
  return #self:_foeReserves(slot)>0
end

-- Whether a side has nobody left to go on with.
function Upkeep:_routed(side)
  if #self:living(side)>0 then return false end
  if side==2 then return #self:_foeReserves()==0 end
  return not Roster.first(self.player,self:activeSlotSet()) and #self:_partnerReserves()==0
end

-- ------- the start of a turn

-- Users of Focus Punch say so before anything else happens, unless they are
-- asleep or loafing around. Returns whether anyone did. after comes when they have.
function Upkeep:_tighten(after)
  if self.tightened==self.turns then return false end
  self.tightened=self.turns
  local list,raging={},{}
  for _,action in ipairs(self.actions) do
    local user,move=action.user,action.move
    if move and move.effect==170 and move.key and user.hp>0 and user.status~="sleep"
        and not Abilities.loafs(user,self) then list[#list+1]=action end
    if move and move.effect==81 then raging[user]=true end
  end
  for _,mon in ipairs(self:mons()) do
    if mon.volatile.rage and not raging[mon] then Carry.relent(mon) end
  end
  if #list==0 then return false end
  local i=0
  local function nextOne()
    i=i+1
    if not list[i] then return after() end
    local user=list[i].user
    local function say()
      self:_display(self:_text(497+self:side(user),user.name,user.name.." is tightening its focus!"),nextOne)
    end
    self.phase,self.actor,self.panel,self.message,self.printer="action",nil,nil,"",nil
    if Animation.part(self,{user=user,target=user,move=list[i].move,pictures=true,blows={},bars={}}) then
      self.resume=say
    else say() end
  end
  nextOne()
  return true
end

-- ------- after every action

-- Toxic Spikes, Spikes and Stealth Rock.
local function hurt(battle,mon,part,lines,id,words)
  mon.hp=max(0,mon.hp-max(1,floor(part)))
  lines[#lines+1]=battle:_text(id+battle:side(mon),mon.name,words)
  if mon.hp==0 then Lifecycle.fainted(battle,mon) end
end
local function land(battle,mon,lines)
  local side=battle:position(mon)
  local state=battle.sides[side].state
  if mon.hp<=0 or Abilities.of(mon)==Abilities.MAGIC_GUARD then return end
  local toxic=state.toxicSpikes or 0
  if toxic>0 and Field.grounded(mon) then
    if Types.is(mon,3) then
      state.toxicSpikes=nil
      lines[#lines+1]=battle:_text(1064+side,nil,"The poison spikes disappeared!")
    else
      local kind=toxic>1 and "toxic" or "poison"
      local id=Ailments.refusal(mon,kind,nil,nil,Field.weather(battle))
      if not id then
        Ailments.afflict(mon,kind,battle.random,nil,nil,Field.weather(battle))
        lines[#lines+1]=battle:_text(Ailments.text[kind]+battle:side(mon),mon.name,mon.name.." was poisoned!")
      elseif id==650 then lines[#lines+1]=battle:_line(Words.ability(battle.cart,650,mon))
      elseif id==200 then lines[#lines+1]=battle:_text(200+battle:side(mon),mon.name) end
    end
  end
  if state.spikes>0 and Field.grounded(mon) then
    hurt(battle,mon,mon.maxHp/(state.spikes==1 and 8 or state.spikes==2 and 6 or 4),lines,429,
      mon.name.." is hurt by the spikes!")
  end
  if (state.stealthRock or 0)>0 and mon.hp>0 then
    hurt(battle,mon,mon.maxHp*Types.multiplier(5,mon)/8,lines,1079,"Pointed stones dug into "..mon.name.."!")
  end
end

-- Healing Wish and Lunar Dance.
local function bless(battle,mon,lines)
  local side,slot=battle:position(mon)
  local state=battle.sides[side].state
  local blessing=state.blessing
  if not blessing or blessing.slot~=slot or mon.hp<=0 then return end
  state.blessing=nil
  Ailments.cure(mon)
  if blessing.move==461 then
    for _,mv in ipairs(mon.moves) do if mv.key then mon.pp[mv.key]=mv.maxPP or mon.pp[mv.key] end end
  end
  lines[#lines+1]=battle:_text(blessing.move==461 and 1006 or 1005,nil,"The healing wish came true!")
  lines[#lines+1]=battle:_text((mon.hp<mon.maxHp and 184 or 187)+battle:side(mon),mon.name)
  mon.hp=mon.maxHp
end

-- Berries and the like, one after the other, and then the battle goes on.
function Upkeep:_nibble()
  local before={}
  for _,mon in ipairs(self:mons()) do before[mon]=mon.hp end
  local lines,mons=HeldItems.check(self)
  local i=0
  local function nextLine()
    i=i+1
    if not lines[i] then return self:_advance() end
    self:_display(lines[i],nextLine)
    Animation.action(self,mons[i],nil,nil,899,before[mons[i]],nil)
  end
  nextLine()
end

-- What awaits the ones that have just come out, in speed order. Returns the
-- lines.
local function receive(battle)
  local lines,out,new={},battle:mons(),0
  for _,mon in ipairs(out) do if not mon.volatile.arrived then new=new+1 end end
  for _,mon in ipairs(new>1 and battle:_bySpeed() or out) do
    if not mon.volatile.arrived then
      Entry.arrive(battle,mon)
      -- Whoever of the player's has been out (BattleSystem_FlagMonBattled).
      local side,place=battle:position(mon)
      local record=side==1 and battle:recordAt(1,place)
      battle.fielded=battle.fielded or {}
      if record then battle.fielded[record]=true end
      if battle.opened then
        land(battle,mon,lines)
        bless(battle,mon,lines)
      end
    end
  end
  battle.opened=true
  return lines
end

-- Only what lies on the ground, with who falls to it. after comes next.
function Upkeep:_touchDown(after)
  local lines=receive(self)
  self:_save()
  self:_messages(lines,function()
    local place=self:_down()
    if place then return self:_countOut(place,after) end
    after()
  end)
end

-- The places that somebody can still take. Of two that belong to the same
-- trainer the second one waits (TryReplaceFaintedMons).
function Upkeep:_vacancies()
  local battle,list=self,{}
  local function open(side,slot)
    local mon=battle:monAt(side,slot)
    return mon and mon.hp==0 and battle:_hasReserve(mon)
  end
  for slot=1,2 do
    for _,side in ipairs(battle.order) do
      local own=battle:controls(side,1)~=battle:controls(side,2) or side==2 and battle.trainer and battle.trainer.owner
      if open(side,slot) and (slot==1 or own or not open(side,1)) then
        list[#list+1]={side=side,slot=slot,mon=battle:monAt(side,slot)}
      end
    end
  end
  return list
end

-- Pictures that come before a message or after it, if there are any. go is
-- what follows.
function Upkeep:_before(go,start,...)
  if not self.animated then return go() end
  self.phase,self.actor,self.panel,self.message,self.printer="action",nil,nil,"",nil
  if start(self,...) then self.resume=go else go() end
end

-- That, and then what abilities and items do as soon as nobody is busy, one
-- after the other (see Entry.lua). Returns whether there was anything to say.
-- after comes when it was said, and has to ask again: there may be more.
function Upkeep:_settle(after)
  if not self.entering then
    local lines=receive(self)
    self.entering=Entry.steps(self)
    if #lines>0 then
      self:_save()
      self.entering=nil
      self:_messages(lines,after)
      return true
    end
    if self.refilling and (self.refilling[1] or self:_vacancies()[1]) then
      self.entering=nil
      return false
    end
    -- After the last turn's replacements, before their abilities.
    if self.closed==self.turns and self:_remark(after) then
      self.entering=nil
      return true
    end
  end
  local event=self.entering()
  if not event then self.entering=nil return false end
  local mon=event.mon
  local number=type(event.message)=="table" and event.message.id or event.message
  self:_save()
  local line=Report.line(self,event.message,{subject=mon,value=event.value}) or event.words
  if number==721 then
    self:_before(function()
      self:_display(line,function() self:_before(after,Animation.morph,mon,event.value,true) end)
    end,Animation.morph,mon,event.value)
    return true
  elseif Show.ahead[number] then
    self:_before(function() self:_display(line,after) end,Animation.ahead,mon or self.ally,Show.ahead[number])
    return true
  end
  self:_display(line,after)
  local old=event.old or mon and mon.hp
  if mon and (mon.hp~=old or Show.alone[number]) then
    Animation.action(self,mon,nil,nil,number,old,nil)
    self.turnEnd=self.animated and true or nil
  end
  return true
end

-- The next one who has fainted and was not counted out yet. The targets of a
-- move go in the order they were hit, before its user. Only one that Destiny
-- Bond took along goes before its target. self.falls has them.
function Upkeep:_down()
  local list=self:places(self.order[2])
  for _,place in ipairs(self:places(self.order[1])) do list[#list+1]=place end
  local best,found=math.huge,nil
  for _,place in ipairs(list) do
    if place.mon.hp==0 and not place.mon.fainted then
      local turn=#self.falls+1
      for i,mon in ipairs(self.falls) do if mon==place.mon then turn=i; break end end
      if turn<best then best,found=turn,place end
    end
  end
  return found
end

-- Someone sinks and is said to have fainted. The EXP comes later (_reward),
-- for those who had a part in it until now.
function Upkeep:_countOut(place,after)
  local mon,side,slot=place.mon,place.side,place.slot
  if Animation.fall(self,mon) then
    self.resume=function() self:_countOut(place,after) end
    return
  end
  mon.fainted=true
  -- files/battledata/script/subscript/subscript_0006_FaintMon.s:6
  Records.add(self.tally or self.player,side==1 and self:controls(side,slot)=="player" and 97 or 42)
  local aim=mon.volatile.aim
  if aim and aim.turns>1 then self.aims[2*side+slot]={at=aim.at,turns=aim.turns-1} end
  self:_forget(mon)
  if side==1 then self:_mourn(place)
  else self.owed[#self.owed+1]={mon=mon,slot=slot,sharers=self.double and self.foeParticipants[slot] or self.participants} end
  self:_save()
  -- Its box slides away meanwhile.
  self.fell=self.fell or {}
  self.fell[mon]=self.time
  self:_display(self:_text(30+self:side(mon),mon.name,mon.name.." fainted."),function()
    self:_syncActive()
    -- After Healing Wish the next one comes at once and is there for what is
    -- left of the turn.
    local blessing=self.sides[side].state.blessing
    if not blessing or blessing.slot~=slot or not self:_hasReserve(mon) then return after() end
    self:_reward(function()
      if self:controls(side,slot)=="player" then
        self.replaceSlot=slot
        self:_ask(self.double and slot or nil)
        self.panel=Panels.new(self.cart,self.player,"forced",nil,self)
      else self:_send(place,self:_successor(side,slot)) end
    end,true)
  end)
end

-- Shell Bell and what Life Orb costs, once everyone the move brought down has
-- been counted out (TryAfterMoveItems). Returns whether there was any.
function Upkeep:_settleUp(after)
  local toll=self.toll
  self.toll=nil
  if not toll or toll.user.hp<=0 or not self:position(toll.user) then return false end
  local user,line=toll.user,nil
  local old=user.hp
  HeldItems.finish({user=user,target=toll.target,move=toll.move,battle=self,opts={cart=self.cart},
    say=function(_,id) line=id end},toll.dealt)
  if user.hp==old then return false end
  if user.hp==0 then Lifecycle.fainted(self,user) end
  self:_save()
  -- Nothing is said about Life Orb.
  local function say()
    if self.held and user.hp>0 then self.held[user]=nil end
    if line then self:_display(self:_line(line),after) else after() end
  end
  if self.animated then
    self.held=self.held or {}
    self.held[user]={hp=old,status=Ailments.shown(user),doll=user.volatile.substitute~=nil}
    self.phase,self.actor,self.panel,self.message,self.printer="action",nil,nil,"",nil
    if Animation.part(self,{user=user,blows={},bars={{mon=user,hp=user.hp}},item=line and {10,user} or nil}) then
      self.resume=say
      return true
    end
  end
  say()
  return true
end

-- EXP for the opponents that have fallen since the last time. Returns whether
-- there was any, or always goes on with after.
function Upkeep:_reward(after,always)
  local owed,lines=self.owed,{}
  self.owed={}
  if owed[1] and Roster.first(self.player) then
    if not self.trainer and #self:living(2)==0 then self:_cheer(1129) end
    table.sort(owed,function(a,b) return a.slot<b.slot end)
    for _,fallen in ipairs(owed) do
      for _,line in ipairs(self:_spoils(fallen.mon,fallen.sharers)) do lines[#lines+1]=line end
    end
  end
  if #lines==0 and not always then return false end
  self:_messages(lines,after)
  return true
end

-- Someone fainted, or the battle is over. Returns true when there was
-- something to deal with. The next ones only come out at the end of the turn
-- (see _refill).
function Upkeep:_casualties(after)
  after=after or function() self:_advance() end
  local place=self:_down()
  if place then
    self:_countOut(place,after)
    return true
  end
  -- Everyone a move hits is hit before the rest of it.
  if self.actions[1] and self.actions[1].spreadFollowup then return false end
  if self:_settleUp(after) or self:_reward(after) then return true end
  self.falls={}
  -- With nobody left on either side it is a loss. A partner can't go on alone.
  if (self.partner or #self:living(1)==0) and not Roster.first(self.player) then
    self:_beaten()
    return true
  end
  if #self:living(2)==0 and #self:_foeReserves()==0 then
    self.actions={}
    self:_victory({})
    return true
  end
  return false
end

-- ------- the end of the turn

-- One step of it. The action comes back until there is none left.
function Upkeep:_residual(action)
  action.steps=action.steps or Residual.steps(self)
  local event=action.steps()
  if not event then return self:_advance() end
  table.insert(self.actions,1,action)
  local user,old,other=event.user,event.old,event.other
  if user and user.hp==0 and old>0 then Lifecycle.fainted(self,user) end
  self:_save()
  self:_display(self:_line(event.message,event.words),self:_afterBerries())
  -- Weather, Leech Seed, Leftovers and others have pictures of their own.
  local number=type(event.message)=="table" and event.message.id or event.message
  if user and user.hp~=old or other and other.hp~=event.otherOld or Show.alone[number] then
    local who=user or self.ally
    Animation.action(self,who,other,nil,number,user and old or who.hp,event.otherOld)
    self.turnEnd=self.animated and true or nil
  end
end

-- The one with that number takes the place of one that fell.
function Upkeep:_send(place,index)
  local side,slot=place.side,place.slot
  if side==2 then
    if self.double then return self:_sendNext(slot,place.mon,index) end
    return self:_sendEnemy(self:_moveUp(index))
  end
  if self:controls(1,slot)=="partner" then return self:_sendPartner(place.mon,"faint",nil,index) end
  self:_sendOwn(slot,index,"faint")
end

-- Every place that is free is filled before the next turn. Who comes is
-- settled for all of them first, the player's by asking. Then they come one
-- after the other, and only then do abilities have their say. A trainer's next
-- one is announced if it is the only one to come (subscripts 10 and 231).
-- Returns whether there was one to send.
function Upkeep:_refill()
  local queue=self.refilling
  if not queue or not queue[1] then
    queue=self:_vacancies()
    self.refilling=queue[1] and queue or nil
    if not queue[1] then return false end
    for _,place in ipairs(queue) do
      if self:controls(place.side,place.slot)~="player" then place.index=self:_successor(place.side,place.slot) end
    end
    if not self.double and not queue[2] and queue[1].side==2 then
      self.refilling=nil
      self:_nextOpponent(queue[1].index)
      return true
    end
  end
  for _,place in ipairs(queue) do
    if not place.index then self:_replacement(place.slot) return true end
  end
  local place=table.remove(queue,1)
  self:_send(place,place.index)
  return true
end

function Upkeep:_endTurn()
  if self.closed~=self.turns then
    self.closed=self.turns
    Lifecycle.turnEnded(self)
  end
  if self:_refill() then return end
  if self:_remark(function() self:_advance() end) then return end
  if self.turnEnd then
    self.turnEnd=nil
    self.message,self.timer,self.resume="",6/30,function() self:_choose() end
    return
  end
  return self:_choose()
end

return Upkeep
