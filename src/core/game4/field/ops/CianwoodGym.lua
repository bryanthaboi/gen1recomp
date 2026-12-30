-- The winch in Cianwood Gym.
local Gym=require("src.core.game4.CianwoodGym")
return {ops={
  [318]={"CianwoodGymInit","",run=function(s) Gym.reset(s.p) end},
  [319]={"CianwoodGymTurnWinch","h",run=function(s,ret)
    s:flush()
    local turn=Gym.turn(s.game)
    s:set(ret,turn~=nil)
    if turn then coroutine.yield("task",turn) end
  end},
}}
