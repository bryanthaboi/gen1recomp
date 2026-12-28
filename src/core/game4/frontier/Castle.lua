-- The Battle Castle: one challenge with Castle Points
-- (battle_castle_challenge.c and battle_castle_setup.c), what the scripts of
-- its rooms ask for (frontier_cmd_castle.c) and its battles. Nobody is healed
-- in between: HP, PP and what is held go on from battle to battle, and
-- CastleParty.lua and CastleFoes.lua sell help.
-- Types: 0 single, 1 double, 2 and 3 with somebody on another system. Only the
-- first two can be played, and the original has no partner of its own here.
local Binary = require("src.import.gen5.Binary")
local Fight = require("src.core.game4.frontier.Fight")
local Foes = require("src.core.game4.frontier.CastleFoes")
local Party = require("src.core.game4.frontier.CastleParty")
local Records = require("src.core.game4.Records")
local Rooms = require("src.core.game4.frontier.CastleRooms")
local Roster = require("src.core.game4.battle.Roster")
local Save = require("src.core.game4.frontier.Save")
local Trainers = require("src.core.game4.frontier.Trainers")
local Castle = {SINGLE=0,DOUBLE=1,valets={313,314},commands={}}
Castle.__index = Castle
local floor, min = math.floor, math.min
local TEAM, BATTLES, MET, LEVEL, KINDS = 3, 7, 14, 50, 3
local most, met = 9999, 15 -- the flag for having been told the rules

-- ------- who is met

-- BattleCastle_GetRandomTrainerId: at counts from 0.
local function someone(cart,type,round,at,roll)
  if type==Castle.SINGLE then
    local battle=at+1+round*BATTLES
    if battle==21 then return Castle.valets[1] elseif battle==49 then return Castle.valets[2] end
  end
  local r=Binary.reader(cart:table("castle.trainers"))
  local first=min(round,7)*8+((at==6 or at==13) and 4 or 0)
  local low,high=r.u16(first),r.u16(first+2)
  return low+roll()%(high-low)
end

