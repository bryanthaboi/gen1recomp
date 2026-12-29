-- Abilities by number, and what they do to an attack, a condition, the
-- weather or a Pokémon coming in.
local DSStatus = require("src.mods.DSStatus")
local DSHooks=require("src.mods.DSHooks")
local Words = require("src.core.game4.battle.Words")
local Abilities = {
  STURDY=5, DRIZZLE=2, SPEED_BOOST=3, BATTLE_ARMOR=4, DAMP=6, LIMBER=7, SAND_VEIL=8, STATIC=9, VOLT_ABSORB=10,
  WATER_ABSORB=11, OBLIVIOUS=12, CLOUD_NINE=13, COMPOUND_EYES=14, INSOMNIA=15, COLOR_CHANGE=16, IMMUNITY=17,
  FLASH_FIRE=18, SHIELD_DUST=19, OWN_TEMPO=20, SUCTION_CUPS=21, INTIMIDATE=22, SHADOW_TAG=23, ROUGH_SKIN=24,
  WONDER_GUARD=25, LEVITATE=26, EFFECT_SPORE=27, SYNCHRONIZE=28, CLEAR_BODY=29, NATURAL_CURE=30, LIGHTNINGROD=31,
  SERENE_GRACE=32, SWIFT_SWIM=33, CHLOROPHYLL=34, TRACE=36, HUGE_POWER=37, POISON_POINT=38, INNER_FOCUS=39,
  MAGMA_ARMOR=40, WATER_VEIL=41, MAGNET_PULL=42, SOUNDPROOF=43, RAIN_DISH=44, SAND_STREAM=45, PRESSURE=46,
  THICK_FAT=47, EARLY_BIRD=48, FLAME_BODY=49, RUN_AWAY=50, KEEN_EYE=51, HYPER_CUTTER=52, PICKUP=53, TRUANT=54,
  HUSTLE=55, CUTE_CHARM=56, PLUS=57, MINUS=58, FORECAST=59, STICKY_HOLD=60, SHED_SKIN=61, GUTS=62, MARVEL_SCALE=63,
  LIQUID_OOZE=64, OVERGROW=65, BLAZE=66, TORRENT=67, SWARM=68, ROCK_HEAD=69, DROUGHT=70, ARENA_TRAP=71,
  VITAL_SPIRIT=72, WHITE_SMOKE=73, PURE_POWER=74, SHELL_ARMOR=75, AIR_LOCK=76, TANGLED_FEET=77, MOTOR_DRIVE=78,
  RIVALRY=79, STEADFAST=80, SNOW_CLOAK=81, GLUTTONY=82, ANGER_POINT=83, UNBURDEN=84, HEATPROOF=85, SIMPLE=86,
  DRY_SKIN=87, DOWNLOAD=88, IRON_FIST=89, POISON_HEAL=90, ADAPTABILITY=91, SKILL_LINK=92, HYDRATION=93,
  SOLAR_POWER=94, QUICK_FEET=95, NORMALIZE=96, SNIPER=97, MAGIC_GUARD=98, NO_GUARD=99, STALL=100, TECHNICIAN=101,
  LEAF_GUARD=102, KLUTZ=103, MOLD_BREAKER=104, SUPER_LUCK=105, AFTERMATH=106, ANTICIPATION=107, FOREWARN=108,
  UNAWARE=109, TINTED_LENS=110, FILTER=111, SLOW_START=112, SCRAPPY=113, STORM_DRAIN=114, ICE_BODY=115,
  SOLID_ROCK=116, SNOW_WARNING=117, HONEY_GATHER=118, FRISK=119, RECKLESS=120, MULTITYPE=121, FLOWER_GIFT=122,
  BAD_DREAMS=123,
}
local floor, max, min = math.floor, math.max, math.min
-- Data itself needs the abilities.
local function data() return require("src.core.game4.battle.Data") end

