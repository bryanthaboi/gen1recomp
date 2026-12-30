-- Pokémon leaving and entering the field: the player's own switches, forced
-- ones, U-turn and the next one of a trainer.
-- These functions belong to every battle (see Encounter.lua).
local AI = require("src.core.game4.battle.AI")
local Abilities = require("src.core.game4.battle.Abilities")
local Animation = require("src.core.game4.battle.Animation")
local Carry = require("src.core.game4.battle.Carry")
local Holding = require("src.core.game4.battle.Holding")
local Lifecycle = require("src.core.game4.Lifecycle")
local Pages = require("src.core.game4.battle.Pages")
local Panels = require("src.core.game4.battle.Panels")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Seen = require("src.core.game4.dex.Seen")
local DSHooks = require("src.mods.DSHooks")
local DSStatus = require("src.mods.DSStatus")
local Runtime = require("src.mods.Runtime")
local Switching = {}
local floor = math.floor

-- Everything a Pokémon loses on leaving. Mimic and Transform are undone.
local function reset(mon)
  local mimic,original,born=mon.volatile.mimic,mon.volatile.original,mon.volatile.born
  mon.stages,mon.volatile={},{}
  if mimic then
    mon.moves[mimic.slot]=mimic.move
    mon.pp[mimic.copyKey]=nil
    mon.pp[mimic.key]=mimic.pp
  end
  if born then mon.primary,mon.secondary=born[1],born[2] end
  -- An ability gained after Transform goes first, one from before it last.
  Abilities.left(mon)
  for key,value in pairs(original or {}) do mon[key]=value end
  if original then Abilities.left(mon) end
end

-- What one did to others is over when it leaves or falls: love, Wrap and the
-- like, Mean Look, an aim at it, and what Mirror Move could have used. Baton
-- Pass hands the aim and Mean Look on (InitSwitchWork, InitFaintedWork).
function Switching:_forget(gone)
  local side,passing=self:position(gone),gone.volatile.passing
  for _,place in ipairs(self:places()) do
    local volatile=place.mon.volatile
    if volatile.infatuated==gone then volatile.infatuated=nil end
    if volatile.wrapper==gone then volatile.wrap,volatile.wrapMove,volatile.wrapper=nil,nil,nil end
    if not passing then
      if volatile.captor==gone then volatile.trapped,volatile.captor=nil,nil end
      if volatile.aim and volatile.aim.at==gone then volatile.aim=nil end
    end
    local copied=volatile.copied
    if copied then
      if place.side~=side then copied.last=nil end
      copied.by[gone]=nil
    end
  end
end

-- The party's record of one of the player's.
local function recorded(battle,mon)
  local side,slot=battle:position(mon)
  return side==1 and battle:recordAt(1,slot) or mon
end

function Switching:_leave(mon)
  local record=recorded(self,mon)
  self:_forget(mon)
  reset(mon)
  record.status,record.sleep=mon.status,mon.sleep
  DSStatus.leave(mon,record)
  if Holding.knocked(self,mon) then Holding.hold(self.cart,mon,nil) end
end

-- Party member index shares in the EXP for every opponent it faces, but not
-- for one that has just fallen.
function Switching:_faced(index)
  if not self.double then
    if self.foe.hp>0 then self.participants[index]=true end
    return
  end
  for _,foe in ipairs(self:living(2)) do self.foeParticipants[foe.slot][index]=true end
end

-- Whoever faces a new opponent shares its EXP.
function Switching:_faceNew(slot,known)
  if not self.double then self.participants={[self.active]=true} return end
  local set=known or {}
  for _,ally in ipairs(self:living(1)) do
    if self:controls(1,ally.slot)=="player" then set[self:indexAt(1,ally.slot)]=true end
  end
  self.foeParticipants[slot]=set
end

-- A replacement has taken its position. What lies on the ground there is up
-- to Upkeep:_settle. The opening pair and previews never pass through here.
-- An aim belongs to the place it was taken from, so it outlives a faint.
function Switching:_arrive(mon,old,oldIndex,reason)
  local side,slot=self:position(mon)
  local at=side and 2*side+slot
  local aim=at and self.aims[at]
  if aim then
    self.aims[at]=nil
    if reason=="faint" and self:position(aim.at) then mon.volatile.aim=aim end
  end
  DSStatus.arrive(mon,recorded(self,mon))
  Lifecycle.switched(self,mon,old,oldIndex,reason)
end

