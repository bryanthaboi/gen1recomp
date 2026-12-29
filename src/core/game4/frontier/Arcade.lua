-- The Battle Arcade: one challenge (battle_arcade_data.c and
-- battle_arcade_setup.c), what the scripts of its rooms ask for
-- (frontier_cmd_arcade.c) and its battles. A board decides before each battle
-- what befalls whom: ArcadeBoard.lua shows it and ArcadeEvents.lua knows what
-- its events do. What is held comes from the board alone and stays.
-- Types: 0 single, 1 double, 2 and 3 with somebody on another system. Only the
-- first two can be played, and the original has no partner of its own here.
local Binary = require("src.import.gen5.Binary")
local Board = require("src.core.game4.frontier.ArcadeBoard")
local Events = require("src.core.game4.frontier.ArcadeEvents")
local Fight = require("src.core.game4.frontier.Fight")
local Rooms = require("src.core.game4.frontier.ArcadeRooms")
local Roster = require("src.core.game4.battle.Roster")
local Save = require("src.core.game4.frontier.Save")
local Shiny = require("src.core.game4.battle.Shiny")
local Trainers = require("src.core.game4.frontier.Trainers")
local Arcade = {SINGLE=0,DOUBLE=1,stars={311,312},commands={}}
Arcade.__index = Arcade
local floor, max, min = math.floor, math.max, math.min
local TEAM, BATTLES, MET, LEVEL = 3, 7, 14, 50

-- ------- who is met

-- BattleArcade_GetRandomTrainerId: at counts from 0.
local function someone(cart,type,round,at,roll)
  if type==Arcade.SINGLE then
    local battle=at+1+round*BATTLES
    if battle==21 then return Arcade.stars[1] elseif battle==49 then return Arcade.stars[2] end
  end
  local r=Binary.reader(cart:table("arcade.trainers"))
  local first=min(round,7)*8+((at==6 or at==13) and 4 or 0)
  local low,high=r.u16(first),r.u16(first+2)
  return low+roll()%(high-low)
end

