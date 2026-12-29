-- What both games keep of the rooms they visit: own.marks holds the rooms of a
-- day, by UTC, and own.room the last one with who waits in it.
local Standing={trainers=7,team=3,ranks=10,rooms=200,leaders=30}
local floor=math.floor

-- src/frontier_data.c:233
-- ARM9 +0x9c94
function Standing.score(battle,tally)
  local spent=10*tally.turns+20*tally.fainted
  return 1000*(battle-1)+(spent>950 and 0 or 950-spent)+(tally.damage>970 and 0 or floor((1000-tally.damage)/30))
end

-- src/frontier_data.c:118
-- ARM9 +0x99e8
function Standing.add(tally,more)
  for key,most in pairs({turns=65535,fainted=255,damage=65535}) do
    local sum=tally[key]+more[key]
    if sum<most then tally[key]=sum end
  end
end

-- battle counts one more than was won.
function Standing.result(room,battle,tally,team)
  local score=math.max(0,math.min(7983,Standing.score(battle,tally)))
  return {rank=room.rank,room=room.room,wins=floor(score/1000),score=score,team=team}
end

local function today() return floor(os.time()/86400) end

function Standing.marked(own,rank,room)
  local marks=own.marks
  return marks~=nil and marks.day==today() and marks.rooms[rank.."/"..room]==true
end

function Standing.enter(own,rank,room,trainers)
  local day,rooms=today(),{}
  if own.marks and own.marks.day==day then
    for key,value in pairs(own.marks.rooms) do rooms[key]=value end
  end
  rooms[rank.."/"..room]=true
  own.marks={day=day,rooms=rooms}
  own.room={rank=rank,room=room,trainers=trainers}
end

return Standing
