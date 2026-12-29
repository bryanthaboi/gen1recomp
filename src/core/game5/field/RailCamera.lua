-- Rail positions are world coordinates in tiles. The matrix positions
-- scenery only. Movement, projection and touch all use the same path.
local Data=require("src.core.game5.field.RailData")
local Rails=require("src.core.game5.field.Rails")
local Camera={}
local sqrt=math.sqrt

-- The plaza has both grid actors and curved streets in one model.
-- Grid coordinates denote tiles, while rail points denote tile centers.
function Camera.uses(p)
  return p.rail~=nil or Rails.isMixed(p.map)
end

local function point(data,rail,x,y)
  if rail==nil then return x+0.5,0,y+0.5 end
  if data then return Data.point(data,rail,x,y) end
end

local function basis(data,rail,distance)
  if rail==nil then return 1,0,0 end
  local line=data.lines[rail]
  local x,y,z=Data.point(data,rail,math.max(0,distance-0.5),0)
  local u,v,w=Data.point(data,rail,math.min(line.length,distance+0.5),0)
  local dx,dz=u-x,w-z
  local span=sqrt(dx*dx+dz*dz)
  -- Rotate the tangent into the line's forward direction on screen.
  -- Raise the view on downhill steps across the bridge.
  if line.dir==1 then return -dz/span,dx/span,math.max(0,math.atan2(y-v,span)) end
  if line.dir==2 then return dx/span,dz/span,0 end
  if line.dir==3 then return dz/span,-dx/span,0 end
  return -dx/span,-dz/span,0
end

function Camera.frame(field,p,motion,player)
  local data=field:railData(p.map)
  player=player or p
  local x,y,z=point(data,p.rail,player.x,player.y)
  if not x then return end
  local rx,rz,slope=basis(data,p.rail,player.x)
  local from=motion and motion.from
  if from then
    local t=math.max(0,1-motion.elapsed/motion.duration)
    local ax,ay,az=point(data,from.rail,from.x,from.y)
    if ax then
      if p.rail and from.rail==p.rail then
        x,y,z=Data.point(data,p.rail,p.x+t*(from.x-p.x),p.y+t*(from.y-p.y))
      else
        x,y,z=x+t*(ax-x),y+t*(ay-y),z+t*(az-z)
      end
      local a,b,h=basis(data,from.rail,from.x)
      rx,rz,slope=rx+t*(a-rx),rz+t*(b-rz),slope+t*(h-slope)
      local length=sqrt(rx*rx+rz*rz)
      if length>0.001 then rx,rz=rx/length,rz/length end
    end
  end
  local _,_,k,s,c,inv=field:camera(p,x,z)
  local pitch=math.min(1.34,math.atan2(s,c)+slope)
  return {data=data,x=x,y=y,z=z,rx=rx,rz=rz,k=k,s=math.sin(pitch),c=math.cos(pitch),inv=inv}
end

function Camera.offset(cam,rail,distance,lane)
  local x,y,z=point(cam.data,rail,distance,lane)
  if not x then return end
  return (x-cam.x)*16,(y-cam.y)*16,(z-cam.z)*16
end

function Camera.project(cam,rail,distance,lane,h)
  local x,y,z=Camera.offset(cam,rail,distance,lane)
  if not x then return end
  x,z=x*cam.rx+z*cam.rz,z*cam.rx-x*cam.rz
  y=y+(h or 0)
  local q=1-(y*cam.s+z*cam.c)*cam.inv
  if q<=0 then return end
  local k=cam.k/q
  return 128+x*k,96+(z*cam.s-y*cam.c)*k,k
end

function Camera.playerPoint(field,p)
  local cam=Camera.frame(field,p)
  if not cam then return end
  local x,y,k=Camera.project(cam,p.rail,p.x,p.y,2)
  return x,y-10*k
end

return Camera
