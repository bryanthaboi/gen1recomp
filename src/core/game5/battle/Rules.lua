-- Shared action and residual rules. Only persistent conditions and consumed
-- held items update party records. Turn counters live on battle stages.
local Types=require("src.core.game4.battle.Types")
local Gear=require("src.core.game5.battle.Gear")
local DSHooks=require("src.mods.DSHooks")
local DSStatus = require("src.mods.DSStatus")
local dice=require("src.core.game5.battle.Random").dice
local Rules={}
local Moves
local floor,max,min=math.floor,math.max,math.min

local function part(n,d) return max(1,floor(n/d)) end
local function chance(p) return p==0 or p>=100 or dice(100)<=p end
local function is(b,mon,kind)
  local species=b.data:personal(mon.id,mon.form)
  return species.kind==kind or species.secondary==kind
end

Rules.ability=Gear.ability

function Rules.held(b,mon)
  if Rules.ability(b,mon)==103 then return 0,0 end -- Klutz
  local held=DSHooks.held(mon,b.data:item(mon.item))
  if held then return held.effect,held.amount end
  return 0,0
end

-- Gen V closes the unused slot before Fire in the Gen IV chart.
local function typeIndex(kind)
  return kind>=9 and kind+1 or kind
end

function Rules.multiplier(b,move,target,source)
  local species=b.data:personal(target.id,target.form)
  local ability=Rules.ability(b,target)
  local user=source and Rules.ability(b,source)
  if user==104 or user==163 or user==164 then ability=0 end
  if move.kind==4 and (ability==26 or target.item==541 or b.stages[target].magnet) or move.kind==9 and ability==18
    or move.kind==10 and (ability==11 or ability==114)
    or move.kind==12 and (ability==10 or ability==31 or ability==78)
    or move.kind==11 and ability==157 then return 0 end
  local factor=Types.multiplier(typeIndex(move.kind),{
    primary=typeIndex(species.kind),secondary=typeIndex(species.secondary or species.kind),
    volatile=b.stages[target],
  },{ability=user})
  if factor<=1 and ability==25 then return 0 end
  return factor
end

local statNames={nil,"attack","defense","speed","spAtk","spDef"}
function Rules.stat(b,mon,i)
  local stage=b.stages[mon][i] or 0
  local raw=b.data:stat(mon,i)
  local value=floor(raw*(2+max(0,stage))/(2+max(0,-stage)))
  local ability,item=Rules.ability(b,mon),Rules.held(b,mon)
  if i==4 then
    if Moves.side(b,mon).tailwind then value=value*2 end
    if ability==33 and b.weather=="rain" or ability==34 and b.weather=="sun"
      or ability==146 and b.weather=="sand" then value=value*2 end
    if item==115 then value=floor(value*1.5) elseif item==106 then value=floor(value/2) end
    if mon.status and ability==95 then value=floor(value*1.5)
    elseif mon.status==1 then value=floor(value/4) end
  elseif i==2 then
    if ability==37 or ability==74 then value=value*2 end
    if item==55 then value=floor(value*1.5) end
    if ability==62 and mon.status then value=floor(value*1.5)
    elseif mon.status==4 then value=floor(value/2) end
  elseif i==5 and item==125 then value=floor(value*1.5)
  elseif i==3 and ability==63 and mon.status then value=floor(value*1.5) end
  return max(1,DSStatus.penalty(mon,statNames[i],Gear.stat(b,mon,i,value)))
end

function Rules.priority(b,mon,move)
  local item,amount=Rules.held(b,mon)
  local p=move.priority
  if move.category==0 and Rules.ability(b,mon)==158 then p=p+1 end
  if item==52 and chance(amount) then p=p+0.5 end
  return p
end

function Rules.accurate(b,source,target,move)
  if Rules.ability(b,source)==99 or Rules.ability(b,target)==99 then return true end
  if move.target~=7 and source~=target and not Moves.reach(b,target,move) then return false end
  local storm=move.effect==152 or move.effect==337
  if move.accuracy==0 or move.accuracy>100 or storm and b.weather=="rain"
    or move.effect==260 and b.weather=="hail" then return true end
  local acc=b.stages[source][7] or 0
  local eva=b.stages[target].identified and 0 or b.stages[target][8] or 0
  local stage=max(-6,min(6,acc-eva))
  local pct=(storm and b.weather=="sun" and 50 or move.accuracy)*(3+max(0,stage))/(3+max(0,-stage))
  if Rules.ability(b,source)==14 then pct=pct*1.3 end
  if Rules.ability(b,source)==55 and move.category==1 then pct=pct*0.8 end
  return chance(pct)
end

local boost={[57]=6,[68]=8,[72]=4,[73]=5,[74]=11,[75]=16,[76]=1,[77]=12,[78]=10,
  [79]=2,[80]=3,[81]=14,[82]=7,[83]=13,[84]=9,[85]=15,[86]=0}
