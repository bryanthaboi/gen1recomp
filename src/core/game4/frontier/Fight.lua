-- A battle as the Frontier holds it (BATTLE_TYPE_FRONTIER). The player fights
-- with copies, so nothing that happens reaches the save. Nobody earns EXP or
-- money, nobody disobeys, the Bag stays shut, and Run gives the match up.
-- The style is always "set", and a draw counts as a loss.
local Recording = require("src.core.game4.battle.Recording")
local Roster = require("src.core.game4.battle.Roster")
local BattleTrainer = require("src.core.game4.battle.Trainer")
local Fight = {}
-- The battle needs the field's scripts, which bring this file in.
local Battle,Animation,Lifecycle
local function load()
  Battle=require("src.core.game4.battle.Battle")
  Animation=require("src.core.game4.battle.Animation")
  Lifecycle=require("src.core.game4.Lifecycle")
end
-- Tower Tycoon, Hall Matron, Factory Head, Arcade Star and Castle Valet.
local brains = {[97]=true,[99]=true,[100]=true,[101]=true,[102]=true}

Fight.brains = brains

local function copy(value)
  if type(value)~="table" then return value end
  local out={}
  for key,inner in pairs(value) do out[key]=copy(inner) end
  return out
end
Fight.copy=copy

-- A copy of a party member. Above the level it is lowered to it, with the
-- stats that belong to that (CalcMonLevelAndStats).
function Fight.lent(cart,record,level)
  local mon=copy(record)
  mon.counted,mon.isStarter=nil,nil
  if level and mon.level>level then
    local hp=mon.hp
    mon.level,mon.experience=level,Roster.mon(cart,record).growth.u32(level*4)
    mon.hp,mon.maxHp=nil,nil
    local new=Roster.mon(cart,mon)
    mon.maxHp,mon.hp=new.maxHp,math.min(hp or new.maxHp,new.maxHp)
  end
  return mon
end

function Fight.loan(p,party)
  local settings=copy(p.settings or {})
  settings[3]=1
  return {name=p.name,sprite=p.sprite,trainerId=p.trainerId,secretId=p.secretId,settings=settings,map=p.map,party=party,box={},
    seen={},caught={},inventory={},flags={},vars={},badges=16,money=0,friendName=p.friendName,rivalName=p.rivalName}
end

-- ------- what is different from any other trainer's battle

local rules={}

function rules:_spoils() return {} end
function rules:_mourn() end

-- BattleControllerPlayer: the Bag is refused, and Run asks first.
function rules:_select()
  if self.menu=="command" and self.cursor==2 then
    return self:_display(self:_text(593),function() self:_choose(self.double and self.commandSlot or nil) end)
  end
  return Battle._select(self)
end

local function forfeit(self)
  self.gaveUp,self.actions=true,{}
  self:_finish("lost",self:_text(956,self.player.name))
end
function rules:_act(move,target)
  if move then return Battle._act(self,move,target) end
  local slot=self.double and self.commandSlot or nil
  -- The question starts the turn over. What the first of two was told stays.
  local told,called=self.pendingCommands,self.pendingSwitchSlot
  self:_display(self:_text(955),function()
    self.pendingCommands=nil
    self:_options(940,function(yes)
      if yes then return forfeit(self) end
      self:_choose(slot)
      self.pendingCommands,self.pendingSwitchSlot=told,called
    end)
  end)
end

