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
  if not healthy then return "Keep a Pokémon that can battle.","healthy" end
  if p.stage<5 and not partner then return "Keep your first Pokémon for now.","partner" end
end

-- The Pokémon in the party, the Battle Box or a box.
function Storage.group(p,id)
  if id==0 then return p.party end
  if id=="battle" then return p.battleBox and p.battleBox.mons end
  return p.boxes[id]
end

function Storage.locked(p) return p.battleBox~=nil and p.battleBox.locked==true end

local function known(id) return id==0 or id=="battle" or valid(id,Storage.boxes) end
local function packed(id) return id==0 or id=="battle" end

function Storage.release(p,id,slot)
  local group=Storage.group(p,id)
  if packed(id) then return table.remove(group,slot) end
  local mon=group[slot]
  group[slot]=nil
  return mon
end

-- Check the resulting party before changing either side of the transfer.
function Storage.move(p,from,i,to,j)
  if not known(from) or not known(to) then return false,"Invalid slot." end
  local src,dest=Storage.group(p,from),Storage.group(p,to)
  local room=packed(to) and math.min(6,#(dest or {})+(from==to and 0 or 1)) or Storage.slots
  if packed(to) and valid(j,6) then j=math.min(j,room) end
  if not valid(i,packed(from) and #(src or {}) or Storage.slots) or not valid(j,room) then
    return false,"Invalid slot."
  end
  if (from=="battle" or to=="battle") and Storage.locked(p) then
    return false,"The Battle Box is locked.","locked"
  end
  if from==0 and to==0 then return Party.swap(p,i,j) end
  local a,b=src and src[i],dest and dest[j]
  if not a then return false,"Empty slot." end
  if to~=0 and from==0 and Mail.is(a.item) or from~=0 and to==0 and b and Mail.is(b.item) then
    return false,"Please remove the Mail.","mail"
  end
  if from==0 or to==0 and b then
    local leaving,replacement=i,b
    if to==0 then leaving,replacement=j,a end
    local why,kind=Storage.kept(p,leaving,replacement)
    if why then return false,why,kind end
  end
  if not dest then
    dest={}
    if to=="battle" then
      p.battleBox=p.battleBox or {}
      p.battleBox.mons=dest
    else p.boxes[to]=dest end
  end
  if packed(from) and not b then table.remove(src,i) else src[i]=b end
  dest[j]=a
  return true
end

return Storage
