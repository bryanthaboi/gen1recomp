-- The unseen walls of Fuchsia Gym: 330. They belong to the map and are there
-- as soon as the player is, so that the arrival only has to put out what a
-- wall of the last visit still shows. The rest is in FuchsiaGym.lua.
return {ops={
  [330]={"FuchsiaGymInit","",run=function(s) s.game.world.walls=nil end},
}}
