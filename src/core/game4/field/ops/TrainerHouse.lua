-- The Trainer House: 807 to 809. See src/core/game4/TrainerHouse.lua.
local House=require("src.core.game4.TrainerHouse")

return {ops={
  -- How a visitor from a Pokéwalker looks. There are none, and the script
  -- hides whoever has no look.
  [807]={"SetTrainerHouseSprite","hh",run=function(s,slot,to)
    s:set(0x4021+s:get(slot),0)
    s:set(to,0)
  end},
  [808]={"TrainerHouseBattle","h",run=function(s)
    s:flush()
    local result
    House.fight(s.game,function(how) result=how end)
    coroutine.yield("task",{update=function() return result~=nil end})
    s.won=result=="won"
    s:set(0x4013,s.won and 1 or 2) -- VAR_BATTLE_RESULT
  end},
  [809]={"ShowTrainerHouseIntroMessage","h",run=function(s)
    s:flush()
    local text,bank,number=House.message(s.cart,"intro")
    s.pending=text
    if s.game.onMessage then s.game:onMessage(bank,number,text) end
  end},
}}
