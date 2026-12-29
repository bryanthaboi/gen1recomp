-- Rail positions are world coordinates in tiles. The matrix positions
-- scenery only. Movement, projection and touch all use the same path.
local Data=require("src.core.game5.field.RailData")
local Camera={}
local sqrt=math.sqrt

local function basis(data,rail,distance)
  local line=data.lines[rail]
  local x,y,z=Data.point(data,rail,math.max(0,distance-0.5),0)
  local u,v,w=Data.point(data,rail,math.min(line.length,distance+0.5),0)
  local dx,dz=u-x,w-z
  local span=sqrt(dx*dx+dz*dz)
  -- The camera follows a bend. Positive distance points up on the
  -- bridge, and left around the city. Raise the view on downhill steps.
  if line.dir==1 then return -dz/span,dx/span,math.max(0,math.atan2(y-v,span)) end
  return -dx/span,-dz/span,0
end

function Camera.frame(field,p,motion)
  local data=field:railData(p.map)
  if not data then return end
  local x,y,z=Data.point(data,p.rail,p.x,p.y)
  if not x then return end
  local rx,rz,slope=basis(data,p.rail,p.x)
  local from=motion and motion.from
  if from and from.rail then
    local t=math.max(0,1-motion.elapsed/motion.duration)
    local ax,ay,az=Data.point(data,from.rail,from.x,from.y)
    if ax then
      if from.rail==p.rail then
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
  local x,y,z=Data.point(cam.data,rail,distance,lane)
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
