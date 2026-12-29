-- A battle against another player. Each game sees its own team on side 1, and
-- everything that takes a random number goes in the order of the seats. The
-- games only tell each other what their players chose:
--   {turn={...}}  a command for each place, in order: {m=slot of the move, 0
--                 goes on with one of several turns, 5 is Struggle, s=side of
--                 the target seen from the sender, t=its place}, {w=number in
--                 the party} or {q=1}, which ends the battle
--   {fill={...}}  who takes the empty places, as numbers in the party
local Choice = require("src.core.game4.battle.Choice")
local Recording = require("src.core.game4.battle.Recording")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Shiny = require("src.core.game4.battle.Shiny")
local Duel = {}
-- BATTLE_BG_BUILDING_1 and TERRAIN_BUILDING, src/battle/battle_setup.c:277
Duel.backdrop,Duel.terrain=6,9
local ROLLING,STRUGGLE=0,5

local function whole(n,low,high) return type(n)=="number" and n%1==0 and n>=low and n<=high end

local function find(list,mon)
  for i,one in ipairs(list) do if one==mon then return i end end
end

local function add(sum,value)
  local text=tostring(value)
  for i=1,#text do sum=(sum*31+text:byte(i))%4294967296 end
  return (sum*31+32)%4294967296
end

local stages={"attack","defense","speed","specialAttack","specialDefense","accuracy","evasion"}
local fields={"species","form","level","hp","maxHp","ability","attack","defense","speed","specialAttack",
  "specialDefense"}

local function describe(sum,mon,out)
  if mon.hp<=0 then return add(sum,0) end
  for _,key in ipairs(fields) do sum=add(sum,mon[key] or 0) end
  sum=add(add(sum,mon.status or ""),mon.status=="sleep" and mon.sleep or 0)
  for _,move in ipairs(mon.moves) do sum=add(add(sum,move.id),mon.pp[move.key] or 0) end
  if out then
    sum=add(add(add(sum,mon.primary),mon.secondary),mon.holds and mon.holds.id or 0)
    for _,key in ipairs(stages) do sum=add(sum,mon.stages[key] or 0) end
  end
  return sum
end

local function team(b,side)
  if side==2 then return b.duel.theirs end
  local list={}
  for i,record in ipairs(b.player.party) do
    for _,place in ipairs(b:places(1)) do if b:indexAt(1,place.slot)==i then list[i]=place.mon end end
    list[i]=list[i] or Roster.mon(b.cart,record)
  end
  return list
end

local function measure(b)
  local sum=add(add(add(7,b.duel.source.seed()),b.turns),b.weather or "")
  for _,side in ipairs(b.order) do
    for _,mon in ipairs(team(b,side)) do sum=describe(sum,mon,b:position(mon)~=nil) end
  end
  return sum
end
Duel.measure=measure

local rules={}

local function broken(b,why)
  local d=b.duel
  d.waiting,d.broken=nil,d.broken or why
  b.actions,b.refilling={},nil
  b:_finish("broken",d.words and d.words(why) or "")
end

local function swap(b,choice,after)
  local d=b.duel
  d.exchange:put(measure(b),choice)
  d.waiting=after
  b.phase,b.actor,b.panel,b.printer,b.timer,b.resume="action",nil,nil,nil,nil,nil
  b.message=b:_text(923)
end

function rules:_advance()
  if self.duel.waiting then return end
  return self.duel.base._advance(self)
end

function rules:update(dt)
  local d=self.duel
  d.base.update(self,dt)
  if self.phase=="result" or self.phase=="done" then return end
  if d.exchange.link.beat then d.exchange.link:beat() end
  if not d.waiting then return end
  local answer,why=d.exchange:take()
  if not answer then
    if why~="waiting" then broken(self,why) end
    return
  end
  if d.exchange.late then return broken(self,"late") end
  local after=d.waiting
  d.waiting=nil
  after(answer)
end

