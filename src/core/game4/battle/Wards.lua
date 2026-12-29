-- What stands between a Pokémon and an attack or a condition: a substitute,
-- Endure, and refusals that last (Torment, Imprison, Gravity, Heal Block and
-- the Choice items).
local Field = require("src.core.game4.battle.Field")
local HeldItems = require("src.core.game4.battle.HeldItems")
local Holding = require("src.core.game4.battle.Holding")
local Moves = require("src.core.game4.battle.Moves")
local Wards = {}
local floor, max, min = math.floor, math.max, math.min

-- A substitute also covers for the hit that broke it.
function Wards.covers(mon) return mon.volatile.substitute~=nil or mon.volatile.shielded==true end

-- The user puts up a substitute with a quarter of its HP. Returns whether it
-- could.
function Wards.raise(mon)
  local cost=max(1,floor(mon.maxHp/4))
  if mon.hp<=cost then return false end
  mon.hp=mon.hp-cost
  mon.volatile.substitute=cost
  mon.volatile.wrap,mon.volatile.wrapMove,mon.volatile.wrapper=nil,nil,nil
  return true
end

-- Damage about to be dealt to a.target. Returns what the target itself loses.
-- a.damage becomes what was really hit, a substitute included, which is what
-- drains and recoil go by. a.endured is said with the effectiveness.
function Wards.take(a,damage)
  local target=a.target
  local volatile=target.volatile
  volatile.shielded=nil
  if target~=a.user and volatile.substitute then
    a.damage=min(damage,volatile.substitute)
    volatile.substitute,volatile.shielded=volatile.substitute-a.damage,true
    a.say("The substitute took damage.",354,target)
    if volatile.substitute<=0 then
      volatile.substitute=nil
      a.say("The substitute faded.",357,target)
    end
    return 0
  end
  damage=HeldItems.soothes(a,damage)
  if a.effect and a.effect.spares then damage=min(damage,target.hp-1) end -- False Swipe
  local clings=not volatile.enduring and target~=a.user and HeldItems.clings(a)
  local falls=damage>=target.hp
  a.endured=falls and volatile.enduring or nil
  -- Said once with the effectiveness.
  if falls and clings then a.clung=clings end
  a.damage=min(target.hp-(falls and (a.endured or clings) and 1 or 0),damage)
  return a.damage
end

local grounding={[19]=true,[26]=true,[136]=true,[150]=true,[340]=true,[393]=true}
local healing={[105]=true,[135]=true,[156]=true,[208]=true,[234]=true,[235]=true,[236]=true,
  [256]=true,[273]=true,[303]=true,[355]=true,[361]=true,[456]=true,[461]=true}
-- The message that refuses a move, if one of these does.
function Wards.refuses(mon,move)
  local volatile=mon.volatile
  if volatile.tormented and move.key and volatile.lastMove==move.key then return 612 end
  for _,sealer in ipairs(Field.state(mon).sealed or {}) do
    if sealer.hp>0 and sealer.volatile.imprisoning and Moves.known(sealer,move.id) then return 616 end
  end
  if (Field.over(mon).gravity or 0)>0 and grounding[move.id] then return 1001 end
  if volatile.healBlock and healing[move.id] then return 1057 end
  local bound=move.key and Holding.locked(mon)
  if bound and bound~=move.key then return 911 end
end

return Wards
