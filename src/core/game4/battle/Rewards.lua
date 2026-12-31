-- What a fainted opponent brings: EXP, new moves, prize money, and evolution
-- once the battle is over. These functions belong to every battle (see
-- Encounter.lua).
local ItemList = require("src.core.game4.ItemList")
local Animation = require("src.core.game4.battle.Animation")
local Evolution = require("src.core.game4.Evolution")
local Forms = require("src.core.game4.Forms")
local Language = require("src.core.game4.dex.Language")
local LevelWindow = require("src.core.game4.battle.LevelWindow")
local Opening = require("src.core.game4.battle.Opening")
local Panels = require("src.core.game4.battle.Panels")
local pickup = require("src.core.game4.battle.Pickup")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Trainer = require("src.core.game4.battle.Trainer")
local DSHooks = require("src.mods.DSHooks")
local Rewards = {}
local floor, max, min = math.floor, math.max, math.min

local refreshFields={"level","experience","friendship","maxHp","hp","attack","defense",
  "specialAttack","specialDefense","speed","moves","pp"}
local grown={attack=true,defense=true,specialAttack=true,specialDefense=true,speed=true}
-- A Pokémon on the field takes over what changed in its saved record. One
-- that has transformed gets its own numbers back, but not its moves.
local function refresh(battle,mon,record)
  if not record then return end
  local volatile=mon.volatile
  local mimic=volatile.mimic
  local copy=mimic and mon.moves[mimic.slot]
  local copyPP=mimic and mon.pp[mimic.copyKey]
  local fresh=Roster.mon(battle.cart,record)
  local own=volatile.original
  for i=1,#refreshFields-(own and 2 or 0) do mon[refreshFields[i]]=fresh[refreshFields[i]] end
  -- They are also the ones it keeps when it leaves.
  if own then
    for key in pairs(own) do if type(own[key])=="number" and grown[key] then own[key]=fresh[key] end end
    return
  end
  if not mimic then return end
  local slot=mon.moves[mimic.slot]
  if copy and slot and slot.id==102 then
    mimic.move=slot
    mon.moves[mimic.slot]=copy
    mon.pp[mimic.copyKey]=copyPP
  else volatile.mimic=nil end
end

-- Level-up decisions follow battle_command.c's EXP sequence. Declining
-- the move-selection screen asks again before discarding the new move.
-- An event with a run function is a step of its own that takes longer.
function Rewards:_learn(event,after)
  if event.run then return event.run(self,after) end
  local record,id=event.record,event.move
  local mon=Roster.mon(self.cart,record)
  local move=Rules.move(self.cart,id,{})
  local names={mon.name,move.name}
  local function giveUp()
    self:_messages({self:_text(1184),self:_text(1185)},function()
      self:_options(1186,function(yes)
        if yes then self:_display(self:_text(1188,names),after)
        else self:_learn(event,after) end
      end,move.name)
    end)
  end
  local function selectSlot(index)
    self.panel=nil
    if not index then return giveUp() end
    local oldId=record.moves[index]
    local old=Rules.message(self.cart,750,oldId)
    Roster.replace(self.cart,record,index,id)
    for _,place in ipairs(self:places(1)) do
      if self:recordAt(1,place.slot)==record then
        local ally=place.mon
        local volatile=ally.volatile
        if volatile.mimic and volatile.mimic.slot==index then volatile.mimic=nil end
        local shown=ally.experience
        refresh(self,ally,record)
        ally.experience=shown
        if not record.pp[volatile.lastMove] then volatile.lastMove=nil end
        if not self.double then self.lastMove=nil end
        for _,action in ipairs(self.actions) do
          if action.user==ally and action.move and not action.spreadFollowup
              and (action.moveSlot==index or action.move.id==oldId) then
            action.move,action.target=ally.moves[index],nil
          end
        end
      end
    end
    self:_messages({self:_text(1189),self:_text(1190,{mon.name,old}),self:_text(1191),
      {text=self:_text(1192,names),fanfare=1184}},after)
  end
  self:_messages({self:_text(1178,names),self:_text(1179,names),self:_text(1180)},function()
    self:_options(1181,function(yes)
      if not yes then return giveUp() end
      self:_display(self:_text(1183),function()
        self:_ask()
        self.panel=Panels.new(self.cart,record,"learn",selectSlot,self)
        self.panel.newMove,self.panel.owner=move,self.player
      end)
    end)
  end)
