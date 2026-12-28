-- Integer motions shared by the move pictures (src/battle/battle_anim_util.c).
-- Positions are whole pixels, scales 256ths, angles 65536ths of a turn, and
-- the running values keep twelve binary places like the original.
local U={}
local floor,ceil,abs=math.floor,math.ceil,math.abs
local FX=4096

-- C division and the console's rounded multiply and divide.
local function div(a,b)
  local q=a/b
  return q<0 and ceil(q) or floor(q)
end
local function mul(a,b) return floor((a*b+2048)/FX) end
local function fxdiv(a,b) return floor(a*FX/b+0.5) end
local function s16(v) v=v%65536; return v>=32768 and v-65536 or v end
local function s8(v) v=v%256; return v>=128 and v-256 or v end
local function s32(v) v=v%4294967296; return v>=2147483648 and v-4294967296 or v end
U.div,U.mul,U.fxdiv,U.s16,U.s8,U.s32=div,mul,fxdiv,s16,s8,s32

-- The sine table has 4096 steps.
local sine={}
for i=0,4095 do sine[i]=floor(math.sin(i*math.pi/2048)*FX+0.5) end
function U.sinIdx(a) return sine[floor(a%65536/16)] end
function U.cosIdx(a) return sine[(floor(a%65536/16)+1024)%4096] end
local sinIdx,cosIdx=U.sinIdx,U.cosIdx

local function step(from,to,duration) return fxdiv((to-from)*FX,duration*FX) end

-- ------- straight lines

function U.linear(x0,x1,y0,y1,duration)
  return {x=x0,y=y0,left=duration,sx=step(x0,x1,duration),sy=step(y0,y1,duration),cx=x0*FX,cy=y0*FX}
end
function U.linearStep(m)
  if m.left==0 then return false end
  m.left=m.left-1
  m.cx,m.cy=m.cx+m.sx,m.cy+m.sy
  m.x,m.y=floor(m.cx/FX),floor(m.cy/FX)
  return true
end

-- ------- waves: x follows a sine, y a cosine. Amplitudes have twelve places.

function U.sin(x0,x1,y0,y1,ampX,ampY,duration)
  return {x=0,y=0,left=duration,ax=x0,ay=y0,ampX=ampX,ampY=ampY,
    sx=div(x1-x0,duration),sy=div(y1%65536-y0,duration)}
end
function U.sinFromStep(x0,x1,y0,y1,ampX,ampY,by)
  if x0>x1 then by=-by end
  by=s16(by)
  local count=ceil(abs((x1-x0)/by))
  return {x=0,y=0,left=count,ax=x0,ay=y0,ampX=ampX,ampY=ampY,sx=by,sy=div(y1%65536-y0,count)}
end
function U.sinStep(m)
  if m.left==0 then return false end
  m.left=m.left-1
  m.ax,m.ay=(m.ax+m.sx)%65536,(m.ay+m.sy)%65536
  m.x=floor(mul(sinIdx(m.ax),m.ampX)/FX)
  m.y=floor(mul(cosIdx(m.ay),m.ampY)/FX)
  return true
end
function U.circle(rounds,duration)
  local m=U.sin(0,0xFFFF,0,0xFFFF,0x20000,-0x8000,duration)
  m.left=m.left*rounds
  return m
end

-- A line with a vertical arc on top.
function U.arc(x0,x1,y0,y1,duration,amplitude)
  local m=U.linear(x0,x1,y0,y1,duration)
  m.arc=U.sin(0,0,0x3FFF,0xBFFF,0,amplitude,duration)
  return m
end
function U.arcStep(m)
  local line,wave=U.linearStep(m),U.sinStep(m.arc)
  m.x,m.y=m.x+m.arc.x,m.y+m.arc.y
  return line or wave
end

-- ------- single values

function U.value(from,to,duration)
  return {value=from,left=duration,by=floor(step(from,to,duration)/FX)}
end
function U.valueStep(m)
  if m.left==0 then return false end
  m.left,m.value=m.left-1,m.value+m.by
  return true
end
function U.valueFx(from,to,duration)
  return {value=from,left=duration,by=step(from,to,duration),at=from*FX}
end
function U.valueFxStep(m)
  if m.left==0 then return false end
  m.left,m.at=m.left-1,m.at+m.by
  m.value=floor(m.at/FX)
  return true
