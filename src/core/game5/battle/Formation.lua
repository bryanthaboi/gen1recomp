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
  if not first then
    if forced then return end
    first=1
  end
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

-- Both sides' fainted Pokémon are named before any Exp. Points are given.
local function fall(b)
  b.owed=b.owed or {}
  for _,side in ipairs({b.allies,b.enemies}) do
    for _,mon in ipairs(side) do
      if mon.hp>0 then b.fallen[mon]=nil
      elseif not b.fallen[mon] then
        b:notify(mon,0,{kind="faint",target=mon})
        b.fallen[mon]=true
        Rules.side(b,mon).fell=b.turn
        if side==b.enemies then table.insert(b.owed,mon) end
      end
    end
  end
end

local function share(b)
  local owed,front=b.owed or {},b.foe
  b.owed=nil
  if b.duel or #owed==0 then return end
  if b.audio and not b.won and not bench(b.foes) and standing(b) then
    b.won=true
    b.audio:play(b.theme.win,true)
  end
  for _,mon in ipairs(owed) do
    b.foe=mon
    b:reward()
  end
  b.foe=front
end

local function send(b,side,lane,mon,left,reason)
  local old,i=at(b,side,lane)
  local previous=left or old and Events.leaving(b,old)
  if old then
    Rules.leave(b,old)
    b.lanes[old]=nil
  end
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

-- The front place is never empty, and two left of three meet in the middle.
local function settle(b)
  for _,side in ipairs({b.allies,b.enemies}) do
    table.sort(side,function(a,c) return b.lanes[a]<b.lanes[c] end)
    if b.format==3 and side[1] then b.lanes[side[1]]=1 end
  end
  if b.format==2 and #b.allies==1 and #b.enemies==1 then
    local hero,foe=b.allies[1],b.enemies[1]
    if b.lanes[hero]~=2 or b.lanes[foe]~=2 then
      local from,to=b.lanes[hero],b.lanes[foe]
      b.lanes[hero],b.lanes[foe]=2,2
      b:say(b:msg(15,195),{kind="shift",swapped={[hero]=from,[foe]=to}})
    end
  end
end