-- BattleArcade_GetRoundTrainerIds. The second seven are for two systems.
function Arcade.trainers(cart,type,round,roll)
  local list,seen={},{}
  while #list<MET do
    local id=someone(cart,type,round,#list,roll)
    if not seen[id] then seen[id],list[#list+1]=true,id end
  end
  return list
end

-- ------- a challenge

-- The records: best streak and streak.
local function stat(self,n) return 94+2*self.type+n end
local function any() return math.random(0,65535) end

-- BattleArcadeData_Alloc. slots count the party from 0.
function Arcade.new(app,resume,type,slots)
  local p,cart=app.p,app.cart
  local self=setmetatable({cart=cart,p=p,battle=0,streak=0,speed=3,random=false,event=Events.NONE,number=0,gain=0,
    trainers={},sets={},foes={},cell=0,roll=any},Arcade)
  local kept=resume and Arcade.waiting(cart,p)
  if kept then
    self.kept,self.type,self.battle,self.slots=kept,kept.type,kept.battle,Fight.copy(kept.slots)
    self.speed,self.random,self.streak=kept.speed,kept.random==1,Save.stat(p,stat(self,1))
  else
    self.type,self.slots=type==1 and 1 or 0,slots
    Save.drop(p)
    if Save.going(p,"arcade",self.type) then self.streak=Save.stat(p,stat(self,1)) end
  end
  self.round=floor(self.streak/BATTLES)
  self:muster()
  return self
end

local function healed(cart,record)
  record.status,record.sleep,record.hp,record.maxHp,record.pp=nil,nil,nil,nil,{}
  record.maxHp=Roster.mon(cart,record).maxHp
  record.hp=record.maxHp
  return record
end

-- The player's three as they came: healed, at level 50 at most and without
-- what they hold outside.
function Arcade:muster()
  self.party={}
  for i,slot in ipairs(self.slots) do
    self.party[i]=healed(self.cart,Fight.lent(self.cart,self.p.party[slot+1],LEVEL))
    self.party[i].item=nil
  end
end

-- BattleArcadeData_Init. After a rest the next opponent is only drawn when the
-- player goes on.
function Arcade:begin()
  local kept=self.kept
  if kept then
    self.trainers,self.sets=Fight.copy(kept.trainers),Fight.copy(kept.sets)
    for i,item in ipairs(kept.items) do self.party[i].item=item>0 and item or nil end
    return
  end
  self.trainers=Arcade.trainers(self.cart,self.type,self.round,self.roll)
  self:meet()
  -- How fast the board begins: a round and the speed from there on.
  local r=Binary.reader(self.cart:tableAt(80,0x11FB8,6))
  for i=0,4,2 do
    if self.round>=r.u8(i) then self.speed=r.u8(i+1) break end
  end
end

-- FrontierTrainer_GenerateMons. Here their own items stay outside as well.
function Arcade:meet()
  local id=self.trainers[self.battle+1]
  self.sets,self.foes=Trainers.pickOther(self.cart,id,TEAM,self.roll),{}
  for i,set in ipairs(self.sets) do
    self.foes[i]=Trainers.mon(self.cart,set,{iv=Trainers.iv(id),otId=Trainers.number(self.roll)},self.roll)
    self.foes[i].item=0
  end
end

-- One of either team with all its numbers, ready to fight.
function Arcade:fighter(i)
  local mon=Roster.mon(self.cart,self.party[i])
  mon.item=self.party[i].item
  return mon
end
function Arcade:foe(i)
  local foe=self.foes[i]
  local mon=Trainers.fighter(self.cart,foe,foe.level or LEVEL)
  mon.hp,mon.status,mon.sleep=foe.hp or mon.maxHp,foe.status,foe.sleep
  -- They are made out to belong to the player.
  mon.shiny=Shiny.check((self.p.secretId or 0)*65536+(self.p.trainerId or 0),mon.pid)
  return mon
end

-- LEVEL +3
function Arcade:raise(one,by)
  one.level=(one.level or LEVEL)+by
  if not one.set then
    one.experience=Roster.mon(self.cart,one).growth.u32(one.level*4)
    healed(self.cart,one)
  end
end

-- ------- the board

-- GameBoardArgs_Set. What a board brought about ends with the next one, but
-- the speed of its cursor and what is held go on.
function Arcade:shuffle(app)
  local board=Board.new(app,self)
  self.random,self.failed,self.weather,self.twisted=false,false,nil,nil
  return board
end

-- ------- battles

-- 1 before the Arcade Star's first battle and 2 before the second.
function Arcade:star()
  if self.type~=Arcade.SINGLE then return 0 end
  return self.streak==20 and 1 or self.streak==48 and 2 or 0
end

-- BattleArcade_GetTrainerAIFlags
function Arcade:wits()
  local id=self.trainers[self.battle+1]
  if self.type==Arcade.SINGLE and (id==Arcade.stars[1] or id==Arcade.stars[2]) then return 7 end
  return self.round<2 and 0 or self.round<4 and 1 or 7
end

-- BattleArcade_GetWonBattlePoints: how much there is to make up for. The next
-- board is the kinder the higher it is. team is who fought for the player.
function Arcade:rate(team,turns)
  local fainted,sick=0,0
  for _,record in ipairs(team) do
    if (record.hp or 1)<=0 then fainted=fainted+1 end
    if record.status then sick=sick+1 end
  end
  local lost=Binary.reader(self.cart:tableAt(80,0x11FA8,16))
  local quick=Binary.reader(self.cart:table("arcade.rankPoints"))
  self.gain=lost.u8(fainted)+lost.u8(8+sick)
  for i=0,8,2 do
    if turns<quick.u8(i) then self.gain=self.gain+quick.u8(i+1) break end
  end
end

-- BattleArcade_NewBattleSetup, and FrtCmd_ArcadeEndBattle once it is over.
function Arcade:fight(app)
  local own,theirs,swapped={},{},self.event==Events.SWAP
  for i=1,TEAM do
    if swapped then
      local record=Trainers.record50(self.cart,self.foes[i])
      record.ot,record.otId,record.otSecret=self.p.name,self.p.trainerId,self.p.secretId
      own[i],theirs[i]=record,self:fighter(i)
    else own[i],theirs[i]=Fight.copy(self.party[i]),self:foe(i) end
  end
  local trainer=Trainers.opponent(self.cart,self.trainers[self.battle+1],{},LEVEL)
  -- Lists of their own, because whoever is sent out gets another place.
  trainer.party,trainer.flags={unpack(theirs)},self:wits()
  Fight.launch(app,{party={unpack(own)},trainer=trainer,double=self.type==Arcade.DOUBLE,backdrop=20,weather=self.weather,
    prepare=function(battle) if self.twisted then battle.field.trickRoom=5 end end},
  function(result,battle)
    self.won=result=="won"
    -- The turn that ends a battle isn't counted.
    self:rate(own,battle and max(0,battle.turns-1) or 0)
    self:muster()
    for i,one in ipairs(swapped and theirs or own) do self.party[i].item=one.item end
  end)
end

-- ------- how it goes

-- BattleArcadeData_SaveRecord. rest only breaks the challenge off.
function Arcade:record(rest)
  local p=self.p
  Save.setStat(p,stat(self,1),self.streak)
  if rest then
    local items={}
    for i,record in ipairs(self.party) do items[i]=record.item or 0 end
    return Save.keep(p,"arcade",{type=self.type,battle=self.battle,speed=self.speed,random=self.random and 1 or 0,
      slots=Fight.copy(self.slots),items=items,trainers=Fight.copy(self.trainers),sets=Fight.copy(self.sets)})
  end
  Save.raiseStat(p,stat(self,0),self.streak)
  Save.setGoing(p,"arcade",self.type,self.goesOn or false)
  Save.drop(p)
end
function Arcade:complete()
  self.goesOn,self.round,self.battle=true,min(8,self.round+1),0
  self:record()
end

-- What seven wins are worth, once they count.
function Arcade:prize()
  if self.type==Arcade.SINGLE and (self.streak==21 or self.streak==49) then return 20 end
  return Binary.reader(self.cart:table("arcade.points")).u8(min(self.round,8))
end

-- ------- taken up again

local function within(value,low,high) return type(value)=="number" and value%1==0 and value>=low and value<=high end
local function every(list,count,check)
  if type(list)~="table" or #list~=count then return false end
  for _,value in ipairs(list) do if not check(value) then return false end end
  return true
end

-- The challenge that was saved, if all of it can be used.
function Arcade.waiting(cart,p)
  local kept=Save.challenge(p,"arcade")
  if not kept or not within(kept.type,0,1) or not within(kept.battle,1,BATTLES-1) or not within(kept.speed,0,7)
    or not within(kept.random,0,1) then return end
  local people,sets=cart:archive("a/2/0/2").count-1,cart:archive("a/2/0/3").count-1
  if not every(kept.trainers,MET,function(id) return within(id,0,people) end)
    or not every(kept.sets,TEAM,function(id) return within(id,0,sets) end)
    or not every(kept.items,TEAM,function(id) return within(id,0,536) end) then return end
  local taken={}
  if not every(kept.slots,TEAM,function(slot)
    local mon=within(slot,0,5) and not taken[slot] and p.party[slot+1]
    if mon then taken[slot]=true end
    return mon and not mon.egg
  end) then return end
  return kept
end

-- ------- the scripts' side

local function trainer(self,which) return self.trainers[self.battle+which*BATTLES+1] end
local function held(one) return one.item or 0 end

local actions={
  [2]=function(self,type) self.type=type end,
  [3]=function(self) return self.cell end,
  [4]=function(self) return self.streak end,
  [5]=function(self) self.streak=min(Save.most,self.streak+1) end,
  [7]=function(_,_,_,t) t.app:restart() end,
  [9]=function(self) return Save.challenge(self.p,"arcade")~=nil end,
  [10]=function(self) self:record(true) end,
  [11]=function(self,_,_,t) Rooms.event(t.app.room,self.event) end,
  [12]=function(self) return self.event==Events.ONE and 1 or 3 end,
  [14]=function(self) self.battle=self.battle+1 return self.battle end,
  [15]=function(self,side) return held((side==0 and self.party or self.foes)[1]) end,
  [16]=function(self) return self.event end,
  [17]=function(self) return self.type end,
  [18]=function() end, -- what they held before never left them
  [19]=function(self) return self.round end,
  [20]=function(self,which) return Trainers.sprite(self.cart,Trainers.record(self.cart,trainer(self,which)).class) end,
  [21]=function(self) self:record() end,
  [22]=function(self) self:complete() end,
  [23]=function(self) return self.battle end,
  [25]=function(self,_,_,t) if self.event==Events.SWAP then Rooms.swap(t.app.room) end end,
  [31]=function(self,side,_,t) Rooms.mons(t.app.room,side,side==0 and self.party or self.foes) end,
  [32]=function(_,side,_,t) Rooms.mons(t.app.room,side) end,
  [35]=function(self,side,_,t) Rooms.items(t.app.room,side,side==0 and self.party or self.foes) end,
  [36]=function(_,side,_,t) Rooms.items(t.app.room,side) end,
  [38]=function(self,slot,which,t)
    t:buffer(slot,Events.color(self.event)==0 and Trainers.record(self.cart,trainer(self,which)).name or self.p.name)
  end,
  [40]=function(self) self.talkers={trainer(self,0),trainer(self,1)} end,
  [41]=function(_,on,slot,t) Rooms.show(t.app.room,"mons",0,slot,on==1) end,
  [42]=function(_,on,slot,t) Rooms.show(t.app.room,"mons",1,slot,on==1) end,
  [43]=function(_,level,which,t) Rooms.dim(t.app.room,level,which) end,
  [44]=function(_,level,who,t) Rooms.shade(t.app.room,level,who) end,
  [45]=function(self) return self:prize() end,
  [46]=function(_,_,_,t) t.app.room.layers[2]=false end,
  [47]=function(self) return self.failed or false end,
  [48]=function(self) return self:star() end,
  [51]=function(self)
    local before=self.asked or 0
    self.asked=1
    return before
  end,
}
-- 29, 30, 33 and 34 load pictures, which come when they are first drawn. 6, 37,
-- 49, 50 and 52 are for two systems, and nothing calls 39.
for _,id in ipairs({24,28}) do actions[id]=function() return 0 end end

local C=Arcade.commands
function C.ArcadeAction(t,action,value,other,var)
  local run=actions[action]
  local result=run and run(t.app.data,value,other,t)
  if result~=nil then t:set(var,result) end
end
function C.ArcadeAlloc(t,resume,type,one,two,three) t.app.data=Arcade.new(t.app,resume~=0,type,{one,two,three}) end
function C.ArcadeInit(t) t.app.data:begin() end
function C.ArcadeFree(t) t.app.data=nil end
function C.ArcadeSetPartyBeforeBattle() end -- they are ready as soon as they are drawn
function C.ArcadeSetPartyAfterBattle(t) t.app.data:meet() end

function C.LaunchGameBoard(t)
  local self=t.app.data
  t.app:launch(self:shuffle(t.app),function(board) self.event,self.number,self.cell=board.event,board.number,board.at end)
  return true
end
function C.ArcadeSetEvent(t)
  Events.apply(t.app.data,t.app.data.event)
  return true
end
function C.ArcadeSetItemIconVisible(t,side,slot,on)
  local self=t.app.data
  local one=(side==0 and self.party or self.foes)[slot+1]
  if one then Rooms.show(t.app.room,"items",side,slot,on==1 and held(one)>0) end
end

function C.ArcadeStartBattle(t)
  t.app.data:fight(t.app)
  return true
end
function C.ArcadeEndBattle() end
function C.ArcadeGetBattleResult(t,var) t:set(var,t.app.data.won or false) end
function C.ArcadePrintMsg(t,which)
  local self=t.app.data
  if self then return t.app.commands.say(t,Trainers.says(t.app.cart,self.talkers[which+1],0)) end
end

-- For two systems. No script gets here alone.
function C.ArcadeSendBuffer(t,_,_,var) t:set(var,1) return true end
function C.ArcadeReceiveBuffer() return true end

return Arcade