-- What Mold Breaker attacks as if it wasn't there.
local fragile = {}
for _,name in ipairs({"BATTLE_ARMOR","CLEAR_BODY","DAMP","DRY_SKIN","FILTER","FLASH_FIRE","FLOWER_GIFT","HEATPROOF",
    "HYPER_CUTTER","IMMUNITY","INNER_FOCUS","INSOMNIA","KEEN_EYE","LEAF_GUARD","LEVITATE","LIGHTNINGROD","LIMBER",
    "MAGMA_ARMOR","MARVEL_SCALE","MOTOR_DRIVE","OBLIVIOUS","OWN_TEMPO","SAND_VEIL","SHELL_ARMOR","SHIELD_DUST",
    "SIMPLE","SNOW_CLOAK","SOLID_ROCK","SOUNDPROOF","STICKY_HOLD","STORM_DRAIN","STURDY","SUCTION_CUPS",
    "TANGLED_FEET","THICK_FAT","UNAWARE","VITAL_SPIRIT","VOLT_ABSORB","WATER_ABSORB","WATER_VEIL","WHITE_SMOKE",
    "WONDER_GUARD"}) do
  fragile[Abilities[name]]=true
end
local function breaks(mon)
  return mon.ability==Abilities.MOLD_BREAKER and not (mon.volatile and mon.volatile.suppressed)
end

-- The ability that counts right now. Every rule asks here. The ones about a
-- Pokémon being attacked also name the attacker, whose Mold Breaker may take
-- no notice of it. Gastro Acid leaves none, and nobody levitates with roots,
-- under Gravity or with an Iron Ball.
function Abilities.of(mon,attacker)
  local volatile,ability=mon.volatile,mon.ability
  if volatile and volatile.suppressed then return 0 end
  if attacker and attacker~=mon and fragile[ability] and breaks(attacker) then return 0 end
  if ability==Abilities.LEVITATE then
    local field=mon.side and mon.side.field
    local ball=mon.holds and not (volatile and volatile.embargo) and (DSHooks.held(mon,mon.holds,106) or {}).effect==106
    if volatile and volatile.rooted or field and (field.gravity or 0)>0 or ball then return 0 end
  end
  return ability
end

-- Cloud Nine and Air Lock suppress the weather for both sides.
function Abilities.calms(mon)
  local ability=Abilities.of(mon)
  return mon.hp>0 and (ability==Abilities.CLOUD_NINE or ability==Abilities.AIR_LOCK)
end
function Abilities.weather(weather,a,b)
  if weather and not Abilities.calms(a) and not Abilities.calms(b) then return weather end
end

local immune = {
  burn={[Abilities.WATER_VEIL]=true},paralyze={[Abilities.LIMBER]=true},
  sleep={[Abilities.INSOMNIA]=true,[Abilities.VITAL_SPIRIT]=true},
  confusion={[Abilities.OWN_TEMPO]=true},love={[Abilities.OBLIVIOUS]=true},
  poison={[Abilities.IMMUNITY]=true},toxic={[Abilities.IMMUNITY]=true},
  freeze={[Abilities.MAGMA_ARMOR]=true},
}
-- In the sun Leaf Guard keeps off what stays on a Pokémon.
function Abilities.prevents(mon,condition,user,weather)
  local ability=Abilities.of(mon,user)
  if ability==Abilities.LEAF_GUARD then
    return weather=="sun" and condition~="confusion" and condition~="love" and condition~="freeze"
  end
  return immune[condition]~=nil and immune[condition][ability]==true
end

-- The message when something keeps others from lowering a stat.
function Abilities.keepsStat(mon,stat,user)
  local ability,side=Abilities.of(mon,user),mon.side
  if side and (side.state.mist or 0)>0 then return 273 end
  if ability==Abilities.CLEAR_BODY or ability==Abilities.WHITE_SMOKE then return 669 end
  if stat=="accuracy" and ability==Abilities.KEEN_EYE or stat=="attack" and ability==Abilities.HYPER_CUTTER then
    return 704
  end
end

-- ------- during an attack (a is the attack, see Effects.lua)

local sounds={[45]=true,[46]=true,[47]=true,[48]=true,[103]=true,[173]=true,[253]=true,[304]=true,[319]=true,[320]=true,[405]=true,[448]=true}
function Abilities.deaf(mon,move,user)
  return sounds[move.id]==true and Abilities.of(mon,user)==Abilities.SOUNDPROOF
