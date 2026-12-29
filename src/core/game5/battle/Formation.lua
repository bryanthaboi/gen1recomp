-- Active lists stay dense for the renderer. Lanes belong to the field, so
-- removing a fainted middle battler never brings the two edges closer.
local DSStatus = require("src.mods.DSStatus")
local Rules=require("src.core.game5.battle.Rules")
local Items=require("src.core.game5.battle.Items")
local Gear=require("src.core.game5.battle.Gear")
local AI=require("src.core.game5.battle.TrainerAI")
local Events=require("src.core.game5.BattleEvents")
local DSHooks=require("src.mods.DSHooks")
local dice=require("src.core.game5.battle.Random").dice
local Formation={}

local function position(list,mon)
  for i,candidate in ipairs(list) do if candidate==mon then return i end end
end

function Formation.choices(b,mon)
  local out={}
  for i,slot in ipairs(mon.moves) do
    if b:canUse(mon,slot) then out[i]=b:move(slot.id) end
  end
  return out
end

function Formation.choice(mon,item,slot)
  if item then return {kind=item.switch and "switch" or "item"} end
  return {kind="move",slot=slot and position(mon.moves,slot) or nil}
end

function Formation.wildPair(p,options,ally)
  local fit=0
  for _,mon in ipairs(p.party) do if mon.hp>0 then fit=fit+1 end end
  if fit<2 and not ally then return end
  -- The second land table supplies the species and levels. The chance of
  -- finding a pair in that grass is an estimate, separate from its rate.
  if options.paired~=nil then return options.paired end
  return options.method==2 and dice(100)<=40
end

function Formation.configure(b,options)
  b.lanes,b.canShift={},false
  b.allyTrainer=options.allyTrainer
    or (options.allyTrainerId and b.data:trainer(options.allyTrainerId))
  if b.allyTrainer then b.format=1 end
  if b.kind~="wild" then return end
  local pair=Formation.wildPair(b.p,options,b.allyTrainer)
  if pair==nil then return end
  local other=(options.second or pair) and require("src.core.game5.Identity").encounter(b,options,true)
  if other then b.foes[2],b.format=other,1 end
end

