-- Teams that other players sent to Black's Wi-Fi Trains.
local Rooms={}

local function mon(id,moves,more)
  local out={id=id,moves={},otId=4,pid=id*7919,ivs={31,30,29,28,27,26},evs={0,252,4,252,0,0},friendship=200,nature=3}
  for i,move in ipairs(moves) do out.moves[i]={id=move,pp=1} end
  for key,value in pairs(more or {}) do out[key]=value end
  return out
end
Rooms.mon=mon

function Rooms.trainer(name,more)
  local out={name=name,gender=0,version="black",look=2,
    team={mon(500,{53,280},{item=234,nickname="ROCKY"}),mon(503,{57}),mon(497,{202},{shiny=true})}}
  for key,value in pairs(more or {}) do out[key]=value end
  return out
end

return Rooms
