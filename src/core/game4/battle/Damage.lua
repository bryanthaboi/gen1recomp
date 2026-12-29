-- How hard an attack hits. a is the attack (see Effects.lua).
local Abilities = require("src.core.game4.battle.Abilities")
local Field = require("src.core.game4.battle.Field")
local HeldItems = require("src.core.game4.battle.HeldItems")
local Types = require("src.core.game4.battle.Types")
local DSStatus = require("src.mods.DSStatus")
local DSHooks = require("src.mods.DSHooks")
local Damage = {}
local floor, max, min = math.floor, math.max, math.min

-- sLowKickDamageTable, in tenths of a kilogram.
function Damage.byWeight(target)
  for _,row in ipairs({{100,20},{250,40},{500,60},{1000,80},{2000,100}}) do
    if target.weight<=row[1] then return row[2] end
  end
  return 120
end

local magnitudes={{5,10},{15,30},{35,50},{65,70},{85,90},{95,110},{100,150}}
function Damage.magnitude(random)
  local roll=random(100)
  for i,row in ipairs(magnitudes) do if roll<=row[1] then return row[2],i+3 end end
end

-- The order matters: every step rounds down (CalcMoveDamage).
local function power(a)
  local user,target,kind=a.user,a.target,a.kind
  local value=a.power
  if user.volatile.charged and kind==13 then value=value*2 end -- Charge
  if user.volatile.helped then value=floor(value*1.5) end -- Helping Hand
  value=a.move.key and Abilities.technician(user,value) or value
  value=Abilities.softens(a,HeldItems.power(a,value))
  if kind==10 and (target.volatile.water or user.volatile.water)
      or kind==13 and (user.volatile.mud or target.volatile.mud) then
    value=floor(value/2)
  end
  return Abilities.pinch(a,value)
end

-- What stages make of a stat. A critical hit takes no notice of a lowered
-- attack or a raised defense.
local function staged(a,mon,stat,value)
  local stage=Abilities.stage(a,mon,stat)
  if a.critical and (mon==a.user)==(stage<0) then stage=0 end
  return floor(value*(2+max(0,stage))/(2-min(0,stage)))
end

local function calculate(a)
  local user,target=a.user,a.target
  local value=power(a)
  local attack=Abilities.fierce(a,HeldItems.attack(a,Abilities.strong(a,a.attack)))
  local defense=Abilities.tough(a,HeldItems.defense(a,a.defense))
  if a.special and a.weather=="sand" and Types.is(target,5) then defense=floor(defense*15/10) end
  if a.crumbles then defense=floor(defense/2) end -- Explosion
  attack=staged(a,user,a.special and "specialAttack" or "attack",attack)
  defense=max(1,staged(a,target,a.special and "specialDefense" or "defense",defense))
  local base=floor(attack*value*(floor(2*user.level/5)+2)/(50*defense))
  if not a.special and user.status=="burn" and Abilities.of(user)~=Abilities.GUTS then base=floor(base/2) end
  base=Field.damage(a,base) -- screens, several targets and weather
  if user.volatile.kindled and a.kind==10 then base=floor(base*15/10) end
  return base+2
end

-- Hitting oneself in confusion or out of disobedience, before the roll: a
-- Normal attack with a power of 40 that no type makes a difference to.
-- Abilities and items count, but no screen.
function Damage.own(mon,battle,weather)
  return calculate({user=mon,target=mon,battle=battle,weather=weather,opts={},kind=0,power=40,
    move={id=1,key="1",type=0,category=0,power=40},attack=mon.attack,defense=mon.defense,own=true})
end

-- One in 16, 8, 4, 3 or 2.
local odds={[0]=16,8,4,3,2}
function Damage.critical(a)
  local user,effect=a.user,a.effect
  local stage=(user.volatile.focus and 2 or 0)+(effect and effect.critical and 1 or 0)+HeldItems.critical(user)
    +(user.ability==Abilities.SUPER_LUCK and 1 or 0)
  local function roll()
    return a.random(odds[min(4,stage)])==1 and not Abilities.noCritical(a) and (Field.state(a.target).luckyChant or 0)<=0
  end
  if a.estimate then return roll() end
  return DSHooks.crit(a.battle,user,a.move,stage>0,roll)
end

function Damage.basis(a)
  local attack,defense=a.special and "specialAttack" or "attack",a.special and "specialDefense" or "defense"
  a.attack=DSStatus.penalty(a.user,attack,a.user[attack])
  a.defense=DSStatus.penalty(a.target,defense,a.target[defense])
end

-- Fills in a.special, a.kind, a.attack, a.defense and a.power for one hit.
-- a.element is a type that only counts for the strength. Returns
-- false and the message when the effect's power says it fails.
function Damage.ready(a)
  local user,target,effect=a.user,a.target,a.effect
  a.multiple=a.multiple or Types.multiplier(a.move.type,target,user)
  a.special=a.move.category==1
  -- Struggle has the strength of a Normal move, though it has no type.
  a.kind=a.element or not a.move.key and 0 or a.move.type
  Damage.basis(a)
  a.power=a.move.power
  if effect and effect.power then
    local words,id,mon,value
    a.power,words,id,mon,value=effect.power(a,a.power)
    if not a.power then return false,words,id,mon,value end
  end
  return true
end

-- Fills in a.critical and returns the damage of one hit, once Damage.ready
-- has been called. An effect with a damage of its own still uses up
-- the roll.
function Damage.roll(a)
  local user,target,move=a.user,a.target,a.move
  if a.crits==nil then a.critical=not (a.effect and a.effect.damage) and Damage.critical(a) else a.critical=a.crits end
  local damage=calculate(a)
  if a.critical then damage=damage*(Abilities.of(user)==Abilities.SNIPER and 3 or 2) end
  damage=HeldItems.boosts(a,damage)
  if user.volatile.hasty then damage=floor(damage*1.5) end -- Me First
  damage=max(1,floor(damage*(a.effect and a.effect.full and 100 or 84+a.random(16))/100)) -- Spit Up
  if Types.is(user,move.type) then
    damage=floor(damage*(Abilities.of(user)==Abilities.ADAPTABILITY and 20 or 15)/10)
  end
  -- The computer works out the types of an estimate by itself.
  if a.multiple>0 and not a.estimate then damage=Types.weigh(damage,move.type,target,user) end
  damage=HeldItems.settles(a,Abilities.settles(a,damage))
  if a.multiple<1 and Abilities.of(user)==Abilities.TINTED_LENS then damage=damage*2 end
  return a.effect and a.effect.damage and a.effect.damage(a) or damage
end

return Damage
