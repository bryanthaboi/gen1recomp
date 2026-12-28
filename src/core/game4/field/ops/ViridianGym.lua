-- The floor of Viridian Gym. The spinners themselves are in tiles/Spin.lua.
local Gym=require("src.core.game4.ViridianGym")
return {ops={
  [331]={"ViridianGymInit","",run=function(s) Gym.reset(s.game.world) end},
}}
