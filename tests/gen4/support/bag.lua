-- A Bag without its pictures: open at one item, for whoever uses that.
local Bag=require("src.core.game4.Bag")
local Screen=require("src.core.game4.mail.Screen")
return function(fields)
  fields.pocket,fields.selection,fields.places=fields.pocket or 1,fields.selection or 1,{}
  fields.words=setmetatable({cart=fields.cart,player=fields.player,hud={},art={},fonts={}},Screen)
  return setmetatable(fields,Bag)
end
