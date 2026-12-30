-- The rules of a battle between players, a/1/0/5. ARM9 0x0200ae54 reads their
-- fields and 0x02013160 the times.
local Binary=require("src.import.gen5.Binary")
local Regulation={archive="a/1/0/5"}
Regulation.__index=Regulation

local function mask(r,at,count)
  local out={}
  for i=0,count*8-1 do
    if math.floor(r.u8(at+math.floor(i/8))/2^(i%8))%2==1 then out[i]=true end
  end
  return out
end

function Regulation.read(cart,id)
  local r=Binary.reader(cart:member(Regulation.archive,id))
  return setmetatable({id=id,least=r.u8(2),most=r.u8(3),level=r.u8(4),scale=r.u8(5),
    sameMon=r.u8(8)==1,sameItem=r.u8(9)==1,mons=mask(r,10,82),items=mask(r,92,76),
    battle=60*r.u8(179),turn=60*r.u8(180),pick=r.u8(185),format=r.u8(186)},Regulation)
end

-- ARM9 0x02019fd0.
function Regulation:allows(mon)
  return not mon.egg and not self.mons[mon.id] and not self.items[mon.item or 0]
end

-- Whether every one of a team may come along.
function Regulation:fits(team)
  if #team<self.least or #team>6 then return false end
  for i,mon in ipairs(team) do
    if not self:allows(mon) then return false end
    for j=1,i-1 do
      local other=team[j]
      if not self.sameMon and other.id==mon.id then return false end
      if not self.sameItem and (mon.item or 0)~=0 and mon.item==other.item then return false end
    end
  end
  return true
end

-- Scale 3 brings only higher ones down.
function Regulation:levelOf(mon)
  if self.scale==3 then return math.min(mon.level,self.level) end
  if self.scale==4 then return self.level end
  return mon.level
end

return Regulation
