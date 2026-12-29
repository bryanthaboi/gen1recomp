-- Singles camera from ov094/btlv_camera.c and BTLV_EFFVM_CmdSetupCamera.
-- Interpolate the eye and target in world space before projecting the actors.
-- The two platforms and backdrop use the same eye and target in Art.
local Camera={}
local floor,sqrt=math.floor,math.sqrt
local function vec(x,y,z) return {x=x,y=y,z=z} end
local function preset(x,y,z,u,v,w)
  return {eye=vec(x/4096,y/4096,z/4096),target=vec(u/4096,v/4096,w/4096)}
end

-- The single-LCD layout reserves the lower third for the controls.
Camera.compact={eye=vec(13.7,5.6,22.3),target=vec(2.65,1.55,4)}
Camera.action=preset(27443,27443,70861,0,10650,0)
-- ov094 d_0220ACE8, d_0220AD00, d_0220ACA0
Camera.hero=preset(23718,24371,81091,-3725,7578,10230)
Camera.foe=preset(27028,28467,28281,-415,11674,-42580)
Camera.faint=preset(35635,31539,97485,8192,14746,26624)
-- a/0/6/7 script 14 pans to the action selection camera in seven ticks.
Camera.command=preset(23347,21299,70861,-4096,4506,0)

local function add(v,x,y,z)
  return vec(v.x+x,v.y+y,v.z+z)
end
local function offset(c,x,y,z,u,v,w)
  return {eye=add(c.eye,x,y,z),target=add(c.target,u,v,w)}
end
Camera.distant=offset(Camera.action,10,1,16,6,2,16)
Camera.quote=offset(Camera.action,1,0,0,1,0,0)
-- Wider framing for doubles, triples and rotation so every active lane
-- stays inside the 256x192 viewport without clipping flanking actors.
Camera.teamAction=offset(Camera.action,1.8,0.8,4.6,0,0.35,0)
Camera.teamCommand=offset(Camera.command,1.6,0.7,4.2,0,0.25,0)

local slotGround=1638/4096
local function slotTable(back,index,count,format)
  if (format or 0)==0 and (count or 1)<=1 then
    return back and vec(0.5,slotGround,7) or vec(1229/4096,slotGround,-10)
  end
  if format==3 then
    if index==1 then
      return back and vec(0.5,slotGround,7) or vec(1229/4096,slotGround,-10)
    end
    local right=index==3
    if back then return vec(right and 4.4 or -3.6,slotGround,right and 9.4 or 9.8) end
    return vec(right and -3.8 or 4.4,slotGround,right and -12.6 or -13.0)
  end
  if format==2 or (count or 1)>=3 then
    local lane=math.max(1,math.min(3,index or 1))
    local dx=(lane-2)*3.8
    if back then return vec(0.4+dx,slotGround,7.0-(lane-2)*0.45) end
    return vec(0.3-dx,slotGround,-10.0+(lane-2)*0.45)
  end
  local lane=index==2 and 1 or -1
  if back then return vec(0.4+lane*2.4,slotGround,7.0-lane*0.35) end
  return vec(0.3-lane*2.4,slotGround,-10.0+lane*0.35)
end

function Camera.slotWorld(back,index,count,format)
  return slotTable(back,index,count,format)
end

function Camera.slot(camera,back,index,count,format)
  local world=slotTable(back,index,count,format)
  local x,y,w=camera.at(world.x,world.y,world.z)
  return {x=x,y=y,w=w,world=world}
end

function Camera.focusSlot(world,back)
  local base=back and Camera.hero or Camera.foe
  local ref=back and vec(0.5,slotGround,7) or vec(1229/4096,slotGround,-10)
  local dx,dz=world.x-ref.x,world.z-ref.z
  return offset(base,dx*0.65,0,dz*0.35,dx,0,dz*0.5)
end

function Camera.trainers(camera,paired)
  if not paired then
    return {{x=camera.trainerX,y=camera.trainerY,scale=camera.trainerScale}}
  end
  local lX,lY,lS=camera.at(-1.8,slotGround,-12.2)
  local rX,rY,rS=camera.at(2.0,slotGround,-11.8)
  return {
    {x=lX,y=lY,scale=lS*1.1875/16},
    {x=rX,y=rY,scale=rS*1.1875/16},
  }
end

-- The light landing branch of scripts 3 and 8 translates both vectors
-- by 0x400, holds through the VM wait, then reverses the two-step tween.
function Camera.land(c,t)
  if t<=0 or t>=6 then return c end
  local rise=math.min(t,2,6-t)/8
  return offset(c,0,rise,0,0,rise,0)
