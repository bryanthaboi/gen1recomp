-- Slot numbers are one-based in both the user interface and the profile.
local bit = require("bit")
local Party = {}

function Party.swap(p,i,j)
  local team=p.party
  if not team[i] or not team[j] then return false,"Invalid slot." end
  if (i==1 and team[j].hp==0) or (j==1 and team[i].hp==0) then
    return false,"Choose a Pokémon that can battle."
  end
  team[i],team[j]=team[j],team[i]
  return true
end

function Party.heal(data,p)
  for _,mon in ipairs(p.party) do
    mon.hp,mon.status,mon.sleepTurns=mon.egg and 0 or mon.maxHp,nil,nil
    for _,move in ipairs(mon.moves) do move.pp=data:move(move.id).pp end
  end
end

-- Form sightings predate the search upgrade. Keep them separate from
-- ownership so a trainer battle cannot add a capture to the Pokédex.
function Party.sight(p,mon)
  local id=tostring(mon.id)
  p.seen[id]=true
  p.seenForms=p.seenForms or {}
  local form=require("src.core.game5.battle.Data").formIndex(mon.id,mon.form)
  p.seenForms[id]=bit.bor(p.seenForms[id] or 0,2^form)
end

function Party.register(p,mon)
  if mon.egg then return end
  Party.sight(p,mon)
  p.caught[tostring(mon.id)]=true
end

return Party
