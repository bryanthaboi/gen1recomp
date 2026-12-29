-- The Battle Hall (battle_hall_data.c, battle_hall_setup.c and
-- frontier_cmd_hall.c): one Pokémon, or two of a kind, against ten opponents
-- of types the player chooses. Every win raises the rank of its type, which
-- makes the next ones of that type stronger. HallBoard.lua is where the type
-- is chosen.
-- Types: 0 single, 1 double, 2 and 3 with somebody on another system. Only the
-- first two can be played.
local bit = require("bit")
local Binary = require("src.import.gen5.Binary")
local Board = require("src.core.game4.frontier.HallBoard")
local Fight = require("src.core.game4.frontier.Fight")
local Roster = require("src.core.game4.battle.Roster")
local Save = require("src.core.game4.frontier.Save")
local Trainers = require("src.core.game4.frontier.Trainers")
local Hall = {SINGLE=0,DOUBLE=1,commands={}}
Hall.__index = Hall
local floor, min = math.floor, math.min

local CELLS, MOST, ROUNDS, PER_ROUND = 18, 10, 18, 10
local TRAINERS, SETS, SLOTS = 300, 477, 20
-- The Hall Matron waits at two battles of a single streak.
local matrons = {[50]=307,[170]=308}
local SILVER, GOLD = matrons[50], matrons[170]
local function argenta(id) return id==SILVER or id==GOLD end

local cached=setmetatable({},{__mode="k"})
local function tables(cart)
  cached[cart]=cached[cart] or setmetatable({sets={}},{__index=function(self,name)
    local r=Binary.reader(cart:table("hall."..name))
    self[name]=r
    return r
  end})
  return cached[cart]
end

-- A set of the Hall's own, which are apart from those of the other places.
function Hall.set(cart,id)
  local known=tables(cart).sets
  if not known[id] then
    local data,moves=Binary.reader(cart:member("a/2/0/4",id)),{}
    for i=1,4 do moves[i]=data.u16(2*i) end
    known[id]={species=data.u16(0),moves=moves,mask=data.u8(10),nature=data.u8(11),
      item=data.u16(12),form=data.u16(14)}
  end
  return known[id]
end

-- ------- a challenge

local function rankStat(type,cell) return 37+type*12+floor(cell/2) end
local function savedRank(p,type,cell)
  local pair=Save.stat(p,rankStat(type,cell))
  return cell%2==0 and pair%16 or floor(pair/16)%16
end
local function saveRanks(p,type,ranks)
  for cell=0,CELLS-2,2 do Save.setStat(p,rankStat(type,cell),ranks[cell]+ranks[cell+1]*16) end
end

