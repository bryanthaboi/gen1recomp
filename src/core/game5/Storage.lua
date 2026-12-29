-- The party is box zero. Boxes are sparse, the party stays packed.
local Party = require("src.core.game5.Party")
local Mail = require("src.core.game5.Mail")
local Storage = {boxes=24, slots=30}

local function valid(n,max)
  return type(n)=="number" and n%1==0 and n>=1 and n<=max
end

function Storage.firstFree(p,box)
  if not valid(box,Storage.boxes) then return end
  local slots=p.boxes[box]
  for i=1,Storage.slots do
    if not slots or not slots[i] then return i end
  end
end

function Storage.receive(p,mon)
  if #p.party<6 then
    p.party[#p.party+1]=mon
    Party.register(p,mon)
    return true,0,#p.party
  end
  for box=1,Storage.boxes do
    local i=Storage.firstFree(p,box)
    if i then
      p.boxes[box]=p.boxes[box] or {}
      p.boxes[box][i]=mon
      Party.register(p,mon)
      return true,box,i
    end
  end
  return false,"Storage is full."
end

local function isPartner(mon,p)
  return mon and p.starter and mon.id>=p.starter and mon.id<=p.starter+2
end

-- Why the party can't do without the one in this slot, or nil.
function Storage.kept(p,leaving,replacement)
  local healthy=replacement and replacement.hp>0
  local partner=isPartner(replacement,p)
  for slot,mon in ipairs(p.party) do
    if slot~=leaving then
      healthy=healthy or mon.hp>0
      partner=partner or isPartner(mon,p)
    end
  end
  if not healthy then return "Keep a Pokémon that can battle." end
  if p.stage<5 and not partner then return "Keep your first Pokémon for now." end
end

-- Check the resulting party before changing either side of the transfer.
function Storage.move(p,from,i,to,j)
  if from~=0 and not valid(from,Storage.boxes) or to~=0 and not valid(to,Storage.boxes)
      or not valid(i,from==0 and #p.party or Storage.slots)
      or not valid(j,to==0 and math.min(6,#p.party+1) or Storage.slots) then
    return false,"Invalid slot."
  end
  if from==0 and to==0 then return Party.swap(p,i,j) end
  local src=from==0 and p.party or p.boxes[from]
  local dest=to==0 and p.party or p.boxes[to]
  local a,b=src and src[i],dest and dest[j]
  if not a then return false,"Empty slot." end
  if to>0 and from==0 and Mail.is(a.item) or from>0 and to==0 and b and Mail.is(b.item) then
    return false,"Please remove the Mail."
  end
  if from==0 or to==0 and b then
    local leaving,replacement=i,b
    if to==0 then leaving,replacement=j,a end
    local why=Storage.kept(p,leaving,replacement)
    if why then return false,why end
  end
  if not dest then dest={} p.boxes[to]=dest end
  if from==0 and not b then table.remove(src,i) else src[i]=b end
  dest[j]=a
  return true
end

return Storage
