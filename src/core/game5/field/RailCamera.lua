-- Rail positions are world coordinates in tiles. The matrix positions
-- scenery only. Movement, projection and touch all use the same path.
local Data=require("src.core.game5.field.RailData")
local Rails=require("src.core.game5.field.Rails")
local Camera={}
local sqrt=math.sqrt

-- The plaza has both grid actors and curved streets in one model.
-- Grid coordinates denote tiles, while rail points denote tile centers.
function Camera.uses(p)
  return p.rail~=nil or p.map=="zone:121" or Rails.isMixed(p.map)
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

-- Courtyard ramps and the Gym share a fixed camera with their grid.
-- All four courtyard approaches rise one tile over the last stair
-- then stay level for two grid tiles, including the rail joint.
local function fixedPoint(cam,rail,x,y,upper)
  local area,field=cam.area,cam.field
  if rail~=nil then return area.world(field,cam.grid,x,y,rail) end
  if cam.gym then return x+0.5,area.height(field,cam.grid,x,y,upper)/16,y+0.5 end
  for _,room in ipairs(area.rooms) do
    local j=room.joint
    if x==j.x and y>=j.y and y<j.y+3 then
      local _,h=area.world(field,cam.grid,0,0,room.rail)
      return x+0.5,h*math.min(1,(j.y+3-y)/2),y+0.5
    end
  end
  return x+0.5,0,y+0.5
end

local function fixedFrame(field,p,motion,player,time)
  local gym=p.map=="zone:121"
  local area=gym and require("src.core.game5.field.Dragons") or require("src.core.game5.field.League")
  if not area.load(field) then return end
  local cam={gym=gym,area=area,field=field,grid={map=p.map},rx=1,rz=0}
  local x,y,z=fixedPoint(cam,p.rail,player.x,player.y,p.upper)
  if not x then return end
  local from=motion and motion.from
  local hop=gym and area.motion(field,time or 0)
  if hop then
    x,z=hop.x+0.5,hop.y+0.5
  elseif from then
    local t=math.max(0,math.min(1,1-motion.elapsed/motion.duration))
    if p.rail and p.rail==from.rail then
      x,y,z=fixedPoint(cam,p.rail,p.x+t*(from.x-p.x),0)
    else
      local ax,ay,az=fixedPoint(cam,from.rail,from.x,from.y,from.upper)
      if ax then x,y,z=x+t*(ax-x),y+t*(ay-y),z+t*(az-z) end
    end
  end
  local cx,cz,k,s,c,inv=field:camera(p,x-0.5,z-0.5)
  cam.x,cam.y,cam.z,cam.k,cam.s,cam.c,cam.inv=cx+0.5,y,cz+0.5,k,s,c,inv
  cam.heroX,cam.heroZ,cam.hop=(x-0.5-cx)*16,(z-0.5-cz)*16,hop
  return cam
end

function Camera.frame(field,p,motion,player,time)
  if p.map=="zone:121" or p.map=="zone:137" then return fixedFrame(field,p,motion,player or p,time) end
  local data=field:railData(p.map)
  player=player or p
  local x,y,z=point(data,p.rail,player.x,player.y)
  if not x then return end
  local rx,rz,slope=basis(data,p.rail,player.x)
  local from=motion and motion.from
  local other,t
  if motion and motion.victory then
    -- The player stays at the launch point until the final tick.
    -- The cliff path can cross a junction and an elevation change.
    x,y,z=require("src.core.game5.field.VictoryRoad").position(field,motion)
    if not x then return end
    other,t=motion.target,math.min(1,motion.elapsed/motion.duration)
  elseif from then
    t=math.max(0,1-motion.elapsed/motion.duration)
    local ax,ay,az=point(data,from.rail,from.x,from.y)
    if ax then
      other=from
      if p.rail and from.rail==p.rail then
        x,y,z=Data.point(data,p.rail,p.x+t*(from.x-p.x),p.y+t*(from.y-p.y))
      else
        x,y,z=x+t*(ax-x),y+t*(ay-y),z+t*(az-z)
      end
    end
  end
  if other then
    local a,b,h=basis(data,other.rail,other.x)
    rx,rz,slope=rx+t*(a-rx),rz+t*(b-rz),slope+t*(h-slope)
    local length=sqrt(rx*rx+rz*rz)
    if length>0.001 then rx,rz=rx/length,rz/length end
  end
  local _,_,k,s,c,inv=field:camera(p,x,z)
  local pitch=math.min(1.34,math.atan2(s,c)+slope)
  return {data=data,x=x,y=y,z=z,rx=rx,rz=rz,k=k,s=math.sin(pitch),c=math.cos(pitch),inv=inv}
end

function Camera.offset(cam,rail,distance,lane,upper)
  local x,y,z
  if cam.area then x,y,z=fixedPoint(cam,rail,distance,lane,upper)
  else x,y,z=point(cam.data,rail,distance,lane) end
  if not x then return end
  return (x-cam.x)*16,(y-cam.y)*16,(z-cam.z)*16
end

local function projectOffset(cam,x,y,z,h)
  x,z=x*cam.rx+z*cam.rz,z*cam.rx-x*cam.rz
  y=y+(h or 0)
  local q=1-(y*cam.s+z*cam.c)*cam.inv
  if q<=0 then return end
  local k=cam.k/q
  return 128+x*k,96+(z*cam.s-y*cam.c)*k,k
end

function Camera.project(cam,rail,distance,lane,h,upper)
  local x,y,z=Camera.offset(cam,rail,distance,lane,upper)
  if x then return projectOffset(cam,x,y,z,h) end
end

function Camera.lip(cam,m)
  return projectOffset(cam,(m.startX-cam.x)*16,0,(m.startZ-cam.z)*16)
end

function Camera.playerPoint(field,p)
  local cam=Camera.frame(field,p)
  if not cam then return end
  local x,y,k=Camera.project(cam,p.rail,p.x,p.y,2,p.upper)
  return x,y-10*k
end

return Camera
