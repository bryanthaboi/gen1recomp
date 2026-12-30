-- The Battle Tower: one challenge (frontier_field_system.c and
-- frontier_save_data_helpers.c), what its scripts ask for and its battles.
-- A challenge is made at the desk and goes up the lift with the player.
-- Modes: 0 single, 1 double, 2 with one of five trainers, 3 with somebody on
-- another system, 4 against a Wi-Fi Battle Room, 5 against it again for
-- practice, 6 with somebody over Wi-Fi. 3 and 6 can't be played.
local Binary = require("src.import.gen5.Binary")
local Fight = require("src.core.game4.frontier.Fight")
local Records = require("src.core.game4.Records")
local Save = require("src.core.game4.frontier.Save")
local Trainers = require("src.core.game4.frontier.Trainers")
local Wifi = require("src.core.game4.frontier.Wifi")
local Tower = {MULTI=2,WIFI=4,PRACTICE=5,commands={}}
Tower.__index = Tower
local floor, min = math.floor, math.min

local teams = {[0]=3,4,2,2,3,3,2}
local function online(mode) return mode==Tower.WIFI or mode==Tower.PRACTICE end

-- ------- a challenge

-- FrontierFieldSystem_New
function Tower.new(game,resume,mode)
  local p,cart=game.player,game.cart
  local self=setmetatable({cart=cart,p=p,opponents={},species={},items={},allies={},session=0,round=0,
    tally={turns=0,fainted=0,damage=0}},Tower)
  local kept=resume and Tower.waiting(cart,p) or Save.challenge(p,"tower")
  if resume and kept then
    self.mode,self.number,self.slots=kept.mode,kept.number,Fight.copy(kept.slots)
    self.trainers,self.state,self.ally=Fight.copy(kept.trainers),kept.state,kept.ally
    self.wins=self.number-1
    if kept.tally then self.tally=Fight.copy(kept.tally) end
    if self.mode==Tower.MULTI then
      local mons={}
      for i,set in ipairs(kept.team.sets) do
        mons[i]=Trainers.mon(cart,set,{iv=Trainers.iv(300+self.ally),otId=kept.team.otId,pid=kept.team.pids[i],
          slot=i-1,replace=kept.team.replace},self:roll())
      end
      self.allies[self.ally]={mons=mons,replace=kept.team.replace}
    end
    kept.saved=false
  else
    self.mode,self.number,self.wins=resume and 0 or mode,1,0
    self.slots,self.trainers,self.state={},{},0
    Save.keep(p,"tower",{mode=self.mode,saved=false})
  end
  self.count=teams[self.mode] or 0
  if (self.mode<=Tower.MULTI or self.mode==Tower.WIFI) and Save.flag(p,self.mode+8) then
    self.session,self.round=Save.stat(p,2*self.mode+1),Save.round(p,self.mode)
  end
  return self
end

-- FrontierFieldSystem_NextRandom, as a function.
function Tower:roll()
  return function()
    self.state=Save.step(self.state,0x02E90EDD,1)
    return floor(self.state/65535)%65536
  end
end

-- FrontierFieldSystem_InitChallengeRandom. A streak that goes on is dealt the
-- trainers of the day it stopped at, whatever is tried.
function Tower:shuffle()
  local p=self.p
  if not Save.flag(p,self.mode+8) then self.state=Save.step(Save.nextSeed(p),0x02E90EDD,1)
  else
    self.state=Save.step(Save.seed(p),0x02E90EDD,1)
    for _=1,Save.round(p,self.mode)*24 do self.state=Save.step(self.state,0x02E90EDD,1) end
  end
  return floor(self.state/65535)%65536
end

-- ------- who is chosen