end

-- The text printer's WAIT commands play a cue and hold the message.
-- Trigger it on display, even when it is the final page of a victory.
function Rewards:_rewardLine(line)
  if type(line)~="table" then return line end
  if not line.fanfare then return line end
  if self.audio and self.audio.fanfare then
    self.audio:fanfare(line.fanfare)
    self.waitFanfare=self.audio:fanfarePlaying()
  end
  return line.text
end

-- Leaves the last message up and goes on when the pictures are done.
local function whenStill(battle,after,time)
  battle.phase,battle.actor,battle.resume,battle.timer="action",nil,after,time or 1/30
end

-- The bar fills as far as the next level, for the one that has a bar.
local function gauge(battle,index,previous)
  if battle.double or battle.active~=index then return false end
  Animation.experience(battle,previous)
  return battle.anim~=nil
end

local function onField(battle,record)
  for _,place in ipairs(battle:places(1)) do
    if battle:recordAt(1,place.slot)==record then return place.mon end
  end
end

local function held(mon)
  local copy={}
  for k,v in pairs(mon) do copy[k]=v end
  return copy
end

-- One level after the other, each with its message, its two pages of numbers
-- and its moves, as Task_GetExp does it.
local function climb(battle,index,after)
  local record=battle.player.party[index]
  local old,new=Roster.levelUp(battle.cart,battle.player,record)
  if not old then return after() end
  battle.leveled[index]=true
  DSHooks.leveled(battle.game,record,record.level-1,Roster.newMoves(battle.cart,record))
  battle:_evolveLater()
  local mon=onField(battle,record)
  local total=record.experience
  if mon then
    refresh(battle,mon,record)
    -- The bar is empty now and shows the rest when it goes on.
    mon.experience=min(total,new.growth.u32(4*record.level))
  end
  battle:_syncActive()
  Roster.sync(battle.player)
  local text=battle:_text(3,{new.name,tostring(record.level)},"Level "..record.level.."!")
  local lines={{text=text,fanfare=1184},{run=function(_,done) LevelWindow.show(battle,old,new,mon==nil,done) end}}
  for _,id in ipairs(Roster.newMoves(battle.cart,record)) do
    lines[#lines+1]={run=function(_,done)
      if #record.moves>=4 then return battle:_learn({record=record,move=id},done) end
      Rules.learn(record.moves,id)
      DSHooks.learned(battle.game,record,id)
      Roster.store(record,Roster.mon(battle.cart,record))
      if mon then
        local shown=mon.experience
        refresh(battle,mon,record)
        mon.experience=shown
      end
      local name=Rules.message(battle.cart,750,id)
      local learned=name and battle:_text(4,{new.name,name})
      if not learned then return done() end
      battle:_display(battle:_rewardLine({text=learned,fanfare=1184}),done)
    end}
  end
  battle:_messages(lines,function()
    if not mon then return climb(battle,index,after) end
    local previous=held(mon)
    mon.experience=record.level<100 and min(total,new.growth.u32(4*(record.level+1))) or total
    if gauge(battle,index,previous) then whenStill(battle,function() climb(battle,index,after) end)
    else climb(battle,index,after) end
  end)
end

-- UpdateFriendshipFainted: the higher opponent counts, whoever brought it down.
function Rewards:_mourn(place)
  local record,level=self:recordAt(place.side,place.slot),0
  if not record then return end
  for _,foe in ipairs(self:places(2)) do level=max(level,foe.mon.level) end
  Roster.befriend(self.cart,self.player,record,level-place.mon.level>=30 and "outclassed" or "faint")
  place.mon.friendship=record.friendship
end

