-- The Battle Factory: one challenge with rented Pokémon (battle_factory_data.c
-- and battle_factory_setup.c), what the scripts of its rooms ask for
-- (frontier_cmd_factory.c) and its battles.
-- Types: 0 single, 1 double, 2 and 3 with somebody on another system. Only the
-- first two can be played. Level 0 is 50 and level 1 is 100.
local TypeList = require("src.core.game4.TypeList")
local Binary = require("src.import.gen5.Binary")
local Dialogue = require("src.core.game4.Dialogue")
local Fight = require("src.core.game4.frontier.Fight")
local Records = require("src.core.game4.Records")
local Rental = require("src.core.game4.frontier.FactoryRental")
local Rooms = require("src.core.game4.frontier.FactoryRooms")
local Save = require("src.core.game4.frontier.Save")
local Trainers = require("src.core.game4.frontier.Trainers")
local Factory = {SINGLE=0,DOUBLE=1,heads={309,310},commands={}}
Factory.__index = Factory
local floor, min = math.floor, math.min
local TEAM, RENTALS, BATTLES, MET, NOBODY = 3, 6, 7, 14, 255
local most = 9999

-- ------- who is met and what is picked

-- BattleFactory_GetRandomTrainerId: at counts from 0.
local function someone(cart,type,round,at,roll)
  round=min(round,7)
  if type==Factory.SINGLE then
    local battle=at+1+round*BATTLES
    if battle==21 then return Factory.heads[1] elseif battle==49 then return Factory.heads[2] end
  end
  local r=Binary.reader(cart:table("factory.trainers"))
  local first=round*8+((at==6 or at==13) and 4 or 0)
  local low,high=r.u16(first),r.u16(first+2)
  return low+roll()%(high-low)
end

