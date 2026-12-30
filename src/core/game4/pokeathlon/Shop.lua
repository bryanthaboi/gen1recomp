-- The two counters of the Dome that take Athlete Points: the prizes of the
-- day and the Data Cards (commands 771 and 772, shop_menu.c kinds 3 and 4).
-- They look like any other shop, but sell one of a thing and only once: a
-- prize per day, a card for ever.
local Binary=require("src.import.gen5.Binary")
local Counter=require("src.core.game4.Counter")
local Dialogue=require("src.core.game4.Dialogue")
local Inventory=require("src.core.game4.Inventory")
local Save=require("src.core.game4.pokeathlon.Save")
local floor=math.floor
local Shop={}
local firstCard,apricorns=505,{485,491}

-- Where the lists lie in the main program, Sunday first and the same again
-- for players with the National Pokédex; then the cards, six at a time.
local prizes={[0]=0xFBC82,0xFBCD6,0xFBCF2,0xFBD2A,0xFBD46,0xFBD62,0xFBD7E,0xFBDB6,0xFBDEA,0xFBE1E,0xFBE52,0xFBE86,
  0xFBEBA,0xFBEEE}
local cards={[0]=0xFBCBA,0xFBD0E,0xFBD9A,0xFBC9E,0xFBBA4}

local function list(cart,at)
  local r,out=Binary.reader(cart:tableAt("arm9",at,64)),{}
  for i=0,15 do
    local id=r.u16(i*4)
    if id==0xFFFF then break end
    out[i+1]={id=id,price=r.u16(i*4+2)}
  end
  return out
end
-- What is on offer: {id,price} and whether it is gone already.
function Shop.prizes(cart,p,day)
  local out=list(cart,prizes[(day or tonumber(os.date("%w")))+(p.nationalDex and 7 or 0)])
  for i,v in ipairs(out) do v.sold=Save.bought(p,i-1) end
  return out
end
-- The day's prizes are gone once as many were bought as there are.
function Shop.hasPrizes(cart,p)
  for _,v in ipairs(Shop.prizes(cart,p)) do if not v.sold then return true end end
  return false
end
function Shop.cards(cart,p)
  local out=list(cart,cards[math.min(4,floor(Save.nextCard(p)/6))])
  for _,v in ipairs(out) do v.sold=Save.card(p,v.id-firstCard) end
  return out
end

local function apricorn(id) return id>=apricorns[1] and id<=apricorns[2] and tostring(id-apricorns[1]) end

function Shop.new(game,kind,done)
  local cart,p,text=game.cart,game.player,Dialogue.new(game.cart)
  local list,prices=Shop[kind](cart,p),{}
  local goods={items={},single=true,points=true}
  for i,v in ipairs(list) do goods.items[i],prices[v.id]=v.id,v.price end
  function goods.price(id) return prices[id] end
  function goods.money() return Save.points(p) end
  function goods.pay(amount) Save.addPoints(p,-amount) end
  function goods.owned(id)
    local tree=apricorn(id)
    if tree then return (p.apricorns or {})[tree] or 0 end
    return kind=="cards" and 0 or Inventory.count(p,id)
  end
  function goods.room(id)
    if apricorn(id) then return goods.owned(id)<99 end
    return kind=="cards" or Inventory.space(p,id)>0
  end
  -- src/overlay_03/shop_menu.c:720
  function goods.gone(i)
    if kind=="cards" then return Save.card(p,goods.items[i]-firstCard) and 26 end
    return Save.bought(p,i-1) and 25
  end
  function goods.take(id,_,i)
    local tree=apricorn(id)
    if tree then
      p.apricorns=p.apricorns or {}
      p.apricorns[tree]=(p.apricorns[tree] or 0)+1
    elseif kind=="prizes" then Inventory.add(p,id,1) end
    if kind=="prizes" then Save.buyToday(p,i-1) else Save.buyCard(p,id-firstCard) end
  end
  function goods.name(id,form) return text:message(form=="a" and 223 or 222,id) end
  function goods.pocket(id) return text:message(226,Inventory.pocket(id)-1,nil,{plain=true,inks="raw"}) end
  function goods.icon(id) return Inventory.icon(cart,id) end
  function goods.about(id) return text:message(221,id,nil,true) end
  function goods.thanks(id) return (kind=="cards" or apricorn(id)) and 49 or 15 end
  local self=Counter.new(cart,p,goods,done)
  self.game,self.audio,self.kind=game,game.audio,kind
  return self
end
function Shop.open(game,kind,done)
  game.menu,game.fieldPanel=Shop.new(game,kind,function()
    game.menu,game.fieldPanel=nil,nil
    done()
  end),true
  return game.menu
end

return Shop
