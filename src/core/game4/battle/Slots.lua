-- Who stands where. Side 1 is the player's, side 2 the opponent's, and each
-- has one place, or two in a double battle.
-- battle.sides[n] has control, who decides for each place ("player",
-- "trainer", "wild" or "partner"), and state, what lies on that side: layers of spikes,
-- toxicSpikes and stealthRock, and the turns left of reflect, lightScreen,
-- mist, safeguard, tailwind and luckyChant. sealed has the opponents that used
-- Imprison, wishes has the coming Wishes by place, and blessing says that
-- Healing Wish waits for the next one. mon.side is the side it is on.
-- battle.field has what belongs to neither side: turns left of the weather
-- (weatherTurns, nil when it doesn't end), gravity and trickRoom.
-- battle.weather is nil, "rain", "sun", "sand", "hail" or "fog".
-- mon.volatile has what a Pokémon loses when it leaves the field. The stat
-- stages in mon.stages go with it.
-- battle.partner is the trainer who fights beside the player and has the
-- second place. Two opposing trainers share battle.trainer.party, where
-- battle.trainer.owner says whose each one is. Each keeps to one place.
-- These functions belong to every battle (see Encounter.lua).
local Abilities = require("src.core.game4.battle.Abilities")
local Roster = require("src.core.game4.battle.Roster")
local Slots = {order={1,2}}

function Slots:monAt(side,slot)
  if self.double then return (side==1 and self.allies or self.foes)[slot] end
  if slot~=1 then return nil end
  if side==1 then return self.ally end
  return self.foe
end

-- Its number in the player's party or the trainer's. A partner's Pokémon
-- count on from 7, so they are never taken for one of the player's.
function Slots:indexAt(side,slot)
  if self.double then return (side==1 and self.activeSlots or self.enemySlots)[slot] end
  if side==1 then return self.active end
  return self.enemyIndex
end

-- The saved record of one of the player's Pokémon.
function Slots:recordAt(side,slot)
  return side==1 and self.player.party[self:indexAt(1,slot)] or nil
end

function Slots:put(side,slot,mon,index)
  mon.side=self.sides[side]
  if self.fell then self.fell[mon]=nil end
  self:_toFront(side,slot,mon,index)
  if self.double then
    if side==1 then self.allies[slot],self.activeSlots[slot]=mon,index
    else self.foes[slot],self.enemySlots[slot]=mon,index end
    self:_syncActive()
  elseif side==1 then self.ally,self.active=mon,index
  else self.foe,self.enemyIndex=mon,index end
end

-- The party in its battle order (partyOrder): whoever comes out changes
-- places with the one in front, or with the second in a double battle. One
-- list for each trainer on that side, of the player's records or of Pokémon.
function Slots:lineup(side)
  self.lineups=self.lineups or {}
  if self.lineups[side] then return self.lineups[side] end
  local lists={{}}
  if side==1 then
    for i,record in ipairs(self.player.party or {}) do lists[1][i]=record end
    if self.partner then
      lists[2]={}
      for i,mon in ipairs(self.partner.party) do lists[2][i]=mon end
    end
  elseif self.trainer then
    if self.trainer.owner then lists[2]={} end
    for i,mon in ipairs(self.trainer.party) do
      local list=lists[self.trainer.owner and self.trainer.owner[i] or 1]
      list[#list+1]=mon
    end
  end
  self.lineups[side]=lists
  for _,place in ipairs(self:places(side)) do
    self:_toFront(side,place.slot,place.mon,self:indexAt(side,place.slot))
  end
  return lists
end

function Slots:_toFront(side,slot,mon,index)
  local lists=self.lineups and self.lineups[side]
  if not lists then return end
  local list,front=lists[lists[2] and slot or 1],lists[2] and 1 or slot
  local who=side==1 and self:controls(1,slot)=="player" and self.player.party and self.player.party[index] or mon
  for i,other in ipairs(list) do
    if other==who then list[front],list[i]=who,list[front] return end
  end
end

-- The trainer whose Pokémon has a place. Nothing for the player's own and
-- for wild ones.
function Slots:trainerAt(side,slot)
  if side==1 then return self:controls(1,slot)=="partner" and self.partner or nil end
  local trainer=self.trainer or nil
  return trainer and slot==2 and trainer.partnerTrainer or trainer
end

-- Whether one walks beside its trainer, so it comes in and leaves on foot
-- (BattleSystem_GetFollowMonSlot). A partner's first one may do so too.
function Slots:onFoot(mon)
  local side,slot=self:position(mon)
  if side~=1 then return false end
  if self:controls(1,slot)=="partner" then
    return self.partner.beside and self:indexAt(1,slot)==7 or false
  end
  return self.followerSlot~=nil and self.followerSlot==self:indexAt(1,slot)
end

-- Everyone out, the fainted too, as {side=,slot=,mon=}. The player's come
-- first, unless order says otherwise. With a side, only that one.
function Slots:places(side)
  local list={}
  for _,s in ipairs(side and {side} or self.order) do
    for slot=1,2 do
      local mon=self:monAt(s,slot)
      if mon then list[#list+1]={side=s,slot=slot,mon=mon} end
    end
  end
  return list
end

-- Whose party it belongs to, and its number there. Two trainers beside each
-- other share one list, but not each other's Pokémon.
function Slots:partyOf(mon)
  local side,slot=self:position(mon)
  if not side then return {} end
  local index=self:indexAt(side,slot)
  if side==1 then
    local partner=self:trainerAt(1,slot)
    if partner then return partner.party,index-6 end
    return self.player.party,index
  end
  local trainer=self.trainer
  if not trainer then return {} end
  if not trainer.owner then return trainer.party,index end
  local party,own={},nil
  for i,other in ipairs(trainer.party) do
    if trainer.owner[i]==slot then
      party[#party+1]=other
      if i==index then own=#party end
    end
  end
  return party,own
end

function Slots:living(side)
  local list={}
  for _,place in ipairs(self:places(side)) do
    if place.mon.hp>0 then list[#list+1]=place end
  end
  return list
end
function Slots:livingAllies() return self:living(1) end
function Slots:livingFoes() return self:living(2) end

function Slots:_seat(mon)
  local side,slot=self:position(mon)
  return (side==self.order[1] and 0 or 1)+2*(slot-1)
end

-- Only the Pokémon of living().
function Slots:mons(side)
  local list={}
  for i,place in ipairs(self:living(side)) do list[i]=place.mon end
  return list
end

-- The side and place of a Pokémon, or nothing once it has left.
function Slots:position(mon)
  for _,place in ipairs(self:places()) do
    if place.mon==mon then return place.side,place.slot end
  end
end

function Slots:isAlly(mon) return mon~=nil and self:position(mon)==1 end
function Slots:sideOf(mon) return self.sides[self:isAlly(mon) and 1 or 2] end
function Slots:sideAgainst(mon) return self.sides[self:isAlly(mon) and 2 or 1] end
function Slots:opponents(mon) return self:living(self:isAlly(mon) and 2 or 1) end

function Slots:controls(side,slot)
  return self.sides[side].control[slot]
end

-- The other one on its side, if it can fight.
function Slots:_partner(mon)
  local side,slot=self:position(mon)
  if not side or not self.double then return nil end
  local partner=self:monAt(side,3-slot)
  return partner and partner.hp>0 and partner or nil
end

function Slots:isActiveSlot(partyIndex)
  return self:activeSlotSet()[partyIndex]==true
end

function Slots:activeSlotSet()
  local set={}
  for _,place in ipairs(self:places(1)) do set[self:indexAt(1,place.slot)]=true end
  if self.double and self.pendingSwitchSlot then set[self.pendingSwitchSlot]=true end
  return set
end

-- In a double battle ally and foe are the ones the menus are about. That is
-- never the partner's.
function Slots:_syncActive()
  if not self.double then return end
  local allies,foes=self.allies,self.foes
  local slot=self.commandSlot or 1
  if self.partner then slot=1
  elseif not allies[slot] or allies[slot].hp<=0 then
    slot=(allies[1] and allies[1].hp>0) and 1 or (allies[2] and allies[2].hp>0) and 2 or 1
  end
  if allies[slot] then self.ally,self.active=allies[slot],self.activeSlots[slot] end
  self.foe=(foes[1] and foes[1].hp>0) and foes[1] or (foes[2] and foes[2].hp>0) and foes[2] or foes[1] or foes[2]
end

-- Which wording of a message to use: it is about the player's Pokémon, a wild
-- one or a trainer's.
function Slots:side(mon)
  if not mon or self:isAlly(mon) then return 0 end
  return self.trainer and 2 or 1
end

function Slots:_sync() Roster.sync(self.player) end

function Slots:_save(ending)
  for _,place in ipairs(self:places(1)) do
    local record=self:recordAt(1,place.slot)
    if record then
      if ending then Abilities.left(place.mon) end
      Roster.store(record,place.mon)
    end
  end
  self:_sync()
end

return Slots