local pinch={[65]=11,[66]=9,[67]=10,[68]=6}
function Rules.power(b,source,target,move,factor)
  local power=Moves.power(b,source,target,move)
  local ability=Rules.ability(b,source)
  local item,amount=Rules.held(b,source)
  if pinch[ability]==move.kind and source.hp*3<=source.maxHp or ability==101 and power<=60 then power=power*1.5 end
  if b.waterSport and move.kind==9 then power=power/3 end
  if b.weather=="sun" or b.weather=="rain" then
    if move.kind==9 then power=power*(b.weather=="sun" and 1.5 or 0.5)
    elseif move.kind==10 then power=power*(b.weather=="rain" and 1.5 or 0.5) end
  end
  if boost[item]==move.kind or item==94 and move.category==1 or item==95 and move.category==2
      or item==96 and factor>1 or item==98 then power=power*(100+amount)/100 end
  if Rules.ability(b,target)==47 and (move.kind==9 or move.kind==14) then power=power/2 end
  power=Gear.power(b,source,target,move,power,factor)
  return max(1,floor(power))
end

function Rules.limitDamage(b,mon,amount)
  local item=Rules.held(b,mon)
  if mon.hp==mon.maxHp and amount>=mon.hp then
    if Rules.ability(b,mon)==5 then return mon.hp-1 end
    if item==103 then mon.item=nil return mon.hp-1 end
  end
  return amount
end

function Rules.heal(b,mon,amount)
  if mon.hp<=0 or mon.hp>=mon.maxHp or b.stages[mon] and b.stages[mon].healBlock then return false end
  local old=mon.hp
  mon.hp=min(mon.maxHp,old+max(1,floor(amount)))
  b:notify(mon,387,{kind="heal",target=mon,old=old})
  return true
end

local function clear(mon)
  mon.status,mon.sleepTurns=nil,nil
  DSStatus.cure(mon)
end
function Rules.berry(b,mon)
  if mon.hp<=0 then return end
  local item,amount=Rules.held(b,mon)
  local stages=b.stages[mon]
  if (item==1 or item==13) and mon.hp*2<=mon.maxHp then
    mon.item=nil
    Rules.heal(b,mon,item==1 and amount or mon.maxHp*amount/100)
  elseif mon.status and (item==12 or item==4+min(5,mon.status)) or stages.confused and (item==11 or item==12) then
    mon.item=nil
    if item~=11 then clear(mon) end
    if item==11 or item==12 then stages.confused=nil end
    b:notify(mon,228)
  end
end

local prevent={[1]=7,[2]=15,[3]=40,[4]=41,[5]=17}
local onset={273,306,288,255,234,237}
local function afflict(b,mon,kind,move,source)
  local stages=b.stages[mon]
  local ability=Rules.ability(b,mon)
  if kind==6 then
    if stages.confused or ability==20 then return false end
    stages.confused=dice(1,4)
    b:notify(mon,345)
  elseif kind>=1 and kind<=5 then
    if mon.status or DSStatus.of(mon) or ability==prevent[kind] or kind==2 and ability==72
      or kind==3 and is(b,mon,14) or kind==4 and is(b,mon,9)
      or kind==5 and (is(b,mon,3) or is(b,mon,8)) then return false end
    mon.status=kind==5 and move.minTurns==15 and 6 or kind
    if kind==2 then mon.sleepTurns=dice(1,3) end
    if mon.status==6 then stages.toxic=0 end
    b:notify(mon,onset[mon.status])
    if kind==3 and require("src.core.game5.Progression").land(b.data,mon) then b:notify(mon,222) end
    DSHooks.statusInflicted(b,mon,mon.status,source)
  else return false end
  Rules.berry(b,mon)
  return true
end

Rules.afflict=afflict
function Rules.cure(b,mon)
  clear(mon)
  b.stages[mon].toxic=nil
end

Moves=require("src.core.game5.battle.MoveEffects")(Rules,afflict,is)
function Rules.guarded(b,mon) return Moves.side(b,mon).safeguard~=nil end

local function bound(b,mon,early)
  local can,texts=DSStatus.beforeMove(b,mon,early)
  for _,text in ipairs(texts or {}) do b:say(text) end
  return not can
end

function Rules.canAct(b,mon)
  local s=b.stages[mon]
  if bound(b,mon,true) then return false end
  if mon.status==2 then
    if (mon.sleepTurns or 0)>0 then
      mon.sleepTurns=mon.sleepTurns-1
      b:notify(mon,309)
      return false
    end
    clear(mon)
    b:notify(mon,312)
  elseif mon.status==3 then
    if not chance(20) then b:notify(mon,291) return false end
    clear(mon)
    b:notify(mon,294)
  elseif mon.status==1 and chance(25) then b:notify(mon,276) return false end
  if s.confused then
    if s.confused==0 then
      s.confused=nil
      b:notify(mon,351)
    else
      s.confused=s.confused-1
      b:notify(mon,348)
      if chance(50) then
        local damage=floor((floor(2*mon.level/5)+2)*40*Rules.stat(b,mon,2)/Rules.stat(b,mon,3)/50)+2
        mon.hp=max(0,mon.hp-damage)
        b:say(b:msg(15,80))
        return false
      end
    end
  end
  return not bound(b,mon,false)
