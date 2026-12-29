-- Shops: 275, 276 and 782. The scripts of the counter are the cartridge's own.
return {ops={
  [275]={"MartBuy","h",run=function(s)
    s:flush()
    coroutine.yield("mart",not s.p.eggReturned and "early" or "normal")
  end},
  [276]={"SpecialMartBuy","h",run=function(s,counter)
    s:flush()
    coroutine.yield("mart",s:get(counter))
  end},
  [782]={"MartSell","",run=function(s)
    local game=s.game
    s:flush()
    game.menu,game.fieldPanel=require("src.core.game4.Mart").sell(game,function() game.menu=nil end),true
    coroutine.yield("wait",0)
  end},
}}