end

local function orbit(c,pitch,yaw)
  local v,t=c.eye,c.target
  local x,y,z=v.x-t.x,v.y-t.y,v.z-t.z
  local r=sqrt(x*x+y*y+z*z)
  local p=math.atan2(y,z)+pitch*math.pi/32768
  local a=math.atan2(z,x)+yaw*math.pi/32768
  return {eye=add(t,r*math.cos(a)*math.cos(p),r*math.sin(p),r*math.sin(a)*math.cos(p)),target=t}
end

local function lerp(a,b,f)
  return vec(a.x+(b.x-a.x)*f,a.y+(b.y-a.y)*f,a.z+(b.z-a.z)*f)
end

-- BTLV_CAMERA_StepMove halves the step *before* applying the easeCount-th tick.
function Camera.pan(a,b,t,steps,easeCount)
  if t<=0 then return a end
  if easeCount and t>=easeCount then t=(t+easeCount-1)/2 end
  if t>=steps then return b end
  return {eye=lerp(a.eye,b.eye,t/steps),target=lerp(a.target,b.target,t/steps)}
end

-- Trainer intro (6) interrupts the 70-tick orbit at frame 20. The wild
-- entrance (0) revolves 45 degrees around the opposing Pokémon instead.
local opening=orbit(preset(1229,30720,-61440,1229,14336,-102400),-2000,-16000)
local approach=Camera.pan(opening,Camera.foe,20,70)
local wild=orbit(Camera.foe,0,-8192)
function Camera.intro(t,isWild)
  if isWild then
    if t<31 then return Camera.pan(wild,Camera.foe,t,20,10) end
    return Camera.pan(Camera.foe,Camera.action,t-31,20,20)
  end
  if t<20 then return Camera.pan(opening,Camera.foe,t,70) end
  return Camera.pan(approach,Camera.action,t-20,30,28)
end

-- Script 28 pans across the field while the command buttons are idle.
-- The script saves the current selection view and returns to it.
local farRight=preset(6963,21299,70861,-20480,4506,0)
local farLeft=preset(35635,17203,70861,8192,410,0)
function Camera.idle(t)
  if t<111 then return Camera.pan(Camera.command,farRight,t,100,90) end
  if t<532 then return Camera.pan(farRight,farLeft,t-111,400,380) end
  return Camera.pan(farLeft,Camera.command,t-532,50,40)
end

-- Script 9 starts a slow push in. Forty ticks later a short second
-- movement above the target replaces the first, relative to its last eye.
local captureStart=Camera.pan(Camera.action,Camera.foe,40,200)
local capture=offset(captureStart,-17613/4096,2,-7,1434/4096,0,-7)
function Camera.capture(from,t)
  if t<10 then return Camera.pan(from,Camera.action,t,10) end
  if t<50 then return Camera.pan(Camera.action,Camera.foe,t-10,200) end
  return Camera.pan(captureStart,capture,t-50,10)
end

local fy=96*0xf97/0x399
local fx=128*(0xf97/0x399)/(0x159a/4096)
Camera.fx,Camera.fy=fx,fy
function Camera.project(c)
  local e,t=c.eye,c.target
  local x,y,z=e.x-t.x,e.y-t.y,e.z-t.z
  local r=sqrt(x*x+z*z)
  local d=sqrt(r*r+y*y)
  local cos,sin=z/r,x/r
  local pitch,up=y/d,r/d
  local function at(px,py,pz)
    local x,y,z=px-e.x,py-e.y,pz-e.z
    local depth=-(sin*x+cos*z)
    local distance=up*depth-pitch*y
    if distance<1 then return -1024,0,0 end
    local scale=fy/distance
    return floor(128+fx*(cos*x-sin*z)/distance),floor(96-scale*(pitch*depth+up*y)),scale
  end
  -- gBtlvMcssSlotPosSingle and gBtlvMcssSlotPosTrainer. A loaded slot
  -- can be behind the near plane during the opening orbit.
  local hx,hy,hs=at(0.5,1638/4096,7)
  local ox,oy,os=at(1229/4096,1638/4096,-10)
  local tx,ty,ts=at(0,1638/4096,-12)
  return {eye=e,target=t,at=at,right=vec(cos,0,-sin),back=vec(sin*up,pitch,cos*up),
    up=vec(-sin*pitch,up,-cos*pitch),heroX=hx,heroY=hy,heroW=hs,foeX=ox,foeY=oy,foeW=os,
    trainerX=tx,trainerY=ty,trainerScale=ts*1.1875/16}
end
return Camera