end

function Abilities.damp(user,target)
  return Abilities.of(user)==Abilities.DAMP and user or Abilities.of(target,user)==Abilities.DAMP and target or nil
end

-- sHitChanceTable: what the accuracy stages of both together leave of 100.
local odds={[0]={33,100},{36,100},{43,100},{50,100},{60,100},{75,100},{1,1},{133,100},{166,100},{2,1},{233,100},
  {133,50},{3,1}}
-- BattleSystem_CheckMoveHit as far as the abilities go. Every step rounds
-- down. HeldItems.aim has the rest.
function Abilities.chance(a,value)
  local user,target,state=a.user,a.target,a.target.volatile
  local one,other=Abilities.of(user),Abilities.of(target,user)
  local up,down=user.stages.accuracy or 0,target.stages.evasion or 0
  if one==Abilities.SIMPLE then up=2*up end
  if other==Abilities.SIMPLE then down=2*down end
  if other==Abilities.UNAWARE then up=0 end
  if one==Abilities.UNAWARE then down=0 end
  -- Foresight and Miracle Eye see through a raised evasion.
  if (state.identified or state.eyed) and down>0 then down=0 end
  local row=odds[max(0,min(12,6+up-down))]
  value=floor(value*row[1]/row[2])
  if one==Abilities.COMPOUND_EYES then value=floor(value*130/100) end
  if a.weather=="sand" and other==Abilities.SAND_VEIL or a.weather=="hail" and other==Abilities.SNOW_CLOAK then
    value=floor(value*80/100)
  end
  if a.weather=="fog" then value=floor(value*6/10) end
  if one==Abilities.HUSTLE and a.move.category==0 then value=floor(value*80/100) end
  if other==Abilities.TANGLED_FEET and (state.confused or 0)>0 then value=floor(value*50/100) end
  return value
end

function Abilities.certain(a)
  local aim=a.user.volatile.aim
  return Abilities.of(a.user)==Abilities.NO_GUARD or Abilities.of(a.target)==Abilities.NO_GUARD
    or aim~=nil and aim.at==a.target
end

local function drink(a)
  local target=a.target
  if target.hp>=target.maxHp then
    return "No effect.",Words.ability(a.opts.cart,638,target,a.move.name),target
  end
  target.hp=min(target.maxHp,target.hp+max(1,floor(target.maxHp/4)))
  return "No damage.",Words.ability(a.opts.cart,635,target),target
end

-- The abilities that take in an attack of one type (CheckAbilityImmunity).
-- Volt Absorb and Motor Drive take status moves too, Water Absorb and Dry
-- Skin only attacks. Will-O-Wisp (effect 167) is the only status move that
-- feeds Flash Fire.
-- A move that isn't aimed at anyone else is no food for the opponent, even
-- where a single battle has it as the target.
local homely={[1]=true,[16]=true,[32]=true,[64]=true,[256]=true,[512]=true}
function Abilities.takes(a)
  local target,move=a.target,a.move
  if target==a.user or homely[move.target] then return end
  local ability,kind,attack=Abilities.of(target,a.user),move.type,move.category~=2
  if ability==Abilities.VOLT_ABSORB and kind==13
      or (ability==Abilities.WATER_ABSORB or ability==Abilities.DRY_SKIN) and kind==11 and attack then return drink(a) end
  if ability==Abilities.MOTOR_DRIVE and kind==13 then
    if (target.stages.speed or 0)>=6 then
      return "No effect.",Words.ability(a.opts.cart,638,target,move.name),target
    end
    target.stages.speed=(target.stages.speed or 0)+1
    return "No damage.",Words.ability(a.opts.cart,622,target,data().statName(a.opts.cart,"speed")),target
  end
  if ability==Abilities.FLASH_FIRE and kind==10 and target.status~="freeze" and (attack or move.effect==167) then
    if target.volatile.kindled then return "No effect.",714,target end
    target.volatile.kindled=true
    return "No effect.",656,target
  end
end

