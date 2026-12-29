-- Heights in field units for the four isolated room platforms. The
-- return pad (model 114) marks the top deck. The two stair rows meet
-- lower landings on props 103/116 and blocks 555/556 respectively.
local LeagueFloor={}
local floors={
  ["zone:140"]={top=224,last=13,entry=0},
  ["zone:141"]={top=160,last=13,landing=120,entry=0},
  ["zone:142"]={top=288,last=14,landing=256,entry=16},
  ["zone:143"]={top=288,last=13,landing=256,entry=0},
}

function LeagueFloor.uses(p)
  return floors[p.map]~=nil
end

local function level(room,y)
  if y>=24 then return room.entry end
  if y<=room.last or not room.landing then return room.top end
  -- Sample the slope at the center of each step.
  local t=math.max(0,math.min(1,(y-room.last-0.5)/2))
  return room.top+(room.landing-room.top)*t
end

function LeagueFloor.height(p,y)
  return level(floors[p.map],y)
end

function LeagueFloor.pick(p,focus,at)
  local room=floors[p.map]
  if p.y>=24 then return at(room.entry-focus) end
  if room.landing then
    for i=0,3 do
      local h=level(room,room.last+i)
      local x,y=at(h-focus)
      if level(room,math.floor(y+0.5))==h then return x,y end
    end
  end
  return at(room.top-focus)
end

return LeagueFloor
