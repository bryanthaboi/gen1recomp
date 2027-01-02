-- Battle-local orders. A trainer's bag belongs to that trainer even when
-- two opponents share the field. Reserve at selection and consume on use.
local Rules=require("src.core.game5.battle.Rules")
local dice=require("src.core.game5.battle.Random").dice
local DSHooks=require("src.mods.DSHooks")
local ModBattle=require("src.mods.gen5.Battle")
local AI={}
local healing={[17]=20,[23]=math.huge,[25]=200,[26]=50}
local boosts={[56]="focus",[57]=2,[58]=3,[59]=4,[61]=5,[62]=6}

function AI.item(b,owner,mon)
  if not owner or not owner.items or b.facility or mon.hp<=0 then return end
  local stages=b.stages[mon]
  local status=mon.status or stages.confused
  local best,score=nil,0
  for index,id in ipairs(owner.items) do
    local amount,boost=healing[id],boosts[id]
    local value=0
    if amount and mon.hp*4<=mon.maxHp then
      value=100+math.min(amount,mon.maxHp-mon.hp)
      if id==23 and status then value=value+50 end
    elseif status and (id==27 or id==23) then
      value=id==27 and 80 or 70
    elseif boost and b.turn==1 and not stages[boost] then
      value=10
    end
    if value>score then
      best={source=mon,owner=owner,item=id,index=index,priority=6,speed=0,tie=index}
      score=value
    end
  end
  return best
end

function AI.act(b,owner,mon,active,reserved)
  if not owner or b.facility or mon.hp<=0 then return end
  local spent=reserved and reserved[owner]
  local function stocked(item)
    for index,id in ipairs(not spent and owner.items or {}) do
      if id==item and id~=0 then
        return {source=mon,owner=owner,item=id,index=index,priority=6,speed=0,tie=index}
      end
    end
  end
  local function reserve(index)
    local other=owner.party[index]
    if not other or other.hp<=0 or reserved and reserved[other] then return end
    for _,member in ipairs(active) do if member==other then return end end
    return {source=mon,switch=other,priority=7,speed=0,tie=index}
  end
  local own={
    item=function(id)
      local action=stocked(id)
      return action and {kind="item",item=id,action=action}
    end,
    switch=function()
      for index in ipairs(owner.party) do
        local action=reserve(index)
        if action then return {kind="switch",index=index,action=action} end
      end
    end}
  local act=DSHooks.switchOrItem(b,function()
    local class=ModBattle.class(b,owner,mon,own)
    if class then return class end
    local action=not spent and AI.item(b,owner,mon) or nil
    return action and {kind="item",item=action.item,action=action}
  end)
  if not act or act.action then return act and act.action end
  if act.kind=="item" then return stocked(act.item)
  elseif act.kind=="switch" then return reserve(act.index) end
end

function AI.withdraw(b,mon)
  local name,class=b.trainer,b.class
  if b.partner and b.lanes and b.lanes[mon]==2 then name,class=b:owner(b.partner) end
  b:say(b:msg(15,30,class,name,b:label(mon)))
end

function AI.use(b,action)
  if action.switch then
    for index,mon in ipairs(b.foes) do
      if mon==action.switch and mon.hp>0 then
        AI.withdraw(b,action.source)
        b:replaceFoe(index)
        return true
      end
    end
    return false
  end
  local owner,mon,id=action.owner,action.source,action.item
  if mon.hp<=0 or owner.items[action.index]~=id then return false end
  owner.items[action.index]=0
  local name,class=b:owner(owner)
  b:say(b:msg(15,35,class,name,b:msg(54,id)))
  local stages=b.stages[mon]
  if id==23 or id==27 then
    Rules.cure(b,mon)
    stages.confused=nil
  end
  if healing[id] then Rules.heal(b,mon,healing[id]) end
  local boost=boosts[id]
  if boost=="focus" then stages.focus=true
  elseif boost then stages[boost]=math.min(6,(stages[boost] or 0)+1) end
  return true
end

-- Only score legal targets. Prefer finishing a weakened foe and avoid
-- damaging a teammate with a spread move when an alternative is better.
function AI.move(b,source,targets,owner)
  local best,target,score,fallback
  local values,aims={},{}
  local species=b.data:personal(source.id,source.form)
  for _,slot in ipairs(source.moves) do
    if b:canUse(source,slot) then
      fallback=fallback or slot
      local move=b:move(slot.id)
      local legal=targets(move)
      local function damage(mon)
        local factor=Rules.multiplier(b,move,mon,source)
        if Rules.useless(b,source,mon,move) then return 0 end
        local stab=(species.kind==move.kind or species.secondary==move.kind) and 1.5 or 1
        return move.power*factor*stab*math.min(100,move.accuracy>0 and move.accuracy or 100)/100
      end
      local spread=move.target==4 or move.target==5
      local value=0
      if spread and move.power>0 then
        for _,mon in ipairs(legal) do
          value=value+damage(mon)*(b.used[mon]==b.used[source] and -1 or 1)
        end
        if #legal>1 then value=value*0.75 end
      end
      for _,mon in ipairs(legal) do
        local ally=b.used[mon]==b.used[source]
        local choice
        if move.id==505 then
          if ally then choice=150*(1-mon.hp/mon.maxHp) end
        elseif move.target==2 or move.target==1 then choice=32
        elseif move.power>0 then
          if not ally then choice=spread and value or damage(mon)*(2-mon.hp/mon.maxHp) end
        elseif mon==source or not ally then
          choice=move.heal>0 and (source.hp*2<=source.maxHp and 110 or -1) or 25
        end
        if choice and not owner then choice=dice(65536) end
        if choice and choice>(values[slot] or -math.huge) then values[slot],aims[slot]=choice,mon end
        if choice and (not score or choice>score) then
          best,target,score=slot,mon,choice
        end
      end
    end
  end
  if best and owner and b.used[source]~=true then
    local rival=target
    if b.used[rival]==b.used[source] then
      for _,mon in ipairs(targets(b:move(33))) do if b.used[mon]~=b.used[source] then rival=mon break end end
    end
    local picked=ModBattle.pick(b,owner,source,rival,best,values)
    if picked~=best then best,target=picked,aims[picked] or targets(b:move(picked.id))[1] end
  end
  if best then return best,target end
  if fallback then return fallback end
  return nil,targets(b:move(165))[1]
end

return AI