end
function U.cos(from,to,amplitude,duration)
  return {value=0,left=duration,angle=from,amp=amplitude,by=floor((to-from)%4294967296/duration)}
end
function U.cosStep(m)
  if m.left==0 then return false end
  m.left,m.angle=m.left-1,(m.angle+m.by)%65536
  m.value=floor(mul(cosIdx(m.angle),m.amp)/FX)
  return true
end

-- ------- sizes, in 256ths

function U.scaleXY(x0,x1,y0,y1,divisor,duration)
  return U.linear(div(x0*256,divisor),div(x1*256,divisor),div(y0*256,divisor),div(y1*256,divisor),duration)
end
function U.scale(from,divisor,to,duration) return U.scaleXY(from,to,from,to,divisor,duration) end
U.scaleStep=U.linearStep

-- Half the height an 80 pixel picture (without inset rows at each end) loses.
function U.scaleOffset(inset,scale)
  local height=(80-2*inset)*FX
  local offset=height-fxdiv(mul(height,scale*FX),256*FX)
  if offset%FX~=0 then offset=offset+FX/2 end
  return div(floor(offset/FX),2)
end
-- The y that keeps the bottom (or with top, the upper edge) of a picture still.
function U.scaledY(y,inset,scale,top)
  local offset=U.scaleOffset(inset,scale)
  if top==1 then return y-inset-offset end
  return y+offset
end

-- ------- shaking: +amp, 0, -amp, 0 with interval ticks between

function U.shake(ampX,ampY,interval,count)
  return {x=0,y=0,timer=interval,interval=interval,count=count,phase=0,px=-ampX,py=-ampY}
end
function U.shakeStep(m)
  if m.count==0 then return false end
  m.timer=m.timer+1
  if m.timer>=m.interval then
    m.timer=0
    m.x,m.px=-m.px,m.x
    m.y,m.py=-m.py,m.y
    m.phase=m.phase+1
    if m.phase>=4 then m.phase,m.count=0,m.count-1 end
  end
  return true
end

-- ------- up to four sprites following one motion after the other

function U.sequence(motion,update,x,y,interval,scale,sprites)
  local m={x=x,y=y,update=update,interval=interval,timer=0,started=0,scale=scale,sprites=sprites,motions={}}
  for i,sprite in ipairs(sprites) do
    local copy={}
    for k,v in pairs(motion) do copy[k]=v end
    m.motions[i],sprite.shown=copy,false
  end
  return m
end
function U.sequenceStep(m)
  local count,running=#m.sprites,false
  if m.interval<=m.timer and m.started<count then
    m.started=m.started+1
    m.sprites[m.started].shown=true
    m.timer=0
  end
  if m.started<count then m.timer=m.timer+1 end
  for i,sprite in ipairs(m.sprites) do
    if i>m.started then running=true
    elseif m.update(m.motions[i]) then
      running=true
      local motion=m.motions[i]
      if m.scale then sprite.sx,sprite.sy=motion.x/256,motion.y/256
      else sprite.x,sprite.y=m.x+motion.x,m.y+motion.y end
    else sprite.shown=false end
  end
  return running
end

-- ------- points

function U.midpoint(x0,y0,x1,y1) return div(x0+x1,2),div(y0+y1,2) end
-- Length with twelve places.
function U.distance(x,y,tx,ty) return floor(math.sqrt((x-tx)^2+(y-ty)^2)*FX) end
function U.angle(x,y,tx,ty)
  local dy,dx=ty-y,x-tx
  local angle=floor(math.atan2(dy,dx)*32768/math.pi+0.5)%65536
  if angle~=0 and dy<0 then angle=(0x7FFF-angle)%65536 end
  return angle
end
-- The next value, and whether the target is reached.
function U.towards(value,target,by)
  value=value+by
  if by<0 and value>target or by>=0 and value<target then return value,false end
  return target,true
end

-- ------- colours of fifteen bits

function U.blend(from,to,amount)
  local out,place=0,1
  for _=1,3 do
    local a,b=floor(from/place)%32,floor(to/place)%32
    out=out+(a+floor((b-a)*amount/16))*place
    place=place*32
  end
  return out
end
function U.gray(color)
  local level=floor((color%32*76+floor(color/32)%32*151+floor(color/1024)%32*29)/256)
  return level*1057
end
return U
