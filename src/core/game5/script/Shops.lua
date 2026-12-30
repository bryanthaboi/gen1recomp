-- Member 871 greets the customer and opens the screens. The first operand
-- of 0x149 names the shop: the ordinary list for 0xff, the Battle Points
-- lists for 0xfd and 0xfe, a clerk of Black City for 0xf7..0xfb.
local Binary=require("src.import.gen5.Binary")
local BlackCity=require("src.core.game5.field.BlackCity")
local Records=require("src.core.game5.menu.Records")
local Shops={archive="shop_tables"}
local first,lists=6,26

function Shops.available(cart)
  return (pcall(function() cart:archive(Shops.archive) end))
end

-- Overlay 21 +0x2b370
function Shops.offer(g,shop)
  local p=g.player
  if shop>=0xf7 and shop<=0xfb then
    local city=assert(p.services and p.services.city,BlackCity.missingFor(g.cart))
    local items,prices=BlackCity.stock(g.cart,city,shop)
    return {items=items,prices=prices}
  end
  local function member(index) return Binary.reader(g.cart:member(Shops.archive,index)) end
  local offer={items={}}
  if shop==0xfd or shop==0xfe then
    local r=member(1+lists+0xfe-shop)
    offer.prices,offer.points={},require("src.core.game5.activities.MusicalRecords").state(p)
    for at=0,r.size-8,8 do
      offer.items[#offer.items+1]=r.u16(at)
      offer.prices[r.u16(at)]=r.u32(at+4)
    end
    return offer
  end
  local list=shop==0xff and member(0).u8(Records.count(p.badges)) or shop+first
  assert(list<lists,"unsupported shop "..shop)
  local r=member(1+list)
  for at=0,r.size-2,2 do offer.items[#offer.items+1]=r.u16(at) end
  return offer
end

function Shops.install(C)
  local menu=require("src.core.game5.menu.Services")
  -- The buying screen leaves its second operand alone.
  C[0x149]=function(s)
    local shop=s:value()
    s:word()
    menu.trade(s.g,Shops.offer(s.g,shop))
  end
  C[0x14e]=function(s)
    local mode,closed,item=s:value(),s:word(),s:word()
    if mode==0 then
      menu.trade(s.g)
      s:write(closed,1)
      s:write(item,0)
      return
    end
    assert(mode==1,"unsupported Bag mode "..mode)
    local id=require("src.core.game5.script.Collectors").pick(s.g)
    s:write(closed,id and 1 or 0)
    s:write(item,id or 0)
  end
end

return Shops