-- Queued actions of the one that left are dropped, except the end of the
-- turn. What was aimed at it now hits the new one, unless it fainted.
function Switching:_rebind(old,new)
  local actions={}
  for _,action in ipairs(self.actions) do
    if action.user~=old then
      if old.hp>0 and action.target==old then action.target=new end
      actions[#actions+1]=action
    elseif not action.move then actions[#actions+1]={user=new} end
  end
  self.actions=actions
end

-- The player's Pokémon makes way for a party member, a partner's for one of
-- theirs.
function Switching:_callIn(old,index)
  local _,slot=self:position(old)
  local oldIndex,partner=self:indexAt(1,slot),self:trainerAt(1,slot)
  self:_leave(old)
  local theirs=partner and partner.party[index-6]
  local sent=theirs or Roster.mon(self.cart,self.player.party[index])
  if not theirs and self.knocked and self.knocked[self.player.party[index]] then Rules.hold(self.cart,sent,nil) end
  self:put(1,slot,sent,index)
  self:_rebind(old,sent)
  if partner then Seen.see(self.player,sent)
  else self:_faced(index) end
  return sent,oldIndex
end

-- A trainer's Pokémon changes places with a reserve and can return later.
function Switching:_swapFoe(old,index)
  local party,_,slot=self.trainer.party,self:position(old)
  AI.count(party)
  local current=self:indexAt(2,slot)
  self:_leave(old)
  party[current],party[index]=party[index],old
  local sent=party[current]
  self:put(2,slot,sent,current)
  self:_rebind(old,sent)
  if not self.double then
    self:_faceNew(slot)
    self.entryHP=sent.hp
  end
  Seen.see(self.player,sent)
  return sent
end

-- The Pokémon of trainers that are still to come. Alone they come in order,
-- so later places are enough. With a slot, only those that can take it: two
-- trainers don't lend each other any.
function Switching:_foeReserves(slot)
  local list,trainer={},self.trainer
  if not trainer then return list end
  local out=self.double and self.enemySlots
  for i=out and 1 or self.enemyIndex+1,#trainer.party do
    if trainer.party[i].hp>0 and not (out and (i==out[1] or i==out[2]))
        and (not slot or not trainer.owner or trainer.owner[i]==slot) then list[#list+1]=i end
  end
  return list
end

-- And those of the player's partner.
function Switching:_partnerReserves()
  local list={}
  for i,mon in ipairs(self.partner and self.partner.party or list) do
    if mon.hp>0 and i+6~=self.activeSlots[2] then list[#list+1]=i+6 end
  end
  return list
end

-- Roar and Whirlwind. A trainer sends out a random healthy reserve.
function Switching:_reserve(target)
  if not self.trainer then return true end
  local choices={}
  local side,slot=self:position(target)
  if self:controls(side,slot)=="partner" then choices=self:_partnerReserves()
  elseif side==1 then
    local active=self:activeSlotSet()
    for i,record in ipairs(self.player.party) do
      if not active[i] and Roster.eligible(record) then choices[#choices+1]=i end
    end
  else choices=self:_foeReserves(slot) end
  -- With a fallen partner beside it one more is not enough (TryWhirlwind).
  local alone=self.double and self:controls(side,1)==self:controls(side,2) and not (side==2 and self.trainer.owner)
    and self:monAt(side,3-slot)
  if alone and alone.hp<=0 and #choices<2 then return nil end
  return #choices>0 and choices[self.random(#choices)] or nil
end

function Switching:_force(target,index)
  if not self.trainer then
    self:_finish("fled","")
    self.timer=0.5
    return
  end
  local sent,oldIndex
  if self:isAlly(target) then
    self:_save()
    sent,oldIndex=self:_callIn(target,index)
    if not self.double then self.lastMove=nil end
  else
    sent=self:_swapFoe(target,index)
    local _,slot=self:position(sent)
    self:_faceNew(slot,self.double and self.foeParticipants[slot])
  end
  self:_arrive(sent,target,oldIndex,"forced")
  self:_display(self:_text(603+self:side(sent),sent.name,sent.name.." was dragged out!"))
  Animation.send(self,sent,"dragged")
end

-- Whom the computer sends to a place next (BattleAI_PostKOSwitchIn), or nil.
-- taken are the ones that others wait for.
function Switching:_successor(side,slot,taken)
  if side==2 then AI.count(self.trainer.party) end
  return AI.next(self,side-1+2*(slot-1),taken)
end

-- The one that comes next moves up to the front of those still to come.
function Switching:_moveUp(index)
  local party,front=self.trainer.party,self.enemyIndex+1
  party[front],party[index]=party[index],party[front]
  return front
end

-- Whether U-turn takes its user out: someone has to be there to come in, and
-- the hit must not have ended the battle.
function Switching:_canPivot(user)
  local side=self:position(user)
  return side~=nil and self:_hasReserve(user) and not self:_routed(3-side)
end

-- The user of U-turn or Baton Pass leaves after its move. Whoever fell to the
-- move is only counted out when the next one is there (subscript 175).
function Switching:_pivot(user,move,target)
  local side,slot=self:position(user)
  if not side or not self:_hasReserve(user) then return self:_advance() end
  local function leave(shown)
    self:_save()
    local function relieve() self:_relieve(user) end
    if not Animation.vanish(self,user,shown,target) then return relieve() end
    self.phase,self.actor,self.resume,self.timer="action",nil,relieve,1/30
  end
  if user.volatile.passing then return leave() end
  local who=self:trainerAt(side,slot)
  local text
  if side==1 then
    text=self:_text(1067,{user.name,who and who.name or self.player.name or "Trainer"},user.name.." went back!")
  else
    text=self:_text(1069,{user.name,who.title and who.title.." "..who.name or who.name},
      user.name.." went back to "..who.name.."!")
  end
  self:_display(text,function()
    self:_chase(user,function(fell)
      if fell then return self:_advance() end
      leave(move)
    end)
  end)
end

-- Someone takes the place of the one that made way.
function Switching:_relieve(user)
  local side,slot=self:position(user)
  local kept=user.volatile.passing and Carry.pass(self,user) or nil
  local function after() self:_nibble() end
  if side==1 then
    if self:controls(1,slot)=="partner" then return self:_sendPartner(user,"pivot",kept,nil,after) end
    self.pivotSlot,self.kept,self.called=slot,kept,{[user]=true}
    self:_ask(slot)
    self.panel=Panels.new(self.cart,self.player,"forced",nil,self)
    return
  end
  local who=self:trainerAt(2,slot)
  local sent=self:_swapFoe(user,self:_successor(2,slot))
  if self.double then self:_faceNew(slot,self.foeParticipants[slot]) end
  if kept then Carry.receive(sent,kept) end
  self:_arrive(sent,user,nil,"pivot")
  self:_display(self:_text(972,{who.title,who.name,sent.name},sent.name.." entered battle."),after)
  Animation.send(self,sent)
end

-- index is 1 or the front of those still to come.
function Switching:_sendEnemy(index)
  local trainer=self.trainer
  local old,oldIndex=self.foe,self.enemyIndex
  self:put(2,1,trainer.party[index],index)
  self:_faceNew(1)
  self.entryHP=self.foe.hp
  Seen.see(self.player,self.foe)
  local lines={self:_text(972,{trainer.title,trainer.name,self.foe.name},self.foe.name.." entered battle.")}
  if index==1 then
    self:_display(lines[1],function()
      self:_display(self:_text(979,self.ally.name),function() self:_ready() end)
      Animation.send(self,self.ally)
    end)
  else
    self:_arrive(self.foe,old,oldIndex,"faint")
    self:_messages(lines,function() self:_advance() end)
  end
  Animation.send(self,self.foe)
end

-- The next one takes a place in a double battle where old has fainted.
function Switching:_sendNext(slot,old,index)
  local trainer,oldIndex=self:trainerAt(2,slot),self:indexAt(2,slot)
  local sent=self.trainer.party[index]
  self:put(2,slot,sent,index)
  self:_faceNew(slot)
  Seen.see(self.player,sent)
  local lines={self:_text(972,{trainer.title,trainer.name,sent.name},sent.name.." entered battle.")}
  self:_arrive(sent,old,oldIndex,"faint")
  self:_messages(lines,function() self:_advance() end)
  Animation.send(self,sent)
end

-- The partner's next one takes the place of old. The player reads the same
-- words as for one of their own (GetSendOutMessage).
-- kept is what Baton Pass hands over.
function Switching:_sendPartner(old,reason,kept,index,after)
  local side,slot=self:position(old)
  local sent,oldIndex=self:_callIn(old,index or self:_successor(side,slot))
  if kept then Carry.receive(sent,kept) end
  self:_arrive(sent,old,oldIndex,reason)
  self:_display(self:_text(979,sent.name,"Go! "..sent.name.."!"),after)
  Animation.send(self,sent)
end

local function stays(self)
  local set=(self.player.settings and self.player.settings[3])==1
  if not (DSHooks.host(self) and Runtime.wantsHook("battle.style")) then return set end
  local style=Runtime.call("battle.style",function() return set and "set" or "shift" end,self)
  return style=="set" or style~="shift" and set
end

-- Subscript 231. The new opponent is named before the free switch,
-- but only registered in the Pokédex when actually sent out.
function Switching:_nextOpponent(chosen)
  local trainer,index=self.trainer,self:_moveUp(chosen or self:_successor(2,1))
  local function send()
    self.panel,self.between=nil,nil
    self:_sendEnemy(index)
  end
  if stays(self) then return send() end
  if not Roster.first(self.player,self:activeSlotSet()) then return send() end
  local text=Rules.message(self.cart,197,835,{trainer.title,trainer.name,trainer.party[index].name},true)
  local pages={}
  for page in text:gmatch("[^\f]+") do pages[#pages+1]=page end
  self:_messages(pages,function()
    self:_options(1215,function(yes)
      if not yes then return send() end
      self.between=send
      self.panel=Panels.new(self.cart,self.player,"party",send,self)
    end)
  end)
end

-- The player picks who takes a place.
function Switching:_replacement(slot)
  self.replaceSlot=slot
  local function party()
    self:_ask(self.double and slot or nil)
    self.panel=Panels.new(self.cart,self.player,"forced",nil,self)
  end
  if self.trainer or stays(self) then return party() end
  self:_display(self:_text(11),function()
    self:_options(1217,function(yes)
      if yes then return party() end
      local away,how=self:_escape()
      if away then return self:_finish("fled",how or self:_text(781)) end
      self:_display(self:_text(794),party)
    end)
  end)
end

-- The place among the actions of an opponent's Pursuit that is still to come,
-- and the move, which an Encore may have forced on it (BtlCmd_TryPursuit).
function Switching:_chased(old)
  local side=self:position(old)
  for _,place in ipairs(self:living(3-side)) do
    local user=place.mon
    for i,action in ipairs(self.actions) do
      if action.user==user and action.move and not action.kind then
        local move=action.move
        for _,mv in ipairs(user.volatile.encore and user.moves or {}) do
          if mv.key==user.volatile.encore then move=mv end
        end
        if move.effect==128 and user.status~="sleep" and user.status~="freeze" and not Abilities.loafs(user,self)
            and (not move.key or (user.pp[move.key] or 0)>0) then return i,move end
      end
    end
  end
end

-- An opponent about to use Pursuit does so while old is on its way out, at
-- double power and without fail. Only sleep, ice and Truant keep it from
-- that. after comes once it is over, and is told whether old fell.
function Switching:_chase(old,after)
  local i,move=self:_chased(old)
  if not i then return after(false) end
  local user,oldHp=table.remove(self.actions,i).user,old.hp
  local text,detail=self:_attack(user,old,move,{switching=true,skipStatus=true})
  self:_save()
  local told=self.told
  self.told=nil
  local function done()
    if self:_casualties(done) then return end
    if old.hp==0 then return after(true) end
    return self:_chase(old,after)
  end
  self:_show(text,detail,told and function() Pages.close(self,told,done) end or done,told)
  if not told then Animation.action(self,user,old,move,self.outcome,user.hp,oldHp) end
end

-- old is called back with text. Pursuit gets in before it is in its Ball. The
-- one that was chosen comes in even if there is nothing left to call back.
function Switching:_withdraw(old,text,after)
  self:_display(text,function()
    self:_chase(old,function(fell)
      if fell then return after() end
      self.phase,self.actor,self.resume,self.timer="action",nil,after,1/30
      Animation.recall(self,old)
    end)
  end)
end

-- A switch chosen in a double battle, when its turn comes.
function Switching:_switchAction(action)
  local old,record=self:monAt(1,action.slot),self.player.party[action.to]
  if not old or old.hp<=0 or not Roster.eligible(record) or self:isActiveSlot(action.to) then return self:_advance() end
  local function send()
    self:_save()
    local sent,oldIndex=self:_callIn(old,action.to)
    self:_arrive(sent,old,oldIndex,"switch")
    self:_display(self:_text(979,sent.name,"Sent out "..sent.name.."."),function() self:_advance() end)
    Animation.send(self,sent)
  end
  self:_withdraw(old,self:_text(985,old.name),send)
end

-- A trainer or the partner calls one back for another (subscript 9). after
-- is for a switch of the player's that comes next.
function Switching:_callBack(action,after)
  after=after or function() self:_advance() end
  local old=action.user
  local side,slot=self:position(old)
  if not side or old.hp<=0 then return after() end
  local who=self:trainerAt(side,slot)
  local function send()
    local sent,oldIndex
    if side==1 then
      sent,oldIndex=self:_callIn(old,action.to)
    else
      sent=self:_swapFoe(old,action.to)
      if self.double then self:_faceNew(slot,self.foeParticipants[slot]) end
    end
    self:_arrive(sent,old,oldIndex,"switch")
    self:_display(side==1 and self:_text(979,sent.name,"Go! "..sent.name.."!")
      or self:_text(972,{who.title,who.name,sent.name},sent.name.." entered battle."),after)
    Animation.send(self,sent)
  end
  self:_withdraw(old,side==1 and self:_text(985,old.name)
    or self:_text(989,{who.title,who.name,old.name},who.name.." withdrew "..old.name.."!"),send)
end

-- What the player says on calling one back depends on how much HP the
-- opponent lost to it.
function Switching:_recallText(between)
  local lost=between and 0 or floor(100*(self.entryHP-self.foe.hp)/self.entryHP)%65536
  return self:_text(lost==0 and 984 or lost<25 and 985 or lost<50 and 988 or lost<75 and 986 or 987,self.ally.name)
end

-- The player's own takes a place. What is said depends on how much HP the
-- opponent has left, if any.
function Switching:_sendOwn(slot,index,reason,after)
  local old=self:monAt(1,slot)
  local sent,oldIndex=self:_callIn(old,index)
  self.called=nil
  if self.kept then Carry.receive(sent,self.kept) self.kept=nil end
  self.entryHP=self.foe.hp
  self:_arrive(sent,old,oldIndex,reason)
  local hp=(self.foe.hp==0 or self.double) and 1000 or floor(1000*self.foe.hp/self.foe.maxHp)
  local id=hp<100 and 982 or hp<325 and 983 or hp<550 and 981 or hp<775 and 980 or 979
  self:_display(self:_text(id,sent.name,"Sent out "..sent.name.."."),after or function() self:_advance() end)
  Animation.send(self,sent)
end

-- The player picked party member index. required replaces a fainted one.
-- Returns false when it can't come in.
function Switching:switch(index,required)
  local record=self.player.party[index]
  if not Roster.eligible(record) or self:isActiveSlot(index) then return false end
  -- The free switch before a trainer's next Pokémon.
  local between=self.between
  local pivot=self.pivotSlot~=nil
  if not between and not required and not pivot
      and Rules.trappedBy(self.ally,self.double and self.foes or self.foe,false) then
    return false
  end
  if self.double and not required and not pivot then
    self.panel=nil
    self.pendingSwitchSlot=index
    self:_queueDouble({kind="switch",slot=self.commandSlot,to=index})
    return true
  end
  self:_save()
  self.lastMove,self.panel=nil,nil
  -- Both sides have one to send, and mine is known now (see Upkeep:_refill).
  if required and self.refilling and not pivot then
    for _,place in ipairs(self.refilling) do
      if place.side==1 and place.slot==(self.replaceSlot or 1) then place.index=index end
    end
    self.replaceSlot=nil
    return self:_refill()
  end
  local slot=self.pivotSlot or self.replaceSlot or 1
  self.pivotSlot,self.replaceSlot,self.between=nil,nil,nil
  local function send()
    self:_sendOwn(slot,index,pivot and "pivot" or required and "faint" or "switch",
      between and function() self:_touchDown(between) end or pivot and function() self:_nibble() end)
  end
  if required or pivot then send() return true end
  local other=not between and self:_enemyTurn() or nil
  if not between then Lifecycle.turnStarted(self,"switch",nil,index) end
  local function recall()
    self:_withdraw(self.ally,self:_recallText(between),send)
  end
  if between then recall() return true end
  local function leave() if not self:_tighten(recall) then recall() end end
  -- Of two switches the faster one's comes first.
  if other.kind=="call" and self:_faster(self.foe,self.ally) then
    self:_callBack(table.remove(self.actions,1),leave)
  else leave() end
  return true
end

return Switching
