-- Rail positions are world coordinates in tiles. The matrix positions
-- scenery only. Movement, projection and touch all use the same path.
local Data=require("src.core.game5.field.RailData")
local Tilt=require("src.core.ds.Tilt")
local Rails=require("src.core.game5.field.Rails")
local Camera={}
local sqrt=math.sqrt

-- The plaza has both grid actors and curved streets in one model.
-- Grid coordinates denote tiles, while rail points denote tile centers.
-- Two Castelia rooms look straight ahead and share this path.
local level={["zone:35"]=true,["zone:250"]=true}
function Camera.uses(p)
  return p.rail~=nil or p.map=="zone:121" or Rails.isMixed(p.map) or level[p.map]==true
end

local function point(data,rail,x,y)
  if rail==nil then return x+0.5,0,y+0.5 end
  if data then return Data.point(data,rail,x,y) end
end

local turn=2*math.pi/65536

local function mix(a,b,t) return a+(b-a)*t end
local function angle(a,b,t)
  a,b=a%65536,b%65536
  local d=b-a
  if d>=32768 then d=d-65536 elseif d<= -32768 then d=d+65536 end
  return a+d*t
end

-- The direction of increasing distance, overlay 21 +0x30150.
local function heading(data,rail,distance)
  local line=data.lines[rail]
  local from=math.min(distance,line.length-1)
  local x,y,z=Data.point(data,rail,math.max(0,from),0)
  local u,v,w=Data.point(data,rail,math.max(0,from)+1,0)
  local dx,dy,dz=u-x,v-y,w-z
  return dx,dy,dz,sqrt(dx*dx+dz*dz)
end

-- Overlay 21 0x021dddb8 has a function for each kind of camera record.
-- They return the player's side of the view first, then the eye, in
-- world units.
local function arm(x,y,z,pitch,yaw,length)
  local flat=length/4096*math.abs(math.cos(pitch*turn))
  return x,y,z,x+flat*math.sin(yaw*turn),y+length/4096*math.sin(pitch*turn),z+flat*math.cos(yaw*turn)
end
local function orbit(px,pz,pitch,length,x,y,z)
  x,y,z=x/4096,y/4096,z/4096
  local dx,dz=px-x,pz-z
  local span=sqrt(dx*dx+dz*dz)
  local flat=length/4096*math.cos(pitch*turn)
  return x,y,z,x+dx/span*flat,y+length/4096*math.sin(pitch*turn),z+dz/span*flat
end

local function shot(data,rail,distance,lane,lens)
  local line=data.lines[rail]
  local row,t=line.camera,distance/line.length
  local kind=row.kind
  local a,b=data.nodes[line.start].camera,data.nodes[line.finish].camera
  local side,up,back=lens.side,lens.up,lens.back
  local px,py,pz=Data.point(data,rail,distance,lane)
  if not px then return end
  px,py,pz=px*16,py*16,pz*16
  if kind==11 or kind==15 or kind==16 then
    px,py,pz=Data.point(data,rail,distance,0)
    px,py,pz=px*16,py*16,pz*16
  end
  local x,y,z,ex,ey,ez
  if kind==0 then
    x,y,z,ex,ey,ez=px,py,pz,px+row[1]/4096,py+row[2]/4096,pz+row[3]/4096
  elseif kind==1 or kind==15 or kind==17 or kind==19 then
    x,y,z,ex,ey,ez=arm(px,py,pz,row[1],row[2],row[3])
    if kind>=17 then side,up,back=row[4]/4096,row[5]/4096,row[6]/4096 end
  elseif kind==2 or kind==14 or kind==16 or kind==18 then
    x,y,z,ex,ey,ez=arm(px,py,pz,angle(a[1],b[1],t),angle(a[2],b[2],t),mix(a[3],b[3],t))
    if kind==18 then side,up,back=mix(a[4],b[4],t)/4096,mix(a[5],b[5],t)/4096,mix(a[6],b[6],t)/4096 end
  elseif kind==3 then
    ex,ey,ez,x,y,z=row[1]/4096,row[2]/4096,row[3]/4096,row[4]/4096,row[5]/4096,row[6]/4096
  elseif kind==4 then
    local v={}
    for i=1,6 do v[i]=mix(a[i],b[i],t)/4096 end
    ex,ey,ez,x,y,z=v[1],v[2],v[3],v[4],v[5],v[6]
  elseif kind==5 then
    x,y,z,ex,ey,ez=orbit(px,pz,mix(a[1],b[1],t),mix(a[2],b[2],t),a[3],a[4],a[5])
  elseif kind==6 then
    x,y,z,ex,ey,ez=orbit(px,pz,row[1],row[2],row[3],row[4],row[5])
  elseif kind==7 then
    x,y,z,ex,ey,ez=orbit(px,pz,row[1],row[2],mix(row[3],row[6],t),mix(row[4],row[7],t),mix(row[5],row[8],t))
  elseif kind==8 then
    x,y,z,ex,ey,ez=arm(px,py,pz,row[1],math.atan2(px-row[3]/4096,pz-row[4]/4096)/turn,row[2])
  elseif kind==9 or kind==10 or kind==11 then
    local dx,dy,dz,flat=heading(data,rail,distance)
    local tilt=kind==10 and math.atan2(-dy,flat)/turn or 0
    x,y,z,ex,ey,ez=arm(px,py,pz,row[2]+tilt,row[1]+math.atan2(-dx,-dz)/turn,row[3])
  elseif kind==12 or kind==13 then
    local node=kind==12 and a or b
    px,py,pz=Data.point(data,rail,kind==12 and 0 or line.length,lane)
    x,y,z,ex,ey,ez=arm(px*16,py*16,pz*16,node[1],node[2],node[3])
  else error("unsupported rail camera") end
  return x+side,y+up,z+back,ex,ey,ez