function Formation.combine(left,right)
  local team={}
  for i=1,math.max(#left,#right) do
    if left[i] then team[#team+1]=left[i] end
    if right[i] then team[#team+1]=right[i] end
  end
  return team
end

local function at(b,side,lane)
  for i,mon in ipairs(side) do if b.lanes[mon]==lane then return mon,i end end
end

local function roster(b,side,lane)
  if side==b.allies then
    if lane==2 and b.allyTrainer then return b.allyTrainer.party,b.allyTrainer end
    return b.p.party
  end
  if b.partner and lane==2 then return b.partner.party,b.partner end
  return b.opponent and b.opponent.party or b.foes,b.opponent
end

local function bench(team,active,reserved)
  for i,mon in ipairs(team) do
    if mon.hp>0 and not (active and position(active,mon)) and not (reserved and reserved[mon]) then return i end
  end
end

-- A Multi Train team fights on until both trainers are out of Pokémon.
local function standing(b)
  return bench(b.p.party) or b.facility and b.allyTrainer and bench(b.allyTrainer.party)
end

local function replacement(b,reserved,forced,stuck)
  local team=b.p.party
  local first=bench(team,b.allies,reserved)
  if not first then return end
  repeat
    b.mustPick,b.stuck=forced,stuck
    local i=b:choose("party",#team,first)
    b.mustPick,b.stuck=nil,nil
    if i then
      local mon=team[i]
      if mon.hp==0 then b:say(b:msg(18,87,b:label(mon)))
      elseif position(b.allies,mon) or reserved and reserved[mon] then b:say(b:msg(18,86,b:label(mon)))
      elseif mon.egg then b:say(b:msg(18,89))
      elseif stuck then b:say(b:msg(18,88,b:label(stuck)))
      else return mon end
    elseif not forced then return end
  until false
end

local function send(b,side,lane,mon,left,reason)
  local old,i=at(b,side,lane)
  local previous=left or old and Events.leaving(b,old)
  if old then b.stages[old],b.lanes[old]={},nil end
  side[i or #side+1],b.lanes[mon]=mon,lane
  if side==b.allies then
    b.hero,b.stages[mon],b.used[mon]=mon,{},true
    DSStatus.returned(mon)
    Events.switched(b,mon,previous,reason)
    local line=b:msg(15,11,b:label(mon))
    if b.facility and b.allyTrainer and lane==2 then
      local name,class=b:owner(b.allyTrainer)
      line=b:msg(15,14,class,name,b:label(mon))
    end
    b:say(line,{kind="enter",target=mon})
    Rules.enter(b,mon)
  else
    b:sendFoe(assert(position(b.foes,mon)),previous,reason)
  end
end

local function fill(b,opening)
  Events.faints(b)
  for _,side in ipairs({b.enemies,b.allies}) do
    local left={}
    for i=#side,1,-1 do
      if side[i].hp==0 then
        left[b.lanes[side[i]]]=Events.leaving(b,side[i])
        b.lanes[table.remove(side,i)]=nil
      end
    end
    for lane=1,b.format==1 and 2 or 3 do
      while not at(b,side,lane) do
        local team,owner=roster(b,side,lane)
        local mon
        if not opening and side==b.allies and not owner then mon=replacement(b,nil,true)
        else mon=team[bench(team,side)] end
        if not mon then break end
        send(b,side,lane,mon,left[lane])
        Events.faints(b)
        if mon.hp==0 then
          b:notify(mon,0,{kind="faint",target=mon})
          if side==b.enemies then b:reward() end
          b.lanes[mon]=nil
          table.remove(side,position(side,mon))
        end
      end
    end
    if b.format~=3 then table.sort(side,function(a,c) return b.lanes[a]<b.lanes[c] end) end
    if #side==0 then return side==b.allies and "lose" or "win" end
    if side==b.allies and not standing(b) then return "lose" end
  end
  b.hero,b.foe=b.allies[1],b.enemies[1]
  if b.format==2 and #b.allies==1 and #b.enemies==1 then
    b.lanes[b.hero],b.lanes[b.foe]=2,2
  end
end

-- Bit 11 of the move flags marks distant targets (including pulses).
local function distant(b,move)
  if move.distant==nil then
    local data=b.data.cart:member("a/0/2/1",move.id)
    move.distant=data:byte(34)%16>=8
  end
  return move.distant
end

function Formation.targets(b,source,move)
  local friends,foes=b.allies,b.enemies
  if not position(friends,source) then friends,foes=foes,friends end
  local mode,out=move.target,{}
  if mode==7 or mode==10 or mode==12 then return {source} end
  if b.format==3 then
    if mode==1 or mode==6 then return {source} end
    if mode==2 then return {} end
    return {foes[1]}
  end
  local function add(side,self)
    for _,mon in ipairs(side) do
      if mon.hp>0 and (self or mon~=source)
        and (b.format~=2 or math.abs(b.lanes[source]-b.lanes[mon])<=1 or distant(b,move)) then
        out[#out+1]=mon
      end
    end
  end
  if mode~=1 and mode~=2 and mode~=6 then add(foes) end
  if mode==0 or mode==1 or mode==2 or mode==4 or mode==6 or mode==8 then
    add(friends,mode==1 or mode==6 or mode==8)
  end
  return out
end

local function pick(b,mode,choices)
  b.picks=choices
  local i=b:choose(mode,#choices)
  b.picks=nil
  return choices[i]
end

local function order(b,source,target,slot)
  if b.choosing then return {source=source,target=target,slot=slot} end
  local move=b:move(slot and slot.id or 165)
  local speed=Rules.stat(b,source,4)
  return {source=source,target=target,slot=slot,move=move,priority=Rules.priority(b,source,move),
    lane=b.lanes[target],same=target and b.used[source]==b.used[target],
    speed=b.trickRoom and -speed or speed,tie=dice(65536)}
end

local function forced(b,source)
  local slot=Rules.forced(b,source)
  if not slot then return end
  local charge=b.stages[source].charge
  local action=order(b,source,nil,slot)
  if charge then action.lane,action.same=charge.lane,charge.same end
  action.forced=true
  return action
end

local function shift(b,source)
  if b.choosing then return {source=source,shift=true} end
  local speed=Rules.stat(b,source,4)
  return {source=source,shift=true,priority=0,speed=b.trickRoom and -speed or speed,tie=dice(65536)}
end

local function command(b,index,reserved)
  local source=b.allies[index]
  b.hero=source
  local action=forced(b,source)
  if action then return action end
  b.canShift=b.format==2 and b.lanes[source]~=2
  local choice=b:choose("commands",b.canShift and 5 or 4)
  b.canShift=false
  if not choice and index>1 then return false end
  if choice==1 then
    if b.format==3 and #b.allies>1 then
      source=pick(b,"rotate",b.allies)
      if not source then return end
      b.hero=source
    end
    local usable=false
    for _,slot in ipairs(source.moves) do if b:canUse(source,slot) then usable=true end end
    local slot
    if usable then
      local i=b:choose("moves",#source.moves)
      if not i then return end
      slot=source.moves[i]
      if not b:canUse(source,slot) then b:say(b:msg(15,82)) return end
    end
    local move=b:move(slot and slot.id or 165)
    local choices=Formation.targets(b,source,move)
    local target=choices[1]
    if move.target<=3 and #choices>1 then
      target=pick(b,"target",choices)
      if not target then return end
    end
    if b.format==3 then
      local i=position(b.allies,source)
      b.allies[1],b.allies[i]=source,b.allies[1]
      local action=order(b,source,target,slot)
      action.turned=i
      return action
    end
    return order(b,source,target,slot)
  elseif choice==3 then
    local mon=replacement(b,reserved,false,Rules.trapped(b,source) and source or nil)
    if mon then
      reserved[mon]=true
      return {source=source,switch=mon,priority=7,speed=0,tie=index}
    end
  elseif choice==2 then
    local item,mon,move=Items.pick(b,source)
    if not item then return end
    local action=b:useItem(item,mon,function(id)
      if not id then
        if b.trainer then b:say(b:msg(15,67))
        elseif b:ballCount()>0 then return {source=source,ball=true} end
      elseif Items.left(b,id)>0 then
        Items.reserve(b,id,1)
        return {source=source,used=id,target=mon or source,move=move}
      end
    end,move)
    if action then action.priority,action.speed,action.tie=6,0,index end
    return action
  elseif choice==4 then
    if b.duel then return b.duel.forfeit(b)
    elseif b.trainer then b:say(b:msg(15,76))
    elseif Rules.trapped(b,source) and Rules.held(b,source)~=63 and Rules.ability(b,source)~=50 then
      b:say(b:msg(15,73))
    else
      return {source=source,run=true,priority=8,speed=0,tie=index}
    end
  elseif choice==5 then
    return shift(b,source)
  end
end

local function collect(b)
  local queue,reserved={},{}
  b.reserved=reserved
  local rotate=b.format==3
  local own=rotate and 1 or #b.allies
  if b.allyTrainer then own=at(b,b.allies,1) and 1 or 0 end
  while #queue<own do
    local action=command(b,#queue+1,reserved)
    if action==false and not queue[#queue].spent then
      local old=table.remove(queue)
      if old.switch then reserved[old.switch]=nil end
      if old.used then Items.reserve(b,old.used,-1) end
    elseif action then
      queue[#queue+1]=action
      if action.run or action.ball then break end
    end
  end
  if rotate then
    local i=dice(#b.enemies)
    b.enemies[1],b.enemies[i]=b.enemies[i],b.enemies[1]
  end
  local function automatic(side,source)
    local _,owner=roster(b,side,b.lanes[source])
    local action=forced(b,source)
    if not action then
      local item,slot,target
      local function choose()
        if side==b.enemies then item=AI.act(b,owner,source,side,reserved)
        else item=not reserved[owner] and AI.item(b,owner,source) or nil end
        if not item then
          slot,target=AI.move(b,source,function(move) return Formation.targets(b,source,move) end,owner)
        end
        return Formation.choice(source,item,slot)
      end
      local chosen=side==b.enemies and DSHooks.enemyAction(b,source,Formation.choices(b,source),choose) or choose()
      if chosen.changed then
        item,slot=nil,source.moves[chosen.slot]
        target=Formation.targets(b,source,b:move(slot.id))[1]
      end
      if item then action,reserved[item.switch or owner]=item,true
      elseif not target and b.format==2 and b.lanes[source]~=2 then action=shift(b,source)
      else action=order(b,source,target,slot) end
    end
    queue[#queue+1]=action
  end
  local friend=b.allyTrainer and at(b,b.allies,2)
  if friend then automatic(b.allies,friend) end
  for i=1,rotate and 1 or #b.enemies do automatic(b.enemies,b.enemies[i]) end
  DSHooks.sort(b,queue,function(a,c)
    if a.priority~=c.priority then return a.priority>c.priority end
    if a.speed~=c.speed then return a.speed>c.speed end
    return a.tie>c.tie
  end,function(action) return b.used[action.source]==true end)
  b.reserved=nil
  return queue
end

local function act(b,action,flinch)
  local source=action.source
  local lane=b.lanes[source]
  if not lane or source.hp==0 then return end
  local own=b.used[source]
  local friends,foes=own and b.allies or b.enemies,own and b.enemies or b.allies
  if own then b.hero=source else b.foe=source end
  if action.switch and not own then AI.withdraw(b,source) end
  if action.switch and own and b.judge then b.judge.switches=b.judge.switches+1 end
  if action.switch then send(b,friends,lane,action.switch) return end
  if action.used then return not action.spent and Items.act(b,action) or nil end
  if action.item then AI.use(b,action) return end
  if action.run then if b:escape() then return "run" end return end
  if action.ball then if b:throwBall() then return "caught" end return end
  if flinch[source] then b:notify(source,363) return end
  if action.shift then
    local other=at(b,friends,2)
    if other then b.lanes[other]=lane end
    b.lanes[source]=2
    table.sort(friends,function(a,c) return b.lanes[a]<b.lanes[c] end)
    return
  end
  local move=action.move
  local choices=Formation.targets(b,source,move)
  local spread=move.target==4 or move.target==5 or move.target==6 or move.target==8
  if not spread then
    local chosen=at(b,action.same and friends or foes,action.lane)
    if move.target==9 and #choices>0 then chosen=choices[dice(#choices)] end
    if b.format==3 or choices[1]==source and #choices==1 then chosen=choices[1] end
    if not chosen or not position(choices,chosen) then
      chosen=nil
      if not action.same then
        for _,mon in ipairs(choices) do if position(foes,mon) then chosen=mon break end end
      end
    end
    choices={chosen}
  end
  local stages=b.stages[source]
  if #choices==0 and (stages.recharge or stages.charge) then
    Rules.prepare(b,source,source,action.slot)
    if stages.action then b:say(b:msg(15,71)) end
    return
  elseif #choices==0 then
    if action.slot then
      Gear.lock(b,source,action.slot)
      action.slot.pp=math.max(0,action.slot.pp-1)
    end
    b:say(b:msg(15,71))
    return
  end
  local landed=false
  for i,target in ipairs(choices) do
    if own and not b.used[target] then b.foe=target
    elseif not own and b.used[target] then b.hero=target end
    local stagger,hit=b:attack(source,target,action.slot,i>1,#choices>1)
    if stagger then flinch[target]=true end
    if hit then landed=true end
    if stages.charge then stages.charge.lane,stages.charge.same=action.lane,action.same end
    if source.hp==0 or not stages.action then break end
  end
  if #choices>1 and landed then Rules.finishMove(b,source,move) end
end

Formation.at,Formation.bench,Formation.send,Formation.order,Formation.forced=at,bench,send,order,forced
Formation.replacement,Formation.shift,Formation.command,Formation.act=replacement,shift,command,act

function Formation.play(b)
  b.allies,b.enemies={b.hero},{b.foe}
  b.lanes[b.hero],b.lanes[b.foe]=1,1
  fill(b,true)
  while true do
    local queue=collect(b)
    Events.turnStarted(b,queue)
    local flinch={}
    for _,action in ipairs(queue) do
      local result=act(b,action,flinch)
      if result then return result end
      local mon,forcedOut=Rules.switchRequest(b)
      if mon and b.lanes[mon] and mon.hp>0 then
        local side=b.used[mon] and b.allies or b.enemies
        local team,owner=roster(b,side,b.lanes[mon])
        local i=bench(team,side)
        if i then
          local nextMon=team[i]
          if side==b.allies and not owner and not forcedOut then nextMon=replacement(b,nil,true) end
          send(b,side,b.lanes[mon],nextMon,nil,forcedOut and "force" or nil)
          Events.faints(b)
        else
          b.sides[side==b.allies and 1 or 2].pass=nil
        end
      end
      if not bench(b.foes) or not standing(b) then break end
    end
    local hit={}
    for _,team in ipairs({b.allies,b.enemies}) do
      for i,mon in ipairs(team) do if i==1 or b.format~=3 then hit[#hit+1]=mon end end
    end
    Rules.fieldResidual(b,hit)
    for _,team in ipairs({b.allies,b.enemies}) do
      for i,mon in ipairs(team) do
        if team==b.allies then b.hero=mon else b.foe=mon end
        if i==1 or b.format~=3 then Rules.residual(b,mon) end
        b.stages[mon].protect=nil
        Events.faints(b)
        if mon.hp==0 then
          b:notify(mon,0,{kind="faint",target=mon})
          if team==b.enemies then b:reward() end
        end
      end
    end
    Events.turnEnded(b)
    if not standing(b) then return "lose" end
    local result=fill(b,false)
    if result=="lose" then return result end
    if result=="win" then
      if b.audio then b.audio:play(b.theme.win,true) end
      b:victory()
      return "win"
    end
    b.turn=b.turn+1
    Rules.tick(b)
  end
end

return Formation
