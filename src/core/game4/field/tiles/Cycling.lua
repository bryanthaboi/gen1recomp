-- The slope of Cycling Road (player_avatar_movement.c). Whoever lets go of the
-- buttons there rolls south. game.bikeLocked says that nobody may get off. The
-- maps' own scripts turn it on and off with command 186, every warp ends it, and
-- it isn't saved.
local Input=require("src.core.Input")
local Cycling={}

-- The bridge's tiles. They count only for someone who came over its first one,
-- 112, and nobody reaches them in another way.
local first,last=113,115

local function held()
  for _,dir in ipairs({"up","down","left","right"}) do if Input:isDown(dir) then return true end end
  return false
end

function Cycling.slope(game)
  local p=game.player
  if not game.bikeLocked or p.travel~="bike" then return false end
  local tile=(game.world:tile(p.map,p.x,p.z) or 0)%256
  return tile>=first and tile<=last and not held()
end

-- Whether the tile to the south can be ridden onto.
function Cycling.free(game)
  local p=game.player
  local dest=game.world:step(p.map,p.x,p.z,"down",p.starter,p.liftUp,{y=p.y,travel=p.travel})
  return dest~=nil and not dest.warp
end

function Cycling.enter(game,via)
  if via~="connection" then game.bikeLocked=nil end
end

return Cycling