end

-- The grid parts of these maps use the camera of their zone.
local function view(field,p,data,rail,x,y)
  local lens=field:preset(p)
  if rail~=nil then return shot(data,rail,x,y,lens) end
  if not lens.follows then
    return arm(lens.side,lens.up,lens.back,lens.pitch,lens.yaw,lens.length*4096)
  end
  x,y=field:confine(p,x,y)
  local tx,ty,tz,ex,ey,ez=arm(x*16+8,0,y*16+8,lens.pitch,lens.yaw,lens.length*4096)
  return tx+lens.side,ty+lens.up,tz+lens.back,ex,ey,ez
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
  local cx,cz,k,s,c,inv,ground=field:camera(p,x-0.5,z-0.5)
  cam.x,cam.y,cam.z,cam.k,cam.s,cam.c,cam.inv,cam.ground=cx+0.5,y,cz+0.5,k,s,c,inv,ground
  cam.heroX,cam.heroZ,cam.hop=(x-0.5-cx)*16,(z-0.5-cz)*16,hop
  return cam
end

function Camera.frame(field,p,motion,player,time)
  if p.map=="zone:121" or p.map=="zone:137" then return fixedFrame(field,p,motion,player or p,time) end
  local data=not level[p.map] and field:railData(p.map) or nil
  player=player or p
  local x,y,z=point(data,p.rail,player.x,player.y)
  if not x then return end
  local from=motion and motion.from
  local v={view(field,p,data,p.rail,player.x,player.y)}
  if not v[1] then return end
  local function blend(other,t)
    local w={view(field,p,data,other.rail,other.x,other.y)}
    if w[1] then for i=1,6 do v[i]=mix(v[i],w[i],t) end end
  end
  if motion and motion.victory then
    -- The player stays at the launch point until the final tick.
    -- The cliff path can cross a junction and an elevation change.
    local ax,ay,az=x,y,z
    x,y,z=require("src.core.game5.field.VictoryRoad").position(field,motion)
    if not x then return end
    local t=math.min(1,motion.elapsed/motion.duration)
    local bx,by,bz=point(data,motion.target.rail,motion.target.x,motion.target.y)
    blend(motion.target,t)
    if bx then
      local dx,dy,dz=(x-mix(ax,bx,t))*16,(y-mix(ay,by,t))*16,(z-mix(az,bz,t))*16
      v={v[1]+dx,v[2]+dy,v[3]+dz,v[4]+dx,v[5]+dy,v[6]+dz}
    end
  elseif from then
    local t=math.max(0,1-motion.elapsed/motion.duration)
    local ax,ay,az=point(data,from.rail,from.x,from.y)
    if ax then
      if from.rail==p.rail then
        local u,w=p.x+t*(from.x-p.x),p.y+t*(from.y-p.y)
        x,y,z=point(data,p.rail,u,w)
        v={view(field,p,data,p.rail,u,w)}
      else
        x,y,z=mix(x,ax,t),mix(y,ay,t),mix(z,az,t)
        blend(from,t)
      end
    end
  end
  local dx,dy,dz=v[4]-v[1],v[5]-v[2],v[6]-v[3]
  local flat=sqrt(dx*dx+dz*dz)
  local distance=sqrt(flat*flat+dy*dy)
  local sine,cosine,inv=dy/distance,flat/distance,1/distance
  local k=field:preset(p).focal*inv*(field.zoom or 1)
  local ground
  if (field.tilt or 0)>0 then sine,cosine,inv,ground=Tilt.ground(sine,cosine,inv,k,field.tilt) end
  return {data=data,x=v[1]/16,y=v[2]/16,z=v[3]/16,rx=dz/flat,rz=-dx/flat,s=sine,c=cosine,k=k,inv=inv,ground=ground,
    heroX=x*16-v[1],heroY=y*16-v[2],heroZ=z*16-v[3]}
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
  -- The first step is level with the player. Victory Road's camera
  -- targets a point three tiles above this part of the path.
  return projectOffset(cam,(m.startX-cam.x)*16,cam.heroY,(m.startZ-cam.z)*16)
end

function Camera.playerPoint(field,p)
  local cam=Camera.frame(field,p)
  if not cam then return end
  local x,y,k=Camera.project(cam,p.rail,p.x,p.y,2,p.upper)
  return x,y-10*k
end

return Camera
