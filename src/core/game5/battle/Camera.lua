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
-- ov094 d_0220ADD8 on. The view of one battler, by format, lane and side.
Camera.views={
  [1]={{preset(11059,21299,70861,-16384,4506,0),preset(35220,28467,28281,8607,11674,-42580)},
    {preset(27443,21299,70861,0,4506,0),preset(18836,28467,28281,-8607,11674,-42580)}},
  [2]={{preset(6963,25395,83149,-20480,8602,12288),preset(47508,28467,28281,20895,11674,-42580)},
    {Camera.hero,Camera.foe},
    {preset(27443,25395,83149,20480,8602,12288),preset(10644,28467,28281,-16799,11674,-42580)}},
}
Camera.wide=preset(35635,31539,97485,8192,14746,26624)
-- a/0/6/7 scripts 15 to 18 and 20 to 22, the command views by format and lane.
Camera.commands={
  [1]={preset(11059,21299,70861,-16384,4506,0),preset(31539,21299,70861,4096,4506,0)},
  [2]={preset(2867,21299,70861,-24576,4506,0),Camera.command,preset(39731,21299,70861,12288,4506,0)},
  [3]={preset(35635,31539,111821,8192,14746,40960),preset(15155,31539,111821,-12288,14746,40960),
    preset(43827,31539,111821,16384,14746,40960)},
}

-- ov094 d_0220A050, d_0220A070, d_0220A158 and d_0220A1A0: ours, then theirs.
local function place(x,y,z) return vec(x/4096,y/4096,z/4096) end
local slots={
  [0]={{place(2048,1638,28672),place(1229,1638,-40960)}},
  [1]={{place(-6912,1638,26112),place(9933,1638,-42496)},{place(10240,1638,31232),place(-9011,1638,-47360)}},
  [2]={{place(-16384,1638,28672),place(18432,1638,-49152)},{place(3072,1638,19456),place(3021,1638,-36864)},
    {place(21248,1638,25344),place(-17971,1638,-49152)}},
  [3]={{place(0,1638,28672),place(0,1638,-32768)},{place(-17740,1638,59393),place(17738,1638,-63489)},
    {place(17738,1638,59393),place(-17740,1638,-63489)}},
}
-- d_02209FC8, d_02209FD0, d_0220A038 and d_0220A008, the size of each.
Camera.sizes={
  [0]={{4144,4543}},
  [1]={{4536,4494},{3690,4896}},
  [2]={{4592,4592},{4720,4366},{3780,5104}},
  [3]={{4160,4252},{3456,5184},{3072,5648}},
}
local function slotTable(back,index,_,format)
  return slots[format or 0][index or 1][back and 1 or 2]
end

function Camera.slotWorld(back,index,count,format)
  return slotTable(back,index,count,format)
end

function Camera.slot(camera,back,index,count,format)
  local world=slotTable(back,index,count,format)
  local x,y,w=camera.at(world.x,world.y,world.z)
  return {x=x,y=y,w=w,world=world}
end

function Camera.view(format,lane,back)
  local own=Camera.views[format]
  if own then return own[lane][back and 1 or 2] end
  return back and Camera.hero or Camera.foe
end

function Camera.trainers(camera,paired)
  if not paired then
    return {{x=camera.trainerX,y=camera.trainerY,scale=camera.trainerScale}}
  end
  -- d_0220A118
  local lX,lY,lS=camera.at(9933/4096,1638/4096,-12)
  local rX,rY,rS=camera.at(-9011/4096,1638/4096,-12)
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
