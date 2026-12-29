-- The seal shop (ScrCmd_SealMart, sealMartItems). HeartGold still has it from
-- the games before, but no script of its own opens it.
local Capsules=require("src.core.game4.BallCapsules")
local Counter=require("src.core.game4.Counter")
local Dialogue=require("src.core.game4.Dialogue")
local SealMart={}
local stock={[0]={1,8,29,43,15,22,36},{2,9,30,37,44,16,23},{3,10,31,38,45,17,24},{4,25,32,39,46,11,18},
  {26,33,40,47,5,12,19},{27,34,41,48,6,13,20},{7,49,28,42,14,21,35}}
SealMart.stock=stock

function SealMart.new(game,done,number)
  local cart,p,text=game.cart,game.player,Dialogue.new(game.cart)
  local goods={items=assert(stock[number],"Unknown seal shop"),full=24}
  function goods.price() return 100 end
  function goods.money() return p.money end
  function goods.pay(amount) p.money=p.money-amount end
  function goods.owned(id) return Capsules.counts(p)[id] or 0 end
  function goods.room(id,n) return Capsules.room(p,id)>=n end
  function goods.take(id,n) Capsules.change(p,id,n) end
  function goods.name(id,many) return text:message(many and 16 or 15,(select(2,Capsules.seal(cart,id)))) end
  function goods.about(id) return text:message(434,(select(4,Capsules.seal(cart,id))),nil,true) end
  function goods.thanks() return 23 end
  local self=Counter.new(cart,p,goods,done)
  self.game,self.audio=game,game.audio
  return self
end
return SealMart
