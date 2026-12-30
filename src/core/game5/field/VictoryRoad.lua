-- The exterior uses horizontal paths at several elevations. A cliff
-- connects them by a ray in world space, independently of path links.
local Data=require("src.core.game5.field.RailData")
local Rails=require("src.core.game5.field.Rails")
local Road={}
local map="zone:214"
local floor,sqrt=math.floor,math.sqrt

local function point(data,p)
  return Data.point(data,p.rail,p.x,p.y)
end

-- Overlay 21 +31f84 and +320c8. Straight paths measure from the far
-- endpoint in sixteenths. Curves test successive chords and use the
-- distance index of the chord's second point.
local function project(data,i,x,z)
  local line=data.lines[i]
  local a,b=data.nodes[line.start],data.nodes[line.finish]
  local function chord(ax,az,bx,bz)
    local dx,dz=bx-ax,bz-az
    local len=sqrt(dx*dx+dz*dz)
    local along=((x-ax)*dx+(z-az)*dz)/len
    if along>=0 and along<=len then
      return ((z-az)*dx-(x-ax)*dz)/len,len-along
    end
  end
  local lane,remaining=chord(a.x,a.z,b.x,b.z)
  if not lane then return end
  local d
  if line.kind==0 then
    d=line.length+floor(0.5-floor(remaining*16)/16)
  else
    local ax,az=a.x,a.z
    for j=1,line.length-1 do
      local bx,_,bz=Data.point(data,i,j,0)
      lane=chord(ax,az,bx,bz)
      if lane then d=j break end
      ax,az=bx,bz
    end
    if not d then return end
  end
  local y=floor(math.abs(lane)+0.5)*(lane<0 and -1 or 1)
  if Data.tile(data,i,d,y) then return {rail=i,x=d,y=y} end
end

-- Overlay 63 +106..2be. Start one tile ahead, then select the nearest
-- projected surface before testing collision. Walk back along contiguous
-- open lanes on that path.
local function landing(data,p)
  local x,h,z=point(data,p)
  local px,_,pz=Data.point(data,p.rail,p.x,p.y-1)
  if not px then return end
  local dx,dz=x-px,z-pz
  x,z=x+dx,z+dz
  local best,dist
  for i=0,data.count-1 do
    local line=data.lines[i]
    local height=data.nodes[line.start].y
    if height<h and height>=-10/16 then
      local run=(h-height)*0x127b/4096
      local hit=project(data,i,x+dx*run,z+dz*run)
      if hit then
        local tx,th,tz=point(data,hit)
        local d=(tx-x)^2+(th-h)^2+(tz-z)^2
        if not dist or d<dist then best,dist=hit,d end
      end
    end
  end
  if not best then return end
  local half=floor(data.lines[best.rail].width/2)
  local _,flags=Data.tile(data,best.rail,best.x,best.y)
  local clear=flags%2==0
  for y=math.min(half,best.y+2)-1,-half,-1 do
    local _,f=Data.tile(data,best.rail,best.x,y)
    if f%2==1 then break end
    best.y,clear=y,true
  end
  if clear then return best,x,h,z end
end

local function motion(p,target,kind,duration)
  return {from={rail=p.rail,x=p.x,y=p.y},target=target,victory=kind,
    elapsed=0,duration=duration,x=0,y=0,kind="floor",ledge=kind=="ledge"}
end

local function open(field,p,t)
  return Rails.tile(field,p,t.x,t.y,t.rail)=="floor"
end

-- Also used by scripted actor movement. The actor can occupy its start.
function Road.drop(field,p)
  if p.map and p.map~=map then return end
  local data,err=Rails.data(field,map)
  if not data then return nil,err end
  local attr=Data.tile(data,p.rail,p.x,p.y)
  if attr~=160 and attr~=161 then return end
  local target,x,h,z=landing(data,p)
  if not target then return end
  local probe=p.map and p or setmetatable({map=map},{__index=p})
  if not open(field,probe,target) then return end
  local tx,th,tz=point(data,target)
  -- Eight world units per tick, sixteen units per tile.
  local ticks=2*sqrt((tx-x)^2+(th-h)^2+(tz-z)^2)
  local m=motion(p,target,"slide",math.ceil(ticks)/30)
  m.ticks,m.startX,m.startZ=ticks,x,z
  return m
end

function Road.step(field,p,dir)
  if p.map~=map or p.rail==nil then return "wall" end
  local kind,x,y,rail,err=Rails.step(field,p,dir)
  if dir=="up" or kind~="wall" or rail==nil then return kind,x,y,rail,err end
  local m
  if dir=="down" then
    m=Road.drop(field,p)
  else
    -- Both directional lips and their landings are on the entrance
    -- path. The approach may be across a junction on another path.
    local data=Rails.data(field,map)
    local attr=Data.tile(data,rail,x,y)
    if dir=="right" and attr==114 or dir=="left" and attr==115 then
      local t={rail=rail,x=x+(dir=="right" and 1 or -1),y=y}
      if open(field,p,t) then m=motion(p,t,"ledge",32/60) end
    end
  end
  if m then
    local t=m.target
    return "floor",t.x,t.y,t.rail,nil,nil,m
  end
  return kind,x,y,rail
end

function Road.position(field,m)
  local data=Rails.data(field,map)
  if not data then return end
  local x,h,z=point(data,m.from)
  local tx,th,tz=point(data,m.target)
  if m.ticks and m.elapsed>0 then x,z=m.startX,m.startZ end
  local t=math.min(1,m.elapsed/(m.ticks and m.ticks/30 or m.duration))
  return x+(tx-x)*t,h+(th-h)*t,z+(tz-z)*t
end

function Road.finish(g,m)
  local p,t=g.player,m.target
  if p.map~=map or p.rail~=m.from.rail or p.x~=m.from.x or p.y~=m.from.y
    or not open(g.field,p,t) then
    g.pending,g.pendingTap=nil,nil
    return true
  end
  p.rail,p.x,p.y=t.rail,t.x,t.y
  return false
end

return Road