-- BattleCastle_GetRoundTrainerIds. The second seven are for two systems.
function Castle.trainers(cart,type,round,roll)
  local list,seen={},{}
  while #list<MET do
    local id=someone(cart,type,round,#list,roll)
    if not seen[id] then seen[id],list[#list+1]=true,id end
  end
  return list
end

-- ------- a challenge

-- The records: best streak, streak, points, points spent, points of the best
-- streak, and the three ranks (healing, rental, information).
local function stat(self,n) return 70+8*self.type+n end

-- BattleCastleData_Alloc. slots count the party from 0.
function Castle.new(app,resume,type,slots)
  local p,cart=app.p,app.cart
  local self=setmetatable({cart=cart,p=p,battle=0,streak=0,asked=0,selection=0,trainers={},foes={},
    roll=function() return app:roll() end},Castle)
  local kept=resume and Castle.waiting(cart,p)
  if kept then
    self.kept,self.type,self.battle,self.slots=kept,kept.type,kept.battle,Fight.copy(kept.slots)
    self.streak=Save.stat(p,stat(self,1))
  else
    self.type,self.slots=type==1 and 1 or 0,slots
    Save.drop(p)
    if Save.going(p,"castle",self.type) then self.streak=Save.stat(p,stat(self,1))
    else
      Save.setStat(p,stat(self,2),0)
      Save.setStat(p,stat(self,3),0)
      for kind=0,KINDS-1 do self:setRank(kind,1) end
    end
    Save.addStat(p,stat(self,2),10)
  end
  self.round=floor(self.streak/BATTLES)
  -- What they hold stays outside.
  self.party={}
  for i,slot in ipairs(self.slots) do
    self.party[i]=Fight.lent(cart,p.party[slot+1],LEVEL)
    self.party[i].item=nil
  end
  self:forget()
  return self
end

-- BattleCastleData_Init. What is left of a team that took a rest comes back.
-- Its next opponent is drawn anew when it goes on.
function Castle:begin()
  local kept=self.kept
  if not kept then
    self.start=self:power()
    self.trainers=Castle.trainers(self.cart,self.type,self.round,self.roll)
    self:meet()
    return
  end
  -- The original forgets how much PP there was, so nothing counts as used.
  self.start=0
  self.trainers=Fight.copy(kept.trainers)
  for i,was in ipairs(kept.party) do
    local record=self.party[i]
    record.hp=min(was.hp,self:fighter(i).maxHp)
    record.status,record.sleep,record.item=was.status,was.sleep,was.item
    record.pp={}
    for at,move in ipairs(self:fighter(i).moves) do record.pp[move.key]=min(was.pp[at],move.maxPP) end
  end
end

-- FrontierTrainer_GenerateMons
function Castle:meet()
  local id=self.trainers[self.battle+1]
  local otId=Trainers.number(self.roll)
  self.foes={}
  for i,set in ipairs(Trainers.pickOther(self.cart,id,TEAM,self.roll)) do
    self.foes[i]=Trainers.mon(self.cart,set,{iv=Trainers.iv(id),otId=otId},self.roll)
  end
end

-- One of the team with all its numbers.
function Castle:fighter(i)
  local mon=Roster.mon(self.cart,self.party[i])
  mon.item=self.party[i].item
  return mon
end
-- LEVEL +5 and -5 last for one battle.
function Castle:foe(i)
  return Trainers.fighter(self.cart,self.foes[i],LEVEL+({[0]=0,5,-5})[self.known[i].level])
end
function Castle:forget()
  self.known={}
  for i=1,TEAM do self.known[i]={checked=false,stats=false,moves=false,level=0} end
end

-- All PP of the team.
function Castle:power()
  local sum=0
  for i=1,#self.party do
    local mon=self:fighter(i)
    for _,move in ipairs(mon.moves) do sum=sum+mon.pp[move.key] end
  end
  return sum
end

-- ------- points and ranks

function Castle:points() return Save.stat(self.p,stat(self,2)) end
function Castle:spend(n)
  Save.addStat(self.p,stat(self,2),-n)
  Save.addStat(self.p,stat(self,3),n)
end
function Castle:earn(n)
  Save.addStat(self.p,stat(self,2),n)
  Records.add(self.p,66,n)
end
function Castle:rank(kind) return math.max(1,min(3,Save.stat(self.p,stat(self,5+kind)))) end
function Castle:setRank(kind,rank) Save.setStat(self.p,stat(self,5+kind),rank) end

-- BattleCastleData_CalcPointsEarned
function Castle:award()
  local sum=0
  self.fainted=false
  for i,record in ipairs(self.party) do
    local mon=self:fighter(i)
    if mon.hp>0 then
      sum=sum+3+(mon.hp==mon.maxHp and 3 or mon.hp>=floor(mon.maxHp/2) and 2 or 1)+(record.status and 0 or 1)
    else self.fainted=true end
  end
  local used=self.start-self:power()
  sum=sum+(used<=5 and 8 or used<=10 and 6 or used<=15 and 4 or 0)
  for _,known in ipairs(self.known) do if known.level==1 then sum=sum+7 end end
  sum=math.max(1,sum)
  self:earn(sum)
  return sum
end

-- BattleCastleData_RecordLinkPartyPP: before the next battle. Who fainted gets
-- up with 1 HP, and all are free of what ailed them.
function Castle:rise()
  self.start=self:power()
  for _,record in ipairs(self.party) do
    if record.hp<=0 then record.hp=1 end
    record.status,record.sleep=nil,nil
  end
  self:forget()
end

-- ------- how it goes

-- 1 before the Castle Valet's first battle and 2 before the second.
function Castle:brain()
  if self.type~=Castle.SINGLE then return 0 end
  return self.streak==20 and 1 or self.streak==48 and 2 or 0
end

-- BattleCastleData_Save. rest only breaks the challenge off.
function Castle:record(rest)
  local p,party=self.p,{}
  for i,record in ipairs(self.party) do
    local mon=self:fighter(i)
    local pp={}
    for at=1,4 do pp[at]=mon.moves[at] and mon.pp[mon.moves[at].key] or 0 end
    party[i]={hp=mon.hp,pp=pp,status=record.status,sleep=record.sleep,item=record.item}
  end
  Save.keep(p,"castle",{type=self.type,battle=self.battle,saved=true,slots=Fight.copy(self.slots),
    trainers=Fight.copy(self.trainers),party=party})
  Save.setStat(p,stat(self,1),self.streak)
  if rest then return end
  local old=Save.stat(p,stat(self,0))
  Save.raiseStat(p,stat(self,0),self.streak)
  -- The points of the best streak, and the most of them if it is reached again.
  if self.streak==old then Save.raiseStat(p,stat(self,4),self:points())
  elseif old<Save.stat(p,stat(self,0)) then Save.setStat(p,stat(self,4),self:points()) end
  Save.setGoing(p,"castle",self.type,self.goesOn or false)
end

function Castle:complete()
  self.goesOn,self.round,self.battle=true,min(8,self.round+1),0
  self:record()
end
function Castle:fail()
  for kind=0,KINDS-1 do self:setRank(kind,1) end
  self:record()
end

-- What seven wins are worth, once they count.
function Castle:prize()
  if self.type==Castle.SINGLE and (self.streak==21 or self.streak==49) then return 20 end
  return Binary.reader(self.cart:table("castle.points")).u8(min(self.round,7))
end

-- ------- taken up again

local function within(value,low,high) return type(value)=="number" and value%1==0 and value>=low and value<=high end
local function every(list,count,check)
  if type(list)~="table" or #list~=count then return false end
  for _,value in ipairs(list) do if not check(value) then return false end end
  return true
end
local ailments={sleep=true,poison=true,toxic=true,burn=true,freeze=true,paralyze=true}
local function power(value) return within(value,0,64) end
local function shape(was)
  return type(was)=="table" and within(was.hp,0,999) and every(was.pp,4,power) and (was.status==nil or ailments[was.status])
    and (was.sleep==nil or within(was.sleep,0,7)) and (was.item==nil or within(was.item,1,536))
end

-- The challenge that was saved, if all of it can be used.
function Castle.waiting(cart,p)
  local kept=Save.challenge(p,"castle")
  if not kept or kept.saved~=true or not within(kept.type,0,1) or not within(kept.battle,0,BATTLES-1) then return end
  local seen=cart:archive("a/2/0/2").count-1
  if not every(kept.trainers,MET,function(id) return within(id,0,seen) end) or not every(kept.party,TEAM,shape) then return end
  local taken={}
  if not every(kept.slots,TEAM,function(slot)
    local mon=within(slot,0,5) and not taken[slot] and p.party[slot+1]
    if mon then taken[slot]=true end
    return mon and not mon.egg
  end) then return end
  return kept
end

-- ------- battles

-- BattleCastle_GetTrainerAIFlags
function Castle:wits()
  local id=self.trainers[self.battle+1]
  if self.type==Castle.SINGLE and (id==Castle.valets[1] or id==Castle.valets[2]) then return 7 end
  return self.round<2 and 0 or self.round<4 and 1 or 7
end

-- ------- the scripts' side

local function trainer(self,which) return self.trainers[self.battle+which*BATTLES+1] end

local actions={
  [2]=function(self,type) self.type=type end,
  [3]=function(self) return self.selection end,
  [4]=function(self) return self.streak end,
  [5]=function(self) self.streak=min(most,self.streak+1) end,
  [7]=function(_,_,_,t) t.app:restart() end,
  [9]=function(self) return Save.challenge(self.p,"castle")~=nil end,
  [10]=function(self) self:record(true) end,
  [14]=function(self) self.battle=self.battle+1 return self.battle end,
  [15]=function(self,which) return self.foes[which+1].species end,
  [16]=function(self,which,move) return self.foes[which+1].moves[move+1] end,
  [17]=function(self) return self.type end,
  [18]=function() end, -- what they held before never left them
  [19]=function(self) return self.round end,
  [20]=function(self,which) return Trainers.sprite(self.cart,Trainers.record(self.cart,trainer(self,which)).class) end,
  [21]=function(self) self:fail() end,
  [22]=function(self) self:complete() end,
  [23]=function(self) return self.battle end,
  [25]=function(self) return self.fainted or false end,
  [27]=function(self) return self:award() end,
  [28]=function(self) self:rise() end,
  [36]=function(self,_,_,t) Rooms.banner(t.app.room,self.round) end,
  [37]=function(self) self.talkers={trainer(self,0),trainer(self,1)} end,
  [38]=function(self) return self:prize() end,
  [39]=function(self)
    local before=Save.flag(self.p,met)
    Save.setFlag(self.p,met,true)
    return before
  end,
  [40]=function(self) return self:brain() end,
  [43]=function(self)
    local before=self.asked
    self.asked=1
    return before
  end,
}
-- 29 to 33, 41, 42 and 44 are for two systems too, but don't answer.
for _,id in ipairs({24,26,30,34,35}) do actions[id]=function() return 0 end end

local C=Castle.commands
function C.CastleAction(t,action,value,move,var)
  local run=actions[action]
  local result=run and run(t.app.data,value,move,t)
  if result~=nil then t:set(var,result) end
end
function C.CastleAlloc(t,resume,type,one,two,three) t.app.data=Castle.new(t.app,resume~=0,type,{one,two,three}) end
function C.CastleInit(t) t.app.data:begin() end
function C.CastleFree(t) t.app.data=nil end

local function open(t,class)
  local self=t.app.data
  local screen=class.new(t.app,self)
  t.app:launch(screen,function() self.selection=screen.at==screen.EXIT and 4 or screen.at end)
  return true
end
function C.CastleLaunchPartyApp(t) return open(t,Party) end
function C.CastleLaunchOpponentApp(t) return open(t,Foes) end
function C.CastleSetPartyBeforeBattle() end -- they are ready as soon as they are drawn
function C.CastleGenerateOpponents(t) t.app.data:meet() end

function C.CastleShowPoints(t)
  local self=t.app.data
  Rooms.points(t.app,function() return self:points() end)
end
function C.CastleHidePoints(t) Rooms.points(t.app) end
function C.CastlePrintPoints() end -- the window always shows how many there are
local function purse(type) return 72+8*min(type,3) end
function C.CastleGetPoints(t,type,var) t:set(var,Save.stat(t.app.p,purse(type))) end
function C.CastleSpendPoints(t,type,n)
  Save.addStat(t.app.p,purse(type),-n)
  Save.addStat(t.app.p,purse(type)+1,n)
end
function C.CastleAddPoints(t,type,n)
  Save.addStat(t.app.p,purse(type),n)
  Records.add(t.app.p,66,n)
end

function C.CastleStartBattle(t)
  local self,app=t.app.data,t.app
  local foe=Trainers.opponent(self.cart,trainer(self,0),self.foes,LEVEL)
  for i=1,TEAM do foe.party[i]=self:foe(i) end
  foe.flags=self:wits()
  app:music(1117)
  Fight.launch(app,{party=Fight.copy(self.party),trainer=foe,double=self.type==1,backdrop=21},
    function(result,_,party) self.won,self.party=result=="won",Fight.copy(party) end)
  return true
end
function C.CastleEndBattle() end
function C.CastleGetBattleResult(t,var) t:set(var,t.app.data.won or false) end
function C.CastlePrintTrainerMessage(t,which)
  local self=t.app.data
  if self then return t.app.commands.say(t,Trainers.says(t.app.cart,self.talkers[which+1],0)) end
end

-- For two systems. No script gets here alone.
function C.CastleSendLinkMessage(t,_,_,var) t:set(var,1) return true end
function C.CastleWaitLink() return true end
function C.CastleWaitLinkChoice() return true end
function C.CastleLaunchEmptyApp() return true end

return Castle