end

local statIndex={2,3,5,6,4,7,8}
Rules.side=Moves.side
function Rules.room(b,mon,which,delta)
  if Rules.ability(b,mon)==126 then delta=-delta end
  local value=b.stages[mon][statIndex[which]] or 0
  return delta>0 and value<6 or delta<0 and value>-6
end

function Rules.change(b,source,mon,which,delta,quiet)
  local i,ability=statIndex[which],Rules.ability(b,mon)
  if ability==126 then delta=-delta elseif ability==86 then delta=2*delta end
  if mon~=source and delta<0 and (ability==29 or ability==73 or i==2 and ability==52) then delta=0 end
  if delta<0 and mon~=source and Moves.side(b,mon).mist then
    if not quiet then b:notify(mon,842) end
    return false
  end
  local value=b.stages[mon][i] or 0
  local nextValue=max(-6,min(6,value+delta))
  b.stages[mon][i]=nextValue
  local base=delta>0 and 27 or 90
  if nextValue==value then base=delta>0 and 153 or 174 end
  b:notify(mon,base+3*(which-1),{kind="status",target=mon,up=delta>0,changed=nextValue~=value})
  return nextValue~=value
end

function Rules.effects(b,source,target,move)
  local changed=false
  if move.effect==111 then
    b.stages[source].protect=true
    return true
  end
  if move.effect==259 then
    if b.trickRoom then b.trickRoom=nil else b.trickRoom=5 end
    return true
  end
  local handled=Moves.status(b,source,target,move)
  if handled~=nil then return handled end
  if (move.heal or 0)>0 then changed=Rules.heal(b,source,source.maxHp*move.heal/100) end
  if (move.ailment or 0)>0 and target.hp>0 and not Moves.side(b,target).safeguard and chance(move.chance or 0) then
    if afflict(b,target,move.ailment,move,source) then changed=true end
  end
  local mon=(move.target==7 or move.class==7) and source or target
  if mon.hp==0 then return changed end
  for _,change in ipairs(move.changes or {}) do
    if statIndex[change.stat] and chance(change.chance) then
      Rules.change(b,source,mon,change.stat,change.delta,move.category~=0)
      changed=true
    end
  end
  return changed
end

function Rules.afterHit(b,source,target,move,damage)
  local blocked=b.stages[target].subHit
  Moves.afterHit(b,source,target,move,blocked,damage)
  damage=blocked or damage
  if (move.drain or 0)>0 then Rules.heal(b,source,damage*move.drain/100)
  elseif (move.drain or 0)<0 and Rules.ability(b,source)~=69 then
    source.hp=max(0,source.hp-max(1,floor(damage*-move.drain/100+0.5)))
  end
  if blocked then
    b:notify(target,b.stages[target].substitute and 791 or 794)
    return
  end
  if target.item==541 then target.item=nil end
  if move.kind==9 and target.status==3 then clear(target) b:notify(target,294) end
  Rules.effects(b,source,target,move)
  Rules.berry(b,target)
end

function Rules.finishMove(b,source,move)
  if move.effect==7 then source.hp=0 end
  if Rules.held(b,source)==98 and Rules.ability(b,source)~=98 then
    source.hp=max(0,source.hp-part(source.maxHp,10))
  end
  Rules.berry(b,source)
end

function Rules.residual(b,mon)
  local s=b.stages[mon]
  s.protect=nil
  if mon.hp==0 then return end
  Moves.residual(b,mon)
  if mon.hp==0 then return end
  local item=Rules.held(b,mon)
  if item==69 then Rules.heal(b,mon,part(mon.maxHp,16)) end
  local ability=Rules.ability(b,mon)
  if mon.status and mon.status>=4 and ability~=98 then
    if ability==90 and mon.status>=5 then Rules.heal(b,mon,part(mon.maxHp,8))
    else
      local amount=part(mon.maxHp,8)
      if mon.status==6 then
        s.toxic=min(15,(s.toxic or 0)+1)
        amount=part(mon.maxHp,16)*s.toxic
      end
      mon.hp=max(0,mon.hp-amount)
      b:notify(mon,mon.status==4 and 261 or 243)
      Rules.berry(b,mon)
    end
  end
  for _,text in ipairs(DSStatus.residual(b,mon)) do b:say(text) end
  Rules.berry(b,mon)
  if mon.hp>0 and (item==100 or item==101) then afflict(b,mon,item==100 and 5 or 4,{minTurns=15}) end
end

function Rules.fieldResidual(b,members)
  for _,row in ipairs(DSHooks.residuals(b,b.weather,b.turn,members)) do
    local mon=row.mon
    if mon.hp>0 then
      mon.hp=max(0,mon.hp-row.amount)
      if row.message and row.message~="" then b:say(row.message) end
      Rules.berry(b,mon)
    end
  end
end

function Rules.tick(b)
  Moves.tick(b)
  if b.trickRoom then
    b.trickRoom=b.trickRoom-1
    if b.trickRoom<=0 then b.trickRoom=nil end
  end
end

return Rules