-- BattleFactory_GetRoundTrainerIds. The second seven are for two systems.
function Factory.trainers(cart,type,round,roll)
  local list,met={},{}
  while #list<MET do
    local id=someone(cart,type,round,#list,roll)
    if not met[id] then met[id],list[#list+1]=true,id end
  end
  return list
end

local function range(r,row)
  local at=row*8
  return {low=r.u16(at+2),high=r.u16(at+4),iv=r.u8(at+6),more=r.u8(at+7)==1,row=row}
end
-- Which sets a trainer has, and which are for rent.
local function trainerRange(cart,id,level)
  local r=Binary.reader(cart:table(level==0 and "factory.sets50" or "factory.sets100"))
  local row=0
  while row<9 and id>=r.u16(row*8) do row=row+1 end
  return range(r,row),range(r,min(9,row+1))
end
local function rentalRange(cart,round,level)
  local r=Binary.reader(cart:table(level==0 and "factory.sets50" or "factory.rentals100"))
  local row=min(round,7)
  return range(r,row),range(r,row+1)
end

-- How many of the six are from the next range, by how often one has traded.
local function better(cart,trades)
  if trades==0 then return 0 end
  local r=Binary.reader(cart:table("factory.trades"))
  for i=0,4 do if trades<=r.u32(i*4) then return i end end
  return 5
end

-- BattleFactory_PickSetIds: no species or item twice, and none that is in
-- others, a list of Pokémon. Answers with the sets and what they start with.
function Factory.pick(cart,count,own,above,trades,others,roll)
  local sets,ivs,taken={},{},{}
  local next=better(cart,trades)
  for _,mon in ipairs(others or {}) do taken[#taken+1]=mon end
  while #sets<count do
    local from=#sets>=count-next and own.more and above or own
    local id=from.high-roll()%(from.high-from.low+1)
    local set,same=Trainers.set(cart,id),false
    for _,mon in ipairs(taken) do
      if mon.species==set.species or mon.item==set.item then same=true break end
    end
    if not same then sets[#sets+1],ivs[#ivs+1],taken[#taken+1]=id,from.iv,set end
  end
  return sets,ivs
end

local function make(cart,sets,ivs,roll,pids)
  local mons={}
  for i,set in ipairs(sets) do
    mons[i]=Trainers.mon(cart,set,{iv=ivs[i],otId=Trainers.number(roll),pid=pids and pids[i]},roll)
  end
  return mons
end

-- ------- a challenge

local function going(self) return self.level*4+self.type end
local function stats(self) return 10+8*self.type+4*self.level end

-- BattleFactoryData_Alloc
function Factory.new(app,resume,type,level)
  local p,cart=app.p,app.cart
  local self=setmetatable({cart=cart,p=p,battle=0,streak=0,trades=0,asked=0,selection={},party={},foes={},next={},
    trainers={},roll=function() return app:roll() end},Factory)
  local kept=resume and Factory.waiting(cart,p)
  if kept then
    self.kept,self.type,self.level,self.battle=kept,kept.type,kept.level,kept.battle
  else
    self.type,self.level=type==1 and 1 or 0,level==1 and 1 or 0
    Save.drop(p)
  end
  if kept or Save.going(p,"factory",going(self)) then
    self.streak,self.trades=Save.stat(p,stats(self)+1),Save.stat(p,stats(self)+3)
  end
  self.round=floor(self.streak/BATTLES)
  return self
end

function Factory:mons() return self.level==0 and 50 or 100 end

-- BattleFactoryData_Init: six to rent and the first opponent, or what the
-- player had on taking a rest.
function Factory:begin()
  local cart,kept,roll=self.cart,self.kept,self.roll
  if kept then
    self.trainers=Fight.copy(kept.trainers)
    self.party=make(cart,kept.mine.sets,kept.mine.ivs,roll,kept.mine.pids)
    self.foes=make(cart,kept.theirs.sets,kept.theirs.ivs,roll,kept.theirs.pids)
    self.next=self.foes
    return
  end
  self.trainers=Factory.trainers(cart,self.type,self.round,roll)
  local own,above=rentalRange(cart,self.round,self.level)
  local sets,ivs=Factory.pick(cart,RENTALS,own,above,self.trades,nil,roll)
  local list=make(cart,sets,ivs,roll)
  -- The better ones are the last. Two of them end up anywhere.
  for i=5,6 do
    local at=roll()%RENTALS+1
    list[i],list[at]=list[at],list[i]
  end
  self.rentals,self.party=list,list
  self.next=self:opponents(list)
end

function Factory:opponents(others)
  local cart=self.cart
  local own,above=trainerRange(cart,self.trainers[self.battle+1],self.level)
  local sets,ivs=Factory.pick(cart,TEAM,own,above,0,others,self.roll)
  return make(cart,sets,ivs,self.roll)
end

-- BattleFactory_SetRentalParty: selection counts from 0.
function Factory:rent()
  self.party={}
  for i=1,TEAM do self.party[i]=self.rentals[(self.selection[i] or i-1)+1] end
  self.foes=self.next
end

-- BattleFactory_GenerateOpponentMons. Those who were beaten stay for a trade.
function Factory:meet()
  local others={}
  for _,list in ipairs({self.party,self.foes}) do
    for _,mon in ipairs(list) do others[#others+1]=mon end
  end
  self.next=self:opponents(others)
end

function Factory:traded() self.trades=min(most,self.trades+1) end
function Factory:trade()
  local own,other=self.selection[1],self.selection[2]
  if own==NOBODY then return end
  self.party[own+1]=self.foes[other+1]
  self:traded()
  Records.add(self.p,65)
end

-- ------- hints about the next opponent

-- The type that most of them have, or 255 if no two share one.
function Factory:favorite()
  local count,best={},0
  for kind=0,TypeList.MAX do count[kind]=0 end
  for _,mon in ipairs(self.next) do
    local fighter=Trainers.fighter(self.cart,mon,self:mons())
    local one,two=fighter.primary,fighter.secondary
    count[one]=count[one]+1
    if two~=one then count[two]=count[two]+1 end
  end
  for kind=1,TypeList.MAX do if count[kind]>count[best] then best=kind end end
  return count[best]>1 and best or NOBODY
end

-- ------- how it goes

-- 1 before the Factory Head's first battle and 2 before the second.
function Factory:brain()
  if self.type~=Factory.SINGLE then return 0 end
  return self.streak==20 and 1 or self.streak==48 and 2 or 0
end

local function brief(mons)
  local out={sets={},ivs={},pids={}}
  for i,mon in ipairs(mons) do out.sets[i],out.ivs[i],out.pids[i]=mon.set,mon.iv,mon.pid end
  return out
end

-- BattleFactoryData_SaveRecord. rest only breaks the challenge off.
function Factory:record(rest)
  local p,first=self.p,stats(self)
  Save.keep(p,"factory",{type=self.type,level=self.level,battle=self.battle,saved=true,
    trainers=Fight.copy(self.trainers),mine=brief(self.party),theirs=brief(self.foes)})
  Save.setStat(p,first+3,self.trades)
  Save.setStat(p,first+1,self.streak)
  if rest then return end
  local old=Save.stat(p,first)
  Save.raiseStat(p,first,self.streak)
  -- The trades of the best streak, and the most of them if it is reached again.
  if self.streak==old then Save.raiseStat(p,first+2,self.trades)
  elseif old<Save.stat(p,first) then Save.setStat(p,first+2,self.trades) end
  Save.setGoing(p,"factory",going(self),self.goesOn or false)
end

function Factory:complete()
  self.goesOn,self.round,self.battle=true,min(8,self.round+1),0
  self:record()
end

function Factory:points()
  if self.type==Factory.SINGLE and (self.streak==21 or self.streak==49) then return 20 end
  if self.round>=8 then return 9 end
  return Binary.reader(self.cart:table("factory.points")).u8(self.round)
end

-- ------- taken up again

local function within(value,low,high) return type(value)=="number" and value%1==0 and value>=low and value<=high end
local function every(list,count,low,high)
  if type(list)~="table" or #list~=count then return false end
  for _,value in ipairs(list) do if not within(value,low,high) then return false end end
  return true
end
local function team(cart,kept)
  return type(kept)=="table" and every(kept.sets,TEAM,1,cart:archive("a/2/0/3").count-1)
    and every(kept.ivs,TEAM,0,31) and every(kept.pids,TEAM,1,4294967295)
end

-- The challenge that was saved, if all of it can be used.
function Factory.waiting(cart,p)
  local kept=Save.challenge(p,"factory")
  if not kept or kept.saved~=true or not within(kept.type,0,1) or not within(kept.level,0,1)
    or not within(kept.battle,0,BATTLES-1) or not every(kept.trainers,MET,0,cart:archive("a/2/0/2").count-1)
    or not team(cart,kept.mine) or not team(cart,kept.theirs) then return end
  return kept
end

-- ------- battles

-- BattleFactory_GetTrainerAIFlags
function Factory:wits()
  local id=self.trainers[self.battle+1]
  if self.type==Factory.SINGLE and (id==Factory.heads[1] or id==Factory.heads[2]) then return 7 end
  return self.round<2 and 0 or self.round<4 and 1 or 7
end

-- The team as a party. All of them belong to the Factory.
function Factory.lend(cart,mons,level)
  local list,owner={},Dialogue.new(cart):message(193,0)
  for i,mon in ipairs(mons) do
    list[i]=Trainers.record50(cart,mon,level)
    list[i].ot,list[i].otGender=owner,0
  end
  return list
end

-- ------- the scripts' side

local function trainer(self,which) return self.trainers[self.battle+which*BATTLES+1] end

local actions={
  [0]=function() end, -- says a friend that the opponent is known
  [1]=function(self,level) self.level=level end,
  [2]=function(self,type) self.type=type end,
  [3]=function(self,which) return self.selection[which+1] or 0 end,
  [4]=function(self) return self.streak end,
  [5]=function(self) self.streak=min(most,self.streak+1) end,
  [7]=function(_,_,_,t) t.app:restart() end,
  [9]=function(self) return Save.challenge(self.p,"factory")~=nil end,
  [10]=function(self) self:record(true) end,
  [14]=function(self) self.battle=self.battle+1 return self.battle end,
  [15]=function(self,which) return self.next[which+1].species end,
  [16]=function(self,which,move) return self.next[which+1].moves[move+1] end,
  [17]=function(self,which) return Trainers.fighter(self.cart,self.next[which+1],self:mons()).primary end,
  [18]=function(self) return self:favorite() end,
  [19]=function(self) return self.round end,
  [20]=function(self,which) return Trainers.sprite(self.cart,Trainers.record(self.cart,trainer(self,which)).class) end,
  [21]=function(self) self:record() end,
  [22]=function(self) self:complete() end,
  [23]=function(self) return self.battle end,
  [28]=function() return false end, -- 24, 26, 27 and 38 to 40 are for two systems
  [29]=function(self) return self.type end,
  [30]=function(_,colors,_,t) Rooms.lamps(t.app.room,colors) end,
  [31]=function(_,_,_,t) Rooms.belt(t.app.room,true) end,
  [32]=function(_,_,_,t) Rooms.belt(t.app.room,false) end,
  [33]=function(self) self.talkers={trainer(self,0),trainer(self,1)} end,
  [34]=function(self,_,_,t)
    for i=1,TEAM do t:buffer(i-1,Dialogue.new(self.cart):message(237,self.party[i].species)) end
  end,
  [35]=function(self) return self:points() end,
  [36]=function(self) self:traded() end,
  [37]=function(self) return self:brain() end,
  [41]=function(self)
    local before=self.asked
    self.asked=1
    return before
  end,
}
for _,id in ipairs({24,26,27,38,39,40}) do actions[id]=function() return 0 end end

local C=Factory.commands
function C.FactoryAction(t,action,value,move,var)
  local run=actions[action]
  local result=run and run(t.app.data,value,move,t)
  if result~=nil then t:set(var,result) end
end
function C.FactoryAlloc(t,resume,type,level) t.app.data=Factory.new(t.app,resume~=0,type,level) end
function C.FactoryInit(t) t.app.data:begin() end
function C.FactoryFree(t) t.app.data=nil end

local function choose(t,trade)
  local self=t.app.data
  self.selection={}
  local screen=Rental.new(t.app,self,trade)
  t.app:launch(screen,function() self.selection=screen.result end)
  return true
end
function C.FactoryLaunchRentalApp(t) return choose(t,false) end
function C.FactoryLaunchTradeApp(t) return choose(t,true) end
function C.FactorySetRentalParty(t) t.app.data:rent() end
function C.FactoryGenerateOpponent(t) t.app.data:meet() end
function C.FactoryTradeMon(t) t.app.data:trade() end
function C.FactorySetOpponentParty(t) t.app.data.foes=t.app.data.next end

function C.FactoryStartBattle(t)
  local self,app=t.app.data,t.app
  local foe=Trainers.opponent(self.cart,trainer(self,0),self.foes,self:mons())
  foe.flags=self:wits()
  app:music(1117)
  Fight.launch(app,{party=Factory.lend(self.cart,self.party,self:mons()),trainer=foe,double=self.type==1,backdrop=19},
    function(result) self.won=result=="won" end)
  return true
end
function C.FactoryEndBattle() end
function C.FactoryGetBattleResult(t,var) t:set(var,t.app.data.won or false) end
function C.FactoryPrintMsg(t,which)
  local self=t.app.data
  if self then return t.app.commands.say(t,Trainers.says(t.app.cart,self.talkers[which+1],0)) end
end

-- For two systems. No script gets here alone.
function C.FactorySendBuffer(t,_,_,var) t:set(var,1) return true end
function C.FactoryReceiveBuffer() return true end

return Factory
