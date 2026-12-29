-- Cold Storage ice movement and touch preview use the same floor checks.
local IceGym={}
local storage="zone:192"
local delta={up={0,-1},right={1,0},down={0,1},left={-1,0}}

local function nextFloor(field,p,x,y,dir)
  local d=delta[dir]
  x,y=x+d[1],y+d[2]
  if field:tile(p,x,y)=="floor" then return x,y end
end

-- A slide continues only while standing on ice. Resolve each new step
-- through Field so that a moved actor, closed gate or wall stops it.
function IceGym.advance(g,motion)
  local p,field=g.player,g.field
  if p.map~=storage then return false end
  if field:attribute(p,p.x,p.y)~=24 then return false end
  local x,y=nextFloor(field,p,p.x,p.y,p.dir)
  if not x then return false end
  g.motion={x=p.x-x,y=p.y-y,elapsed=0,duration=4/60,kind="floor",from=motion.from}
  p.x,p.y=x,y
  return true
end

-- Touch planning stops at script entries, just like a directional step.
function IceGym.preview(field,p,dir)
  if p.map~=storage then return end
  local x,y=nextFloor(field,p,p.x,p.y,dir)
  if not x then return end
  while field:attribute(p,x,y)==24 do
    local nx,ny=nextFloor(field,p,x,y,dir)
    if not nx then break end
    x,y=nx,ny
  end
  return x,y
end

return IceGym
