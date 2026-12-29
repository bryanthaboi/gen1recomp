-- Event IDs are shared across platforms, so verify the zone as well.
local Subway=require("src.core.game5.activities.Subway")
local Car=require("src.core.game5.activities.SubwayCar")
local Train=require("src.core.game5.field.SubwayTrain")
local Stop=require("src.core.game5.script.SubwayStop")
local Musical=require("src.core.game5.activities.Musical")
local Recording=require("src.core.game5.battle.Recording")
local Records=require("src.core.game5.activities.MusicalRecords")
local Results=require("src.core.game5.activities.MusicalResults")
local Institute=require("src.core.game5.script.Institute")
local Menu=require("src.core.game5.menu.Services")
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
  return Subway.valid(s,battle) and Stop.valid(s)
end

-- The interaction dispatcher and the read-only cartridge check use the
-- same lookup. A script number by itself does not identify a counter.
local function board(g,zone)
  Subway.board(g,Records.state(g.player),zone)
end
local musical={
  [10440]=function(g) Musical.play(g,Records.state(g.player),false) end,
  [10441]=Musical.together,
  [10442]=function(g) Musical.play(g,Records.state(g.player),true) end,
}
function Desk.route(zone,id)
  if zone==77 then return musical[id] end
  if zone>=67 and zone<=73 and id==10333 then return board end
end

function Desk.interact(g,_,zone,obj)
  local route=Desk.route(zone,obj.script)
  if not route then return false end
  Menu.converse(g,obj.id and "#"..obj.id,function() route(g,zone) end)
  return true
end

-- These are internal continuations of a Subway desk activity. Car rides
-- and the waiting line run inside the activity coroutine. The Musical
-- desk uses Script.run for the backstage events in member 156.
-- Saves store the standing position and the train state directly, so the
-- restore hooks (152:2 and 882:2) do not run on Continue.
local owners={
  [150]={Car.enter,Car.challenge,Car.proceed},
  [152]={[2]=Train.present},
  [882]={[2]=Train.present,[5]=Subway.board,[6]=Subway.board,[7]=Subway.home,[8]=Subway.home,
    [15]=Stop.choose,[16]=Stop.choose,[17]=Stop.choose,[18]=Stop.choose,[19]=Subway.ask},
}
function Desk.nativeEntry(member,entry)
  local entries=owners[member]
  return entries and entries[entry]
end

return Desk