-- What makes Ground moves miss.
function Abilities.untouched(a)
  local target=a.target
  if a.move.type~=4 then return end
  if Abilities.of(target,a.user)==Abilities.LEVITATE then return "Missed!",21,target end
  if target.volatile.risen and require("src.core.game4.battle.Types").multiplier(4,target,a.user)==0 then
    return "Missed!",{id=1036,names={target.name,Words.moveName(a.opts.cart,393)},of=target},target
  end
end

-- Wonder Guard lets through what is super effective and what has no type.
function Abilities.guarded(a)
  if a.move.key and a.move.type>=0 and Abilities.of(a.target,a.user)==Abilities.WONDER_GUARD
      and a.target~=a.user and a.multiple<=1 then
    return "No effect.",Words.ability(a.opts.cart,18,a.target),a.target
  end
end

-- ------- damage. Damage.lua asks these in the order of CalcMoveDamage.

function Abilities.technician(user,power)
  return Abilities.of(user)==Abilities.TECHNICIAN and power<=60 and floor(power*1.5) or power
end

-- Thick Fat, before what the field does.
function Abilities.softens(a,power)
  local kind=a.kind
  if Abilities.of(a.target,a.user)==Abilities.THICK_FAT and (kind==10 or kind==15) then return floor(power/2) end
  return power
end

-- Overgrow, Blaze, Torrent and Swarm boost only their associated type.
local pinchType = {[Abilities.OVERGROW]=12,[Abilities.BLAZE]=10,[Abilities.TORRENT]=11,[Abilities.SWARM]=6}
local fists={[4]=true,[5]=true,[7]=true,[8]=true,[9]=true,[146]=true,[183]=true,[223]=true,[264]=true,[309]=true,
  [325]=true,[327]=true,[359]=true,[409]=true,[418]=true}
-- And everything after that. A Pokémon without gender has no rivals.
function Abilities.pinch(a,power)
  local user,target,kind=a.user,a.target,a.kind
  local one,other=Abilities.of(user),Abilities.of(target,user)
  if pinchType[one]==kind and user.hp<=floor(user.maxHp/3) then power=floor(power*1.5) end
  if other==Abilities.HEATPROOF and kind==10 then power=floor(power/2) end
  if other==Abilities.DRY_SKIN and kind==10 then power=floor(power*125/100) end
  if one==Abilities.RIVALRY then
    local mine,theirs=user.gender,target.gender
    if (mine==0 or mine==1) and (theirs==0 or theirs==1) then power=floor(power*(mine==theirs and 125 or 75)/100) end
  end
  if one==Abilities.IRON_FIST and fists[a.move.id] then power=floor(power*12/10) end
  return power
end

-- Slow Start holds its owner back for five turns.
function Abilities.sluggish(mon,battle)
  local since=mon.volatile.paced and mon.volatile.paced.slow
  return Abilities.of(mon)==Abilities.SLOW_START and battle~=nil and since~=nil and battle.turns-1-since<5
end
-- Truant's owner moves every second turn, first when it has just come in.
function Abilities.loafs(mon,battle)
  local since=mon.volatile.paced and mon.volatile.paced.truant
  return Abilities.of(mon)==Abilities.TRUANT and battle~=nil and since~=nil and since%2~=(battle.turns-1)%2
end

local function cheered(battle,mon,ability)
  local partner=battle and battle:_partner(mon)
  return partner~=nil and Abilities.of(partner)==ability
end
local function flowers(a,mon,attacker)
  if a.weather~="sun" then return false end
  if Abilities.of(mon,attacker)==Abilities.FLOWER_GIFT then return true end
  local partner=a.battle and a.battle:_partner(mon)
  return partner~=nil and Abilities.of(partner,attacker)==Abilities.FLOWER_GIFT
end

-- What the user's ability makes of its Attack or Special Attack, before and
-- after what it holds.
function Abilities.strong(a,value)
  local ability=Abilities.of(a.user)
  if a.special then return value end
  if ability==Abilities.HUGE_POWER or ability==Abilities.PURE_POWER then value=value*2 end
  if Abilities.sluggish(a.user,a.battle) then value=floor(value/2) end
  return value
