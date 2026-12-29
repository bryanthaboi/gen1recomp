-- Moves one stat and returns the message, and then whether it moved. A drop
-- from someone else can be kept off; what a Pokémon does to itself can't.
local Abilities = require("src.core.game4.battle.Abilities")
local Wards = require("src.core.game4.battle.Wards")
local Words = require("src.core.game4.battle.Words")
local max, min = math.max, math.min

return function(a,mon,stat,by)
  local id=by<0 and mon~=a.user and Abilities.keepsStat(mon,stat,a.user)
  if id==669 then return {"No effect.",Words.ability(a.opts.cart,669,mon),mon} end
  if id then return {"No effect.",id,mon,stat} end
  local old=mon.stages[stat] or 0
  if by<0 and old<=-6 then return {"No further change.",145,mon,stat} end
  if by<0 and mon~=a.user and Wards.covers(mon) then return {"Failed.",796} end
  if by>0 and old>=6 then return {"No further change.",142,mon,stat} end
  mon.stages[stat]=max(-6,min(6,old+by))
  return {mon.name.."'s "..stat..(by>0 and " rose." or " fell."),
    by==1 and 750 or by>1 and 753 or by==-1 and 762 or 765,mon,stat},true
end