-- What the trainers say, each coming back for it. which is "loses" or "wins".
local function words(self,which,lines)
  local one,two=self.trainer,self.trainer.partnerTrainer
  local said={}
  for i,who in ipairs({one,two}) do
    if who[which] and who[which]~="" then
      -- The window has two rows, and some of them say more than that.
      for page in who[which]:gmatch("[^\r\f]+") do said[#said+1]={text=page,who=i} end
    end
  end
  for _,line in ipairs(self:_visits(said)) do lines[#lines+1]=line end
end

local function close(self,result,lines)
  local last=table.remove(lines)
  self:_messages(lines,function() self:_finish(result,self:_rewardLine(last) or "") end)
end

function rules:_victory(lines)
  local one,two=self.trainer,self.trainer.partnerTrainer
  if self.audio and self.audio.play then self.audio:play(one.victoryMusic,true) end
  if two then
    for _,page in ipairs(self:_pages(953,{one.title,one.name,two.title,two.name},
      "Defeated "..one.name.." and "..two.name..".")) do lines[#lines+1]=page end
  else
    lines[#lines+1]=self:_text(839,{one.title,one.name},"Defeated "..one.name..".")
  end
  words(self,"loses",lines)
  close(self,"won",lines)
end

-- Both have fallen, or only the player's side: they lost.
local function lost(self,first)
  self.actions={}
  local lines={first}
  words(self,"wins",lines)
  close(self,"lost",lines)
end

local function helped(self) return self.partner and (#self:_partnerReserves()>0 or self.allies[2].hp>0) end

function rules:_casualties()
  if self.actions[1] and self.actions[1].spreadFollowup then return false end
  local place=self:_down()
  if place then
    if Animation.fall(self,place.mon) then
      self.resume=function() self:_advance() end
      return true
    end
    place.mon.fainted=true
    self:_forget(place.mon)
    self:_save()
    self:_display(self:_text(place.side==1 and 30 or 32,place.mon.name,place.mon.name.." fainted."),function()
      self:_syncActive()
      local blessing=self.sides[1].state.blessing
      if place.side==1 and blessing and blessing.slot==place.slot and self:_hasReserve(place.mon) then
        return self:_replacement(place.slot)
      end
      self:_advance()
    end)
    return true
  end
  self.falls={}
  -- A partner goes on alone.
  local over=not Roster.first(self.player) and not helped(self)
  if over then
    lost(self)
    return true
  end
  if #self:living(2)==0 and #self:_foeReserves()==0 then
    self.actions={}
    self:_victory({})
    return true
  end
  return false
end

-- Someone who has nobody left to command lets the partner fight.
function rules:_choose(slot)
  if self.partner and not slot and self.allies[1].hp<=0 and not self:_hasReserve(self.allies[1]) then
    self.pendingCommands,self.phase,self.printer={},"action",nil
    return self:_resolveDoubleTurn()
  end
  return Battle._choose(self,slot)
end

-- ------- starting one

-- how:
--   party     the player's records (see lent and Trainers.record50)
--   trainer   from Trainers.opponent; second and partner likewise, or nil
--   double    two on each side against a single trainer
--   backdrop  18 Tower, 19 Factory, 20 Arcade, 21 Castle, 22 Hall
--   weather   as battle.weather, for as long as it lasts
--   prepare   called with the battle before anyone is seen
-- own is from loan. A Battle Video makes its battle here again, so all that
-- decides how it goes has to be in those two.
function Fight.make(cart,own,how,ended)
  load()
  local function ready(trainer,double)
    trainer.double,trainer.prize,trainer.items=double or false,0,{}
    trainer.frontier,trainer.id=trainer.id,0 -- those numbers are other people's
    trainer.battleMusic=1117
    trainer.victoryMusic=brains[trainer.class] and 1148 or BattleTrainer.victoryMusic(trainer.class)
    return trainer
  end
  local battle=Battle.trainer(cart,own,ready(how.trainer,how.double),ended,
    {trainer=how.second and ready(how.second),partner=how.partner and ready(how.partner)})
  for name,rule in pairs(rules) do battle[name]=rule end
  battle.frontier,battle.lastStand,battle.followerSlot=true,true,nil
  battle.tile,battle.backdrop,battle.terrain=0,how.backdrop,how.backdrop
  battle.weather=how.weather
  if how.prepare then how.prepare(battle) end
  return battle
end

-- done is called with "won" or "lost", the battle and the party as it is then.
-- While the room has a record open (CreateBattleRecord) it keeps this battle.
function Fight.launch(app,how,done)
  local game,child,tape=app.game,{main="upper"},nil
  if app.record then tape,how=Recording.start(app.cart,app.p,how) end
  local own=Fight.loan(app.p,how.party)
  local battle=Fight.make(app.cart,own,how,function(result)
    game.battle=nil
    if tape then app.record={video=tape:done(),flags=tape.flags} end
    child.result,child.over=result,true
  end)
  if tape then tape:attach(battle) end
  battle.tally=app.p
  battle.game,battle.audio,battle.hud=game,game.audio,game.hud
  child.battle,child.loan=battle,own
  function child:frame()
    if not self.begun then
      self.begun=true
      game.battle=battle
      battle:intro()
      Lifecycle.battleStarted(battle)
    end
    return self.over
  end
  app:launch(child,function() done(child.result,battle,own.party) end)
  return battle
end

return Fight
