-- Two hollow logs cross the ground trail. The model's inside floor
-- rises three tiles between its ends. The 463 surface on the adjoining
-- platform is at the same elevation as the high end of either log.
local Elevation=require("src.core.game5.field.Elevation")
local Forest={}
local floor=math.floor

function Forest.height(field,p,x,y,upper)
  -- Overlay 21 +0x42dfc holds passengers at the platform's height, zero.
  if p.map=="zone:76" then return 0 end
  if p.map~="zone:155" then return Elevation.height(field,p,x,y,upper) end
  x,y=floor(x+0.5),floor(y+0.5)
  local index=field:cell(p,floor(x/32),floor(y/32))
  local block=index and field:block(index)
  if not block or block.index~=284 or not block.logs then return 0 end
  local pos=x%32+y%32*32
  local log=block.logs[pos]
  if log and (upper or block.r.u32(block.grid+pos*8)==log.height) then
    return 48*(pos-log.first)/(log.last-log.first)
  end
  if block.r.u16(block.grid+pos*8+2)==463 then return 48 end
  return Elevation.height(field,p,x,y)
end

function Forest.cameraHeight(field,p,motion)
  local h=Forest.height(field,p,p.x,p.y,p.upper)
  local from=motion and motion.from
  if not from then return h end
  local a=Forest.height(field,p,from.x,from.y,from.upper)
  return a+(h-a)*math.min(1,motion.elapsed/motion.duration)
end

return Forest
