-- Money and the coin box: 110, 115 to 121, 532, 533, 569 and 570.
local Profile=require("src.core.game4.Profile")
local Boxes=require("src.core.game4.field.Boxes")
local most=50000

local function give(p,amount)
  local coins=Profile.get(p,"coins")
  if coins<most then p.coins=math.min(most,coins+amount) end
end
-- Nothing is taken from someone who doesn't have it all.
local function take(p,amount)
  local coins=Profile.get(p,"coins")
  if coins>=amount then p.coins=coins-amount end
end
local function has(s,amount) return Profile.get(s.p,"coins")>=amount end

return {ops={
  [110]={"AddMoney","w",run=function(s,amount) s.p.money=math.min(999999,s.p.money+amount) end},
  -- The windows are drawn from the live amounts, so there is nothing to redo.
  [115]={"UpdateMoneyBox","",run=function() end},
  [116]={"ShowPointsBox","bhh",run=function(s,kind,x,y)
    Boxes.set(s.game,"points",{kind=kind,x=s:get(x),y=s:get(y)})
  end},
  [117]={"HidePointsBox","",run=function(s) Boxes.set(s.game,"points") end},
  [118]={"UpdatePointsBox","b",run=function(s,kind)
    local box=Boxes.get(s.game,"points")
    if box then box.kind=kind end
  end},
  [119]={"GetCoinAmount","h",run=function(s,to) s:set(to,Profile.get(s.p,"coins")) end},
  [120]={"GiveCoins","h",run=function(s,amount) give(s.p,s:get(amount)) end},
  [121]={"TakeCoins","h",run=function(s,amount) take(s.p,s:get(amount)) end},
  [532]={"CheckCoinsImmediate","hw",run=function(s,to,amount) s:set(to,has(s,amount)) end},
  [533]={"CheckGiveCoins","hh",run=function(s,to,amount)
    s:set(to,Profile.get(s.p,"coins")+s:get(amount)<=most)
  end},
  [569]={"TakeCoinsVar","h",run=function(s,amount) take(s.p,s:get(amount)) end},
  [570]={"CheckCoinsVar","hh",run=function(s,to,amount) s:set(to,has(s,s:get(amount))) end},
}}
