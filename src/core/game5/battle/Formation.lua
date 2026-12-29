-- Active positions are separate from save order. Collect orders from every
-- controlled battler before resolving the queue, then replace fainted slots.
local Rules=require("src.core.game5.battle.Rules")
local Formation={}

function Formation.combine(left,right)
  local team={}
  for i=1,math.max(#left,#right) do
    if left[i] then team[#team+1]=left[i] end
    if right[i] then team[#team+1]=right[i] end
  end
  return team
end

local function position(list,mon)
  for i,candidate in ipairs(list) do if candidate==mon then return i end end
end

local function bench(team,active,reserved)
  for i,mon in ipairs(team) do
    if mon.hp>0 and not position(active,mon) and not (reserved and reserved[mon]) then return i end
  end
end

local function send(b,slot,mon)
  b.hero=mon
  b.allies[slot]=mon
  b.stages[mon]={}
  b.used[mon]=true
  b:say(b:msg(15,11,b:label(mon)),{kind="enter",target=mon})
end

local function replacement(b,reserved,forced)
  local team=b.p.party
  local first=bench(team,b.allies,reserved)
  if not first then return end
  repeat
    local i=b:choose("party",#team,first)
    if i then
      local mon=team[i]
      if mon.hp==0 then b:say(b:msg(18,87,b:label(mon)))
      elseif position(b.allies,mon) or reserved and reserved[mon] then b:say(b:msg(18,86,b:label(mon)))
      else return mon end
    elseif not forced then return end
  until false
end

local function removeFainted(active)
  for i=#active,1,-1 do if active[i].hp==0 then table.remove(active,i) end end
end

local function fill(b,opening)
  local n=b.format==1 and 2 or 3
  removeFainted(b.allies)
  removeFainted(b.enemies)
  while #b.enemies<n do
    local i=bench(b.foes,b.enemies)
    if not i then break end
    b.enemies[#b.enemies+1]=b.foes[i]
    b:sendFoe(i)
  end
  if #b.enemies==0 then return "win" end
  b.foe=b.enemies[1]
  while #b.allies<n do
    local mon
    if opening then mon=b.p.party[bench(b.p.party,b.allies)]
    else mon=replacement(b,nil,true) end
    if not mon then break end
    send(b,#b.allies+1,mon)
  end
  if #b.allies==0 then return "lose" end
  b.hero=b.allies[1]
end

-- Triple battles only reach adjacent lanes, except for Flying attacks.
local function targets(b,side,index,move)
  local result={}
  for i,target in ipairs(side) do
    local near=b.format~=2 or #side<3 or index==2 or i==2 or index==i or move.kind==2
    if near and target.hp>0 and (b.format~=3 or i==1) then result[#result+1]=target end
  end
  return result
end

local function pick(b,mode,choices)
  b.picks=choices
  local i=b:choose(mode,#choices)
  b.picks=nil
  return choices[i]
end

local function order(b,source,target,slot)
  local move=b:move(slot and slot.id or 165)
  local speed=Rules.stat(b,source,4)
  return {source=source,target=target,slot=slot,move=move,priority=Rules.priority(b,source,move),
    speed=b.trickRoom and -speed or speed,tie=math.random(65536)}
end

local function command(b,index,reserved)
  local source=b.allies[index]
  b.hero=source
  local choice=b:choose("commands",4)
  if not choice and index>1 then return false end
  if choice==1 then
    if b.format==3 and #b.allies>1 then
      source=pick(b,"rotate",b.allies)
      if not source then return end
      b.hero=source
    end
    local usable=false
    for _,slot in ipairs(source.moves) do if slot.pp>0 then usable=true end end
    local slot
    if usable then
      local i=b:choose("moves",#source.moves)
      if not i then return end
      slot=source.moves[i]
      if slot.pp<=0 then b:say(b:msg(15,82)) return end
    end
    local move=b:move(slot and slot.id or 165)
    local choices=targets(b,b.enemies,index,move)
    local target=choices[1]
    if move.target==0 and #choices>1 then target=pick(b,"target",choices) end
    if not target then return end
    if b.format==3 then
      local i=position(b.allies,source)
      b.allies[1],b.allies[i]=source,b.allies[1]
    end
    return order(b,source,target,slot)
  elseif choice==3 then
    local mon=replacement(b,reserved,false)
    if mon then
      reserved[mon]=true
      return {source=source,switch=mon,priority=7,speed=0,tie=index}
    end
  elseif choice==2 then
    local item=b:choose("bag",2)
    if item==1 then b:say(b:msg(15,67))
    elseif item==2 and source.hp<source.maxHp and (b.p.potions or 0)>(reserved.potions or 0) then
      reserved.potions=(reserved.potions or 0)+1
      return {source=source,potion=true,priority=6,speed=0,tie=index}
    end
  elseif choice==4 then b:say(b:msg(15,76)) end
end

local function collect(b)
  local queue,reserved={},{}
  local rotate=b.format==3
  while #queue<(rotate and 1 or #b.allies) do
    local action=command(b,#queue+1,reserved)
    if action==false then
      local old=table.remove(queue)
      if old.switch then reserved[old.switch]=nil end
      if old.potion then reserved.potions=reserved.potions-1 end
    elseif action then
      queue[#queue+1]=action
    end
  end
  if rotate then
    local i=math.random(#b.enemies)
    b.enemies[1],b.enemies[i]=b.enemies[i],b.enemies[1]
  end
  for i=1,rotate and 1 or #b.enemies do
    b.foe=b.enemies[i]
    b.hero=b.allies[math.min(i,#b.allies)]
    local slot=b:enemyMove()
    local move=b:move(slot and slot.id or 165)
    local choices=targets(b,b.allies,i,move)
    local target=choices[math.random(#choices)]
    queue[#queue+1]=order(b,b.foe,target,slot)
  end
  table.sort(queue,function(a,c)
    if a.priority~=c.priority then return a.priority>c.priority end
    if a.speed~=c.speed then return a.speed>c.speed end
    return a.tie>c.tie
  end)
  return queue
end

local function act(b,action,flinch)
  local source=action.source
  local ally=position(b.allies,source)
  local index=ally or position(b.enemies,source)
  if not index or source.hp==0 then return end
  if action.switch then send(b,index,action.switch) return end
  if action.potion then
    b.hero=source
    b.p.potions=b.p.potions-1
    Rules.heal(b,source,20)
    return
  end
  local move=action.move
  local choices=targets(b,ally and b.enemies or b.allies,index,move)
  if #choices==0 then return end
  local spread=move.target==4 or move.target==5
  if not spread then choices={position(choices,action.target) and action.target or choices[1]} end
  local landed=false
  for i,target in ipairs(choices) do
    b.hero,b.foe=ally and source or target,ally and target or source
    if flinch[source] then b:notify(source,363) return end
    local before=action.slot and action.slot.pp
    local stagger,hit=b:attack(source,target,action.slot,i>1,#choices>1)
    if stagger then flinch[target]=true end
    if hit then landed=true end
    if source.hp==0 or before and before==action.slot.pp and i==1 then break end
  end
  if #choices>1 and landed then Rules.finishMove(b,source,move) end
end

function Formation.play(b)
  b.allies,b.enemies={b.hero},{b.foe}
  fill(b,true)
  while true do
    local queue=collect(b)
    local flinch={}
    for _,action in ipairs(queue) do act(b,action,flinch) end
    for _,team in ipairs({b.allies,b.enemies}) do
      for i,mon in ipairs(team) do
        if team==b.allies then b.hero=mon else b.foe=mon end
        if i==1 or b.format~=3 then Rules.residual(b,mon) end
        if mon.hp==0 then
          b:notify(mon,0,{kind="faint",target=mon})
          if team==b.enemies then b:reward() end
        end
      end
    end
    if not bench(b.p.party,{}) then return "lose" end
    if fill(b,false)=="win" then
      if b.audio then b.audio:play(1149,true) end
      b:victory()
      return "win"
    end
    b.turn=b.turn+1
    Rules.tick(b)
  end
end

return Formation
