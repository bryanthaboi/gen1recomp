-- Member 894: four collectors buy items at their own prices. Archive
-- a/2/0/8 pairs each item with a price, picked by overlay 21 +0x51ad0.
local Binary=require("src.import.gen5.Binary")
local Inventory=require("src.core.game5.Inventory")
local Collectors={}
local archive="a/2/0/8"
local lists={[0]=0,3,2,1}

function Collectors.prices(cart,kind)
  local r=Binary.reader(cart:member(archive,assert(lists[kind],"unknown collector "..kind)))
  local out={}
  for at=0,r.size-8,8 do out[r.u32(at)]=r.u32(at+4) end
  return out
end

-- Overlay 10 +0x5482c opens the Bag in mode 5 to choose one item.
function Collectors.pick(g)
  g.items,g.bagDetail,g.bagPick=Inventory.list(g.cart,g.player),nil,true
  g.mode,g.cursor="bag",require("src.core.game5.Bag").first(g)
  local id=coroutine.yield()
  g.items,g.bagDetail,g.bagPick=nil,nil,nil
  return id
end

function Collectors.install(C)
  C[0x20e]=function(s)
    local kind,dest=s:value(),s:word()
    local found=0
    for id in pairs(Collectors.prices(s.g.cart,kind)) do
      if Inventory.count(s.g.player,id)>0 then found=1 break end
    end
    s:write(dest,found)
  end
  C[0x20f]=function(s)
    local item,kind,dest=s:value(),s:value(),s:word()
    s:write(dest,Collectors.prices(s.g.cart,kind)[item] and 1 or 0)
  end
  C[0x249]=function(s)
    local item,kind,slot=s:value(),s:value(),s:value()
    s:value() -- digits
    local price=Collectors.prices(s.g.cart,kind)[item]
    if price then s.slots[slot]=tostring(price) end
  end
  C[0x24a]=function(s)
    local item,kind=s:value(),s:value()
    local p=s.g.player
    p.money=math.min(9999999,p.money+(Collectors.prices(s.g.cart,kind)[item] or 0))
  end
end

return Collectors
