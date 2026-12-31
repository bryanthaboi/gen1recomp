-- The console's particle library (lib/src/spl_*.c) for move pictures. It
-- keeps the original's whole-number arithmetic (4096 to a unit) and random
-- numbers, so a move always looks the same and uses none of the battle's.
local Binary=require("src.import.gen5.Binary")
local U=require("src.core.game4.battle.anim.Util")
local Spl={}
Spl.__index=Spl
local floor,sqrt,abs=math.floor,math.sqrt,math.abs
local mul,div,sinIdx,cosIdx,s16=U.mul,U.div,U.sinIdx,U.cosIdx,U.s16
local EMITTERS,PARTICLES=20,200

-- ------- random numbers

local Random={}
Random.__index=Random
function Spl.random(seed) return setmetatable({seed=seed%4294967296},Random) end
-- One step of seed*0x5EEDF715+0x1B0CB173, split so doubles stay exact.
function Random:next()
  local seed=self.seed
  local lo=seed%65536
  local hi=(seed-lo)/65536
  local a=lo*0xF715
  local b=(hi*0xF715+lo*0x5EED)%65536
  seed=(a+b*65536+0x1B0CB173)%4294967296
  self.seed=seed
  return seed
end
function Random:top(bits) return floor(self:next()/2^(32-bits)) end
-- -1 to 1, and a half to 1, in 4096ths.
function Random:signed() return self:top(9)*16-4096 end
function Random:half() return self:top(9)*8 end
function Random:around(value,range)
  if range==0 then self:next() return floor(255*value/256) end
  return floor((range+255-floor(self:top(8)*range/128))*value/256)
end
-- A value in [-size,size).
function Random:spread(size) return floor((size*self:top(9)-size*256)/256) end

local function normal(x,y,z)
  local size=sqrt(x*x+y*y+z*z)
  if size==0 then return 0,0,0 end
  local by=4096/size
  return floor(x*by+0.5),floor(y*by+0.5),floor(z*by+0.5)
end
local function signedTop(random)
  local v=random:next()
  return floor((v>=2147483648 and v-4294967296 or v)/256)
end
function Random:sphere() return normal(signedTop(self),signedTop(self),signedTop(self)) end
function Random:circle()
  local x=signedTop(self)
  local a,b=normal(x,signedTop(self),0)
  return a,b
end

-- ------- resources

