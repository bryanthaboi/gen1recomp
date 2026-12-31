-- A turn: everyone's choices put in order, then one action after the other.
-- An action has user and move, or a kind from `kinds` below. The last one is
-- the end of the turn (see Upkeep.lua and Residual.lua).
-- These functions belong to every battle (see Encounter.lua).
local AI = require("src.core.game4.battle.AI")
local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Animation = require("src.core.game4.battle.Animation")
local Carry = require("src.core.game4.battle.Carry")
local Effects = require("src.core.game4.battle.Effects")
local Field = require("src.core.game4.battle.Field")
local Forms = require("src.core.game4.Forms")
local HeldItems = require("src.core.game4.battle.HeldItems")
local Holding = require("src.core.game4.battle.Holding")
local Inventory = require("src.core.game4.Inventory")
local Lifecycle = require("src.core.game4.Lifecycle")
local MoveList = require("src.core.game4.MoveList")
local Order = require("src.core.game4.battle.Order")
local Pages = require("src.core.game4.battle.Pages")
local Report = require("src.core.game4.battle.Report")
local Rules = require("src.core.game4.battle.Rules")
local Types = require("src.core.game4.battle.Types")
local Words = require("src.core.game4.battle.Words")
local DSHooks = require("src.mods.DSHooks")
local ModBattle = require("src.mods.gen4.Battle")
local Turn = {}
local floor = math.floor

-- ------- who goes first

-- Order.lua has the rules for it.
function Turn:_speed(mon) return Order.speed(self,mon) end
function Turn:_order(mon) return Order.key(self,mon) end

-- Whether a goes before b.
function Turn:_faster(a,b)
  local one,other=self:_order(a),self:_order(b)
  if one==other then return self.random(2)==1 end
  return one>other
end