-- PartyIsValidForFrontier: some of the party can make up a team with no
-- species or item twice. free lets items be the same, as the Castle does.
function Tower.partyFits(cart,p,count,free)
  local list={}
  if #p.party<count then return false end
  for _,mon in ipairs(p.party) do
    local item=not free and mon.item or 0
    local fits=not mon.egg and not Trainers.banned(cart,mon.species,mon.form or 0)
    for _,other in ipairs(list) do
      if other.species==mon.species and item~=0 and item==other.item then fits=false end
    end
    if fits then list[#list+1]={species=mon.species,item=item} end
  end
  local team={}
  local function add(from)
    if #team==count then return true end
    for i=from,#list do
      local new,same=list[i],false
      for _,other in ipairs(team) do
        if other.species==new.species or new.item~=0 and other.item==new.item then same=true end
      end
      if not same then
        team[#team+1]=new
        if add(i+1) then return true end
        team[#team]=nil
      end
    end
    return false
  end
  return add(1)
end

-- slots counts the party from 0, as the scripts do.
function Tower:choose(slots)
  self.slots=slots
  for i,slot in ipairs(slots) do
    local mon=self.p.party[slot+1]
    self.species[i],self.items[i]=mon.species,mon.item or 0
  end
end

-- 1 the same species twice, 2 the same item, 0 neither.
function Tower:doubles()
  local party=self.p.party
  for i=2,#self.slots do
    local mon=party[self.slots[i]+1]
    for j=1,i-1 do
      local other=party[self.slots[j]+1]
      if mon.species==other.species then return 1 end
      if (mon.item or 0)~=0 and mon.item==other.item then return 2 end
    end
  end
  return 0
end

function Tower:party(level)
  local list={}
  for i,slot in ipairs(self.slots) do list[i]=Fight.lent(self.cart,self.p.party[slot+1],level) end
  return list
end

-- ------- whom they meet

local function range(cart,name,row)
  local data=Binary.reader(cart:table(name))
  return data.u16(row*4),data.u16(row*4+2)
end

-- FrontierFieldSystem_GetRandomFrontierTrainerID: at counts from 0.
local function someone(self,at,roll)
  if self.mode==0 and at==6 then
    if self.round==2 then return Trainers.palmer[1] elseif self.round==6 then return Trainers.palmer[2] end
  end
  if self.round>=7 then return roll()%100+200 end
  local low,high=range(self.cart,at==6 and "frontier.bosses" or "frontier.brackets",self.round)
  return roll()%(high-low+1)+low
end

function Tower:draw()
  if online(self.mode) then return end
  local pair,roll=self.mode==Tower.MULTI,self:roll()
  local met={}
  for i=0,(pair and 14 or 7)-1 do
    local id
    repeat id=someone(self,pair and floor(i/2) or i,roll) until not met[id]
    met[id],self.trainers[i+1]=true,id
  end
end

local function meet(self,id,species,items)
  return {id=id,mons=Trainers.team(self.cart,id,self.count,self:roll(),species,items)}
end

function Tower:meet()
  if online(self.mode) then
    self.opponents={Wifi.of(self.p).room.trainers[self.number]}
    return
  end
  if self.mode~=Tower.MULTI then
    self.opponents={meet(self,self.trainers[self.number])}
    return
  end
  local one=meet(self,self.trainers[self.number*2-1])
  local species,items={},{}
  for i,mon in ipairs(one.mons) do species[i],items[i]=mon.species,mon.item end
  self.opponents={one,meet(self,self.trainers[self.number*2],species,items)}
end

-- The five who offer to help, each with two Pokémon the player hasn't chosen.
function Tower:invite()
  for i=0,4 do
    local mons,replace=Trainers.team(self.cart,Trainers.partners+i,self.count,self:roll(),self.species,self.items)
    self.allies[i]={mons=mons,replace=replace}
  end
end

function Tower:class(which) return Wifi.class(self.cart,self.opponents[which+1]) end
function Tower:says(which) return Wifi.says(self.cart,self.opponents[which+1],0) end

-- 2 which of the five, 1 how they look in the field, otherwise the player.
function Tower:sprite(which)
  if which==2 then return self.ally or 0 end
  if which==1 and self.mode==Tower.MULTI then
    return Binary.reader(self.cart:table("tower.partners")).u16((self.ally or 0)*2)
  end
  return self.p.sprite==97 and 97 or 0
end

-- ------- how it goes

function Tower:streak() return min(65535,self.session+self.wins%256) end

function Tower:advance()
  self.wins,self.number=self.wins+1,self.number+1
  self:roll()()
  return self.number
end

function Tower:finished()
  self.done=self.done or self.number>7
  return self.done
end

local function ribbon(self)
  if self.mode>0 and self.mode~=Tower.WIFI and self.session+self.wins>=50 then self.ribbon=true end
end

-- FrontierFieldSystem_RecordSetLost and RecordSetWon
function Tower:record(won)
  if self.mode==Tower.PRACTICE then return end
  local p,stat=self.p,self.mode*2
  local streak=Save.setStat(p,stat+1,self.session+self.wins)
  Save.raiseStat(p,stat,streak)
  Save.setFlag(p,self.mode+8,won)
  Records.add(p,30,won and 7 or self.wins)
  Save.setRound(p,self.mode,won and Save.round(p,self.mode)+1 or 0)
  Records.add(p,16)
  if won then Records.score(p,14) end
  if self.mode==Tower.WIFI then Wifi.record(self.cart,p,self.slots,self.number,self.tally) end
  ribbon(self)
end

local prizes={[0]=0,3,3,4,4,5,5}
function Tower:award()
  if self.mode==Tower.PRACTICE then return 0 end
  local points=self.mode==Tower.WIFI and Wifi.points(self.p) or self.palmer and 20 or prizes[Save.round(self.p,self.mode)] or 7
  Save.give(self.p,points)
  return points
end

-- By the number of the ribbon. Answers whether any of the team is new to it.
local function award(self,number)
  local new=false
  for _,slot in ipairs(self.slots) do
    local mon=self.p.party[slot+1]
    mon.ribbons=mon.ribbons or {}
    if not mon.ribbons[tostring(number)] then mon.ribbons[tostring(number)],new=true,true end
  end
  return new
end
function Tower:palmerRibbon()
  if self.mode~=0 or not self.palmer then return false end
  return award(self,52+self.palmer)
end
function Tower:otherRibbon()
  if self.mode==0 or self.mode==Tower.PRACTICE or not self.ribbon then return false end
  return award(self,54+self.mode)
end

-- ------- broken off and taken up again

function Tower:keep()
  local kept={mode=self.mode,number=self.number,slots=Fight.copy(self.slots),trainers=Fight.copy(self.trainers),
    state=self.state,saved=true,tally=online(self.mode) and Fight.copy(self.tally) or nil}
  if self.mode==Tower.MULTI then
    local team,ally={sets={},pids={}},self.allies[self.ally]
    for i,mon in ipairs(ally.mons) do team.sets[i],team.pids[i],team.otId=mon.set,mon.pid,mon.otId end
    team.replace=ally.replace
    kept.ally,kept.team=self.ally,team
  end
  Save.keep(self.p,"tower",kept)
end

local function within(value,low,high) return type(value)=="number" and value%1==0 and value>=low and value<=high end
local function every(list,count,check)
  if type(list)~="table" or #list~=count then return false end
  for _,value in ipairs(list) do if not check(value) then return false end end
  return true
end

-- The challenge that was saved, if all of it can be used.
function Tower.waiting(cart,p)
  local kept=Save.challenge(p,"tower")
  if not kept or kept.saved~=true or not (within(kept.mode,0,2) or online(kept.mode)) or not within(kept.number,1,7)
      or not within(kept.state,0,4294967295) then return end
  local pair,seen=kept.mode==Tower.MULTI,{}
  if online(kept.mode) then
    local tally=kept.tally
    if not Wifi.of(p).room or type(tally)~="table" or not within(tally.turns,0,65535)
        or not within(tally.fainted,0,255) or not within(tally.damage,0,65535) then return end
  end
  if not every(kept.slots,teams[kept.mode],function(slot)
    local mon=within(slot,0,5) and not seen[slot] and p.party[slot+1]
    seen[slot]=true
    return mon and not mon.egg
  end) or not every(kept.trainers,online(kept.mode) and 0 or pair and 14 or 7,function(id) return within(id,0,314) end) then return end
  if pair then
    local team=kept.team
    if not within(kept.ally,0,4) or type(team)~="table" or not within(team.otId,0,4294967295)
        or not every(team.sets,2,function(id) return within(id,0,cart:archive("a/2/0/3").count-1) end)
        or not every(team.pids,2,function(pid) return within(pid,1,4294967295) end) then return end
  end
  return kept
end

-- FrontierFieldSystem_ForfeitSavedChallenge: what switching off costs.
function Tower.forfeit(p)
  local kept=Save.challenge(p,"tower")
  local mode=kept and (within(kept.mode,0,2) or online(kept.mode)) and kept.mode or 0
  if mode==Tower.PRACTICE then return mode end
  Save.setFlag(p,mode+8,false)
  Save.setRound(p,mode,0)
  Save.setStat(p,2*mode+1,0)
  if mode~=Tower.WIFI then Save.nextSeed(p) end
  return mode
end

-- ------- trophies

-- The best streak alone earns one at 20, 50 and 100. take marks it as given.
function Tower.trophy(p,take)
  local best=Save.stat(p,0)
  for i,row in ipairs({{20,13,14},{50,0,2},{100,1,3}}) do
    if best<row[1] then return 0 end
    if not Save.flag(p,row[2]) then
      if take then Save.setFlag(p,row[2],true) return i end
      return Save.flag(p,row[3]) and i+3 or i
    end
  end
  return 0
end

-- ------- the scripts' side

local actions={
  [2]=function(_,_,app) app:restart() end,
  [0x21]=function(self) return self.number end,
  [0x22]=function(self) return self:advance() end,
  [0x23]=function(self) return self:finished() end,
  [0x24]=function(self) return self:streak() end,
  [0x25]=function(self) self:record(false) end,
  [0x26]=function(self) self:record(true) end,
  [0x27]=function(self) self:keep() end,
  [0x28]=function(self) self:meet() end,
  [0x29]=function(self,which)
    return Trainers.sprite(self.cart,self:class(which))
  end,
  [0x2B]=function(self) return self.mode end,
  [0x2C]=function(self,which) self.palmer=which end,
  [0x2E]=function(self,_,app)
    local points=self:award()
    Records.add(app.p,69,points)
    return points
  end,
  [0x37]=function(self,which) return self:sprite(which) end,
  [0x3A]=function() end,[0x3B]=function() end, -- only a friend's room reads these
  [0x64]=function(self) return self==nil end,
}
local C=Tower.commands
function C.TowerAction(t,action,value,var)
  local result=assert(actions[action],"unknown Tower action")(t.app.data,value,t.app)
  if result~=nil then t:set(var,result) end
end
function C.TowerPrintTrainerMessage(t,which)
  if t.app.data then return t.app.commands.say(t,t.app.data:says(which)) end
end
function C.TowerFreeData(t) t.app.game.frontier=nil end
C.TowerFree=C.TowerFreeData

-- src/battle/battle_main.c:429
local function watch(battle)
  local update,left=battle.update,{}
  battle.hurt=0
  for i,record in ipairs(battle.player.party) do left[i]=record.hp or 0 end
  function battle:update(...)
    local result=update(self,...)
    for i,record in ipairs(self.player.party) do
      local hp=record.hp or 0
      if hp<left[i] then self.hurt=self.hurt+left[i]-hp end
      left[i]=hp
    end
    return result
  end
end
local function count(self,battle,party)
  local fainted=0
  for _,record in ipairs(party) do if (record.hp or 0)<=0 then fainted=fainted+1 end end
  Wifi.add(self.tally,{turns=battle.turns or 0,fainted=fainted,damage=battle.hurt or 0})
end

function C.TowerStartBattle(t)
  local self,app=t.app.data,t.app
  local function ready(who)
    local trainer=who and Wifi.opponent(self.cart,who)
    if trainer then trainer.flags=7 end -- everybody here knows how to fight
    return trainer
  end
  local ally=self.mode==Tower.MULTI and self.allies[self.ally]
  app:music(1117)
  local battle=Fight.launch(app,{party=self:party(50),trainer=ready(self.opponents[1]),second=ready(self.opponents[2]),
    partner=ally and ready({id=Trainers.partners+self.ally,mons=ally.mons}),double=self.mode==1,backdrop=18},
    function(result,fought,party)
      self.won=result=="won"
      if fought and online(self.mode) then count(self,fought,party) end
    end)
  if battle and online(self.mode) then watch(battle) end
  return true
end
function C.TowerEndBattle(t,var) t:set(var,t.app.data.won) end

-- For two systems. No script gets here alone.
function C.TowerSendLinkMessage(t,_,_,var) t:set(var,1) end
function C.TowerWaitLink() return function() return true end end

return Tower