end
function Abilities.fierce(a,value)
  local user=a.user
  local ability=Abilities.of(user)
  if a.special then
    if ability==Abilities.PLUS and cheered(a.battle,user,Abilities.MINUS)
        or ability==Abilities.MINUS and cheered(a.battle,user,Abilities.PLUS) then value=floor(value*15/10) end
    if a.weather=="sun" and ability==Abilities.SOLAR_POWER then value=floor(value*15/10) end
    return value
  end
  if ability==Abilities.HUSTLE then value=floor(value*15/10) end
  if ability==Abilities.GUTS and user.status then value=floor(value*15/10) end
  if flowers(a,user) then value=floor(value*15/10) end
  return value
end
-- And the target's of its Defense or Special Defense.
function Abilities.tough(a,value)
  if a.special then return flowers(a,a.target,a.user) and floor(value*15/10) or value end
  if Abilities.of(a.target,a.user)==Abilities.MARVEL_SCALE and a.target.status then return floor(value*15/10) end
  return value
end

-- The stage of a stat of mon that counts. Its own Simple doubles it, and the
-- other one's Unaware disregards it.
function Abilities.stage(a,mon,stat)
  local stage,other=mon.stages[stat] or 0,mon==a.user and a.target or a.user
  if Abilities.of(mon,a.user)==Abilities.SIMPLE then stage=max(-6,min(6,2*stage)) end
  if Abilities.of(other,a.user)==Abilities.UNAWARE then return 0 end
  return stage
end

function Abilities.noCritical(a)
  local ability=Abilities.of(a.target,a.user)
  return ability==Abilities.SHELL_ARMOR or ability==Abilities.BATTLE_ARMOR
end

-- After the types are settled.
function Abilities.settles(a,damage)
  local other=Abilities.of(a.target,a.user)
  if a.multiple>1 and (other==Abilities.FILTER or other==Abilities.SOLID_ROCK) then
    damage=max(1,floor(damage*3/4))
  end
  return damage
end

-- ------- after a hit

-- What touching the target does to the attacker (CheckAbilityEffectOnHit).
local touch={
  [Abilities.STATIC]={"paralyze"},[Abilities.POISON_POINT]={"poison"},[Abilities.FLAME_BODY]={"burn"},
  [Abilities.EFFECT_SPORE]={"poison","paralyze","sleep"},
}
local caught={paralyze=123,poison=66,burn=88,sleep=50}
-- "{by}'s {ability} ... {on}". on is also who shows it (see Pages.lua).
local function named(cart,id,by,on)
  return {id=id,of={by,on},on=on,names={by.name,Words.abilityName(cart,by.ability),on.name}}
end

function Abilities.touched(a)
  local Ailments=require("src.core.game4.battle.Ailments")
  local user,target,random,cart=a.user,a.target,a.random,a.opts.cart
  local ability,move=Abilities.of(target),a.move
  if a.damage<=0 or user==target then return end
  if ability==Abilities.COLOR_CHANGE and target.hp>0 and move.key and move.power>0 and move.type>=0
      and not (target.primary==move.type or target.secondary==move.type) then
    target.volatile.born=target.volatile.born or {target.primary,target.secondary}
    target.primary,target.secondary=move.type,move.type
    return "Its type changed.",Words.ability(cart,641,target,cart and data().message(cart,735,move.type) or ""),target
  end
  if not move.contact then return end
  local row=touch[ability]
  if row then
    if user.hp<=0 or user.status or random(100)>30 then return end
    local kind=row[row[2] and random(3) or 1]
    if not Ailments.afflict(user,kind,random,nil,"touch",a.weather) then return end
    a.mirror={user,target}
    return "The attacker fell ill.",caught[kind],target
  elseif ability==Abilities.CUTE_CHARM then
    if target.hp<=0 or user.hp<=0 or user.volatile.infatuated or random(100)>30
        or not Ailments.opposite(target,user) or Abilities.prevents(user,"love") then return end
    user.volatile.infatuated=target
    a.charmed={user,target}
    return "Infatuated.",707,target
  end
  if user.hp<=0 or Abilities.of(user)==Abilities.MAGIC_GUARD then return end
  local part=ability==Abilities.ROUGH_SKIN and 8
    or ability==Abilities.AFTERMATH and target.hp<=0 and not Abilities.damped(a) and 4
  if part then
    user.hp=max(0,user.hp-max(1,floor(user.maxHp/part)))
    return user.name.." was hurt.",named(cart,part==8 and 672 or 1099,target,user),target
  end
