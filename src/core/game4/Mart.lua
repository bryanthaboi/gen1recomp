-- What the Poké Marts sell: badge tiers and secondary counters from
-- scrcmd_mart.c. Counter.lua is what it looks like.
local Bag=require("src.core.game4.Bag")
local Counter=require("src.core.game4.Counter")
local Dialogue=require("src.core.game4.Dialogue")
local Inventory=require("src.core.game4.Inventory")
local Records=require("src.core.game4.Records")
local Mart={}
local stock = {
  {4,0},{3,3},{2,5},{17,0},{26,1},{25,5},{24,7},{23,8},{28,3},
  {18,0},{22,0},{21,1},{19,1},{20,1},{27,5},{78,1},{79,1},{76,3},{77,5},
}

-- The second clerk's stock, by the counter number the script passes.
local counters = {
  [0]={146,14},{141,14,6},{140,14,6},{17,26,25,24,28,18,22,19,20,21,27},
  {4,3,2,78,63,79,76,77,137,138,139,145},{59,57,58,55,56,60,61,62},{46,47,49,52,48,45},
  {397,344,381,410,343,360,349,379,365,352,341,342},{36,34,35,37},{146,14,6},{143,14,6},
  {17,26,25,27,28},{146,6,13},{2,77,25,24,23,28,27},{146,8,13,15},{146,13,15},{144,13,15},{146,15},
  {17,26,25,24,28,18,22,19,20,21,27},{4,3,2,78,63,79,76,77,137,138,139,145},
  {348,354,414,405,339,368,347,355,403,382,399,406},{146,141,140},{59,57,58,55,56,60,61,62},
  {46,47,49,52,48,45},{142,13,15},{142,8,15},{142,6,14},{63,30,31,32,79,143},{86,4,17},
  {3,26,25,18,22,76,28,146},
}

function Mart.stock(p,clerk)
  if type(clerk)=="number" then return assert(counters[clerk],"Unknown Mart counter "..clerk) end
  if clerk=="early" or (p.map==68 and not p.eggReturned) then return {17,18,22} end
  local list={}
  for _,entry in ipairs(stock) do
    if (p.badges or 0)>=entry[2] then list[#list+1]=entry[1] end
  end
  return list
end

-- src/overlay_03/shop_menu.c:732
function Mart.new(cart,p,done,clerk)
  local text=Dialogue.new(cart)
  local goods={items=Mart.stock(p,clerk)}
  function goods.price(id) return Inventory.price(cart,id) end
  function goods.money() return p.money or 3000 end
  function goods.pay(amount) p.money=goods.money()-amount end
  function goods.owned(id) return Inventory.count(p,id) end
  function goods.room(id,n) return Inventory.space(p,id)>=n end
  function goods.take(id,n) Inventory.add(p,id,n) end
  function goods.name(id,many) return text:message(many and 224 or 222,id) end
  function goods.pocket(id) return text:message(226,Inventory.pocket(id)-1,nil,{plain=true,inks="raw"}) end
  function goods.icon(id) return Inventory.icon(cart,id) end
  function goods.about(id) return text:message(221,id,nil,true) end
  function goods.thanks() return 15 end
  -- One Premier Ball, however many were bought, if there is room for it.
  function goods.bonus(id,n)
    if id~=4 or n<10 or not Inventory.add(p,12) then return end
    Records.add(p,51)
    return true
  end
  local self=Counter.new(cart,p,goods,done)
  self.clerk=clerk
  return self
end

-- Selling is up to the Bag.
function Mart.sell(game,done)
  local bag=Bag.new(game.cart,game.player,done)
  bag.audio,bag.game,bag.selling=game.audio,game,true
  bag:recall()
  return bag
end
return Mart