local function resource(r,p)
  local flags=r.u32(p)
  local function bits(at,count) return floor(flags/2^at)%2^count end
  local function has(n) return bits(n,1)==1 end
  local pack=r.u16(p+76)
  local e={place=bits(0,4),draw=bits(4,2),circle=bits(6,2),randomTurn=has(13),selfEnd=has(14),
    followEmitter=has(15),axis=bits(17,2),plane=bits(19,1),randomLoop=has(20),
    childFirst=has(21),hidden=has(22),cameraOffset=has(23),
    x=r.s32(p+4),y=r.s32(p+8),z=r.s32(p+12),count=r.s32(p+16),radius=r.s32(p+20),length=r.s32(p+24),
    ax=r.s16(p+28),ay=r.s16(p+30),az=r.s16(p+32),color=r.u16(p+34),
    velocity=r.s32(p+36),along=r.s32(p+40),scale=r.s32(p+44),aspect=r.s16(p+48),
    delay=r.u16(p+50),turnMin=r.s16(p+52),turnMax=r.s16(p+54),turn=r.u16(p+56),turning=has(12),
    life=r.u16(p+60),particleLife=r.u16(p+62),varyScale=r.u8(p+64),varyLife=r.u8(p+65),varyVelocity=r.u8(p+66),
    interval=r.u8(p+68),alpha=r.u8(p+69),resist=r.u8(p+70)+0x180,texture=r.u8(p+71),
    loop=r.u8(p+72)}
  e.stretch=r.u8(p+73)+r.u8(p+74)*256
  local s=r.u8(p+75)
  e.repeatS,e.repeatT,e.scaleAxes,e.centre=2^(s%4),2^(floor(s/4)%4),floor(s/16)%8,s>=128
  if pack%2==1 then e.repeatS=-e.repeatS end
  if floor(pack/2)%2==1 then e.repeatT=-e.repeatT end
  e.dx,e.dy=r.s16(p+80),r.s16(p+82)
  p=p+88
  if has(8) then
    e.scales={from=r.s16(p),mid=r.s16(p+2),to=r.s16(p+4),first=r.u8(p+6),last=r.u8(p+7),loop=r.u8(p+8)%2==1}
    p=p+12
  end
  if has(9) then
    local f=r.u8(p+8)
    e.colors={from=r.u16(p),to=r.u16(p+2),first=r.u8(p+4),peak=r.u8(p+5),last=r.u8(p+6),
      random=f%2==1,loop=floor(f/2)%2==1,smooth=floor(f/4)%2==1}
    p=p+12
  end
  if has(10) then
    local a=r.u16(p)
    e.alphas={from=a%32,mid=floor(a/32)%32,to=floor(a/1024)%32,flicker=r.u8(p+2),loop=r.u8(p+3)%2==1,
      first=r.u8(p+4),last=r.u8(p+5)}
    p=p+8
  end
  if has(11) then
    local f=r.u8(p+10)
    e.frames={count=r.u8(p+8),each=r.u8(p+9),random=f%2==1,loop=floor(f/2)%2==1}
    for i=0,7 do e.frames[i]=r.u8(p+i) end
    p=p+12
  end
  if has(16) then
    local f=r.u16(p)
    local function part(at,count) return floor(f/2^at)%2^count end
    local size=r.u8(p+16)
    e.child={fields=part(0,1)==1,scales=part(1,1)==1,fades=part(2,1)==1,turn=part(3,2),
      followEmitter=part(5,1)==1,recolor=part(6,1)==1,draw=part(7,2),axis=part(9,2),plane=part(11,1),
      vary=r.s16(p+2),to=r.s16(p+4),life=r.u16(p+6),velocity=r.u8(p+8),scale=r.u8(p+9),color=r.u16(p+10),
      count=r.u8(p+12),start=r.u8(p+13),interval=r.u8(p+14),texture=r.u8(p+15),
      repeatS=2^(size%4),repeatT=2^(floor(size/4)%4)}
    local turned=floor(size/16)
    if turned%2==1 then e.child.repeatS=-e.child.repeatS end
    if floor(turned/2)%2==1 then e.child.repeatT=-e.child.repeatT end
    p=p+20
  end
  local fields={}
  e.fields=fields
  local function vec(at) return r.s32(at),r.s32(at+4),r.s32(at+8) end
  if has(24) then
    fields[#fields+1]={kind="gravity",x=r.s16(p),y=r.s16(p+2),z=r.s16(p+4)}
    p=p+8
  end
  if has(25) then
    fields[#fields+1]={kind="random",x=r.s16(p),y=r.s16(p+2),z=r.s16(p+4),interval=r.u16(p+6)}
    p=p+8
  end
  if has(26) then
    local f={kind="magnet",mag=r.s16(p+12)}
    f.x,f.y,f.z=vec(p)
    fields[#fields+1]=f
    p=p+16
  end
  if has(27) then
    fields[#fields+1]={kind="spin",turn=r.u16(p),axis=r.u16(p+2)}
    p=p+4
  end
  if has(28) then
    fields[#fields+1]={kind="collision",y=r.s32(p),bounce=r.s16(p+4),type=r.u16(p+6)%4}
    p=p+8
  end
  if has(29) then
    local f={kind="converge",mag=r.s16(p+12)}
    f.x,f.y,f.z=vec(p)
    fields[#fields+1]=f
    p=p+16
  end
  return e,p
end

local banks=setmetatable({},{__mode="k"})
function Spl.bank(cart,path,id)
  local all=banks[cart]
  if not all then all={};banks[cart]=all end
  local key=path..":"..id
  if not all[key] then
    local r=Binary.reader(cart:member(path,id))
    assert(r.sub(0,4)==" APS","invalid particles")
    local out,p={},32
    for i=0,r.u16(8)-1 do out[i],p=resource(r,p) end
    assert(p==r.u32(24),"invalid particle resources")
    all[key]=out
  end
  return all[key]
end

-- ------- a system: twenty emitters and two hundred particles at most

function Spl.new(cart,path,id,random)
  return setmetatable({resources=Spl.bank(cart,path,id),path=path,id=id,random=random,
    fields={},emitters={},used=0,up=1,perspective=1,cycle=0},Spl)
end

function Spl:emit(index)
  local e=self.resources[index]
  if not e or #self.emitters>=EMITTERS then return end
  -- Placement may change the forces, for later emitters of the kind too.
  local fields=self.fields[index]
  if not fields then
    fields={}
    self.fields[index]=fields
    for i,field in ipairs(e.fields) do
      fields[i]={}
      for k,v in pairs(field) do fields[i][k]=v end
    end
  end
  local m={system=self,res=e,x=e.x,y=e.y,z=e.z,ix=0,iy=0,iz=0,vx=0,vy=0,vz=0,age=0,part=0,
    ax=e.ax,ay=e.ay,az=e.az,turn=e.turn,count=e.count,radius=e.radius,length=e.length,
    velocity=e.velocity,along=e.along,scale=e.scale,particleLife=e.particleLife,
    interval=e.interval,alpha=e.alpha,color=0x7FFF,fields=fields,particles={},children={}}
  self.emitters[#self.emitters+1]=m
  return m
end
function Spl:remove(m)
  for i,other in ipairs(self.emitters) do
    if other==m then
      self.used=self.used-#m.particles-#m.children
      table.remove(self.emitters,i)
      return
    end
  end
end

-- Two directions across the emitter's axis, and points measured along them.
local function crossAxes(m)
  local x,y,z
  local circle=m.res.circle
  if circle==2 then x,y,z=4096,0,0 elseif circle==1 then x,y,z=0,4096,0
  elseif circle==0 then x,y,z=0,0,4096 else x,y,z=normal(m.ax,m.ay,m.az) end
  local bx,by=0,4096
  if abs(y)==4096 then bx,by=4096,0 end
  local ax,ay,az=-mul(z,by),mul(z,bx),mul(x,by)-mul(y,bx)
  local cx,cy,cz=mul(y,az)-mul(z,ay),mul(z,ax)-mul(x,az),mul(x,ay)-mul(y,ax)
  ax,ay,az=normal(ax,ay,az)
  cx,cy,cz=normal(cx,cy,cz)
  m.a,m.b={ax,ay,az},{cx,cy,cz}
  m.n={normal(mul(ay,cz)-mul(az,cy),mul(az,cx)-mul(ax,cz),mul(ax,cy)-mul(ay,cx))}
end
local function onAxes(m,x,y,z)
  local a,b,n=m.a,m.b,m.n
  return mul(z,n[1])+mul(x,a[1])+mul(y,b[1]),
    mul(z,n[2])+mul(x,a[2])+mul(y,b[2]),
    mul(z,n[3])+mul(x,a[3])+mul(y,b[3])
end

local function along(m,random) return floor((m.length*random:top(9)-m.length*256)/256) end
local places={
  [0]=function() return 0,0,0 end,
  function(m,random) local x,y,z=random:sphere() return mul(x,m.radius),mul(y,m.radius),mul(z,m.radius) end,
  function(m,random) local x,y=random:circle() return onAxes(m,mul(x,m.radius),mul(y,m.radius),0) end,
  function(m,_,i,count)
    local angle=floor(i*65536/count)
    return onAxes(m,mul(sinIdx(angle),m.radius),mul(cosIdx(angle),m.radius),0)
  end,
  function(m,random)
    local x,y,z=random:sphere()
    x=mul(mul(x,m.radius),random:signed())
    y=mul(mul(y,m.radius),random:signed())
    return x,y,mul(mul(z,m.radius),random:signed())
  end,
  function(m,random)
    local x,y=random:circle()
    x=mul(mul(x,m.radius),random:signed())
    return onAxes(m,x,mul(mul(y,m.radius),random:signed()),0)
  end,
  function(m,random)
    local x,y=random:circle()
    local px,py,pz=onAxes(m,mul(x,m.radius),mul(y,m.radius),along(m,random))
    return px,py,pz,x,y
  end,
  function(m,random)
    local x,y=random:circle()
    local a=mul(mul(x,m.radius),random:signed())
    local b=mul(mul(y,m.radius),random:signed())
    return onAxes(m,a,b,along(m,random))
  end,
  function(m,random)
    local x,y,z=random:sphere()
    if m.n[1]*x+m.n[2]*y+m.n[3]*z<=0 then x,y,z=-x,-y,-z end
    return mul(x,m.radius),mul(y,m.radius),mul(z,m.radius)
  end,
  function(m,random)
    local x,y,z=random:sphere()
    if m.n[1]*x+m.n[2]*y+m.n[3]*z<0 then x,y,z=-x,-y,-z end
    x=mul(mul(x,m.radius),random:half())
    y=mul(mul(y,m.radius),random:half())
    return x,y,mul(mul(z,m.radius),random:half())
  end,
}

local function generate(self,m)
  local e,random=m.res,self.random
  local total=m.count+m.part
  local count=floor(total/4096)
  m.part=total%4096
  if e.place==2 or e.place==3 or e.place>=5 then crossAxes(m) end
  for i=0,count-1 do
    if self.used>=PARTICLES then return end
    self.used=self.used+1
    local x,y,z,cx,cy=places[e.place](m,random,i,count)
    local out=random:around(m.velocity,e.varyVelocity)
    local ahead=random:around(m.along,e.varyVelocity)
    local nx,ny,nz
    if e.place==6 then
      local a,b=m.a,m.b
      nx,ny,nz=normal(mul(cx,a[1])+mul(cy,b[1]),mul(cx,a[2])+mul(cy,b[2]),mul(cx,a[3])+mul(cy,b[3]))
    elseif x==0 and y==0 and z==0 then nx,ny,nz=random:sphere()
    else nx,ny,nz=normal(x,y,z) end
    local p={x=x,y=y,z=z,age=0,ex=m.x,ey=m.y,ez=m.z,
      vx=m.ix+mul(nx,out)+mul(m.ax,ahead),vy=m.iy+mul(ny,out)+mul(m.ay,ahead),vz=m.iz+mul(nz,out)+mul(m.az,ahead)}
    p.scale,p.grow=random:around(m.scale,e.varyScale),4096
    p.color=e.color
    if e.colors and e.colors.random then
      local pick=random:top(12)%3
      p.color=pick==0 and e.colors.from or pick==1 and e.color or e.colors.to
    end
    p.alpha,p.fade=m.alpha,31
    p.turn=e.randomTurn and random:next()%65536 or m.turn
    p.turning=e.turning and floor((e.turnMin*4096+(e.turnMax-e.turnMin)*random:top(12))/4096) or 0
    p.life=floor((255-floor(random:top(8)*e.varyLife/256))*m.particleLife/256)+1
    p.texture=e.texture
    if e.frames then p.texture=e.frames[e.frames.random and random:top(12)%e.frames.count or 0] end
    p.loopRate,p.rate=floor(65535/e.loop),floor(65535/p.life)
    p.offset=e.randomLoop and random:top(8) or 0
    m.particles[#m.particles+1]=p
  end
end

local function spawn(self,m,parent)
  local c,random=m.res.child,self.random
  for _=1,c.count do
    if self.used>=PARTICLES then return end
    self.used=self.used+1
    local p={x=parent.x,y=parent.y,z=parent.z,ex=parent.ex,ey=parent.ey,ez=parent.ez,age=0}
    p.vx=mul(parent.vx,c.velocity*16)+random:spread(c.vary)
    p.vy=mul(parent.vy,c.velocity*16)+random:spread(c.vary)
    p.vz=mul(parent.vz,c.velocity*16)+random:spread(c.vary)
    p.scale,p.grow=floor(floor(parent.scale*parent.grow/4096)*(c.scale+1)/64),4096
    p.color=c.recolor and c.color or parent.color
    p.alpha,p.fade=floor(parent.alpha*(parent.fade+1)/32),31
    p.turn=c.turn==0 and 0 or parent.turn
    p.turning=c.turn==2 and parent.turning or 0
    p.life,p.texture=c.life,c.texture
    m.children[#m.children+1]=p
  end
end

-- ------- changes over a particle's life, measured from 0 to 255

local function between(a,b,t,span)
  local out=0
  for i=0,2 do
    local x,y=floor(a/32^i)%32,floor(b/32^i)%32
    out=out+(x+div(t*(y-x),span))*32^i
  end
  return out
end
local function recolor(p,e,t)
  local c=e.colors
  if t<c.first then p.color=c.from
  elseif t<c.peak then p.color=c.smooth and between(c.from,e.color,t-c.first,c.peak-c.first) or e.color
  elseif t<c.last then p.color=c.smooth and between(e.color,c.to,t-c.peak,c.last-c.peak) or c.to
  else p.color=c.to end
end
local function resize(p,e,t)
  local s=e.scales
  if t<s.first then p.grow=s16(s.from+div((s.mid-s.from)*t,s.first))
  elseif t<s.last or s.last==255 then p.grow=t<s.last and s.mid or s.to
  else p.grow=s16(s.to+div((s.to-s.mid)*(t-255),255-s.last)) end
end
local function refade(p,e,t,random)
  local a=e.alphas
  local alpha
  if t<a.first then alpha=a.from+div(t*(a.mid-a.from),a.first)
  elseif t<a.last then alpha=a.mid
  elseif a.last==255 then alpha=a.to
  else alpha=a.to+div((t-255)*(a.to-a.mid),255-a.last) end
  p.fade=floor(alpha*(255-floor(a.flicker*random:top(8)/256))/256)%32
end
local function repaint(p,e,t)
  local f=e.frames
  for i=0,f.count-1 do
    if t<f.each*(i+1) then p.texture=f[i] return end
  end
end

-- ------- forces

local forces={
  gravity=function(f,_,acc) acc[1],acc[2],acc[3]=acc[1]+f.x,acc[2]+f.y,acc[3]+f.z end,
  random=function(f,p,acc,_,random)
    if p.age%f.interval~=0 then return end
    acc[1]=acc[1]+random:spread(f.x)
    acc[2]=acc[2]+random:spread(f.y)
    acc[3]=acc[3]+random:spread(f.z)
  end,
  magnet=function(f,p,acc)
    acc[1]=acc[1]+floor(f.mag*(f.x-p.x-p.vx)/4096)
    acc[2]=acc[2]+floor(f.mag*(f.y-p.y-p.vy)/4096)
    acc[3]=acc[3]+floor(f.mag*(f.z-p.z-p.vz)/4096)
  end,
  spin=function(f,p)
    local s,c=sinIdx(f.turn),cosIdx(f.turn)
    local x,y,z=p.x,p.y,p.z
    if f.axis==0 then p.y,p.z=floor((y*c-z*s)/4096),floor((y*s+z*c)/4096)
    elseif f.axis==1 then p.x,p.z=floor((x*c+z*s)/4096),floor((z*c-x*s)/4096)
    else p.x,p.y=floor((x*c-y*s)/4096),floor((x*s+y*c)/4096) end
  end,
  collision=function(f,p,_,m)
    local y=m.floor or f.y
    local crossed=p.ey<y and p.ey+p.y>y or p.ey>=y and p.ey+p.y<y
    if not crossed then return end
    p.y=y-p.ey
    if f.type==0 then p.age=p.life elseif f.type==1 then p.vy=-mul(p.vy,f.bounce) end
  end,
  converge=function(f,p)
    p.x,p.y,p.z=p.x+mul(f.mag,f.x-p.x),p.y+mul(f.mag,f.y-p.y),p.z+mul(f.mag,f.z-p.z)
  end,
}

local acc={0,0,0}
local function move(self,m,p,fields)
  acc[1],acc[2],acc[3]=0,0,0
  for i=1,#fields do
    local f=fields[i]
    forces[f.kind](f,p,acc,m,self.random)
  end
  local resist=m.res.resist
  p.turn=(p.turn+p.turning)%65536
  p.vx=floor(p.vx*resist/512)+acc[1]
  p.vy=floor(p.vy*resist/512)+acc[2]
  p.vz=floor(p.vz*resist/512)+acc[3]
  p.x,p.y,p.z=p.x+p.vx+m.vx,p.y+p.vy+m.vy,p.z+p.vz+m.vz
end

local none={}
local function step(self,m)
  local e,random=m.res,self.random
  if (e.life==0 or m.age<e.life) and m.age%m.interval==0 and not m.ended and not m.paused and m.started then
    generate(self,m)
  end
  for i=#m.particles,1,-1 do
    local p=m.particles[i]
    local once=floor(p.rate*p.age/256)
    local again=(p.offset+floor(p.loopRate*p.age/256))%256
    if e.scales then resize(p,e,e.scales.loop and again or once%256) end
    if e.colors and not e.colors.random then recolor(p,e,e.colors.loop and again or once%256) end
    if e.alphas then refade(p,e,e.alphas.loop and again or once%256,random) end
    if e.frames and not e.frames.random then repaint(p,e,e.frames.loop and again or once%256) end
    if e.followEmitter then p.ex,p.ey,p.ez=m.x,m.y,m.z end
    move(self,m,p,m.fields)
    if e.child then
      local since=p.age*4096-floor(p.life*4096*e.child.start/256)
      if since>=0 and floor(since/4096)%e.child.interval==0 then spawn(self,m,p) end
    end
    p.age=p.age+1
    if p.age>p.life then table.remove(m.particles,i);self.used=self.used-1 end
  end
  local c=e.child
  if c then
    local fields=c.fields and m.fields or none
    for i=#m.children,1,-1 do
      local p=m.children[i]
      local t=div(p.age*256,p.life)%256
      if c.scales then p.grow=s16(c.to+div((c.to-4096)*(t-255),255)) end
      if c.fades then p.fade=div((255-t)*31,255) end
      if c.followEmitter then p.ex,p.ey,p.ez=m.x,m.y,m.z end
      move(self,m,p,fields)
      p.age=p.age+1
      if p.age>p.life then table.remove(m.children,i);self.used=self.used-1 end
    end
  end
  m.age=m.age+1
end

function Spl:update()
  for i=#self.emitters,1,-1 do
    local m=self.emitters[i]
    local e=m.res
    if not m.started and m.age>=e.delay then m.started,m.age=true,0 end
    if not m.stopped and (not m.half or self.cycle==m.half-1) then step(self,m) end
    if (e.selfEnd and e.life~=0 and m.started and m.age>e.life or m.ended)
      and #m.particles==0 and #m.children==0 then table.remove(self.emitters,i) end
  end
  self.cycle=1-self.cycle
end

-- ------- what to draw

-- The camera looks at the target from four units away and shows four units
-- up and down. A row of the list: texture, then the picture's middle and its
-- two half sides in screen pixels, repeats, strength, colour and depth.
local FIELDS=14
Spl.FIELDS=FIELDS
local function camera(self)
  local c=self.camera or {x=0,y=0,z=16384,tx=0,ty=0,tz=0}
  local bx,by,bz=c.x-c.tx,c.y-c.ty,c.z-c.tz
  local size=sqrt(bx*bx+by*by+bz*bz)
  bx,by,bz=bx/size,by/size,bz/size
  local ux,uy,uz=c.ux or 0,(c.uy or 1)*self.up,c.uz or 0
  -- right = up x back, up = back x right
  local rx,ry,rz=uy*bz-uz*by,uz*bx-ux*bz,ux*by-uy*bx
  local s=sqrt(rx*rx+ry*ry+rz*rz)
  if s==0 then rx,ry,rz,s=1,0,0,1 end
  rx,ry,rz=rx/s,ry/s,rz/s
  return {x=c.x,y=c.y,z=c.z,rx=rx,ry=ry,rz=rz,
    ux=by*rz-bz*ry,uy=bz*rx-bx*rz,uz=bx*ry-by*rx,bx=bx,by=by,bz=bz}
end
local function row(self,cam,out,m,p,kind,axis,plane,s,t,dx,dy)
  local e=m.res
  local alpha=floor(p.alpha*(p.fade+1)/32)
  if alpha<=0 then return end
  local sx,sy=p.scale*e.aspect/4096,p.scale
  local grow=p.grow/4096
  if e.scaleAxes==0 then sx,sy=sx*grow,sy*grow
  elseif e.scaleAxes==1 then sx=sx*grow
  elseif e.scaleAxes==2 or kind==0 then sy=sy*grow end
  local wx,wy,wz=p.x+p.ex,p.y+p.ey,p.z+p.ez
  local ox,oy=0,0
  if e.cameraOffset then
    wx,wy,wz=wx-e.x,wy-e.y,wz-e.z
    ox,oy=e.x,e.y
  end
  wx,wy,wz=wx-cam.x,wy-cam.y,wz-cam.z
  local vx=wx*cam.rx+wy*cam.ry+wz*cam.rz+ox
  local vy=wx*cam.ux+wy*cam.uy+wz*cam.uz+oy
  local away=-(wx*cam.bx+wy*cam.by+wz*cam.bz)-(e.cameraOffset and e.z or 0)
  local zoom,depth=self.zoom or 96/16384,-1
  if self.perspective==0 then
    if away<=4096 then return end
    zoom=(self.focal or 96)/away
    depth=901/899-1800/899*4096/away
  end
  -- The picture's sides on the camera's plane.
  local ax,ay,bx,by
  if kind==0 then
    local sine,cosine=sinIdx(p.turn)/4096,cosIdx(p.turn)/4096
    ax,ay,bx,by=cosine*sx,sine*sx,-sine*sy,cosine*sy
  elseif kind==1 then
    local x=p.vy*cam.bz-p.vz*cam.by
    local y=p.vz*cam.bx-p.vx*cam.bz
    local z=p.vx*cam.by-p.vy*cam.bx
    local size=sqrt(x*x+y*y+z*z)
    if size==0 then return end
    x,y,z=x/size,y/size,z/size
    local qx,qy=x*cam.rx+y*cam.ry+z*cam.rz,x*cam.ux+y*cam.uy+z*cam.uz
    local speed=sqrt(p.vx^2+p.vy^2+p.vz^2)
    local dot=abs(p.vx*cam.bx+p.vy*cam.by+p.vz*cam.bz)/speed
    sy=sy*((1-dot)*e.stretch/4096+1)
    ax,ay,bx,by=qx*sx,qy*sx,-qy*sy,qx*sy
  else
    -- Row vectors: the picture's own x, y and z after its turn.
    local sine,cosine=sinIdx(p.turn)/4096,cosIdx(p.turn)/4096
    local r
    if axis==0 then r={{cosine,0,-sine},{0,1,0},{sine,0,cosine}}
    else
      local a,b=(1-cosine)/3,sine*0.57735
      local diag,pos,neg=a+cosine,a+b,a-b
      r={{diag,neg,pos},{pos,diag,neg},{neg,pos,diag}}
    end
    if kind==3 then
      local x,y,z=p.vx,p.vy,p.vz
      if e.centre then x,y,z=-p.x,-p.y,-p.z end
      local size=sqrt(x*x+y*y+z*z)
      if size==0 then return end
      x,y,z=x/size,y/size,z/size
      local ux,uy=0,1
      if y>0.8 or y<-0.8 then ux,uy=1,0 end
      local c1={y*0-z*uy,z*ux-x*0,x*uy-y*ux}
      local c2={y*c1[3]-z*c1[2],z*c1[1]-x*c1[3],x*c1[2]-y*c1[1]}
      for i=1,3 do
        local v=r[i]
        r[i]={v[1]*c1[1]+v[2]*x+v[3]*c2[1],v[1]*c1[2]+v[2]*y+v[3]*c2[2],v[1]*c1[3]+v[2]*z+v[3]*c2[3]}
      end
    end
    local a,b=r[1],plane==0 and r[2] or r[3]
    ax=(a[1]*cam.rx+a[2]*cam.ry+a[3]*cam.rz)*sx
    ay=(a[1]*cam.ux+a[2]*cam.uy+a[3]*cam.uz)*sx
    bx=(b[1]*cam.rx+b[2]*cam.ry+b[3]*cam.rz)*sy
    by=(b[1]*cam.ux+b[2]*cam.uy+b[3]*cam.uz)*sy
  end
  vx,vy=vx+ax*dx/4096+bx*dy/4096,vy+ay*dx/4096+by*dy/4096
  local n=#out
  local across=zoom*(self.across or 1)
  out[n+1],out[n+2],out[n+3]=p.texture,128+vx*across,96-vy*zoom
  out[n+4],out[n+5],out[n+6],out[n+7]=ax*across,-ay*zoom,bx*across,-by*zoom
  out[n+8],out[n+9],out[n+10]=s,t,alpha
  -- Each part of the colour is multiplied by the emitter's.
  local c,by32=p.color,m.color
  out[n+11]=floor(c%32*(by32%32)/32)
  out[n+12]=floor(floor(c/32)%32*(floor(by32/32)%32)/32)
  out[n+13]=floor(floor(c/1024)%32*(floor(by32/1024)%32)/32)
  out[n+14]=depth
end
function Spl:list()
  local out={path=self.path,id=self.id}
  local cam=camera(self)
  for i=#self.emitters,1,-1 do
    local m=self.emitters[i]
    local e,c=m.res,m.res.child
    local function children()
      if not c then return end
      for j=#m.children,1,-1 do
        row(self,cam,out,m,m.children[j],c.draw,c.axis,c.plane,c.repeatS,c.repeatT,0,0)
      end
    end
    if e.childFirst then children() end
    if not e.hidden then
      for j=#m.particles,1,-1 do
        row(self,cam,out,m,m.particles[j],e.draw,e.axis,e.plane,e.repeatS,e.repeatT,e.dx,e.dy)
      end
    end
    if not e.childFirst then children() end
  end
  if #out>0 then return out end
end
return Spl