-- What one member gets for it. A level 100 Pokémon learns nothing any more.
local function gain(battle,index,foe,share,after,count,silent)
  local record=battle.player.party[index]
  if not Roster.eligible(record) or record.level>=100 then return after() end
  local before=Roster.mon(battle.cart,record)
  local amount=share
  if ItemList.base(record.item)==231 then amount=floor(amount*150/100) end -- Lucky Egg
  if battle.trainer then amount=floor(amount*150/100) end
  local own=Rules.isPlayerOT(battle.player,record)
  -- One from abroad is worth even more than another Trainer's.
  if not own then amount=floor(amount*(Language.foreign(record) and 170 or 150)/100) end
  amount=DSHooks.experience(battle,record,foe,count,amount)
  if amount<=0 then return after() end
  local from,finish=record.level,after
  after=function()
    DSHooks.gained(battle,record,amount,from)
    return finish()
  end
  record.experience=min(before.growth.u32(400),record.experience+amount)
  Roster.train(battle.cart,record,Forms.index(foe.species,foe.form))
  Roster.sync(battle.player)
  local text=battle:_text(own and 1 or 2,{before.name,tostring(amount)},before.name.." gained "..amount.." EXP.")
  local mon=onField(battle,record)
  local previous=mon and held(mon)
  local function rise() climb(battle,index,after) end
  if silent then
    if not mon then return rise() end
    mon.experience=min(record.experience,before.growth.u32(4*(record.level+1)))
    if gauge(battle,index,previous) then return whenStill(battle,rise) end
    return rise()
  end
  battle:_display(text,rise)
  if mon then
    mon.experience=min(record.experience,before.growth.u32(4*(record.level+1)))
    gauge(battle,index,previous)
  end
end

-- BtlCmd_CalcExpGain. Those who fought share one half with those who hold an
-- Exp. Share, when anybody does. Who does both gets both.
function Rewards:_spoils(foe,participants)
  local party=self.player.party
  local fought,sharing,sent,holders=0,0,{},{}
  for i,record in ipairs(party) do
    if Roster.eligible(record) then
      if participants[i] then fought,sent[i]=fought+1,true end
      if ItemList.base(record.item)==216 then sharing,holders[i]=sharing+1,true end
    end
  end
  local whole=floor(foe.yield*foe.level/7)
  local each,share=whole,0
  if sharing>0 then
    share=max(1,floor(floor(whole/2)/sharing))
    each=floor(whole/2)
  end
  each=max(1,floor(each/max(1,fought)))
  local lines={}
  local function give(i,amount,count,silent)
    lines[#lines+1]={run=function(_,done)
      gain(self,i,foe,amount,function()
        self:_syncActive()
        self:_save()
        done()
      end,count,silent)
    end}
  end
  DSHooks.award(self,foe,party,sent,holders,function()
    for i,record in ipairs(party) do
      local amount=(participants[i] and each or 0)+(ItemList.base(record.item)==216 and share or 0)
      if amount>0 and Roster.eligible(record) then give(i,amount,fought) end
    end
  end,function(i,split,silent)
    if Roster.eligible(party[i]) then give(i,max(1,floor((sharing>0 and floor(whole/2) or whole)/split)),split,silent) end
  end)
  return lines
end

function Rewards:_catchSpoils()
  if not DSHooks.catchExperience(self) then return {} end
  local _,slot=self:position(self.foe)
  return self:_spoils(self.foe,self.double and self.foeParticipants[slot] or self.participants)
end

function Rewards:_gotcha(text,spoils)
  local line={text=text,fanfare=1187}
  if #spoils==0 then return self:_finish("caught",self:_rewardLine(line)) end
  table.insert(spoils,1,line)
  self:_messages(spoils,function() self:_finish("caught",self.message,true) end)
end

-- BattleSystem_CheckEvolution comes after the battle: the scenes play when its
-- last message is gone, in the order of the party.
function Rewards:_evolveLater()
  if self.evolves then return end
  self.evolves=true
  local done=self.onEnd
  self.onEnd=function(result,captured)
    local function finish() if done then done(result,captured) end end
    if result=="lost" then return finish() end
    Evolution.afterBattle(self.game,self.cart,self.player,self.leveled,finish)
  end
end

-- The music of a battle that is won. It starts with the EXP for a wild one.
function Rewards:_cheer(track)
  if self.cheered then return end
  self.cheered=true
  if self.audio and self.audio.play then self.audio:play(track,true) end
end

