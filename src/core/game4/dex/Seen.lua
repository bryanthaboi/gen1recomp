-- Notes who has been met: the species, and for the Pokédex pages the sexes and
-- the forms in the order they were seen (Pokedex_SetMonSeenFlag).
local Language = require("src.core.game4.dex.Language")
local Species = require("src.core.game4.Species")
local Seen = {}
local shapes={[201]=true,[386]=true,[412]=true,[413]=true,[422]=true,[423]=true,[479]=true,[487]=true,[492]=true}

local function add(p,field,id,value,most)
  p[field]=p[field] or {}
  local list=p[field][id] or {}
  for _,known in ipairs(list) do if known==value then return end end
  if #list<most then list[#list+1]=value end
  p[field][id]=list
end

-- mon needs species, and gender and form if they are known. A Pokémon without
-- a sex counts as male, as in the original. Spinda keeps the spots of the
-- first one that was met.
function Seen.see(p,mon)
  local id=Species.key(mon.species)
  p.seen=p.seen or {}
  if mon.species==327 and not p.seen[id] then p.spinda=mon.pid end
  p.seen[id]=true
  local sex=mon.gender==1 and 1 or 0
  if mon.gender then add(p,"seenGenders",id,sex,2) end
  if shapes[mon.species] then add(p,"seenForms",id,mon.form or 0,28)
  elseif mon.species==172 then add(p,"seenForms",id,mon.form==1 and 2 or sex,3) end
end

function Seen.catch(p,mon)
  Seen.see(p,mon)
  p.caught=p.caught or {}
  p.caught[Species.key(mon.species)]=true
  if mon.language then Language.note(p,Species.page(mon.species),mon.language) end
  if mon.species==201 then add(p,"caughtForms","201",mon.form or 0,28) end
end

return Seen
