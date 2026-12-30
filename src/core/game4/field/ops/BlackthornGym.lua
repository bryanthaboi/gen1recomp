-- The platforms of Blackthorn Gym, and the partner who has to stay in its Ball.
local Gym=require("src.core.game4.BlackthornGym")
return {ops={
  [329]={"BlackthornGymInit","",run=function(s) Gym.reset(s.p) end},
  -- See tiles/Platforms.lua. It lasts until the next map, also in a save.
  [783]={"SetFollowMonInhibitState","b",run=function(s,on) s.p.recalled=on~=0 or nil end},
}}