-- Whoever can fight, for when nobody else is known.
local function anyone(p)
  local slots={}
  for i,mon in ipairs(p.party) do if not mon.egg then slots[#slots+1]=i-1 end end
  return slots
end

-- slots counts the party from 0, as the scripts do.
function Hall.new(cart,p,resume,type,slots)
  local self=setmetatable({cart=cart,p=p,ranks={},trainers={},sets={},battle=0,cell=0,cursor=0,kind=0,level=0,
    levelRoot=0,roll=function() return math.random(0,65535) end},Hall)
  local kept=resume and Hall.waiting(cart,p)
  if resume and not kept then type,slots=0,anyone(p) end
  for i=1,SLOTS do self.trainers[i],self.sets[i]=0,0 end
  if kept then
    self.type,self.battle,self.slots=kept.type,kept.battle,Fight.copy(kept.slots)
    self.wins=Save.stat(p,35+self.type*12)
    for i=1,SLOTS do
      -- The original reads only a byte of each set, so that some can come again.
      self.trainers[i],self.sets[i]=kept.trainers[i],kept.sets[i]%256
    end
  else
    self.type,self.slots=type,{slots[1],type==Hall.DOUBLE and slots[2] or nil}
    Save.drop(p)
    if Save.going(p,"hall",type) then self.wins=Save.stat(p,35+type*12)
    else
      self.wins=0
      for i=0,CELLS-1 do self.ranks[i]=0 end
      saveRanks(p,type,self.ranks)
    end
  end
  self.round=floor(self.wins/PER_ROUND)
  for i=0,CELLS-1 do self.ranks[i]=savedRank(p,self.type,i) end
  return self
end

function Hall:mon(which) return self.p.party[self.slots[which or 1]+1] end

-- BattleHall_GetPartyLevel
function Hall:partyLevel()
  local level=self:mon().level
  if self.slots[2] then level=math.max(level,self:mon(2).level) end
  return level
end

-- Which battle of the streak is Argenta's: 1 the silver print, 2 the gold one.
function Hall:matron()
  if self.type~=Hall.SINGLE then return 0 end
  return self.wins+1==50 and 1 or self.wins+1==170 and 2 or 0
end

-- ------- what is chosen on the board

function Hall:chose(cursor)
  self.cursor,self.cell=cursor,min(cursor,CELLS-1)
  self.kind=tables(self.cart).cells.u8(cursor)
end

-- Once every type is at the highest rank they all open again, one below it.
function Hall:reopen()
  for cell=0,CELLS-2 do if self.ranks[cell]<MOST then return end end
  for cell=0,CELLS-2 do self.ranks[cell]=MOST-1 end
end

-- ------- the opponent's level

-- The original counts in floats of 32 bits, and rounds up in the end.
local function float(value)
  if value==0 then return 0 end
  local m,e=math.frexp(value)
  m=m*2^24
  local whole=floor(m)
  local rest=m-whole
  if rest>0.5 or rest==0.5 and whole%2==1 then whole=whole+1 end
  return math.ldexp(whole,e-24)
end

-- FX_Sqrt: 12 bits behind the point.
function Hall.root(level) return floor((floor(math.sqrt(level)*2^22)+512)/1024) end

-- party is the higher level of the player's, rank that of the chosen type,
-- types how many are chosen or have a rank, root what was found when the board
-- was left.
function Hall.levelFor(party,rank,types,root)
  local rest=party*4096-root*3
  local divisor=float(float(root/4096)*5)
  local score=float(party/divisor)<1 and rank or float(rank*party/divisor)
  local total=float((types-1)*0.5+float(float(rest/4096)+score))
  local level=floor(total)
  if total~=level then level=level+1 end
  return min(level,party,100)
end

-- BattleHallData_CalcOpponentLevel
function Hall:foeLevel()
  local types=0
  for cell=0,CELLS-1 do if cell==self.cell or self.ranks[cell]~=0 then types=types+1 end end
  return Hall.levelFor(self:partyLevel(),self.ranks[self.cell],types,self.levelRoot)
end

-- ------- whom they meet

local function ranked(rank) return min(rank,MOST-1) end

-- BattleHall_PickTrainerClasses: two in three by rank, the others by type.
function Hall:pickClasses(count)
  local t,rank=tables(self.cart),ranked(self.ranks[self.cell])
  for i=1,count do
    local roll=self.roll()%12
    self.trainers[self.battle*2+i]=roll<8 and t.rankClasses.u16((rank*8+roll)*2)
      or t.cellClasses.u16((self.cell*4+roll-8)*2)
  end
end

-- BattleHall_PickTrainerIds: somebody of that class who wasn't here since the
-- round began.
function Hall:pickTrainers(count)
  local t,rank,list=tables(self.cart),ranked(self.ranks[self.cell]),self.trainers
  local first=self.battle*2
  local brain=self.type==Hall.SINGLE and matrons[self.battle+1+self.round*PER_ROUND]
  if brain then list[first+1]=brain return end
  for i=1,count do
    local at=first+i
    local id=self.roll()%TRAINERS
    local start=id
    while true do
      local class=list[at]
      local free=t.classes.u16(id*2)==class
      for j=1,at-1 do if list[j]==id then free=false end end
      if free then list[at]=id break end
      id=(id+1)%TRAINERS
      if id==start then
        local new
        repeat new=t.rankClasses.u16((rank*8+self.roll()%8)*2) until new~=class
        list[at]=new
      end
    end
  end
end

-- BattleHall_PickSetIds: one of the type that is of another species and wasn't
-- here since the round began, or only not in the last battle if all were.
-- Argenta takes hers from the part of the list where the player's species is,
-- or from the best.
function Hall:pickSet()
  local t,own=tables(self.cart),self:mon().species
  local id=self.trainers[self.battle*2+1]
  local brain=argenta(id)
  local low,high
  if brain then
    local at=376
    for i=0,SETS-1 do if t.species.u16(i*2)==own then at=i break end end
    low,high=t.goldMatron.u16(0),t.goldMatron.u16(2)
    if id==SILVER then
      for i=0,2 do
        if at<t.matron.u16(i*4+2) then low,high=t.matron.u16(i*4),t.matron.u16(i*4+2) break end
      end
    end
  else
    local rank=ranked(self.ranks[self.cell])
    low,high=t.ranks.u16(rank*4),t.ranks.u16(rank*4+2)
  end
  local base=self.battle*2
  local index=low-1+self.roll()%(high-low+1)
  local start,steps,again=index,0,false
  while true do
    local used=false
    if again then used=base>0 and self.sets[base-1]==index+1
    else for i=1,base do if self.sets[i]==index+1 then used=true end end end
    if not used and t.species.u16(index*2)~=own
        and (brain or t.types.u16(index*4)==self.kind or t.types.u16(index*4+2)==self.kind) then
      self.sets[base+1]=index+1
      return
    end
    index,steps=index+1,steps+1
    if index+1>=high then index=low-1 end
    -- The last one of a part is met only by starting there. The original
    -- would then never notice that it went around, and hang.
    if index==start or steps>SETS then again=true end
    assert(steps<SETS*3,"nobody of that type in the Battle Hall")
  end
end

-- BattleHallData_GenerateOpponents
function Hall:meet()
  local count=self.type==Hall.SINGLE and 1 or 2
  self.level=self:foeLevel()
  self:pickClasses(count)
  self:pickTrainers(count)
  self:pickSet()
end

function Hall:opponent(which) return self.trainers[self.battle*2+(which or 0)+1] end

-- ------- the Pokémon they bring

local function shiny(otId,pid)
  return bit.bxor(otId%65536,floor(otId/65536),pid%65536,floor(pid/65536))<8
end

-- BattleHall_NewBattleSetup. In a double battle both are made from the first
-- set. The number is moved on for each, in steps that keep the nature.
function Hall:mons()
  local id,set=self.sets[self.battle*2+1],Hall.set(self.cart,self.sets[self.battle*2+1])
  local rank=ranked(self.ranks[self.cell])
  local iv=argenta(self:opponent()) and 31 or tables(self.cart).ivs.u8(rank*4)
  local otId=Trainers.number(self.roll)
  local pid
  repeat pid=Trainers.number(self.roll) until pid%25==set.nature and not shiny(otId,pid)
  local list={}
  for i=1,self.type==Hall.DOUBLE and 2 or 1 do
    repeat pid=pid>0x3D0A9 and pid-0x3D0A9 or pid+0x3D0A9 until not shiny(otId,pid)
    local mon={set=id,species=set.species,form=set.form,item=set.item,moves=Fight.copy(set.moves),iv=iv,
      mask=set.mask,friendship=255,otId=otId,pid=pid}
    for _,move in ipairs(mon.moves) do if move==218 then mon.friendship=0 end end -- Frustration
    list[i]=mon
  end
  return list
end

-- BattleHall_GetTrainerAIFlags
function Hall:cunning()
  local rank=self.ranks[self.cell]+1
  return (rank>=8 or argenta(self:opponent())) and 7 or rank>=4 and 1 or 0
end

function Hall:foe()
  local id=self:opponent()
  local trainer=Trainers.opponent(self.cart,id,self:mons(),argenta(id) and self:partyLevel() or self.level)
  trainer.flags=self:cunning()
  return trainer
end

-- They fight at their own level.
function Hall:party()
  local list={}
  for i=1,#self.slots do list[i]=Fight.lent(self.cart,self:mon(i)) end
  return list
end

-- ------- how it goes

function Hall:raise()
  local rank=self.ranks[self.cell]
  if rank<MOST then self.ranks[self.cell]=rank+1 end
end

-- BattleHallData_Save. A rest keeps what is needed to go on. Otherwise the
-- streak that ended here counts as the last one, even below an earlier one.
function Hall:record(resting,going)
  local p,at=self.p,self.type*12
  Save.setStat(p,35+at,self.wins)
  if resting then
    Save.keep(p,"hall",{type=self.type,battle=self.battle,slots=Fight.copy(self.slots),
      trainers=Fight.copy(self.trainers),sets=Fight.copy(self.sets)})
  else
    Save.setStat(p,34+at,self.wins)
    Save.setGoing(p,"hall",self.type,going)
    Save.drop(p)
  end
  saveRanks(p,self.type,self.ranks)
  Save.setStat(p,36+at,self:mon().species)
end

-- Lost or given up.
function Hall:clear()
  for cell=0,CELLS-1 do self.ranks[cell]=0 end
  self:record(false,false)
end
-- Ten won.
function Hall:finish()
  self.round,self.battle=min(ROUNDS,self.round+1),0
  self:record(false,true)
end

function Hall:points()
  if self.type==Hall.SINGLE and matrons[self.wins] then return 20 end
  return self.round>=ROUNDS and 12 or tables(self.cart).points.u8(self.round)
end

-- BattleHallData_UpdateSpeciesRecord: the records of each species. Anything
-- but the same number as before has it saved right there.
function Hall:records()
  local at=self.type*12
  local value,species=Save.stat(self.p,34+at),Save.stat(self.p,36+at)
  local before=Save.species(self.p,self.type,species)
  Save.raiseSpecies(self.p,self.type,species,value)
  return value~=before
end

-- ------- broken off and taken up again

local function within(value,low,high) return type(value)=="number" and value%1==0 and value>=low and value<=high end
local function every(list,count,check)
  if type(list)~="table" or #list~=count then return false end
  for _,value in ipairs(list) do if not check(value) then return false end end
  return true
end

-- The challenge that was saved, if all of it can be used.
function Hall.waiting(_,p)
  local kept,seen=Save.challenge(p,"hall"),{}
  if not kept or not within(kept.type,0,1) or not within(kept.battle,0,PER_ROUND-1) then return end
  if not every(kept.slots,kept.type+1,function(slot)
    local mon=within(slot,0,5) and not seen[slot] and p.party[slot+1]
    seen[slot]=true
    return mon and not mon.egg
  end) or not every(kept.trainers,SLOTS,function(id) return within(id,0,65535) end)
    or not every(kept.sets,SLOTS,function(id) return within(id,0,SETS) end) then return end
  return kept
end

-- ------- the scripts' side

local actions={
  [2]=function(self,type) self.type=type end,
  [3]=function(self) return self.cursor end,
  [4]=function(self) return self.wins end,
  [5]=function(self) self.wins=min(Save.most,self.wins+1) end,
  [7]=function(_,_,app) app:restart() end,
  [9]=function(self) return Save.challenge(self.p,"hall")~=nil end,
  [10]=function(self) self:record(true) end,
  [14]=function(self) self.battle=self.battle+1 return self.battle end,
  [15]=function(self) return self:mon().species end,
  [17]=function(self) return self.type end,
  [19]=function(self) return self.round end,
  [20]=function(self,which) return Trainers.sprite(self.cart,Trainers.record(self.cart,self:opponent(which)).class) end,
  [21]=function(self) self:clear() end,
  [22]=function(self) self:finish() end,
  [23]=function(self) return self.battle end,
  [24]=function() return 0 end, -- what a partner answered
  [27]=function() end, -- gives held items back, but the battle had only copies
  [28]=function(self) self:raise() end,
  [29]=function() end,
  [30]=function() return false end, -- whether there is a partner
  [31]=function(_,off,app) app.room.layers[2]=off==0 end,
  [32]=function(self) self.speakers={[0]=self:opponent(0),self:opponent(1)} end,
  [33]=function(self) return self.ranks[self.cell] end,
  [34]=function(self) return self:points() end,
  [35]=function(self) self:reopen() end,
  [36]=function(self) self.levelRoot=Hall.root(self:partyLevel()) end,
  [37]=function(self) return self:matron() end,
  [38]=function() end,
}
local C=Hall.commands
function C.HallAlloc(t,resume,type,one,two)
  t.app.data=Hall.new(t.app.cart,t.app.p,resume~=0,type,{one,two})
end
function C.HallInit(t) t.app.data:meet() end
function C.HallFree(t) t.app.data=nil end
function C.HallAction(t,action,value,_,var)
  local result=assert(actions[action],"unknown Hall action")(t.app.data,value,t.app)
  if result~=nil then t:set(var,result) end
end

function C.HallLaunchApp(t)
  local self=t.app.data
  t.app:launch(Board.new(t.app,self),function(board) self:chose(board.result) end)
  return true
end

function C.HallStartBattle(t)
  local self,app=t.app.data,t.app
  Roster.heal(app.cart,app.p)
  app:music(1117)
  Fight.launch(app,{party=self:party(),trainer=self:foe(),double=self.type==Hall.DOUBLE,backdrop=22},
    function(result) self.won=result=="won" end)
  return true
end
function C.HallEndBattle() end
function C.HallGetBattleResult(t,var) t:set(var,t.app.data.won) end

function C.HallPrintTrainerMessage(t,which)
  local self=t.app.data
  if self then return t.app.commands.say(t,Trainers.says(self.cart,self.speakers[which],0)) end
end

function C.HallUpdateSpeciesRecord(t,var)
  local changed=t.app.data:records()
  if changed then t.app:save() end
  t:set(var,changed)
  return true
end

-- For two systems. No script gets here alone.
function C.HallSendLinkMessage(t,_,_,var) t:set(var,1) return true end
function C.HallWaitLink() return function() return true end end

return Hall
