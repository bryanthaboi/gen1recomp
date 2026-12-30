-- Badge checkpoints, members 712..726. The badge test and gate flags
-- belong to the script. Neither the camera nor the prop grants access.
local Scenes=require("src.core.game5.Scenes")
local Gates={}

function Gates.index(s)
  local zone=s.zone.id
  if zone and zone>=356 and zone<=363 and s.member==zone*2 then return zone-356 end
end

local function opened(s)
  local index=Gates.index(s)
  local p=s.g.player
  assert(index and p.flags[136+index] and p.badges[index+1],"unearned badge gate")
  return index
end

function Gates.prop(s,kind,x,y)
  local index=opened(s)
  assert(kind==1 and x==15 and y==7,"unsupported gate model")
  return index==0 and 162 or 167+index
end

-- a/0/6/0 camera records 0 and 6. Interpolate the target and lens
-- before projecting onto the ground, as in Field:camera.
local Camera={}
Camera.__index=Camera
function Camera:project(x,y,zoom)
  local t=math.max(0,math.min(1,(self.g.time-self.start)/self.duration))
  local pitch=math.floor((9688-6018*t)/16)*math.pi/2048
  local focal=96/math.tan(math.floor((3640+1536*t)/16)*math.pi/2048)
  local length=237-79*t
  local target=4+50*t
  local rise,run=length*math.sin(pitch)-target,length*math.cos(pitch)+30*t
  local distance=math.sqrt(rise^2+run^2)
  local sine,cosine=rise/distance,run/distance
  local ground=distance+target/sine
  return x,y-(30*t+target*cosine/sine)/16,focal/ground*(zoom or 1),sine,cosine,1/ground
end

function Gates.camera(s)
  opened(s)
  local preset,ticks=s:word(),s:word()
  assert(s.cameraSaved and preset==6 and ticks==30,"unsupported gate camera")
  local g=s.g
  g.field.gateCamera=setmetatable({map=g.player.map,g=g,start=g.time,duration=ticks/30},Camera)
  Scenes.timed(g,"gate",ticks/30)
end

function Gates.transfer(s,id,x,height,y,dir)
  opened(s)
  assert(id==s.zone.id+1 and x==15 and height==0 and y==20 and dir==0,
    "unsupported gate transfer")
  local g=s.g
  local map=g.field:mapName(id)
  s.target=assert(g.field:zone(map),"missing badge gate")
  local p=g.player
  local landing={map=map,x=x,y=y,dir="up",stage=p.stage,flags=p.flags,vars=p.vars,services=p.services}
  assert(g.field:tile(landing,x,y)=="floor","blocked badge gate landing")
  g:place(landing)
end

return Gates
