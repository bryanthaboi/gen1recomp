-- What abilities and items do as soon as someone has come out, or has got
-- another ability (TryAbilityOnEntry). The cartridge goes through its steps
-- after every move, too: each has all Pokémon in it, the fastest first, before
-- the next one begins. Every Pokémon says each thing once for as long as it is
-- out. mon.volatile.known has what it has said.
local DSHooks=require("src.mods.DSHooks")
local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Binary = require("src.import.gen5.Binary")
local Data = require("src.core.game4.battle.Data")
local Effects = require("src.core.game4.battle.Effects")
local Field = require("src.core.game4.battle.Field")
local Forms = require("src.core.game4.Forms")
local HeldItems = require("src.core.game4.battle.HeldItems")
local Identity = require("src.core.game4.Identity")
local Stats = require("src.core.game4.battle.Stats")
local Types = require("src.core.game4.battle.Types")
local Words = require("src.core.game4.battle.Words")
local Entry = {}
local floor, max, min = math.floor, math.max, math.min
local GRISEOUS_ORB = 112

-- What starts to count when a Pokémon comes out. The cartridge counts turns
-- when they end, battle.turns goes up as they begin.
function Entry.arrive(battle,mon)
  mon.volatile.arrived=battle.turns
  mon.volatile.paced={truant=battle.turns,slow=battle.turns}
end
-- Transform makes it all new.
function Entry.again(battle,mon)
  if not battle then return end
  mon.volatile.known=nil
  mon.volatile.paced={truant=battle.turns-1,slow=battle.turns}
end

local function once(mon,what)
  local known=mon.volatile.known or {}
  mon.volatile.known=known
  if known[what] then return false end
  known[what]=true
  return true
end

