-- The game's own count of what the player has done (game_stats.c), by
-- GAME_STAT_* number in p.records. Number 2 is the score.
local Profile = require("src.core.game4.Profile")
local Records = {}

-- Numbers 0 to 71 have a lower and a higher limit, and so do the rest
-- (sIsExtraWide). These have the lower one.
local low = {[4]=true,[71]=true,[74]=true,[77]=true}
for _,range in ipairs({{10,12},{42,57},{78,94},{96,112},{114,148}}) do
  for id=range[1],range[2] do low[id]=true end
end
function Records.limit(id)
  if id<72 then return low[id] and 999999 or 999999999 end
  return low[id] and 9999 or 65535
end

function Records.get(p,id) return Profile.get(p,"records")[tostring(id)] or 0 end

function Records.add(p,id,count)
  Profile.get(p,"records")[tostring(id)]=math.min(Records.limit(id),Records.get(p,id)+(count or 1))
end

-- sScoreMods: what each of the 40 events is worth, from 0.
local points={[0]=1,1,1,1,1,1,1,2,2,2,2,3,3,7,7,7,10,10,11,11,11,20,30,35,40,500,10000,7,7,7,7,1000,11,20,10,
  15,11,11,10,10}
function Records.score(p,event)
  Profile.get(p,"records")["2"]=math.min(99999999,Records.get(p,2)+assert(points[event],"Unknown score event"))
end

return Records
