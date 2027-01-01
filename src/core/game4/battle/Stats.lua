-- The six stats, and what stages, conditions and abilities make of them.
local Abilities = require("src.core.game4.battle.Abilities")
local Binary = require("src.import.gen5.Binary")
local Forms = require("src.core.game4.Forms")
local Stats = {}
local floor, max, min = math.floor, math.max, math.min

-- The five that a nature can touch, in the order its number counts them: it
-- raises number/5 and lowers number%5. The same one twice changes nothing.
local natural = {[0]="attack","defense","speed","specialAttack","specialDefense"}

-- CalcMonStats. data is the species' record. iv is one number for all six
-- stats or a list in the record's order: HP, Attack, Defense, Speed, Sp. Atk,
-- Sp. Def. evs is such a list too, and nature 0 to 24.
function Stats.values(data,level,iv,evs,nature)
  local list = type(iv) == "table" and iv or nil
  local function stat(i)
    local v = list and list[i+1]
    if v == nil then v = list and 15 or (iv or 15) end
    return floor((data.u8(i)*2+v+floor((evs and evs[i+1] or 0)/4))*level/100)
  end
  local values = {maxHp=stat(0)+level+10}
  for i = 0,4 do values[natural[i]] = stat(i+1)+5 end
  local up,down = floor((nature or 0)/5),(nature or 0)%5
  if up ~= down then
    -- The product has 16 bits. A raised 596 and a lowered 729 go past them.
    values[natural[up]] = floor(values[natural[up]]*110%65536/100)
    values[natural[down]] = floor(values[natural[down]]*90%65536/100)
  end
  return values
end

-- Gives a Pokémon that was just made its stats. Shedinja always has 1 HP.
function Stats.count(cart,mon,iv,evs,nature)
  local full = mon.hp == mon.maxHp
  local values = Stats.values(Binary.reader(Forms.personal(cart,mon)),mon.level,iv,evs,nature)
  for stat,value in pairs(values) do mon[stat] = value end
  if mon.species == 292 then mon.maxHp = 1 end
  mon.hp = full and mon.maxHp or min(mon.hp,mon.maxHp)
  return mon
end

function Stats.factor(mon, stat)
  local stage = mon.stages[stat] or 0
  local base = (stat == "accuracy" or stat == "evasion") and 3 or 2
  return (base+max(stage,0))/(base-min(stage,0))
end

function Stats.stat(mon, stat)
  local value = mon[stat] * Stats.factor(mon,stat)
  if stat=="speed" and mon.status=="paralyze" then value = value / 4 end
  if stat=="attack" and mon.status then
    -- Guts also ignores the attack drop from a burn.
    if Abilities.of(mon)==Abilities.GUTS then value = value*1.5
    elseif mon.status=="burn" then value = value / 2 end
  end
  return max(1,floor(value))
end

-- Swift Swim affects turn order. Fleeing compares the plain values.
function Stats.turnSpeed(mon,weather)
  return Stats.stat(mon,"speed")*(weather=="rain" and Abilities.of(mon)==Abilities.SWIFT_SWIM and 2 or 1)
end

-- Returns whether the stage moved. user is who does it, if someone else does:
-- Mold Breaker gets past an ability that keeps the stat.
function Stats.boost(mon,stat,delta,user)
  local old = mon.stages[stat] or 0
  if delta < 0 and Abilities.keepsStat(mon,stat,user) then return false end
  mon.stages[stat] = min(6,max(-6,old+delta))
  return old ~= mon.stages[stat]
end

return Stats
