-- TitleScreenAnim_SetCameraInitialPos, sCameraScript_HG and sCameraScript_SS.
-- Both camera tracks advance on the same 30 Hz application clock.
local Flight = {rate=30,delay=30,duration=2340,fade=60,black=6,idle=75,press=68}
local sqrt,abs,floor=math.sqrt,math.abs,math.floor
local function track(shots)
  shots.cycle=0
  for i,to in ipairs(shots) do
    local from=shots[i==1 and #shots or i-1]
    local distance=math.max(abs(to[1]-from[1]),abs(to[2]-from[2]),abs(to[3]-from[3]))
    -- The camera steps each unfinished axis by five, then spends an update
    -- at the target before the next hold begins.
    to.length=to[4]*30+distance/5+1
    shots.cycle=shots.cycle+to.length
  end
  return shots
end
local gold=track({
  {180,177,301,10}, {335,-293,296,5}, {180,177,301,5}, {625,152,256,10},
})
local silver=track({
  {105,162,291,10}, {395,432,191,5}, {105,162,291,5}, {420,87,331,10},
})

function Flight.position(tick,version)
  local shots=version=="soulsilver" and silver or gold
  local time=math.max(0,floor(tick)-Flight.delay)%shots.cycle
  local from=shots[#shots]
  for _,to in ipairs(shots) do
    if time<to.length then
      local step=math.max(0,time-to[4]*30)*5
      local function axis(i)
        local d=to[i]-from[i]
        return from[i]+math.max(-step,math.min(step,d))
      end
      return axis(1),axis(2),axis(3)
    end
    time=time-to.length
    from=to
  end
end

-- Right, up and back are world-space unit vectors. The target stays
-- fixed while the camera crosses above and below the moving model.
function Flight.camera(tick,version)
  local x,y,z=Flight.position(tick,version)
  local dx,dy,dz=x+2,y-124,z+38
  local horiz=sqrt(dx*dx+dz*dz)
  local dist=sqrt(horiz*horiz+dy*dy)
  local rx,rz=dz/horiz,-dx/horiz
  local bx,by,bz=dx/dist,dy/dist,dz/dist
  return {eye={x,y,z},right={rx,0,rz},up={by*rz,horiz/dist,-by*rx},back={bx,by,bz}}
end

local focal=96/math.tan(0xB60*math.pi/32768)
Flight.focal=focal
local function smooth(t)
  t=math.max(0,math.min(1,t))
  return t*t*(3-2*t)
end

function Flight.viewport(camera,dual)
  if dual then return {127.5,95.5,focal} end
  -- Restore the full lower-screen projection for the view up into the
  -- galaxy. Only the daytime framing makes room for the second screen.
  local tilt=-camera.back[2]
  local center=114+4*smooth((tilt-0.08)/0.22)
  local low=smooth((tilt-0.49)/0.17)
  return {128,center+(96-center)*low,focal*(0.83+0.17*low)}
end

local function billboard(m,camera)
  -- A Nitro BB command preserves column lengths and world position.
  for i=1,3 do
    local length=sqrt(m[i]^2+m[i+4]^2+m[i+8]^2)
    local axis=i==1 and camera.right or i==2 and camera.up or camera.back
    m[i],m[i+4],m[i+8]=axis[1]*length,axis[2]*length,axis[3]*length
  end
end

function Flight.pose(model,joints,tick,camera)
  for i=0,model.count-1 do
    local node=model.nodes[i]
    local m=model:pose(i,joints:sample(tick,i,node.bind))
    if node.billboard then billboard(m,camera) end
  end
  return model:skin()
end

-- src/title_screen.c:162
function Flight.closing(elapsed,idle,level)
  local white=0
  if not idle then
    white=elapsed<8 and level(elapsed-1,5,0,16) or level(elapsed-7,12,16,0)
  end
  return white,level(elapsed-(idle and 58 or 61),Flight.black,0,16)
end

-- src/title_screen.c:853
function Flight.overlay(tick,cameraTick,dual,version)
  local logo=math.min(31,math.max(0,tick-Flight.delay-2))
  -- Only the upper-screen logo yields to the low pass. Freeze its
  -- placement along with the camera when Start is pressed.
  local _,y=Flight.position(cameraTick or tick,version)
  local hide=(dual or version=="soulsilver") and 0 or smooth((150-y)/110)
  return logo*(1-hide),15-floor(logo/2),tick>=45 and tick%45<30
end

-- src/title_screen.c:654
function Flight.glow(tick)
  local step=tick%144
  return step<=61 and step or math.max(0,122-step)
end

return Flight
