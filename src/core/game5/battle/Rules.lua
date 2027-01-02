-- Shared action and residual rules. Only persistent conditions and consumed
-- held items update party records. Turn counters live on battle stages.
local Types=require("src.core.game4.battle.Types")
local Gear=require("src.core.game5.battle.Gear")
local Lines=require("src.core.game5.battle.Lines")
local DSHooks=require("src.mods.DSHooks")
local DSStatus = require("src.mods.DSStatus")
local dice=require("src.core.game5.battle.Random").dice
local Rules={}
local Moves,HeldItems,Talents
local floor,max,min=math.floor,math.max,math.min

local function part(n,d) return max(1,floor(n/d)) end
local function chance(p) return p==0 or p>=100 or dice(100)<=p end

-- ------- who is where

function Rules.own(b,mon) return mon==b.hero or b.used and b.used[mon] or false end

-- Everyone on the field. Two linked games have to ask in the same order.
function Rules.field(b)
  if (b.format or 0)==0 and not b.duel or not b.allies then return {b.hero,b.foe} end
  local out={}
  local sides=b.duel and b.duel:seats(b.allies,b.enemies) or {b.allies,b.enemies}
  for _,side in ipairs(sides) do
    for i,mon in ipairs(side) do if b.format~=3 or i==1 then out[#out+1]=mon end end
  end
  return out
end
function Rules.active(b,mon)
  for _,one in ipairs(Rules.field(b)) do if one==mon then return mon.hp>0 end end
  return false
end
local function others(b,mon,same)
  local out,own={},Rules.own(b,mon)
  for _,one in ipairs(Rules.field(b)) do
    if one~=mon and one.hp>0 and b.stages[one] and Rules.own(b,one)==own==same then out[#out+1]=one end
  end
  return out
end
function Rules.lane(b,mon) return b.lanes and b.lanes[mon] or 1 end
function Rules.beside(b,mon,other) return math.abs(Rules.lane(b,mon)-Rules.lane(b,other))<=1 end
function Rules.near(b,mon,foe)
  return b.format~=2 or math.abs(Rules.lane(b,mon)-(4-Rules.lane(b,foe)))<=1
end
function Rules.foes(b,mon)
  local out={}
  for _,foe in ipairs(others(b,mon,false)) do if Rules.near(b,mon,foe) then out[#out+1]=foe end end
  return out
end
function Rules.ally(b,mon)
  if (b.format or 0)==0 or b.format==3 then return end
  for _,mate in ipairs(others(b,mon,true)) do if Rules.beside(b,mon,mate) then return mate end end
end

-- The party that mon's trainer picks from.
function Rules.team(b,mon)
  if Rules.own(b,mon) then
    for _,one in ipairs(b.allyTrainer and b.allyTrainer.party or {}) do
      if one==mon then return b.allyTrainer.party end
    end
    return b.p.party
  end
  for _,one in ipairs(b.partner and b.partner.party or {}) do if one==mon then return b.partner.party end end
  return b.opponent and b.opponent.party or b.foes
end
function Rules.reserves(b,mon)
  for _,one in ipairs(Rules.team(b,mon)) do
    if one.hp>0 and not one.egg and one~=mon and not Rules.active(b,one) then return true end
  end
  return false
end

-- What mon is about to do this turn, and its place among those still to act.
function Rules.pending(b,mon)
  for i,action in ipairs(b.queue or {}) do
    if action.source==mon and action.move then return action,i end
  end
end

-- A wild Pokémon takes nothing from the player.
function Rules.mayTake(b,mon) return b.trainer~=nil or Rules.own(b,mon) end

local flags={contact=0,charge=1,recharge=2,protect=3,reflect=4,snatch=5,mirror=6,punch=7,sound=8,gravity=9,
  thaws=10,distant=11,heal=12,through=13}
function Rules.flag(move,name) return floor((move.flags or 0)/2^flags[name])%2==1 end

local elsewhere={[1]=true,[2]=true,[6]=true,[7]=true,[8]=true,[10]=true,[11]=true,[12]=true}
function Rules.aimed(move) return not elsewhere[move.target or 0] end

-- ------- what someone is

-- Gen V closes the unused slot before Fire in the Gen IV chart.
local function typeIndex(kind)
  return kind>=9 and kind+1 or kind
end
Rules.typeIndex=typeIndex

function Rules.types(b,mon)
  local stage=b.stages and b.stages[mon]
  local one,two
  if stage and stage.kinds then one,two=stage.kinds[1],stage.kinds[2]
  else
    local species=b.data:personal(mon.id,mon.form)
    one,two=species.kind,species.secondary or species.kind
  end
  if stage and stage.roost then
    if one==2 then one=two==2 and 0 or two end
    if two==2 then two=one end
  end
  return one,two
end
local function is(b,mon,kind)
  local one,two=Rules.types(b,mon)
  return one==kind or two==kind
end
Rules.is=is

Rules.ability=Gear.ability

-- The target's Ability as an attack finds it.
function Rules.against(b,source,target)
  local user=source and source~=target and Rules.ability(b,source)
  if user==104 or user==163 or user==164 then return 0 end
  return Rules.ability(b,target)
end

function Rules.held(b,mon)
  local held=Gear.item(b,mon)
  if held then return held.effect,held.amount end
  return 0,0
end

-- Cloud Nine and Air Lock keep the weather from doing anything.
function Rules.weather(b)
  if not b.weather then return end
  for _,mon in ipairs(Rules.field(b)) do
    if mon and mon.hp>0 then
      local ability=Rules.ability(b,mon)
      if ability==13 or ability==76 then return end
    end
  end
  return b.weather
end

function Rules.weighed(b,mon) return Rules.held(b,mon)==106 end
local function low(b,mon)
  local s=b.stages[mon]
  return s.rooted or s.smacked or b.gravity or Rules.weighed(b,mon) or false
end
local function afloat(b,mon,ability)
  local s=b.stages[mon]
  return ability==26 or HeldItems.is(b,mon,HeldItems.AIR_BALLOON) or s.magnet or s.telekinesis
end
function Rules.grounded(b,mon)
  return low(b,mon) or not is(b,mon,2) and not afloat(b,mon,Rules.ability(b,mon))
end

-- In tenths of a kilogram.
function Rules.weight(b,mon)
  local s=b.stages[mon]
  local shape=s.copy or mon
  local weight=b.data:personal(shape.id,shape.form).weight-(s.lighter or 0)
  local ability=Rules.ability(b,mon)
  if ability==134 then weight=weight*2 elseif ability==135 then weight=weight/2 end
  if HeldItems.is(b,mon,HeldItems.FLOAT_STONE) then weight=weight/2 end
  return max(1,floor(weight))
end

-- Stats before any stage. Some moves change them until mon leaves.
function Rules.raw(b,mon,i)
  local raw=b.stages[mon].raw
  return raw and raw[i] or b.data:stat(mon,i)
end
function Rules.setRaw(b,mon,i,value)
  local s=b.stages[mon]
  s.raw=s.raw or {}
  s.raw[i]=max(1,value)
end

function Rules.multiplier(b,move,target,source)
  local ability=Rules.against(b,source,target)
  local user=source and Rules.ability(b,source)
  local kind,down=move.kind,low(b,target)
  if kind==4 and not down and afloat(b,target,ability) or kind==9 and ability==18
    or kind==10 and (ability==11 or ability==114 or ability==87)
    or kind==12 and (ability==10 or ability==31 or ability==78)
    or kind==11 and ability==157 then return 0 end
  local one,two=Rules.types(b,target)
  local bare=HeldItems.is(b,target,HeldItems.RING_TARGET)
  local function against(t)
    local factor=Types.multiplier(typeIndex(kind),{primary=typeIndex(t),secondary=typeIndex(t),
      volatile=b.stages[target]},{ability=user})
    return factor==0 and (bare or kind==4 and down) and 1 or factor
  end
  local factor=against(one)
  if two~=one then factor=factor*against(two) end
  if factor<=1 and ability==25 and move.category~=0 and move.id~=165 then return 0 end
  return factor
end

local statNames={nil,"attack","defense","speed","spAtk","spDef"}
-- only leaves out the lowered ("up") or the raised ("down") stages, or all.
function Rules.stat(b,mon,i,only)
  local stage=b.stages[mon][i] or 0
  if only=="up" then stage=max(0,stage) elseif only=="down" then stage=min(0,stage) elseif only then stage=0 end
  local weather=Rules.weather(b)
  -- Wonder Room swaps the two defenses themselves, not their stages.
  local raw=Rules.raw(b,mon,b.wonderRoom and (i==3 and 6 or i==6 and 3) or i)
  local value=floor(raw*(2+max(0,stage))/(2+max(0,-stage)))
  local ability,item=Rules.ability(b,mon),Rules.held(b,mon)
  if i==4 then
    if Moves.side(b,mon).tailwind then value=value*2 end
    if ability==33 and weather=="rain" or ability==34 and weather=="sun"
      or ability==146 and weather=="sand" then value=value*2 end
    if item==115 then value=floor(value*1.5) elseif item==106 then value=floor(value/2) end
    if mon.status and ability==95 then value=floor(value*1.5)
    elseif mon.status==1 then value=floor(value/4) end
  elseif i==2 then
    if ability==37 or ability==74 then value=value*2 end
    if item==55 then value=floor(value*1.5) end
    if ability==62 and mon.status then value=floor(value*1.5)
    elseif mon.status==4 then value=floor(value/2) end
  elseif i==5 and item==125 then value=floor(value*1.5)
  elseif i==3 and ability==63 and mon.status then value=floor(value*1.5)
  elseif i==6 and weather=="sand" and is(b,mon,5) then value=floor(value*1.5) end
  value=Talents.stat(b,mon,i,value)
  return max(1,DSStatus.penalty(mon,statNames[i],Gear.stat(b,mon,i,value)))
end

function Rules.priority(b,mon,move)
  local p=move.priority
  if move.category==0 and Rules.ability(b,mon)==158 then p=p+1 end
  return p+HeldItems.priority(b,mon)
end

-- Chip Away and Sacred Sword
local function blunt(move) return move.effect==303 end

function Rules.accurate(b,source,target,move)
  local one,other=Rules.ability(b,source),Rules.ability(b,target)
  local s,t=b.stages[source],b.stages[target]
  if one==99 or other==99 or s.aim and s.aim.at==target then return true end
  local aimed=source~=target and Rules.aimed(move)
  if aimed and not Moves.reach(b,target,move) then return false end
  if move.effect==38 then return chance(move.accuracy+source.level-target.level) end
  local weather=Rules.weather(b)
  local storm=move.effect==152 or move.effect==337
  if move.accuracy==0 or move.accuracy>100 or storm and weather=="rain"
    or move.effect==260 and weather=="hail" or aimed and t.telekinesis then return true end
  other=Rules.against(b,source,target)
  local acc=other==109 and 0 or s[7] or 0
  local eva=(one==109 or blunt(move)) and 0 or t[8] or 0
  if (t.identified or t.eyed or one==51) and eva>0 then eva=0 end
  local stage=max(-6,min(6,acc-eva))
  local pct=(storm and weather=="sun" and 50 or move.accuracy)*(3+max(0,stage))/(3+max(0,-stage))
  if one==14 then pct=pct*1.3 end
  if one==55 and move.category==1 then pct=pct*0.8 end
  if b.gravity then pct=pct*5/3 end
  return chance(HeldItems.accuracy(b,source,target,Talents.accuracy(b,source,target,move,pct)))
end

-- ------- critical hits

-- One in so many, by stage.
local odds={[0]=16,8,4,3,2}
function Rules.critical(b,source,target,move)
  local ability=Rules.against(b,source,target)
  if ability==4 or ability==75 or Moves.side(b,target).luckyChant or b.kind=="tutorial" then return false end
  local stage=move.crit or 0
  if stage>=6 then return true end -- Storm Throw and Frost Breath
  if b.stages[source].focus then stage=stage+2 end
  if Rules.ability(b,source)==105 then stage=stage+1 end
  stage=stage+HeldItems.critical(b,source)
  return dice(odds[min(4,stage)])==1
end

-- The two stats an attack compares. A critical hit takes no notice of what
-- holds the user back or protects the target.
function Rules.offense(b,source,target,move,critical)
  local special=move.category==2
  local mon=move.effect==297 and target or source -- Foul Play
  local only=Rules.against(b,source,target)==109 and "none" or critical and "up"
  return Rules.stat(b,mon,special and 5 or 2,only)
end
function Rules.defense(b,source,target,move,critical)
  local special=move.category==2 and move.effect~=282 -- Psyshock, Psystrike and Secret Sword
  local only=(blunt(move) or Rules.ability(b,source)==109) and "none" or critical and "down"
  return Rules.stat(b,target,special and 6 or 3,only)
end

local boost={[57]=6,[68]=8,[72]=4,[73]=5,[74]=11,[75]=16,[76]=1,[77]=12,[78]=10,
  [79]=2,[80]=3,[81]=14,[82]=7,[83]=13,[84]=9,[85]=15,[86]=0}
local pinch={[65]=11,[66]=9,[67]=10,[68]=6}
function Rules.power(b,source,target,move,factor)
  local power=Moves.power(b,source,target,move)
  local ability=Rules.ability(b,source)
  local item,amount=Rules.held(b,source)
  if pinch[ability]==move.kind and source.hp*3<=source.maxHp or ability==101 and power<=60 then power=power*1.5 end
  if b.waterSport and move.kind==9 or b.mudSport and move.kind==12 then power=power/3 end
  local weather,s=Rules.weather(b),b.stages[source]
  if weather=="sun" or weather=="rain" then
    if move.kind==9 then power=power*(weather=="sun" and 1.5 or 0.5)
    elseif move.kind==10 then power=power*(weather=="rain" and 1.5 or 0.5) end
  end
  if s.charged and move.kind==12 then power=power*2 end
  if s.helped then power=power*1.5^s.helped end
  if s.hasty then power=power*1.5 end -- Me First
  power=HeldItems.power(b,source,Talents.power(b,source,target,move,power))
  if boost[item]==move.kind or item==94 and move.category==1 or item==95 and move.category==2
      or item==96 and factor>1 or item==98 then power=power*(100+amount)/100 end
  if Rules.against(b,source,target)==47 and (move.kind==9 or move.kind==14) then power=power/2 end
  power=Gear.power(b,source,target,move,power,factor)
  return max(1,floor(power))
end

function Rules.limitDamage(b,mon,amount,source)
  local item=Rules.held(b,mon)
  if amount<mon.hp then return amount end
  if mon.hp==mon.maxHp then
    if Rules.against(b,source,mon)==5 then
      b.stages[mon].hung={"sturdy"}
      return mon.hp-1
    end
    if item==103 then
      b.stages[mon].hung={"hungOn",mon.item}
      Gear.spend(b,mon)
      return mon.hp-1
    end
  end
  local id=HeldItems.clings(b,mon)
  if not id then return amount end
  b.stages[mon].hung={"hungOn",id}
  return mon.hp-1
end

-- line is the first number of another message, with what else goes into it.
function Rules.heal(b,mon,amount,line,...)
  if mon.hp<=0 or mon.hp>=mon.maxHp or b.stages[mon] and b.stages[mon].healBlock then return false end
  local old=mon.hp
  mon.hp=min(mon.maxHp,old+max(1,floor(amount)))
  local effect={kind="heal",target=mon,old=old}
  if line then b:say(Lines.text(b,line,mon,...),effect) else b:notify(mon,387,effect) end
  return true
end

-- HP lost to anything but an attack.
function Rules.hurt(b,mon,amount,line,...)
  if mon.hp<=0 then return end
  local old=mon.hp
  mon.hp=max(0,old-max(1,floor(amount)))
  if line then b:say(Lines.text(b,line,mon,...),{kind="drain",target=mon,old=old}) end
  Rules.berry(b,mon)
end

local function clear(mon)
  mon.status,mon.sleepTurns=nil,nil
  DSStatus.cure(mon)
end
function Rules.berry(b,mon) return HeldItems.check(b,mon) end

local prevent={[1]=7,[2]=15,[3]=40,[4]=41,[5]=17}
local onset={273,306,288,255,234,237}
-- Whether one of the five conditions can take hold.
function Rules.canAfflict(b,mon,kind,source)
  local ability=Rules.against(b,source,mon)
  if mon.hp<=0 or mon.status or DSStatus.of(mon) or ability==prevent[kind] or kind==2 and ability==72
    or ability==102 and Rules.weather(b)=="sun"
    or kind==3 and (is(b,mon,14) or Rules.weather(b)=="sun") or kind==4 and is(b,mon,9)
    or kind==5 and (is(b,mon,3) or is(b,mon,8)) then return false end
  if kind==2 then
    for _,one in ipairs(Rules.field(b)) do
      local lock=b.stages[one] and b.stages[one].lock
      if lock and lock.kind=="uproar" and one.hp>0 then return false end
    end
  end
  return true
end

local function afflict(b,mon,kind,move,source)
  local stages=b.stages[mon]
  local ability=Rules.against(b,source,mon)
  if kind==6 then
    if stages.confused or ability==20 then return false end
    stages.confused=dice(1,4)
    b:notify(mon,345)
  elseif kind>=1 and kind<=5 then
    if not Rules.canAfflict(b,mon,kind,source) then return false end
    mon.status=kind==5 and move.minTurns==15 and 6 or kind
    if kind==2 then
      mon.sleepTurns=dice(1,3)
      if ability==48 then mon.sleepTurns=floor(mon.sleepTurns/2) end
    end
    if mon.status==6 then stages.toxic=0 end
    b:notify(mon,onset[mon.status])
    if kind==3 and require("src.core.game5.Progression").land(b.data,mon) then b:notify(mon,222) end
    DSHooks.statusInflicted(b,mon,mon.status,source)
    if ability==28 and source and source~=mon and kind~=2 and kind~=3 and Rules.canAfflict(b,source,kind,mon) then
      Talents.show(b,mon)
      afflict(b,source,kind,{minTurns=move.minTurns})
    end
  else return false end
  Rules.berry(b,mon)
  return true
end

Rules.afflict=afflict
function Rules.cure(b,mon)
  clear(mon)
  if b.stages[mon] then b.stages[mon].toxic,b.stages[mon].nightmare=nil,nil end
end

function Rules.opposite(mon,other)
  return mon.gender~=nil and other.gender~=nil and mon.gender~=other.gender
end
function Rules.canLove(b,source,target)
  return target.hp>0 and Rules.opposite(source,target) and not b.stages[target].love
    and Rules.against(b,source,target)~=12
end
function Rules.love(b,source,target)
  b.stages[target].love=source
  Lines.tell(b,"inLove",target)
  if Rules.held(b,target)==102 and Rules.canLove(b,target,source) then -- Destiny Knot
    b.stages[source].love=target
    Lines.tell(b,330,source,Lines.item(b,target.item))
    Rules.berry(b,source)
  end
  Rules.berry(b,target)
  return true
end

HeldItems=require("src.core.game5.battle.HeldItems")(Rules)
Moves=require("src.core.game5.battle.MoveEffects")(Rules,afflict,is,HeldItems)
function Rules.guarded(b,mon) return Moves.side(b,mon).safeguard~=nil end

-- The chance of an added effect, if the target lets it through.
function Rules.comes(b,source,target,percent)
  if target.hp<=0 or Rules.against(b,source,target)==19 or b.stages[target].subHit then return false end
  if Rules.ability(b,source)==125 then return false end
  return chance(Rules.ability(b,source)==32 and percent<100 and min(100,percent*2) or percent)
end

-- Whether a hit makes its target flinch.
function Rules.flinches(b,source,target,move)
  local own=(move.flinch or 0)>0
  local percent=own and move.flinch or HeldItems.flinch(b,source)
  if percent==0 or target.hp<=0 or Rules.against(b,source,target)==39 then return false end
  if own and Rules.ability(b,source)==125 or Rules.against(b,source,target)==19 then return false end
  if Rules.ability(b,source)==32 then percent=percent*2 end
  return dice(100)<=percent
end

local function bound(b,mon,early)
  local can,texts=DSStatus.beforeMove(b,mon,early)
  for _,text in ipairs(texts or {}) do b:say(text) end
  return not can
end

-- Snore and Sleep Talk
local drowsy={[92]=true,[97]=true}
function Rules.canAct(b,mon,move)
  local s=b.stages[mon]
  if bound(b,mon,true) then return false end
  if mon.status==2 then
    if (mon.sleepTurns or 0)>0 then
      mon.sleepTurns=mon.sleepTurns-1
      b:notify(mon,309)
      if not (move and drowsy[move.effect]) then return false end
    else
      Rules.cure(b,mon)
      b:notify(mon,312)
    end
  elseif mon.status==3 then
    if not (move and Rules.flag(move,"thaws")) and not chance(20) then b:notify(mon,291) return false end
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
  if s.love then
    if not Rules.active(b,s.love) then s.love=nil
    else
      Lines.tell(b,"lovesick",mon,b:label(s.love))
      if chance(50) then Lines.tell(b,"immobile",mon) return false end
    end
  end
  if Rules.ability(b,mon)==54 then -- Truant
    s.loafs=not s.loafs
    if not s.loafs then Lines.tell(b,"truant",mon) return false end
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

-- item is what raised the stat, if it was one.
function Rules.change(b,source,mon,which,delta,quiet,item)
  local i,ability=statIndex[which],Rules.against(b,source,mon)
  if ability==126 then delta=-delta elseif ability==86 then delta=2*delta end
  if mon~=source and delta<0 and (ability==29 or ability==73 or i==2 and ability==52
      or i==3 and ability==145 or i==7 and ability==51) then
    if not quiet then
      Talents.show(b,mon)
      b:notify(mon,216)
    end
    return false
  end
  if delta<0 and mon~=source and Moves.side(b,mon).mist then
    if not quiet then b:notify(mon,842) end
    return false
  end
  local value=b.stages[mon][i] or 0
  local nextValue=max(-6,min(6,value+delta))
  b.stages[mon][i]=nextValue
  if item and nextValue>value then
    Lines.raised(b,mon,item,which,nextValue-value)
    return true
  end
  local base=(delta>0 and 27 or 90)+21*(min(3,math.abs(delta))-1)
  if nextValue==value then base=delta>0 and 153 or 174 end
  b:notify(mon,base+3*(which-1),{kind="status",target=mon,up=delta>0,changed=nextValue~=value})
  if delta<0 and mon~=source and nextValue<value and ability==128 and Rules.own(b,source)~=Rules.own(b,mon) then -- Defiant
    Talents.show(b,mon)
    Rules.change(b,mon,mon,1,2)
  end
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
  local attack=move.category~=0 and source~=target
  if attack and Talents.forceful(b,source,move) then return changed end
  local shielded=attack and Rules.against(b,source,target)==19 -- Shield Dust
  local lucky=attack and Rules.ability(b,source)==32 and 2 or 1 -- Serene Grace
  if (move.ailment or 0)>0 and not shielded and target.hp>0 and not Moves.side(b,target).safeguard and chance((move.chance or 0)*lucky) then
    if afflict(b,target,move.ailment,move,source) then changed=true end
  end
  local mon=(move.target==7 or move.class==7) and source or target
  if mon.hp==0 then return changed end
  if shielded and mon==target then return changed end
  for _,change in ipairs(move.changes or {}) do
    if change.stat==8 and chance(change.chance*lucky) then -- AncientPower and its kind
      for which=1,5 do
        if Rules.room(b,source,which,change.delta) then Rules.change(b,source,source,which,change.delta) end
      end
      changed=true
    elseif statIndex[change.stat] and chance(change.chance*lucky) then
      Rules.change(b,source,mon,change.stat,change.delta,move.category~=0)
      changed=true
    end
  end
  return changed
end

-- factor is how effective the hit was.
function Rules.afterHit(b,source,target,move,damage,factor,critical)
  local s,t=b.stages[source],b.stages[target]
  local blocked=t.subHit
  Moves.afterHit(b,source,target,move,blocked,damage)
  damage=blocked or damage
  s.dealt=(s.dealt or 0)+damage
  if t.hung then
    Lines.tell(b,t.hung[1],target,t.hung[2] and Lines.item(b,t.hung[2]))
    t.hung=nil
  end
  if (move.drain or 0)>0 and damage>0 then
    local amount=HeldItems.drain(b,source,damage*move.drain/100)
    if Rules.ability(b,target)==64 then Rules.hurt(b,source,amount,"hurt")
    else Rules.heal(b,source,amount) end
  elseif (move.drain or 0)<0 and Rules.ability(b,source)~=69 and Rules.ability(b,source)~=98 then
    source.hp=max(0,source.hp-max(1,floor(damage*-move.drain/100+0.5)))
  end
  if blocked then
    b:notify(target,t.substitute and 791 or 794)
    return
  end
  if move.kind==9 and target.status==3 then clear(target) b:notify(target,294) end
  Moves.landed(b,source,target,move,damage)
  Rules.effects(b,source,target,move)
  if damage>0 then
    s.marks=s.marks or {}
    s.marks[#s.marks+1]=target
    HeldItems.struck(b,source,target,move,factor or 1)
    Talents.struck(b,source,target,move,critical)
  end
  Rules.berry(b,target)
end

-- Once after everyone was hit.
function Rules.finishMove(b,source,move,target)
  local s=b.stages[source]
  Moves.finish(b,source,target,move)
  if move.effect==7 then source.hp=0 end
  HeldItems.finish(b,source,s.dealt or 0)
  if Rules.held(b,source)==98 and Rules.ability(b,source)~=98 and (s.dealt==nil or s.dealt>0)
      and not Talents.forceful(b,source,move) then
    Rules.hurt(b,source,source.maxHp/10,"lifeOrb")
  end
  for _,mon in ipairs(s.marks or {}) do HeldItems.ejects(b,source,mon) end
  s.marks=nil
  Rules.berry(b,source)
end

function Rules.residual(b,mon)
  local s=b.stages[mon]
  s.protect=nil
  if mon.hp==0 then return end
  Moves.residual(b,mon)
  if mon.hp==0 then return end
  local item=Rules.held(b,mon)
  HeldItems.residual(b,mon)
  Talents.residual(b,mon)
  if mon.hp==0 then return end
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
  for _,key in ipairs({"gravity","magicRoom","wonderRoom"}) do
    if b[key] then
      b[key]=b[key]>1 and b[key]-1 or nil
      if not b[key] then Lines.field(b,key.."End") end
    end
  end
  if b.trickRoom then
    b.trickRoom=b.trickRoom-1
    if b.trickRoom<=0 then b.trickRoom=nil end
  end
end

Talents=require("src.core.game5.battle.Talents")(Rules)
Rules.talents,Rules.items=Talents,HeldItems
Moves.extend()

return Rules