-- The opponents, the fastest first.
local function foes(c,mon)
  local list,own={},c.battle:isAlly(mon)
  for _,foe in ipairs(c.order) do
    if foe.hp>0 and c.battle:isAlly(foe)~=own and c.battle:position(foe) then list[#list+1]=foe end
  end
  return list
end
local function named(c,id,mon,...) return Words.ability(c.cart,id,mon,...) end

-- ------- one step each. mon is somebody who can fight and has the ability.

-- An ability that can't be copied is passed over.
local untraced={[Abilities.FORECAST]=true,[Abilities.TRACE]=true,[Abilities.MULTITYPE]=true,[0]=true}
local function trace(c,mon)
  local list={}
  for _,foe in ipairs(foes(c,mon)) do if not untraced[foe.ability] then list[#list+1]=foe end end
  local foe=#list>1 and list[c.random(#list)] or list[1]
  if not foe or mon.holds and mon.holds.id==GRISEOUS_ORB or not once(mon,"trace") then return end
  Abilities.change(mon,foe.ability)
  c.say({id=679,of={mon,foe},names={mon.name,foe.name,Words.abilityName(c.cart,foe.ability)}},mon)
end

local function call(c,mon,ability)
  local battle,bring=c.battle,Abilities.bring[ability]
  if not once(mon,"weather") or battle.weather==bring[1] and not battle.field.weatherTurns then return end
  battle.weather,battle.field.weatherTurns=bring[1],nil
  c.say(named(c,bring[2],mon),mon)
end

local function intimidate(c,mon)
  if not once(mon,"intimidate") then return end
  local own=Words.abilityName(c.cart,mon.ability)
  for _,foe in ipairs(foes(c,mon)) do
    if not foe.volatile.substitute then
      local id=Abilities.keepsStat(foe,"attack",mon)
      if id==273 then c.say(273,foe)
      elseif id then
        c.say({id=727,of={foe,mon},names={foe.name,Words.abilityName(c.cart,foe.ability),mon.name,own}},foe)
      elseif (foe.stages.attack or 0)>-6 then
        foe.stages.attack=(foe.stages.attack or 0)-1
        c.say({id=662,of={mon,foe},names={mon.name,own,foe.name,Data.statName(c.cart,"attack")}},foe)
      end
    end
  end
end

-- Goes for the weaker spot of all opponents together: Attack if their Defense
-- is the lower one, or else Special Attack.
local function download(c,mon)
  if not once(mon,"download") then return end
  local defense,special=0,0
  local function counts(foe,stat)
    local stage=foe.stages[stat] or 0
    return floor(foe[stat]*(2+max(0,stage))/(2-min(0,stage)))
  end
  for _,foe in ipairs(foes(c,mon)) do
    if not foe.volatile.substitute then
      defense,special=defense+counts(foe,"defense"),special+counts(foe,"specialDefense")
    end
  end
  if defense+special==0 then return end
  local stat=defense>=special and "specialAttack" or "attack"
  if (mon.stages[stat] or 0)>=6 then return end
  mon.stages[stat]=(mon.stages[stat] or 0)+1
  c.say(named(c,622,mon,Data.statName(c.cart,stat)),mon)
end

-- Shudders at what is super effective, and at one-hit moves of someone who is
-- no lower in level. Those with a fixed damage don't count.
local function anticipate(c,mon)
  if not once(mon,"anticipation") then return end
  for _,foe in ipairs(foes(c,mon)) do
    for _,mv in ipairs(foe.moves) do
      local effect=Effects.of(mv)
      local kind=Abilities.of(foe)==Abilities.NORMALIZE and 0 or mv.type
      local times=Types.multiplier(kind,mon,foe)
      if times>0 and (mv.effect==38 and mon.level<=foe.level
          or times>1 and not (effect and effect.damage)) then
        return c.say({id=1106,of=mon,names={Words.abilityName(c.cart,mon.ability),mon.name}},mon)
      end
    end
  end
end

-- The move with the most power. Some that have none in their record count too.
local answers={[89]=true,[144]=true,[227]=true}
local function forewarn(c,mon)
  if not once(mon,"forewarn") then return end
  local best,most,list=nil,0,foes(c,mon)
  for _,foe in ipairs(list) do
    for _,mv in ipairs(foe.moves) do
      local power=mv.power
      if power==1 then power=mv.effect==38 and 150 or answers[mv.effect] and 120 or 80 end
      if most<power or most==power and power>0 and c.random(2)==2 then best,most=mv,power end
    end
  end
  if not best and #list>0 then
    local foe=list[c.random(#list)]
    best=foe.moves[c.random(max(1,#foe.moves))]
  end
  if best then c.say(named(c,1109,mon,best.name),mon) end
end

local function frisk(c,mon)
  if not once(mon,"frisk") then return end
  local list={}
  for _,foe in ipairs(foes(c,mon)) do if foe.holds then list[#list+1]=foe end end
  local foe=#list>1 and list[c.random(#list)] or list[1]
  if foe then
    c.say({id=1118,of=mon,names={mon.name,require("src.core.game4.Inventory").name(c.cart,foe.holds.id)}},mon)
  end
end

local function slow(c,mon)
  local since=mon.volatile.paced and mon.volatile.paced.slow
  if not since then return end
  local past=max(0,c.battle.turns-1)-since
  if past<=0 then
    if once(mon,"slow") then c.say(named(c,1112,mon),mon) end
  elseif past==5 and once(mon,"quick") then c.say(1115,mon) end
end

local function announces(id,what)
  return function(c,mon) if once(mon,what) then c.say(named(c,id,mon),mon) end end
end

-- Says that somebody has changed. was is how it looked until then.
local function changed(c,mon,was) c.say(721,mon,was) end

-- A form with stats and an ability of its own: a Shaymin that freezes folds
-- up for good (subscript 293), and Giratina keeps its Origin Forme only with
-- its orb, never as a copy (296).
local function plain(c,mon)
  local was=Forms.look(mon.species,Forms.of(mon))
  mon.form=0
  local data=Data.mon(c.cart,mon.species,1,nil,{},0)
  mon.ability=(mon.pid or 0)%2==1 and data.secondAbility~=0 and data.secondAbility or data.ability
  mon.primary,mon.secondary=data.primary,data.secondary
  local from=mon
  if mon.volatile.original then
    for _,foe in ipairs(foes(c,mon)) do if foe.species==mon.species then from=foe break end end
  end
  local values=Stats.values(Binary.reader(Forms.personal(c.cart,mon)),from.level,from.ivs or from.iv,from.evs,
    Identity.nature(from))
  for _,stat in ipairs({"attack","defense","speed","specialAttack","specialDefense"}) do mon[stat]=values[stat] end
  changed(c,mon,was)
end
local SHAYMIN, GIRATINA, ARCEUS = 492, 487, 493
local function fold(c,mon)
  if mon.species~=SHAYMIN or Forms.of(mon)~=1 or mon.status~="freeze" or mon.volatile.substitute then return end
  local side,place=c.battle:position(mon)
  local record=side==1 and not mon.volatile.original and c.battle.recordAt and c.battle:recordAt(1,place)
  if record then record.form,record.ability=nil,nil end
  plain(c,mon)
end

-- Castform goes by the weather and Cherrim blooms in the sun
-- (Battler_CheckWeatherFormChange). mon.form is only a number: 1 is Castform
-- in the sun and Cherrim in bloom, 2 Castform in the rain and 3 in the snow.
local CASTFORM, CHERRIM = 351, 421
local shapes={sun={1,10},rain={2,11},hail={3,15}}
local function shape(c,mon)
  if mon.species==GIRATINA and Forms.of(mon)==1
      and (mon.volatile.original or (mon.holds and mon.holds.id)~=GRISEOUS_ORB) then return plain(c,mon) end
  if mon.species==ARCEUS and Abilities.of(mon)==Abilities.MULTITYPE then
    local form,was=Forms.plate(c.cart,mon.holds and mon.holds.id),Forms.of(mon)
    if form==was then return end
    mon.form=form
    return changed(c,mon,Forms.look(ARCEUS,was))
  end
  local weather=Field.weather(c.battle)
  local form,kind=0,0
  if mon.species==CASTFORM and Abilities.of(mon)==Abilities.FORECAST then
    if shapes[weather] then form,kind=shapes[weather][1],shapes[weather][2] end
  elseif mon.species==CHERRIM then form=weather=="sun" and 1 or 0
  else return end
  if form==(mon.volatile.shape or 0) then return end
  local from=Forms.look(mon.species,mon.volatile.shape)
  mon.volatile.shape=form
  if mon.species==CASTFORM then
    mon.volatile.born=mon.volatile.born or {mon.primary,mon.secondary}
    mon.primary,mon.secondary=kind,kind
  end
  changed(c,mon,from)
end

-- An ability gained by a move cures what it would have prevented. Leaf Guard
-- doesn't. Unburden remembers that there was something to carry.
local function shake(c,mon)
  local volatile,kind=mon.volatile,nil
  if mon.holds then volatile.laden=true end
  if Abilities.of(mon)==Abilities.LEAF_GUARD then return end
  if mon.status and Abilities.prevents(mon,mon.status) then kind=mon.status
  elseif (volatile.confused or 0)>0 and Abilities.prevents(mon,"confusion") then kind="confusion"
  elseif volatile.infatuated and Abilities.prevents(mon,"love") then kind="love" end
  if not kind then return end
  if kind=="confusion" then volatile.confused=nil elseif kind=="love" then volatile.infatuated=nil
  else Ailments.cure(mon) end
  c.say({id=740,of=mon,names={mon.name,Words.condition(c.cart,kind),Words.abilityName(c.cart,mon.ability)}},mon)
end

-- Steadfast speaks up after its owner has lost its turn (Rules.lua).
local function steady(c,mon)
  if not mon.volatile.steadied then return end
  mon.volatile.steadied=nil
  c.say(named(c,622,mon,Data.statName(c.cart,"speed")),mon)
end

local function only(ability,fn)
  return function(c,mon) if Abilities.of(mon)==ability then fn(c,mon) end end
end
local steps={
  fold,
  steady,
  only(Abilities.TRACE,trace),
  function(c,mon)
    local ability=Abilities.of(mon)
    if Abilities.bring[ability] then call(c,mon,ability) end
  end,
  only(Abilities.INTIMIDATE,intimidate),
  only(Abilities.DOWNLOAD,download),
  only(Abilities.ANTICIPATION,anticipate),
  only(Abilities.FOREWARN,forewarn),
  only(Abilities.FRISK,frisk),
  only(Abilities.SLOW_START,slow),
  only(Abilities.MOLD_BREAKER,announces(1087,"mold")),
  only(Abilities.PRESSURE,announces(1238,"pressure")),
  shape,
  -- Amulet Coin and Luck Incense count for the whole battle, whoever holds them.
  function(c,mon)
    if (DSHooks.held(mon,mon.holds,58) or {}).effect==58 then c.battle.lucky=true end
  end,
  shake,
  function(c,mon) HeldItems.look(c,mon) end,
}

-- A function that returns what happens next, or nothing when nobody has
-- anything left to do: message, words, mon, whom it is about, value, and the
-- HP that mon had before.
function Entry.steps(battle)
  local c={battle=battle,cart=battle.cart,random=battle.random,opts={cart=battle.cart}}
  local hp={}
  local function tell(words,message,mon,value)
    coroutine.yield({words=words,message=message,mon=mon,value=value,old=hp[mon]})
    if mon then hp[mon]=mon.hp end
  end
  -- Items call it the way an attack is told.
  function c.say(...)
    local first=...
    if type(first)=="string" then return tell(...) end
    local message,mon,value=...
    return tell("",message,mon,value)
  end
  return coroutine.wrap(function()
    local order=#battle:mons()>1 and battle:_bySpeed() or battle:mons()
    c.order=order
    for _,mon in ipairs(order) do hp[mon]=mon.hp end
    for _,step in ipairs(steps) do
      for _,mon in ipairs(order) do
        if mon.hp>0 and battle:position(mon) then step(c,mon) end
      end
    end
  end)
end

return Entry
