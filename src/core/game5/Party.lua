-- Slot numbers are one-based in both the user interface and the profile.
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
    mon.hp,mon.status,mon.sleepTurns=mon.maxHp,nil,nil
    for _,move in ipairs(mon.moves) do move.pp=data:move(move.id).pp end
  end
end

function Party.register(p,mon)
  local id=tostring(mon.id)
  p.seen[id],p.caught[id]=true,true
end

return Party
