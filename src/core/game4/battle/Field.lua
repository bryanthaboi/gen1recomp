-- What lies over the whole field or one side of it: weather, gravity and the
-- screens. A Pokémon that is out has its side in mon.side, and the side has
-- battle.field in side.field (see Slots.lua). Both are only read here: a move
-- writes through its battle, because a copy of a Pokémon shares its side.
local Abilities = require("src.core.game4.battle.Abilities")
local Types = require("src.core.game4.battle.Types")
local Field = {}
local floor = math.floor

local empty={}
function Field.state(mon) return mon.side and mon.side.state or empty end
function Field.over(mon) return mon.side and mon.side.field or empty end

-- ------- weather

Field.begins={rain=799,sand=804,sun=807,hail=810,fog=813}
Field.goesOn={rain=801,sand=805,sun=808,hail=811,fog=813}
Field.ends={rain=803,sand=806,sun=809,hail=812}

-- What the header of a map means in battle. 1002 is Trick Room.
function Field.ofHeader(number)
  if number>=1 and number<=3 then return "rain" end
  if number>=4 and number<=6 then return "hail" end
  if number==7 then return "sand" end
  if number==9 or number==10 then return "fog" end
  return number==1001 and "sun" or nil
end

-- The weather that counts: none while someone with Cloud Nine is out.
function Field.weather(battle)
  for _,mon in ipairs(battle.weather and battle:mons() or empty) do
    if Abilities.calms(mon) then return nil end
  end
  return battle.weather
end

-- Whether a move is shared between several targets, by who stands right now.
-- For one that hits everybody the user counts, unless it blows itself up
-- (GetMonsHitCount).
local function shared(a)
  local battle,range=a.battle,a.move.target
  if a.estimate or not battle or not battle.double then return a.opts.spread end
  if range==4 then return battle:_partner(a.target)~=nil end
  if range~=8 then return false end
  local others=0
  for _,mon in ipairs(battle:mons()) do
    if mon~=a.target and not (mon==a.user and a.effect and a.effect.selfKO) then others=others+1 end
  end
  return others>=2
end

-- What the screens, several targets and the weather make of the damage, in
-- this order.
function Field.damage(a,base)
  local kind,state=a.kind,Field.state(a.target)
  if not a.critical and not a.own and (state[a.special and "lightScreen" or "reflect"] or 0)>0 then
    -- Two defenders share a screen.
    base=a.battle and a.battle:_partner(a.target) and floor(base*2/3) or floor(base/2)
  end
  if shared(a) then base=floor(base*3/4) end
  if a.weather=="rain" then
    if kind==10 then base=floor(base/2) elseif kind==11 then base=floor(base*15/10) end
  end
  if a.weather and a.weather~="sun" and a.move.effect==151 then base=floor(base/2) end -- Solar Beam
  if a.weather=="sun" then
    if kind==10 then base=floor(base*15/10) elseif kind==11 then base=floor(base/2) end
  end
  return base
end

-- What the weather does to one Pokémon at the end of a turn: HP it gains or
-- loses, and why ("weather", "ability" or "cure").
function Field.exposure(mon,weather)
  local ability,part=Abilities.of(mon),math.max(1,floor(mon.maxHp/16))
  local rolling=mon.volatile.rolling
  local hidden=rolling and (rolling.away=="ground" or rolling.away=="water") -- Dig and Dive
  if weather=="sand" then
    if hidden or Types.is(mon,5) or Types.is(mon,8) or Types.is(mon,4) or ability==Abilities.SAND_VEIL then return 0 end
    return -part,"weather"
  elseif weather=="hail" then
    if ability==Abilities.ICE_BODY then return hidden and 0 or part,"ability" end
    if hidden or Types.is(mon,15) or ability==Abilities.SNOW_CLOAK then return 0 end
    return -part,"weather"
  elseif weather=="sun" then
    if not hidden and (ability==Abilities.DRY_SKIN or ability==Abilities.SOLAR_POWER) then
      return -math.max(1,floor(mon.maxHp/8)),"ability"
    end
  elseif weather=="rain" then
    if ability==Abilities.HYDRATION and mon.status then return 0,"cure" end
    if ability==Abilities.RAIN_DISH then return part,"ability" end
    if ability==Abilities.DRY_SKIN then return math.max(1,floor(mon.maxHp/8)),"ability" end
  end
  return 0
end

-- ------- the ground

-- Spikes, Toxic Spikes and Arena Trap reach only these.
function Field.grounded(mon)
  if (Field.over(mon).gravity or 0)>0 or mon.volatile.rooted or Types.weighed(mon) then return true end
  return not mon.volatile.risen and Types.grounded(mon)
end

return Field