local function pack(b,cmd)
  if cmd.kind=="switch" then return {w=cmd.to} end
  local rolling=cmd.user.volatile.rolling
  local out={m=cmd.move.key and find(cmd.user.moves,cmd.move) or STRUGGLE}
  if rolling and rolling.move==cmd.move then out.m=ROLLING end
  if cmd.target then out.s,out.t=b:position(cmd.target) end
  return out
end

local function comes(b,number,taken)
  local mon=whole(number,1,#b.duel.theirs) and b.duel.theirs[number]
  if not mon or mon.hp<=0 or b:position(mon) or taken and taken[mon] then return nil end
  if taken then taken[mon]=true end
  return mon
end

local function chosen(mon,number)
  local rolling=mon.volatile.rolling
  if rolling or number==ROLLING then return number==ROLLING and rolling and rolling.move or nil end
  local free=Choice.available(mon)
  if not free[1].key then return number==STRUGGLE and free[1] or nil end
  local move=whole(number,1,4) and mon.moves[number]
  if not move or (mon.pp[move.key] or 0)<=0 then return nil end
  return (mon.volatile.encore==move.key or not Choice.blocked(mon,move)) and move or nil
end

local function read(b,said)
  local places,out,taken=b:living(2),{},{}
  if type(said)~="table" or #said~=#places then return nil end
  for i,place in ipairs(places) do
    local one,mon=said[i],place.mon
    if type(one)~="table" then return nil end
    if one.w~=nil then
      local coming=not mon.volatile.rolling and not Rules.trappedBy(mon,b:mons(1),false) and comes(b,one.w,taken)
      if not coming then return nil end
      out[i]={kind="call",user=mon,coming=coming}
    else
      local move=chosen(mon,one.m)
      if not move then return nil end
      local target
      if one.s~=nil or one.t~=nil then
        if not (b.double and whole(one.s,1,2) and whole(one.t,1,2)) then return nil end
        target=b:monAt(3-one.s,one.t)
      end
      out[i]={user=mon,move=move,moveSlot=find(mon.moves,move),target=target}
    end
  end
  return out
end

local function quits(said) return type(said)=="table" and type(said[1])=="table" and said[1].q==1 end

local function ended(b,mine,theirs)
  b.actions={}
  if mine and theirs then return b:_finish("draw",b:_text(781)) end
  if mine then return b:_finish("lost",b:_text(781)) end
  if b.audio and b.audio.play then b.audio:play(b.trainer.victoryMusic,true) end
  b:_finish("won",b:_text(791,b.trainer.name))
end

local function commit(b)
  local own,said=b.pendingCommands,{}
  for i,cmd in ipairs(own) do said[i]=pack(b,cmd) end
  swap(b,{turn=said},function(answer)
    if quits(answer.turn) then return ended(b,false,true) end
    local other=read(b,answer.turn)
    if not other then return broken(b,"bad") end
    b.turns,b.pendingCommands,b.pendingSwitchSlot=b.turns+1,{},nil
    local early,moves={},{}
    for _,side in ipairs(b.order) do
      for _,cmd in ipairs(side==1 and own or other) do
        if cmd.kind=="switch" or cmd.kind=="call" then early[#early+1]=cmd
        else
          moves[#moves+1]=b:_moveAction(cmd.user,cmd.move,cmd.target,cmd.moveSlot)
          moves[#moves].meant=true
        end
      end
    end
    b:_begin(early,moves)
  end)
end

function rules:_resolveDoubleTurn() commit(self) end

function rules:_act(move,target)
  local base=self.duel.base
  if move and self.double then return base._act(self,move,target) end
  if move then
    self.pendingCommands={{kind="move",slot=1,user=self.ally,move=move,moveSlot=find(self.ally.moves,move)}}
    return commit(self)
  end
  local slot=self.double and self.commandSlot or nil
  local told,called=self.pendingCommands,self.pendingSwitchSlot
  self:_display(self:_text(955),function()
    self.pendingCommands=nil
    self:_options(940,function(yes)
      if yes then
        return swap(self,{turn={{q=1}}},function(answer) ended(self,true,quits(answer.turn)) end)
      end
      self:_choose(slot)
      self.pendingCommands,self.pendingSwitchSlot=told,called
    end)
  end)
end

function rules:_resolveTarget(user,move,...)
  if self.phase=="choose" then return nil end
  return self.duel.base._resolveTarget(self,user,move,...)
end

function rules:_disobeys() return false end

function rules:switch(index,required)
  local base=self.duel.base
  if self.duel.waiting or not Roster.eligible(self.player.party[index]) or self:isActiveSlot(index) then return false end
  if self.pivotSlot or required and not self.refilling then
    swap(self,{fill={index}},function() base.switch(self,index,required) end)
    return true
  end
  if required or self.double then return base.switch(self,index,required) end
  if Rules.trappedBy(self.ally,self.foe,false) then return false end
  self.pendingCommands={{kind="switch",slot=1,to=index}}
  commit(self)
  return true
end

function rules:_callBack(action,after)
  if action.coming then action.to=find(self.trainer.party,action.coming) end
  return self.duel.base._callBack(self,action,after)
end

local function hear(b,after)
  swap(b,{fill={}},function(answer)
    local mon=type(answer.fill)=="table" and #answer.fill==1 and comes(b,answer.fill[1])
    if not mon then return broken(b,"bad") end
    after(mon)
  end)
end

function rules:_successor() return find(self.trainer.party,self.duel.next) end

function rules:_relieve(user)
  local base=self.duel.base
  if self:position(user)==1 then return base._relieve(self,user) end
  hear(self,function(mon)
    self.duel.next=mon
    base._relieve(self,user)
    self.duel.next=nil
  end)
end

function rules:_send(place,index)
  local base=self.duel.base
  if place.side==1 or index then return base._send(self,place,index) end
  hear(self,function(mon) base._send(self,place,find(self.trainer.party,mon)) end)
end

function rules:_reserve(target)
  local side,slot=self:position(target)
  local choices={}
  for i,mon in ipairs(team(self,side)) do
    if mon.hp>0 and not mon.egg and not self:position(mon) then choices[#choices+1]=i end
  end
  local beside=self.double and self:monAt(side,3-slot)
  if #choices==0 or beside and beside.hp<=0 and #choices<2 then return nil end
  local number=choices[self.random(#choices)]
  return side==1 and number or find(self.trainer.party,self.duel.theirs[number])
end

function rules:partyOf(mon)
  if self:position(mon)==2 then return self.duel.theirs,find(self.duel.theirs,mon) end
  return self.duel.base.partyOf(self,mon)
end

function rules:_refill()
  local queue=self.refilling
  if not queue then
    queue=self:_vacancies()
    if not queue[1] then return false end
    self.refilling=queue
  end
  for _,place in ipairs(queue) do
    if place.side==1 and not place.index then
      self:_replacement(place.slot)
      return true
    end
  end
  if not queue.told then
    local own={}
    for _,place in ipairs(queue) do if place.side==1 then own[#own+1]=place.index end end
    swap(self,{fill=own},function(answer)
      local said,taken,at=answer.fill,{},0
      for _,place in ipairs(queue) do
        if place.side==2 then
          at=at+1
          place.coming=type(said)=="table" and comes(self,said[at],taken)
          if not place.coming then return broken(self,"bad") end
        end
      end
      queue.told=true
      self:_refill()
    end)
    return true
  end
  local place=table.remove(queue,1)
  if not queue[1] then self.refilling=nil end
  self:_send(place,place.coming and find(self.trainer.party,place.coming) or place.index)
  return true
end

-- src/battle/battle_controller_opponent.c:6518: a player has no title.
local plain={[969]=970,[972]=974,[973]=975,[989]=990}
function rules:_text(id,values,fallback)
  if plain[id] then id,values=plain[id],{unpack(values,2)} end
  return self.duel.base._text(self,id,values,fallback)
end

-- src/battle/battle_controller_opponent.c:6772
local function finish(b,result,id)
  b.actions={}
  b:_finish(result,b:_text(id,b.trainer.name))
end
function rules:_beaten()
  if #self:living(2)==0 and #self:_foeReserves()==0 then return finish(self,"draw",789) end
  finish(self,"lost",787)
end
function rules:_victory()
  if self.audio and self.audio.play then self.audio:play(self.trainer.victoryMusic,true) end
  finish(self,"won",785)
end

local kept={"species","form","pid","iv","friendship","nature","ability","gender"}
local lists={"ivs","evs"}

-- up or down (src/battle/battle_setup.c:285).
function Duel.entry(cart,p,record,level)
  local mon=Roster.mon(cart,record)
  local out={level=level or record.level,moves={},ppUps={},shiny=Shiny.of(p,record),
    item=(record.item or 0)>0 and record.item or nil}
  for _,key in ipairs(kept) do out[key]=record[key] end
  out.species,out.ability,out.gender,out.friendship=mon.species,mon.ability,mon.gender,mon.friendship
  for _,key in ipairs(lists) do out[key]=record[key] and {unpack(record[key],1,6)} or nil end
  for i,move in ipairs(mon.moves) do
    out.moves[i]=move.id
    local ups=record.ppUps and record.ppUps[tostring(move.id)]
    out.ppUps[tostring(move.id)]=ups and ups>0 and ups or nil
  end
  return out
end

function Duel.record(cart,entry)
  if type(entry)~="table" then return nil end
  local record={level=entry.level,moves=entry.moves,ppUps=type(entry.ppUps)=="table" and entry.ppUps or {},pp={},
    item=entry.item}
  for _,key in ipairs(kept) do record[key]=entry[key] end
  for _,key in ipairs(lists) do record[key]=entry[key] end
  local made,mon=pcall(Roster.mon,cart,record)
  if not made then return nil end
  record.hp,record.maxHp,record.experience=mon.maxHp,mon.maxHp,mon.experience
  if not require("src.core.game4.SaveCheck").record(cart,record) then return nil end
  record.shiny=entry.shiny==true
  return record
end

function Duel.team(cart,entries,names)
  local out={}
  if type(entries)~="table" or #entries<1 or #entries>6 then return nil end
  for i,entry in ipairs(entries) do
    out[i]=Duel.record(cart,entry)
    if not out[i] then return nil end
    out[i].nickname=names and names[i] or nil
  end
  return out
end

function Duel.rival(cart,name,class,records)
  local out={id=0,name=name,title="",class=class,party={},flags=0,wins="",loses=""}
  for i,record in ipairs(records) do
    out.party[i]=Roster.mon(cart,record)
    out.party[i].shiny,out.party[i].item=record.shiny,record.item
  end
  return out
end

-- how is for Fight.make, with
--   exchange  tells the other game (see src/battle/duel/Exchange.lua)
--   seed      the same for both
--   words     what to say when the battle breaks off, by the reason
-- ended is called with "won", "lost", "draw" or "broken".
function Duel.make(cart,own,how,ended_)
  local Fight=require("src.core.game4.frontier.Fight")
  local base=require("src.core.game4.battle.Battle")
  how.backdrop=Duel.backdrop
  how.trainer.title=""
  local b=Fight.make(cart,own,how,ended_)
  for _,name in ipairs({"_casualties","_choose"}) do b[name]=nil end
  for name,rule in pairs(rules) do b[name]=rule end
  b.frontier,b.terrain=nil,Duel.terrain
  local random,source=Recording.random(how.seed)
  b.random=random
  b.order=how.exchange.seat==0 and {1,2} or {2,1}
  b.duel={base=base,exchange=how.exchange,source=source,words=how.words,theirs={unpack(b.trainer.party)}}
  b:_challenge()
  return b
end

return Duel
