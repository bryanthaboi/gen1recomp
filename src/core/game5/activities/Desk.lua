-- Event IDs are shared across platforms, so verify the zone as well.
local Subway=require("src.core.game5.activities.Subway")
local Menu=require("src.core.game5.menu.Services")
local Musical=require("src.core.game5.activities.Musical")
local Recording=require("src.core.game5.battle.Recording")
local Records=require("src.core.game5.activities.MusicalRecords")
local Results=require("src.core.game5.activities.MusicalResults")
local Institute=require("src.core.game5.script.Institute")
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
  if not Records.valid(s) or not Institute.valid(s.institute) then return false end
  if s.met~=nil and s.met~=true or s.video~=nil and not Recording.valid(s.video,battle) then return false end
  if s.others~=nil and not require("src.core.game5.Recorder").valid(s.others,battle) then return false end
  return Subway.valid(s,battle) and require("src.core.game5.script.SubwayStop").valid(s)
end

function Desk.interact(g,_,zone,obj)
  local function talk(fn) return Menu.converse(g,obj.id and "#"..obj.id,fn) end
  if zone==77 and (obj.script==10440 or obj.script==10442) then
    talk(function() Musical.play(g,Records.state(g.player),obj.script==10442) end)
  elseif zone==77 and obj.script==10441 then
    talk(function() Musical.together(g) end)
  elseif zone>=67 and zone<=73 then
    if obj.script==10333 then
      talk(function() Subway.board(g,Records.state(g.player),zone) end)
    else return false end
  else return false end
  return true
end

return Desk
