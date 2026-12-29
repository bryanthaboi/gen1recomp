-- For tests of Viridian City, Pallet Town and the routes around them: opens
-- the region even while its file keeps it shut, and stands in for commands
-- that are pieces of their own.
local Maps=require("src.core.game4.Maps")
local Index=require("src.core.game4.field.ops.Index")
local maps={}
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="viridian" then Maps[id],maps[#maps+1]=row,id end
end
table.sort(maps)
-- A script that saves must not do so in a test.
for op,entry in pairs({
  [253]={"GetSaveFileState","h",run=function(s,to) s:set(to,3) end},
  [254]={"SaveGameNormal","h",run=function(s,to) s:set(to,1) end},
  [345]={"AddWaitingIcon","",run=function() end},
  [346]={"RemoveWaitingIcon","",run=function() end},
  [348]={"WaitButtonOrDelay","h",run=function(s) s:flush() end},
  [512]={"PlayerMovementSavingSet","",run=function() end},
  [513]={"PlayerMovementSavingClear","",run=function() end},
  [641]={"SaveWipeExtraChunks","",run=function() end},
  [642]={"CheckExtraSaveChunksExist","h",run=function(s,to) s:set(to,1) end},
}) do Index.ops[op]=entry end
-- The floor of the Gym, Battle Points and one that the Bug-Catching Contest
-- has as well, until they are there.
for op,entry in pairs({
  [34]={"ClearFlagVar","h",run=function(s,flag) s:flag(s:get(flag),false) end},
  [331]={"ViridianGymInitMovement","",run=function() end},
  [555]={"GiveBattlePoints","h",run=function(s,n)
    s.p.frontier={points=(s.p.frontier and s.p.frontier.points or 0)+s:get(n)}
  end},
}) do Index.ops[op]=Index.ops[op] or entry end
return maps
