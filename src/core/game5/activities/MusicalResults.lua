-- The cumulative score selects the next show's roster. Older activity
-- records contain only best Appeal counts, which remain independent.
local Results={}

local function unsigned(n,max)
  return type(n)=="number" and n%1==0 and n>=0 and n<=max
end

function Results.total(state)
  if type(state)=="table" then
    local n=state.musicalPoints
    if n==nil then return 0 end
    if unsigned(n,65535) then return n end
  end
  return nil,"Invalid Musical points."
end

-- Only finish can consume a completed stage. No stage or result object
-- belongs in the save, and a stale roster cannot replace a newer total.
function Results.commit(state,stage)
  local prior,err=Results.total(state)
  if not prior then return nil,err end
  local Judging=require("src.core.game5.activities.MusicalJudging")
  if getmetatable(stage)~=Judging or stage.total~=prior or not unsigned(stage.player,3) then
    return nil,"Invalid Musical stage."
  end
  local result=Judging.finish(stage)
  if not result then return nil,"No completed Musical performance." end
  local score=result.scores[result.player]
  if result.player~=stage.player or not unsigned(score,255)
    or result.total~=math.min(65535,prior+score) then
    return nil,"Invalid Musical result."
  end
  state.musicalPoints=result.total
  return result
end

return Results