-- Everyone who stands beside each other comes out at once, with one line
-- for each trainer.
local function open(b)
  Rules.hold(b)
  for _,side in ipairs({b.enemies,b.allies}) do
    for i=#side,1,-1 do table.remove(side,i) end
    local groups={}
    for lane=1,b.format==0 and 1 or b.format==1 and 2 or 3 do
      local team,owner=roster(b,side,lane)
      local mon=team[bench(team,side)]
      if mon then
        b.lanes[mon],b.stages[mon]=lane,{}
        side[#side+1]=mon
        local group=groups[#groups]
        if not group or group.owner~=owner then
          group={owner=owner}
          groups[#groups+1]=group
        end
        group[#group+1]=mon
        DSStatus.returned(mon)
        Events.switched(b,mon)
      end
    end
    local ready={unpack(side)}
    for i=#side,1,-1 do side[i]=nil end
    for n,group in ipairs(groups) do
      for _,mon in ipairs(group) do side[#side+1]=mon end
      local names={}
      for i,mon in ipairs(group) do names[i]=b:label(mon) end
      local effect={kind="enter",target=group[1],targets=#group>1 and group or nil}
      local line
      if side==b.allies then
        b.hero=group[1]
        for _,mon in ipairs(group) do b.used[mon]=true end
        effect.firstThrow=n==1 or nil
        if group.owner and b.facility then
          local name,class=b:owner(group.owner)
          line=b:msg(15,14,class,name,names[1])
        else line=b:msg(15,10+#names,unpack(names)) end
      else
        b.foe=group[1]
        effect.replacement=n>1
        for _,mon in ipairs(group) do
          b.foeIndex=position(b.foes,mon)
          if b.kind~="tutorial" and not b.facility and b.p.seen then require("src.core.game5.Party").sight(b.p,mon) end
        end
        if b.trainer then
          if b.partner then b.trainer,b.class=b:owner(group.owner) end
          line=b:msg(15,13+#names,b.class,b.trainer,unpack(names))
        else
          line,effect.wild=b:msg(15,#names>1 and 2 or 1,unpack(names)),true
        end
      end
      b:say(line,effect)
    end
    for _,mon in ipairs(ready) do Rules.enter(b,mon) end
  end
  settle(b)
  b.hero,b.foe=b.allies[1],b.enemies[1]
  Rules.arrive(b)
end

local function fill(b)
  Events.faints(b)
  Rules.hold(b)
  for _,side in ipairs({b.enemies,b.allies}) do
    local left={}
    for i=#side,1,-1 do
      if side[i].hp==0 then
        left[b.lanes[side[i]]]=Events.leaving(b,side[i])
        Rules.leave(b,side[i])
        b.fallen[side[i]]=nil
        b.lanes[table.remove(side,i)]=nil
      end
    end
    for lane=1,b.format==1 and 2 or 3 do
      while not at(b,side,lane) do
        local team,owner=roster(b,side,lane)
        local mon
        if side==b.allies and not owner then mon=replacement(b,nil,true)
        else mon=team[bench(team,side)] end
        if not mon then break end
        send(b,side,lane,mon,left[lane])
        Events.faints(b)
        if mon.hp==0 then
          fall(b)
          share(b)
          b.lanes[mon]=nil
          table.remove(side,position(side,mon))
        end
      end
    end
      if #side==0 then return side==b.allies and "lose" or "win" end
    if side==b.allies and not standing(b) then return "lose" end
  end
  settle(b)
  b.hero,b.foe=b.allies[1],b.enemies[1]
  Rules.arrive(b)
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
  -- Each side counts its lanes from its own left, 0x0220a82c.
  local function near(side,mon)
    local lane=side==friends and b.lanes[mon] or 4-b.lanes[mon]
    return math.abs(b.lanes[source]-lane)<=1
  end
  local function add(side,self)
    for _,mon in ipairs(side) do
      if mon.hp>0 and (self or mon~=source)
        and (b.format~=2 or near(side,mon) or distant(b,move)) then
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

-- Moves of these kinds reach all their targets at once.
local whole={[4]=true,[5]=true,[6]=true,[8]=true,[9]=true,[10]=true,[11]=true,[12]=true}

-- The column and row of a panel, foes above in the order they stand on screen.
function Formation.panel(b,mon)
  local wide=b.format==2 and 3 or 2
  if position(b.allies,mon) then return b.lanes[mon],2 end
  return wide+1-b.lanes[mon],1
end

-- The panel the pad leads to from the one under the cursor.
function Formation.reachFrom(b,key)
  if b.whole then return 1 end
  local x,y=Formation.panel(b,b.picks[b.cursor])
  local best,near=b.cursor,99
  for i,mon in ipairs(b.picks) do
    local u,v=Formation.panel(b,mon)
    local far
    if (key=="left" or key=="right") and v==y then far=(u-x)*(key=="left" and -1 or 1)
    elseif key=="down" and v>y or key=="up" and v<y then far=math.abs(u-x)+0.5 end
    if far and far>0 and far<near then best,near=i,far end
  end
  return best
end

-- Overlay 94 0x022050f0. Every move shows whom it reaches before it is chosen.
local function aim(b,source,move,choices)
  local function column(mon)
    local x,y=Formation.panel(b,mon)
    return x+10*y
  end
  local list={unpack(choices)}
  table.sort(list,function(a,c) return column(a)<column(c) end)
  b.picks,b.whole=list,whole[move.target]==true
  b.reach={kind=distant(b,move) and 14 or move.target,lane=b.lanes[source]}
  local i=b:choose("target",b.whole and 1 or #list)
  local target=list[i]
  if i and b.whole then target=choices[1] end
  b.picks,b.whole,b.reach=nil,nil,nil
  return target
end

-- Brings one of the two at the back to the front. The others move on around the circle.
local function turn(b,side,i)
  local mon=side[i]
  local lane=mon and b.lanes[mon]
  if not lane or lane==1 then return end
  local to=#side<3 and {[1]=lane,[lane]=1} or lane==2 and {3,1,2} or {2,3,1}
  for _,one in ipairs(side) do b.lanes[one]=to[b.lanes[one]] end
  table.sort(side,function(a,c) return b.lanes[a]<b.lanes[c] end)
end

local function turned(b,side,before,name)
  local front=side[1]
  if not before[front] or before[front]==1 then return end
  for _,mon in ipairs(side) do b.shown[mon]=b.lanes[mon] end
  b:say("",{kind="rotate",source=front,swapped=before})
  for _,mon in ipairs(side) do b.boxes[mon]=b.lanes[mon] end
  b:say(b:msg(15,before[front]==3 and 38 or 40,name),{kind="rotated",side=side})
end

-- Nobody moves on the field until both sides have chosen.
function Formation.hold(b)
  if b.format~=3 then return end
  b.shown,b.boxes={},{}
  for mon,lane in pairs(b.lanes) do b.shown[mon],b.boxes[mon]=lane,lane end
end

function Formation.prompt(b)
  if b.format==3 then return b:msg(15,70,b.p.name) end
  return b:msg(15,69,b:label(b.hero))
end

local function places(b,side)
  local out={}
  for _,mon in ipairs(side) do out[mon]=b.lanes[mon] end
  return out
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
  local charge=b.stages[source].charge or b.stages[source].lock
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

local function fightPage(b,source)
  local front=1
  local usable
  while true do
    b.hero=source
    usable=false
    for _,slot in ipairs(source.moves) do if b:canUse(source,slot) then usable=true end end
    local ring=b.format==3 and #b.allies>1
    if not usable and not ring then break end
    b.canShift=b.format==2 and b.lanes[source]~=2
    if ring then
      -- The left key brings the third place to the front, the right one the second.
      b.canTurn={}
      for i=2,#b.allies do
        if (front==1 or i==front) and not Rules.forced(b,b.allies[i]) then b.canTurn[5-b.lanes[b.allies[i]]]=i end
      end
    end
    local i=b:choose("moves",#source.moves)
    local way=b.canTurn and (i==5 and b.canTurn[2] or i==6 and b.canTurn[3])
    local shifts=b.canShift and i==5
    b.canShift,b.canTurn=false,nil
    if shifts then return shift(b,source) end
    if way then
      local old=b.allies[1]
      turn(b,b.allies,way)
      b.cameraWait=21
      front=front==1 and position(b.allies,old) or 1
      source=b.allies[1]
    elseif not i or i>#source.moves then
      if front~=1 then
        turn(b,b.allies,front)
        b.cameraWait=21
      end
      return
    else
      local slot=source.moves[i]
      if b:canUse(source,slot) then return slot,source end
      if not usable then break end
      b:say(b:msg(15,82))
    end
  end
  return false,source
end

local function command(b,index,reserved)
  local source=b.allies[index]
  b.hero=source
  local action=forced(b,source)
  if action then return action end
  b.canBack=index>1
  local choice=b:choose("commands",4)
  b.canBack=false
  if (not choice or choice==4) and index>1 then return false end
  if choice==1 then
    local before=b.format==3 and places(b,b.allies)
    local slot,mon=fightPage(b,source)
    if slot and slot.shift then return slot end
    if not mon then return end
    source=mon
    local move=b:move(slot and slot.id or 165)
    local choices=Formation.targets(b,source,move)
    local target=choices[1]
    if b.format~=3 and slot and target then
      target=aim(b,source,move,choices)
      if not target then return end
    end
    local action=order(b,source,target,slot or nil)
    if before then
      action.turned=1
      for i,one in ipairs(Formation.list(before)) do if one==source then action.turned=i end end
      action.places=before
    end
    return action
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
  end
end

function Formation.list(lanes)
  local out={}
  for mon in pairs(lanes) do out[#out+1]=mon end
  table.sort(out,function(a,c) return lanes[a]<lanes[c] end)
  return out
end

local function collect(b)
  local queue,reserved={},{}
  b.reserved=reserved
  Formation.hold(b)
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
    queue.places=places(b,b.enemies)
    turn(b,b.enemies,dice(#b.enemies))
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

-- Status moves for a whole side or the whole field only happen once.
function Formation.once(source,move,choices)
  if move.category~=0 or #choices<2 then return choices end
  if move.target==6 or move.target==8 then return {source} end
  if move.target~=11 then return choices end
  return {choices[1]}
end

local act
-- Pursuit strikes those who are called back before they are gone.
local function chase(b,source)
  local own=b.used[source]==true
  for i=#(b.queue or {}),1,-1 do
    local action=b.queue[i]
    if action and action.move and action.move.effect==128 and (b.used[action.source]==true)~=own
        and not action.same and action.lane==b.lanes[source] and source.hp>0 then
      table.remove(b.queue,i)
      b.fleeing=source
      act(b,action)
      b.fleeing=nil
    end
  end
  if own then b.hero=source else b.foe=source end
end

function act(b,action)
  local source=action.source
  local lane=b.lanes[source]
  if not lane or source.hp==0 then return end
  local own=b.used[source]
  local friends,foes=own and b.allies or b.enemies,own and b.enemies or b.allies
  if own then b.hero=source else b.foe=source end
  if action.switch then
    chase(b,source)
    if source.hp==0 then return end
  end
  if action.switch and not own then AI.withdraw(b,source) end
  if action.switch and own and b.judge then b.judge.switches=b.judge.switches+1 end
  if action.switch then send(b,friends,lane,action.switch) return end
  if action.used then return not action.spent and Items.act(b,action) or nil end
  if action.item then AI.use(b,action) return end
  if action.run then if b:escape() then return "run" end return end
  if action.ball then if b:throwBall() then return "caught" end return end
  if b.stages[source].startled then Rules.startle(b,source) return end
  if action.shift then
    local other=at(b,friends,2)
    if other then b.lanes[other]=lane end
    b.lanes[source]=2
    table.sort(friends,function(a,c) return b.lanes[a]<b.lanes[c] end)
    b:notify(source,231,{kind="shift",source=source,from=lane,target=other,to=2})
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
    choices={Rules.redirect(b,source,chosen,move)}
  end
  choices=Formation.once(source,move,choices)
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
  if #choices>1 and move.category~=0 then
    local _,landed=b:sweep(source,choices,action.slot)
    local held=stages.charge or stages.lock
    if held then held.lane,held.same=action.lane,action.same end
    if landed then Rules.finishMove(b,source,move) end
    return
  end
  local landed=false
  for i,target in ipairs(choices) do
    if own and not b.used[target] then b.foe=target
    elseif not own and b.used[target] then b.hero=target end
    local _,hit=b:attack(source,target,action.slot,i>1,#choices>1)
    if hit then landed=true end
    local held=stages.charge or stages.lock
    if held then held.lane,held.same=action.lane,action.same end
    if source.hp==0 or not stages.action then break end
  end
  if #choices>1 and landed then Rules.finishMove(b,source,move) end
end

Formation.at,Formation.bench,Formation.send,Formation.order,Formation.forced=at,bench,send,order,forced
Formation.replacement,Formation.shift,Formation.command,Formation.act=replacement,shift,command,act
Formation.fall,Formation.open=fall,open
Formation.turn,Formation.settle,Formation.places=turn,settle,places

-- What both sides did before the first move of a rotation battle.
function Formation.announce(b,mine,theirs)
  local function first() if mine then turned(b,b.allies,mine,b.p.name) end end
  local function second() if theirs then turned(b,b.enemies,theirs,(b:owner(b.opponent))) end end
  if Rules.stat(b,b.enemies[1],4)>=Rules.stat(b,b.allies[1],4) then second() first()
  else first() second() end
  b.shown,b.boxes=nil,nil
end

function Formation.play(b)
  b.allies,b.enemies={b.hero},{b.foe}
  b.owed,b.won=nil,nil
  open(b)
  while true do
    local queue=collect(b)
    if b.format==3 then
      local own
      for _,action in ipairs(queue) do own=own or action.places end
      Formation.announce(b,own,queue.places)
    end
    Events.turnStarted(b,queue)
    b.queue,b.acting=queue,true
    Rules.ready(b,queue)
    while #queue>0 do
      local result=act(b,table.remove(queue,1))
      if result then return result end
      Events.faints(b)
      fall(b)
      share(b)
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
    Rules.delayed(b)
    for _,team in ipairs({b.allies,b.enemies}) do
      for i,mon in ipairs(team) do
        if team==b.allies then b.hero=mon else b.foe=mon end
        if i==1 or b.format~=3 then Rules.residual(b,mon) end
        b.stages[mon].protect=nil
        Events.faints(b)
      end
    end
    fall(b)
    share(b)
    Events.turnEnded(b)
    if not standing(b) then return "lose" end
    b.acting=nil
    local result=fill(b)
    if result=="lose" then return result end
    if result=="win" then
      if b.audio and not b.won then b.audio:play(b.theme.win,true) end
      b:victory()
      return "win"
    end
    b.turn=b.turn+1
    Rules.tick(b)
  end
end

return Formation