-- What the player's last one falling brings (subscript 5). Falling together
-- with the last opponent is no different. The money is taken once the player
-- wakes up (Game4:whiteOut), so that is only told here.
function Rewards:_beaten()
  local trainer,p=self.trainer,self.player
  local name=p.name or "Trainer"
  local lines={self:_text(36,name,name.." is out of usable Pokémon!")}
  local said={}
  for i,who in ipairs({trainer or nil,trainer and trainer.partnerTrainer}) do
    local text=Trainer.text(self.cart,who.id,20)
    if text then said[#said+1]={text=text,who=i} end
  end
  -- What still stands is called back, two at the same time, before a trainer
  -- steps in.
  self.called={}
  local standing={}
  for _,place in ipairs(said[1] and self:living(2) or {}) do standing[#standing+1]=place.mon end
  if standing[1] then
    lines[#lines+1]={run=function(_,done)
      whenStill(self,function()
        for _,mon in ipairs(standing) do self.called[mon]=true end
        done()
      end)
      Opening.recall(self,standing)
    end}
  end
  for _,line in ipairs(self:_visits(said)) do lines[#lines+1]=line end
  self.actions={}
  -- A battle that a story lets the player lose ends without a word.
  if self.losable then
    local last=table.remove(lines)
    if said[1] then lines[#lines+1],last=last,nil end
    return self:_messages(lines,function() self:_finish("lost",last or self.message,last==nil) end)
  end
  local fine=Rules.fine(p)
  if fine>0 then
    lines[#lines+1]=self:_text(trainer and 35 or 34,{name,tostring(fine)},name.." lost $"..fine..".")
  end
  lines[#lines+1]=self:_text(38,nil,"... ... ... ...")
  self:_messages(lines,function()
    -- All but the message turns white first, and the message itself last.
    self.white=self.time
    whenStill(self,function()
      self:_display(self:_text(37,name,name.." blacked out!"),function()
        self.whiteAll=self.time
        if self.audio and self.audio.fadeMusic then self.audio:fadeMusic(0,16) end
        whenStill(self,function() self:_finish("lost",self.message,true) end,17/30)
      end)
    end,17/30)
  end)
end

local function prize(battle,lines)
  local trainer,p=battle.trainer,battle.player
  -- Amulet Coin or Luck Incense was out at some time.
  local won=trainer.prize*(battle.lucky and 2 or 1)
  local saving=p.saveMoney and min(floor(won/4),999999-(p.savings or 0)) or 0
  if saving>0 then p.savings=(p.savings or 0)+saving end
  p.money=min(999999,(p.money or 0)+won-saving)
  -- They come back to say something, one after the other.
  local said={}
  local function says(who,id,kind)
    local text=Trainer.text(battle.cart,id,kind)
    if text then said[#said+1]={text=text,who=who} end
  end
  local partner=trainer.partnerTrainer
  if partner then
    for _,page in ipairs(battle:_pages(953,{trainer.title,trainer.name,partner.title,partner.name},
      "Defeated "..trainer.name.." and "..partner.name..".")) do lines[#lines+1]=page end
    says(1,trainer.id,1)
    says(2,partner.id,1)
  else
    lines[#lines+1]=battle:_text(839,{trainer.title,trainer.name},"Defeated "..trainer.name..".")
    if trainer.double then
      says(1,trainer.id,4)
      says(1,trainer.id,8)
    end
    if #said==0 then says(1,trainer.id,1) end
  end
  for _,line in ipairs(battle:_visits(said)) do lines[#lines+1]=line end
  lines[#lines+1]=battle:_text(saving>0 and 1275 or 33,{p.name or "Trainer",tostring(won)})
end

function Rewards:_victory(lines)
  local trainer,p=self.trainer,self.player
  self:_cheer(not trainer and 1129 or trainer.victoryMusic or 1128)
  if trainer then prize(self,lines) end
  pickup(self.cart,p,self.random)
  if (self.payDay or 0)>0 then
    local bonus,name=min(65535,self.payDay*(self.lucky and 2 or 1)),p.name or "Trainer"
    p.money=min(999999,(p.money or 0)+bonus)
    lines[#lines+1]=self:_text(341,{name,tostring(bonus)},name.." picked up $"..bonus.."!")
  end
  local last=table.remove(lines)
  if not last then return self:_finish("won",self.message,true) end
  self:_messages(lines,function()
    last=self:_rewardLine(last)
    if type(last)=="table" then
      self:_learn(last,function() self:_finish("won",self.message,true) end)
    else self:_finish("won",last) end
  end)
end

return Rewards
