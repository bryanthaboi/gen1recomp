-- Event IDs are shared across platforms, so verify the zone as well.
local Subway=require("src.core.game5.activities.Subway")
local Musical=require("src.core.game5.activities.Musical")
local Recording=require("src.core.game5.battle.Recording")
local Results=require("src.core.game5.activities.MusicalResults")
local Desk={}

local function counter(n,limit)
  return type(n)=="number" and n%1==0 and n>=0 and n<=limit
end

function Desk.valid(s,battle)
  if not Results.total(s) or not counter(s.points,9999)
    or type(s.best)~="table" or type(s.shows)~="table" then return false end
  for id,n in pairs(s.best) do
    local limit=Subway.limit(id)
    if not limit or not counter(n,limit) then return false end
  end
  for id,n in pairs(s.shows) do
    if not counter(id,4) or id==0 or not counter(n,2) then return false end
  end
  if s.met~=nil and s.met~=true or s.video~=nil and not Recording.valid(s.video,battle) then return false end
  return Subway.valid(s,battle)
end

local function records(services)
  if not services.activities then
    services.activities={points=0,best={},shows={}}
  end
  return services.activities
end

function Desk.interact(g,services,zone,obj)
  if zone==77 and (obj.script==10440 or obj.script==10442) then
    Musical.play(g,records(services),obj.script==10442)
  elseif Subway.limit(zone) then
    if obj.script==10333 then
      Subway.board(g,records(services),zone)
    elseif obj.model==76 and obj.script==6 then
      Subway.exchange(g,records(services))
    else return false end
  else return false end
  return true
end

return Desk