-- Everyone who can fight, the fastest first (SortMonsBySpeed). The
-- cartridge's order of places is player, opponent, player, opponent.
function Turn:_bySpeed()
  local list={}
  for slot=1,2 do
    for _,side in ipairs(self.order) do
      local mon=self:monAt(side,slot)
      if mon and mon.hp>0 then list[#list+1]=mon end
    end
  end
  for i=1,#list-1 do
    for j=i+1,#list do
      if self:_faster(list[j],list[i]) then list[i],list[j]=list[j],list[i] end
    end
  end
  return list
end

local function sooner(a,b)
  if a.priority~=b.priority then return a.priority>b.priority end
  if a.speed~=b.speed then return a.speed>b.speed end
  return a.tie>b.tie
end

-- Trick Room changes the order of those still to move this turn.
function Turn:_reorder()
  if not self.double then return end
  local places,moves={},{}
  for i,action in ipairs(self.actions) do
    if action.move and action.tie then
      action.speed=self:_order(action.user)
      places[#places+1],moves[#moves+1]=i,action
    end
  end
  DSHooks.sort(self,moves,sooner,function(action) return self:isAlly(action.user) end)
  for i,place in ipairs(places) do self.actions[place]=moves[i] end
end

-- ------- choosing

-- What one of the Pokémon does that the player has no say in. A trainer may
-- call it back or use an item instead, but not in the middle of a move. taken
-- has the reserves that were picked for others this turn.
local told={call="switch",trainerItem="item",roamerFlee="run"}
function Turn:_decide(mon,taken)
  if mon.volatile.rolling or self:position(mon)~=2 then return self:_choice(mon,taken) end
  local choices,native={},nil
  for i,move in ipairs(mon.moves) do
    if mon.pp[move.key]>0 and not Rules.moveBlocked(mon,move) then choices[i]=move end
  end
  local action=DSHooks.enemyAction(self,mon,choices,function()
    native=self:_choice(mon,taken)
    local index
    for i,move in pairs(choices) do if move==native.move then index=i end end
    return {kind=told[native.kind] or "move",slot=index}
  end)
  if action.changed then
    if native.at then AI.keep(self,mon,native.item,native.at) end
    return {user=mon,move=choices[action.slot]}
  end
  return native
end

function Turn:_choice(mon,taken)
  local side,slot=self:position(mon)
  if self:trainerAt(side,slot) and not mon.volatile.rolling then
    local function natural()
      local own=ModBattle.class(self,mon,{
        switch=function()
          local entry=AI.reserves(self,AI.place(self,mon),taken)[1]
          return entry and {kind="switch",index=entry.index}
        end,
        item=function(id)
          local item,at=AI.spend(self,mon,id)
          return item and {kind="item",item=item,at=at}
        end})
      if own then return own end
      local index=AI.switch(self,mon,taken)
      if index then return {kind="switch",index=index} end
      local item,at=AI.item(self,mon)
      if item then return {kind="item",item=item,at=at} end
    end
    local act,unused
    if side==2 then act,unused=DSHooks.switchOrItem(self,natural) else act=natural() end
    if unused and unused.at then AI.keep(self,mon,unused.item,unused.at) end
    if act and act.kind=="switch" then
      for _,entry in ipairs(AI.reserves(self,AI.place(self,mon),taken)) do
        if entry.index==act.index then return {kind="call",user=mon,to=act.index} end
      end
    elseif act and act.kind=="item" and (act.at or AI.spend(self,mon,act.item)) then
      return {kind="trainerItem",user=mon,item=act.item,at=act.at}
    end
  end
  local move,target,flees=Rules.enemy(self,mon)
  if flees then return {kind="roamerFlee",user=mon} end
  return {user=mon,move=move,target=target}
end

-- The opponent's choice in a single battle. The caller adds the player's.
function Turn:_enemyTurn()
  self.turns=self.turns+1
  local action=self:_decide(self.foe)
  self.actions={action,{kind="residual"}}
  return action
end

function Turn:_moveAction(user,move,target,slot)
  return {user=user,move=move,moveSlot=slot,target=target,priority=move.priority or 0,
    speed=self:_order(user),tie=self.random(10000)}
end

-- Switches and items come before all moves, in the order of the places. Of
-- two that do the same the faster one goes first (CalcExecutionOrder).
local alike={switch=1,call=1,item=2,trainerItem=2}
function Turn:_early(list)
  local at={}
  for _,action in ipairs(list) do
    action.actor=action.user or self:monAt(1,action.slot)
    at[action]=self:_seat(action.actor)
  end
  table.sort(list,function(a,b) return at[a]<at[b] end)
  for i=1,#list-1 do
    for j=i+1,#list do
      if alike[list[i].kind]==alike[list[j].kind] and self:_faster(list[j].actor,list[i].actor) then
        list[i],list[j]=list[j],list[i]
      end
    end
  end
  return list
end

function Turn:_resolveDoubleTurn()
  self.turns=self.turns+1
  local early,moves={},{}
  for _,cmd in ipairs(self.pendingCommands) do
    if cmd.kind=="switch" or cmd.kind=="item" then early[#early+1]=cmd
    elseif cmd.kind=="move" then
      moves[#moves+1]=self:_moveAction(cmd.user,cmd.move,cmd.target,cmd.moveSlot)
      moves[#moves].meant=true
    end
  end
  self.pendingCommands={}
  self.pendingSwitchSlot=nil
  for side=2,1,-1 do
    local taken={}
    for _,place in ipairs(self:living(side)) do
      if self:controls(side,place.slot)~="player" then
        local action=self:_decide(place.mon,taken)
        if action.kind=="call" then taken[action.to]=true end
        if action.kind then early[#early+1]=action
        else
          moves[#moves+1]=self:_moveAction(place.mon,action.move,action.target)
          moves[#moves].meant=true
        end
      end
    end
  end
  self:_begin(early,moves)
end

function Turn:_begin(early,moves)
  local users={}
  for i,action in ipairs(moves) do users[i]=action.user end
  Order.hurry(self,users)
  DSHooks.sort(self,moves,sooner,function(action) return self:isAlly(action.user) end)
  local actions=self:_early(early)
  for _,action in ipairs(moves) do actions[#actions+1]=action end
  actions[#actions+1]={kind="residual"}
  self.actions=actions
  Lifecycle.turnStarted(self)
  self:_advance()
end

-- The next place after slot the player gives a command to.
function Turn:_commander(slot)
  for _,place in ipairs(self:living(1)) do
    if place.slot>slot and self:controls(1,place.slot)=="player" then return place.slot end
  end
end

function Turn:_queueDouble(cmd)
  self.pendingCommands[#self.pendingCommands+1]=cmd
  local slot=self:_commander(self.commandSlot)
  if slot then return self:_choose(slot) end
  self:_resolveDoubleTurn()
end

-- Holding a Smoke Ball or Run Away always gets away, and says so. Returns
-- the message too.
function Turn:_escape()
  local mon=self.ally
  if Holding.has(mon,63) then
    return true,self:_line({id=782,of=mon,names={mon.name,Holding.name(self.cart,mon.holds.id)}})
  elseif Abilities.of(mon)==Abilities.RUN_AWAY then return true,self:_line(Words.ability(self.cart,783,mon)) end
  -- BattleTryRun: the bare numbers count, and every attempt makes the next one
  -- easier. The chance is a byte.
  local speed,other,tries=mon.speed,self.foe.speed,self.escapes
  self.escapes=tries+1
  return DSHooks.run(self,speed,other,self.escapes,function()
    return speed>=other or self.random(256)<=(floor(speed*128/other)+30*tries)%256
  end)
end

-- The player's choice. Without a move it is Run.
function Turn:_act(move,target)
  if not move then
    if self.trainer then
      return self:_display(self:_text(793,nil,"Cannot run from this battle."),function() self:_choose(self.double and self.commandSlot or nil) end)
    end
    -- Being held back costs no turn.
    local held,by=Rules.trappedBy(self.ally,self.double and self.foes or self.foe,true)
    if held then
      return self:_display(by and self:_line(Words.ability(self.cart,39,by),by.name.." prevents escape!")
        or self:_text(794,nil,"Can't escape!"),function() self:_choose(self.double and self.commandSlot or nil) end)
    end
    local away,how=self:_escape()
    if away then return self:_finish("fled",how or self:_text(781,nil,"You slipped away safely.")) end
    self:_enemyTurn()
    Lifecycle.turnStarted(self,"run")
    return self:_display(self:_text(794,nil,"The way out was blocked!"))
  end
  if self.double then
    local moveSlot
    for i,m in ipairs(self.ally.moves) do
      if m==move or m.id==move.id then moveSlot=i; break end
    end
    return self:_queueDouble({kind="move",slot=self.commandSlot,user=self.ally,
      move=move,moveSlot=moveSlot,target=target})
  end
  -- Whoever switches or uses an item comes before a move, a roaming Pokémon
  -- that flees after it.
  local other=self:_enemyTurn()
  local first=other.kind=="roamerFlee"
  if not other.kind then
    Order.hurry(self,{self.ally,self.foe})
    first=DSHooks.first(self,self.ally,move,self.foe,other.move,function()
      return move.priority>other.move.priority or move.priority==other.move.priority and self:_faster(self.ally,self.foe)
    end)
  end
  table.insert(self.actions,first and 1 or 2,{user=self.ally,move=move})
  Lifecycle.turnStarted(self)
  self:_advance()
end

-- ------- targets

-- Whether a move needs someone else to be there.
local function aims(user,move)
  local t=move.target or 0
  if move.effect==109 and not Types.is(user,7) then return false end
  if move.effect==26 then -- Bide, once it strikes
    local rolling=user.volatile.rolling
    return rolling~=nil and rolling.kind=="bide" and rolling.left<=1 and rolling.stored>0
  end
  return t==0 or t==2 or t==4 or t==8 or t==1024
end

-- The one Pokémon a move is aimed at. meant is whether somebody chose it. Then
-- it may be the one beside the user. Metronome and a curse without a ghost
-- behind it are for the user, whatever their record says. called is whether
-- another move brought it up: then nobody was chosen (BattleSystem_GetMoveTarget).
function Turn:_resolveTarget(user,move,preferred,meant,called)
  local t=move.target or 0
  local culprit=Carry.culprit(user,move,self) -- Counter and the like
  if culprit and self:position(culprit) then
    for _,place in ipairs(move.effect~=26 and self:opponents(user) or {}) do -- Follow Me
      if place.mon.volatile.followed then return place.mon end
    end
    return culprit
  end
  if t==16 and aims(user,move) then t=1 end
  if t==16 or t==32 or t==64 or t==128 or move.effect==83 or (move.effect==109 and not Types.is(user,7)) then
    return user
  end
  if t==256 then return self:_partner(user) or user end
  if t==512 then
    if called then preferred=self.random(2)==1 and self:_partner(user) or nil end
    return preferred and preferred.hp>0 and self:position(preferred) and preferred or user
  end
  local opponents=self:opponents(user)
  if t==0 or t==2 or t==1024 and not called then
    for _,place in ipairs(opponents) do -- Follow Me
      if place.mon.volatile.followed then return place.mon end
    end
  end
  if preferred and preferred.hp>0 and preferred~=user and t~=2 then
    local side=self:position(preferred)
    if side and (t==8 or meant or side~=self:position(user)) then return preferred end
  end
  if #opponents==0 then return nil end
  if t==1 or self.double then return opponents[self.random(#opponents)].mon end
  return opponents[1].mon
end

-- Nothing when there is nobody left to aim at.
function Turn:_target(user,move,preferred,meant,called)
  if self.double then return self:_resolveTarget(user,move,preferred,meant,called) end
  local target=user==self.ally and self.foe or self.ally
  if target.hp<=0 then return aims(user,move) and nil or target end
  return target
end

-- The fastest is hit first.
function Turn:_spreadTargets(user,move)
  local all,own,list=move.target==8,self:isAlly(user),{}
  for _,mon in ipairs(self:_bySpeed()) do
    if mon~=user and (all or self:isAlly(mon)~=own) then list[#list+1]=mon end
  end
  return list
end

local function spreads(move) return move.target==4 or move.target==8 end

-- A move with several targets becomes one action for each. PP, Damp and
-- Magnitude count once. Returns true when nothing is left to do.
function Turn:_spread(action)
  local user,move=action.user,action.move
  local rolling=user.volatile.rolling and user.volatile.rolling.move==move
  if move.key and not rolling and not action.alreadySpent and (user.pp[move.key] or 0)<=0 then
    self:_display(self:_text(823,user.name,move.name.." is out of PP."))
    return true
  end
  local targets=self:_spreadTargets(user,move)
  if #targets==0 then
    self:_display(self:_text(1234,nil,"But there was no target..."))
    return true
  end
  action.target,action.resolvedSpread=targets[1],true
  local effect=Effects.of(move)
  local selfKO=effect and effect.selfKO
  if selfKO then
    for _,mon in ipairs(self:mons()) do
      if Abilities.of(mon)==Abilities.DAMP then action.dampMon=mon return end
    end
  end
  if move.effect==126 then action.magnitudePower,action.magnitudeSize=Rules.magnitude(self.random) end
  -- The user of Explosion faints with the last hit.
  for i=#targets,2,-1 do
    table.insert(self.actions,1,{
      user=user,move=move,target=targets[i],
      resolvedSpread=true,spreadFollowup=true,
      alreadySpent=true,skipStatus=true,skipDisobey=true,more=i<#targets,
      magnitudePower=action.magnitudePower,magnitudeSize=action.magnitudeSize,
      deferSelfKO=selfKO and i<#targets or nil,
      selfKO=selfKO and i==#targets or nil,
    })
  end
  action.more=#targets>1
  action.deferSelfKO=selfKO and #targets>1 or nil
  action.selfKO=selfKO and #targets==1 or nil
end

-- ------- using a move

local carried={"switching","alreadySpent","skipStatus","dampMon","deferSelfKO","magnitudePower","spreadFollowup","more"}

-- What a target that has fainted does to the one who did it: Destiny Bond
-- takes it along, and Grudge empties the move. Returns the messages.
function Turn:_avenge(user,target,move)
  local lines,volatile={},target.volatile
  if target==user or target.hp>0 or self:isAlly(user)==self:isAlly(target) then return lines end
  if volatile.bond and user.hp>0 then
    user.hp=0
    self.falls[#self.falls+1]=user
    lines[1]=self:_line(Words.pair(391,target,user),target.name.." took "..user.name.." down with it!")
  end
  if volatile.grudge and move.key and (user.pp[move.key] or 0)>0 then
    user.pp[move.key]=0
    lines[#lines+1]=self:_line({id=568,names={user.name,move.name},of=user},move.name.." lost all its PP!")
  end
  volatile.bond,volatile.grudge=nil,nil
  return lines
end

-- Still asleep, storing energy, or out of focus: the move itself isn't seen.
local still={[299]=true,[332]=true,[600]=true}

-- "X used Y!", three for each move. An added one has the line of its base.
local function announced(battle,user,move)
  local id=move.id or 165
  local text=Rules.message(battle.cart,3,3*MoveList.base(id)+battle:side(user),user.name,true)
  if not text or not MoveList.added(id) then return text end
  return (text:gsub("[^\n]+$",function() return move.name.."!" end))
end

-- Each move has three cartridge strings for the player, a wild opponent and a
-- trainer's Pokémon. Returns that and any line about what it did.
function Turn:_attack(user,target,move,action)
  action=action or {}
  local opts={cart=self.cart,battle=self,weather=Field.weather(self),trainer=self.trainer~=false,partner=self:_partner(user)}
  for _,key in ipairs(carried) do opts[key]=action[key] end
  opts.called=action.fromMetronome
  if self.game and self.game.mods and not action.spreadFollowup and not action.again then
    opts.onUse=function() Lifecycle.moveUsed(self,user,target,move,action.fromMetronome) end
  end
  local alive=target.hp>0
  -- What the screen needs to tell it in order (see Pages.lua).
  local told=self.animated and Pages.open(self,user,target,move,action) or nil
  local fallback,id,subject,value=Rules.attack(user,target,move,self.random,opts)
  if told then Pages.struck(self,told,opts.dealt,opts.shown) end
  if opts.drawn then target,alive=opts.drawn,true end
  local stood=user.hp
  local revenge=alive and self:_avenge(user,target,move) or {}
  self.falls[#self.falls+1]=target
  AI.acted(user)
  if target~=user and alive and target.hp==0 then Lifecycle.fainted(self,target) end
  if user.hp==0 then Lifecycle.fainted(self,user) end
  self.forced,self.teleported,self.metronomeId=nil,nil,nil
  self.look,self.hits,self.again,self.told=nil,nil,nil,nil
  if opts.payDay and self:isAlly(user) then self.payDay=(self.payDay or 0)+opts.payDay end
  if id=="force" then
    self.forced=self:_reserve(target)
    id=not self.forced and 796 or nil
  elseif id=="teleport" then self.teleported,id=user,nil
  elseif id=="metronome" then self.metronomeId,id=value,nil end
  self.outcome=id
  if type(id)=="table" then
    self.outcome=id.id
    self.metronomeId,self.again=id.calls,id.again
    -- What the pictures can't tell by themselves.
    self.hits=id.dealt and #id.dealt>1 and id.dealt or nil
    if id.about or id.variant then self.look={about=id.about,variant=id.variant} end
  end
  self.metronomeId=opts.calls or self.metronomeId
  if action.magnitudePower then
    self.look=self.look or {}
    self.look.power=action.magnitudePower
  end
  if not self.cart.archive then return not action.spreadFollowup and fallback or nil end
  self.refusal=id==false and subject or nil
  if id==false then return Report.refusal(self,user,fallback,subject,value or move.name) end
  local text=announced(self,user,move)
  if not text then return fallback end
  local said=opts.said and opts.said[1]
  said=said and id and said[2]==id and said or {nil,id,subject,value}
  local texts,lines,shown={},{},opts.shown
  for i,line in ipairs(type(id)=="table" and id.lines or {said}) do
    local turned=shown and i>(shown.from or 0)
    Report.lines(self,{line},{user=turned and shown.user or user,target=turned and shown.target or target,move=move},
      texts,lines)
  end
  if action.magnitudeSize and not action.spreadFollowup then
    table.insert(texts,1,self:_text(448,tostring(action.magnitudeSize),"Magnitude "..action.magnitudeSize.."!"))
    table.insert(lines,1,{nil,448})
  end
  for i,line in ipairs(revenge) do
    texts[#texts+1]=line
    lines[#lines+1]={nil,i==1 and user.hp<stood and 391 or 568,last=true}
  end
  local detail,counts=Report.pages(self,texts)
  if told and not still[self.outcome] then
    told.bare=action.spreadFollowup or type(id)=="table" and id.instead
    self.told=Pages.write(self,told,lines,counts)
  end
  -- Focus Punch that lost its focus is not announced, nor the first turn of
  -- Fly.
  if action.spreadFollowup or type(id)=="table" and id.instead then return detail end
  return text,detail
end

function Turn:_checkBerries() return HeldItems.check(self) end
-- Shows what Berries did and goes on. Nothing if no one ate one.
function Turn:_afterBerries()
  local berries=self:_checkBerries()
  if #berries==0 then return nil end
  return function() self:_messages(berries,function() self:_advance() end) end
end

-- Sleep, confusion and the like are looked at before the move. Returns true
-- when there is something to say first. The action goes on after it, unless
-- its user loses the turn.
function Turn:_held(action,old)
  local user,lines=action.user,{}
  local words,id,name,rest=Rules.statusCheck(user,self.random,action.move,lines,self)
  action.skipStatus=true
  if not words and #lines==0 then return false end
  local hurt=user.hp
  if hurt==0 then Lifecycle.fainted(self,user) end
  self:_save()
  -- The HP bar only moves with the last line.
  user.hp=old
  local i=0
  local function go()
    i=i+1
    local line=lines[i]
    if line then
      self:_display(Report.line(self,line[2],{subject=user}) or line[1],go)
      Animation.action(self,user,nil,nil,type(line[2])=="table" and line[2].id or line[2],old,nil)
      return
    end
    user.hp=hurt
    if not words then return self:_useMove(action) end
    AI.idle(user,self:_target(user,action.move,action.target,action.meant))
    AI.acted(user)
    local after=self:_afterBerries()
    -- Hung on with a Focus Sash or Focus Band.
    self:_display(Report.refusal(self,user,words,id,name or action.move.name),rest and function()
      self:_display(self:_line(rest[2],rest[1]),after)
      Animation.action(self,user,nil,nil,rest[2].id,hurt,nil)
    end or after)
    Animation.action(self,user,nil,nil,type(id)=="number" and id or nil,old,nil)
    self.turnEnd=self.animated and true or nil
  end
  go()
  return true
end

-- A Pokémon from someone else may not listen (battle_controller_player.c:
-- TryDisobedience). It is checked after its status and before PP. The
-- player's own go through without using up random numbers.
function Turn:_disobeys(action,old)
  local user=action.user
  local refusal=Rules.disobey(self.player,user,action.move,self.random)
  if not refusal then return false end
  if user.hp==0 then Lifecycle.fainted(self,user) end
  self:_save()
  if refusal.kind=="other" then
    table.insert(self.actions,1,{user=user,move=refusal.move,target=self:_resolveTarget(user,refusal.move),
      skipStatus=true,skipDisobey=true})
    self:_display(self:_text(refusal.message,user.name,user.name.." ignored orders!"))
    return true
  end
  local after=self:_afterBerries()
  if refusal.kind=="hurt" then
    local hurt=self:_text(refusal.detail,nil,"It hurt itself in its confusion!")
    self:_display(self:_text(refusal.message,user.name,user.name.." won't obey!"),
      function() self:_display(hurt,after) end)
    Animation.action(self,user,nil,nil,false,old,nil)
  else
    self:_display(self:_text(refusal.message,user.name,user.name.." disobeyed!"),after)
  end
  self.turnEnd=self.animated and true or nil
  return true
end

-- What the user really does, when something changed since the choice.
local function revise(battle,action)
  if action.spreadFollowup or action.again then return end
  local user=action.user
  -- The second turn goes to the place the first one was aimed at.
  local rolling=user.volatile.rolling
  if rolling and rolling.move==action.move and rolling.place then
    action.target=battle:monAt(rolling.place[1],rolling.place[2])
  end
  -- A move learned in the middle of the turn takes the old one's place
  -- (battle_controller_player.c:1699).
  local current=action.moveSlot and user.moves and user.moves[action.moveSlot]
  if current and current.id~=action.move.id then action.move,action.target=current,nil end
  local encore=user.volatile.encore
  if encore and not action.fromMetronome and (user.pp[encore] or 0)>0 then
    -- It picks its target by itself, even if the player chose the same move.
    for _,mv in ipairs(user.moves or {}) do
      if mv.key==encore then action.move,action.target=mv,nil; break end
    end
  end
  if not action.move.key and not action.fromMetronome then action.target=nil end -- Struggle
end

-- There is nobody to use it on. The move is spent all the same.
function Turn:_missing(action)
  local user,move=action.user,action.move
  local none=self:_text(1234,nil,"But there was no target...")
  local rolling=user.volatile.rolling and user.volatile.rolling.move==move
  if move.key and not action.alreadySpent and not rolling then
    if (user.pp[move.key] or 0)<=0 then
      return self:_display(self:_text(823,user.name,move.name.." is out of PP."))
    end
    user.pp[move.key],user.volatile.lastMove=math.max(0,user.pp[move.key]-Abilities.cost(self,user,user,move)),move.key
    self:_save()
  end
  local bide=rolling and move.effect==26
  Carry.stop(user)
  AI.idle(user)
  AI.acted(user)
  if bide then return self:_show(self:_text(335+self:side(user),user.name,user.name.." unleashed energy!"),none) end
  self:_show(announced(self,user,move)
    or user.name.." used "..move.name.."!",none)
end

function Turn:_useMove(action)
  local user,old=action.user,action.user.hp
  revise(self,action)
  -- These two last until their user's next turn, whatever comes of that.
  if not action.skipStatus then user.volatile.bond,user.volatile.grudge=nil,nil end
  if not action.skipStatus and self:_held(action,old) then return end
  if not action.skipDisobey and self:isAlly(user) and not self.tutorialMode
      and not Rules.isPlayerOT(self.player,user) and not user.volatile.rolling
      and user.level>Rules.obedienceLevel(self.player) then
    if self:_disobeys(action,old) then return end
    action.skipDisobey=true
  end
  if self.double and not action.resolvedSpread and spreads(action.move) then
    if self:_spread(action) then return end
  end
  local move,target=action.move,action.target
  if self.double and action.resolvedSpread then
    if not target or target.hp<=0 or not self:position(target) then
      if action.selfKO and user.hp>0 then
        user.hp=0
        Lifecycle.fainted(self,user)
        self:_save()
      end
      if not action.more then Rules.close(self,user,target,move) end
      return self:_advance()
    end
  else
    target=self:_target(user,move,target,action.meant)
    if not target then return self:_missing(action) end
  end
  local oldTarget=target.hp
  target.volatile.pending=nil
  for _,later in ipairs(self.actions) do
    if later.user==target and later.move then target.volatile.pending=later.move end
  end
  local message,detail=self:_attack(user,target,move,action)
  if self.metronomeId then
    local called=Rules.move(self.cart,self.metronomeId,{})
    self.metronomeId=nil
    table.insert(self.actions,1,{user=user,move=called,target=not spreads(called) and self:_target(user,called,nil,false,true) or nil,
      alreadySpent=true,skipStatus=true,skipDisobey=true,fromMetronome=true})
  end
  if self.again then
    self.again=nil
    table.insert(self.actions,1,{user=user,move=move,target=target,alreadySpent=true,skipStatus=true,skipDisobey=true,
      again=true,resolvedSpread=action.resolvedSpread,fromMetronome=action.fromMetronome})
  end
  self:_save()
  local told,berries,eaters=self.told,{},nil
  -- Who makes way does so before anyone eats a Berry, or falls.
  local leaves=user.volatile.pivoting and user.hp>0
  user.volatile.pivoting=nil
  if not leaves then berries,eaters=Pages.check(self) end
  self.told=nil
  if not message and not told then
    if #berries>0 then return self:_messages(berries,function() self:_advance() end) end
    return self:_advance()
  end
  local after=function() self:_advance() end
  if message and self.teleported then
    self.teleported,berries=nil,{}
    after=function()
      self:_finish("fled",self:_text(469+self:side(user),user.name,user.name.." fled from battle!"),nil,user)
    end
  elseif message and self.forced then
    local index=self.forced
    self.forced,berries=nil,{}
    after=function() self:_force(target,index) end
  elseif leaves then after=function() self:_pivot(user,move,target) end end
  local function finish()
    if told then Pages.close(self,told,after,leaves) else after() end
  end
  self:_show(message,detail,#berries>0 and function() Pages.items(self,berries,eaters,finish) end or finish,told)
  if not told then
    -- One that can't move says so first, and is then seen asleep or in love.
    local refused=self.refusal
    Animation.action(self,user,not refused and target or nil,not refused and not still[self.outcome] and move or nil,
      refused or self.outcome,old,oldTarget)
  end
  self.turnEnd=self.animated and true or nil
end

-- told: what comes between the messages, for an attack that is watched.
function Turn:_show(message,detail,after,told)
  if told then return Pages.tell(self,told,message,detail,after) end
  self:_display(message,detail and function() self:_display(detail,after) end or after)
end

-- ------- one action after the other

local kinds={}
kinds.switch=function(self,action) return self:_switchAction(action) end

kinds.residual=function(self,action) return self:_residual(action) end

-- Everything but a Ball has worked by now.
function kinds.item(self,action)
  if action.used then return self:_advance() end
  return self:_blocked(action.item)
end

-- What a trainer's item does. Returns what is said about it.
local function apply(battle,foe,id,name)
  local remedy=AI.remedy(battle.cart,id)
  if id==AI.FULL_RESTORE then
    Ailments.cure(foe)
    foe.volatile.confused=nil
  end
  if remedy.heals then
    foe.hp=math.min(foe.maxHp,foe.hp+(remedy.heals==255 and foe.maxHp or remedy.heals))
  elseif remedy.cures then
    if remedy.cures=="confusion" then foe.volatile.confused=nil else Ailments.cure(foe) end
    return battle:_text(remedy.message+battle:side(foe),{foe.name,name})
  elseif remedy.raises then
    Rules.boost(foe,remedy.raises,remedy.by)
    return battle:_text(756+battle:side(foe),{foe.name,name,Rules.statName(battle.cart,remedy.raises)})
  elseif remedy.guard then
    foe.side.state.mist=5
    return battle:_text(272)
  end
end

function kinds.trainerItem(self,action)
  local foe,id=action.user,action.item
  if not foe or foe.hp<=0 then return self:_advance() end
  AI.acted(foe)
  if self.audio then self.audio:effect("heal",nil,nil,{{at=0,side=117}}) end
  local name=Inventory.name(self.cart,id) or ("Item "..id)
  local _,slot=self:position(foe)
  local trainer=self:trainerAt(2,slot)
  local used=self:_text(858,{trainer.title,trainer.name,name},trainer.name.." used one "..name.."!")
  local old=foe.hp
  local detail=apply(self,foe,id,name)
  self:_display(used,detail and function() self:_display(detail) end)
  if foe.hp~=old then Animation.action(self,foe,nil,nil,858,old,nil) end
end

function kinds.call(self,action) return self:_callBack(action) end

-- A roaming Pokémon gets away, unless something has caught it by now.
function kinds.roamerFlee(self,action)
  local foe=action.user
  if not foe or foe.hp<=0 then return self:_advance() end
  if foe.volatile.wrap or foe.volatile.trapped then
    return self:_display(self:_text(44,foe.name,foe.name.." can't escape!"))
  end
  return self:_finish("fled",self:_text(784,foe.name,"The wild "..foe.name.." fled!"),nil,foe)
end

function Turn:_advance()
  if self.anim or self.transition or (self.printer and not self.printer.done) then return end
  self.printer=nil
  if self.waitFanfare then
    if self.audio:fanfarePlaying() then return end
    self.waitFanfare=nil
  end
  self.actor=nil
  if self.phase=="result" then
    self.phase,self.timer="done",nil
    -- A Burmy that fought wears what lay around, except in the Frontier.
    for record in pairs(not self.frontier and self.fielded or {}) do Forms.cloak(record,self.terrain) end
    Lifecycle.battleEnded(self)
    if self.onEnd then self.onEnd(self.result,self.captured) end
    return
  end
  if self.resume then
    local nextStep=self.resume
    self.resume=nil
    return nextStep()
  end
  local function again() self:_advance() end
  if self:_casualties() or self:_settle(again) or self:_tighten(again) then return end
  local action=table.remove(self.actions,1)
  if not action then return self:_endTurn() end
  if kinds[action.kind] then return kinds[action.kind](self,action) end
  local user=action.user
  if not user or user.hp<=0 or not action.move then return self:_advance() end
  if not (action.skipStatus or action.hurried) then
    -- Quick Claw and Custap Berry show themselves first.
    local words,seen=Order.announce(self,user)
    if seen then
      action.hurried=true
      table.insert(self.actions,1,action)
      self:_save()
      self:_display("",words and function() self:_display(self:_line(words),again) end or again,0)
      Animation.action(self,user,nil,nil,1254,user.hp,nil)
      return
    end
  end
  return self:_useMove(action)
end

return Turn