end

-- Whether anyone keeps things from blowing up.
function Abilities.damped(a)
  for _,mon in ipairs(a.battle and a.battle:mons() or {a.user,a.target}) do
    if mon.hp>0 and Abilities.of(mon)==Abilities.DAMP then return true end
  end
  return false
end

-- Synchronize hands a condition on. a.mirror has who got it and who gave it.
-- Bad poison comes back as the ordinary one. Nothing is said when it can't.
local contagious={poison="poison",toxic="poison",burn="burn",paralyze="paralyze"}
function Abilities.echo(a)
  local pair=a.mirror
  a.mirror=nil
  if not pair or Abilities.of(pair[1])~=Abilities.SYNCHRONIZE or pair[1]==pair[2] then return end
  local mon,other=pair[1],pair[2]
  local kind=contagious[mon.status]
  if kind and require("src.core.game4.battle.Ailments").afflict(other,kind,a.random,nil,"touch",a.weather) then
    return "The other one fell ill too.",named(a.opts.cart,caught[kind],mon,other),mon
  end
end

-- ------- who is hit, and what it costs

-- Lightningrod and Storm Drain draw a move with a single target. Returns who
-- it goes to, if that isn't the one it was for. move has its type by then.
local rods={[13]=Abilities.LIGHTNINGROD,[11]=Abilities.STORM_DRAIN}
function Abilities.draws(battle,user,target,move)
  local rod=rods[Abilities.of(user)==Abilities.NORMALIZE and 0 or move.type]
  if not rod or (move.target or 0)~=0 and move.target~=2 or breaks(user) or not battle.double then return end
  for _,mon in ipairs(battle:mons(battle:isAlly(user) and 2 or 1)) do if mon.volatile.followed then return end end
  for _,mon in ipairs(battle:_bySpeed()) do
    if mon~=user and Abilities.of(mon)==rod then return mon~=target and mon or nil end
  end
end

-- How much PP a move takes. Pressure adds one for everyone it is aimed at.
function Abilities.cost(battle,user,target,move)
  local t,cost=move.target or 0,1
  local function presses(mon) return mon.hp>0 and Abilities.of(mon)==Abilities.PRESSURE end
  local list
  if move.effect==192 or t==4 or t==128 then
    list=battle and battle:mons(battle:isAlly(user) and 2 or 1) or {target}
  elseif t==8 or t==64 then list=battle and battle:mons() or {target}
  elseif t==16 or t==32 or t==256 or t==512 then return cost
  else list={target} end
  for _,mon in ipairs(list) do if mon~=user and presses(mon) then cost=cost+1 end end
  return cost
end

-- ------- coming and going

-- What these bring stays until something else changes it: weather, message.
Abilities.bring={[Abilities.DRIZZLE]={"rain",619},[Abilities.SAND_STREAM]={"sand",695},
  [Abilities.DROUGHT]={"sun",698},[Abilities.SNOW_WARNING]={"hail",701}}

-- Another ability, for as long as it stays out.
function Abilities.change(mon,ability)
  mon.bornAbility=mon.bornAbility or mon.ability
  mon.ability=ability
end

-- Natural Cure counts whether it is its own or was given to it.
function Abilities.left(mon)
  local cure=Abilities.NATURAL_CURE
  if mon.hp>0 and (mon.ability==cure or mon.bornAbility==cure) then
    mon.status,mon.sleep=nil,nil
    DSStatus.cure(mon)
  end
  if mon.bornAbility then mon.ability,mon.bornAbility=mon.bornAbility,nil end
  if mon.tricked then mon.attack,mon.defense,mon.tricked=mon.defense,mon.attack,nil end -- Power Trick
end

return Abilities
