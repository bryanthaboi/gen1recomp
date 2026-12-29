-- SPL particle resources used by the battle move scripts. See spl_manager.c
-- and spl_resource.h. Keep coordinates in DS pixels and time in frames.
local Binary=require("src.import.gen5.Binary")
local Nitro=require("src.core.game4.Nitro")
local band=require("bit").band
local floor,min,max=math.floor,math.min,math.max
local Particles={}
local banks=setmetatable({},{__mode="k"})
local function color(rgb)
  return {rgb%32/31,floor(rgb/32)%32/31,floor(rgb/1024)%32/31}
end

local function resource(r,p)
  local flags=r.u32(p)
  local function has(n) return band(flags,2^n)~=0 end
  local e={kind=flags%16,pointed=floor(flags/16)%4==1,offset=r.u16(p+50),tex=r.u8(p+71),interval=max(1,r.u8(p+68)),
    x=r.s32(p+4)/4096,y=-r.s32(p+8)/4096,resist=(384+r.u8(p+70))/512,
    count=r.u32(p+16)/4096,radius=r.s32(p+20)/4096,aspect=r.s16(p+48)/4096,
    dx=r.s16(p+28)/4096,dy=-r.s16(p+30)/4096,scale=r.s32(p+44)/4096,
    speed=r.s32(p+36)/4096,drift=r.s32(p+40)/4096,alpha=r.u8(p+69)/31,
    life=r.u16(p+62),span=max(1,r.u16(p+60)),color=color(r.u16(p+34)),
    angle=r.u16(p+56)/65536,randomAngle=has(13),
    spin=has(12) and (r.s16(p+52)+r.s16(p+54))/131072 or 0,
    repeatX=2^band(r.u8(p+75),3),repeatY=2^band(floor(r.u8(p+75)/4),3),
    scaleAxes=band(floor(r.u8(p+75)/16),7),variance=r.u8(p+64)/255}
  p=p+88
  if has(8) then
    e.size={r.s16(p)/4096,r.s16(p+2)/4096,r.s16(p+4)/4096,r.u8(p+6),r.u8(p+7)}
    p=p+12
  end
  if has(9) then
    e.tint={color(r.u16(p)),e.color,color(r.u16(p+2)),r.u8(p+4),r.u8(p+5),r.u8(p+6)}
    e.interpolate=band(r.u8(p+8),4)~=0
    p=p+12
  end
  if has(10) then
    local a=r.u16(p)
    e.opacity={a%32/31,floor(a/32)%32/31,floor(a/1024)%32/31,r.u8(p+4),r.u8(p+5)}
    p=p+8
  end
  if has(11) then
    e.frames={}
    for i=1,min(8,r.u8(p+8)) do e.frames[i]=r.u8(p+i-1) end
    e.spacing=max(1,r.u8(p+9))
    e.randomFrame=band(r.u8(p+10),1)~=0
    p=p+12
  end
  if has(16) then
    -- Tackle's one-frame white child is the bright core of each spark.
    -- Longer-lived children use their own motion and are not persistent
    -- highlights on their parent.
    if r.u16(p+6)==1 and band(r.u16(p),64)~=0 and r.u8(p+14)==1 then
      e.core={color=color(r.u16(p+10)),scale=(r.u8(p+9)+1)/64,tex=r.u8(p+15)}
    end
    p=p+20
  end
  if has(24) then e.gravity=-r.s16(p+2)/4096 end
  for i,bytes in ipairs({8,8,16,4,8,16}) do
    if has(23+i) then
      if i==3 then e.pull={x=r.s32(p)/4096,y=-r.s32(p+4)/4096,mag=r.s16(p+12)/4096} end
      if i==4 and r.u16(p+2)==2 then e.turn=r.u16(p)/65536*2*math.pi end
      p=p+bytes
    end
  end
  return e,p
end

function Particles.decode(data)
  local r=Binary.reader(data)
  assert(r.sub(0,4)==" APS" and r.u16(8)<=256 and r.u16(10)<=256,"invalid SPA")
  local set={r=r,textures={},emitters={}}
  local p=32
  for i=0,r.u16(8)-1 do set.emitters[i],p=resource(r,p) end
  assert(p==r.u32(24),"invalid SPA resource section")
  for i=0,r.u16(10)-1 do
    local flags,size=r.u32(p+4),r.u32(p+28)
    local f=flags%16
    local w,h=8*2^(floor(flags/16)%16),8*2^(floor(flags/256)%16)
    assert(r.sub(p,4)==" TPS" and size>=32 and p+size<=r.size and w*h<=262144
      and (f==1 or f==2 or f==3 or f==6),"invalid SPA texture")
    local shared=band(flags,0x20000)~=0 and set.textures[floor(flags/262144)%256]
    set.textures[i]={offset=shared and shared.offset or p+32,format=f,clear=band(flags,65536)~=0,
      wrapX=band(flags,4096)~=0 and (band(flags,16384)~=0 and "mirroredrepeat" or "repeat") or "clamp",
      wrapY=band(flags,8192)~=0 and (band(flags,32768)~=0 and "mirroredrepeat" or "repeat") or "clamp",quads={},
      width=w,height=h,palette=p+r.u32(p+12)}
    p=p+size
  end
  return set
end

function Particles.bank(cart,id)
  banks[cart]=banks[cart] or {}
  local bank=banks[cart]
  if not bank[id] then
    local path=id>=2000 and "a/0/9/5" or id>=1000 and "a/0/9/6" or "a/0/2/9"
    bank[id]=Particles.decode(cart:member(path,id%1000))
  end
  return bank[id]
end

function Particles.texture(g,set,i)
  local tex=set.textures[i]
  if not tex then return end
  if not tex.image then
    local bytes=Nitro.pixels(set,tex,tex.palette)
    local data=love.image.newImageData(tex.width,tex.height,"rgba8",bytes)
    tex.image=g.newImage(data)
    tex.image:setFilter("nearest","nearest")
    tex.image:setWrap(tex.wrapX,tex.wrapY)
    data:release()
  end
  return tex
end

local function tintParticle(g,e,tick,alpha)
  local tint=e.tint
  if not tint then
    g.setColor(e.color[1],e.color[2],e.color[3],alpha)
    return
  end
  local i=tick<tint[5] and 1 or 2
  local first,last=tint[i],tint[i+1]
  local t=tick<tint[i+3] and 0 or 1
  if e.interpolate then
    t=max(0,min(1,(tick-tint[i+3])/max(1,tint[i+4]-tint[i+3])))
  end
  g.setColor(first[1]+(last[1]-first[1])*t,first[2]+(last[2]-first[2])*t,
    first[3]+(last[3]-first[3])*t,alpha)
end

local function curve(keys,t)
  if t<keys[4] then return keys[1]+(keys[2]-keys[1])*t/keys[4] end
  if t>keys[5] then return keys[2]+(keys[3]-keys[2])*(t-keys[5])/(256-keys[5]) end
  return keys[2]
end

-- Seed per emission. Drawing another frame must never consume a battle roll.
local function random(i)
  local n=math.sin(i*81.639)*10000
  return n-floor(n)
end

-- The emitter positioning callbacks in battle_anim_emitter.c convert
-- battler offsets in pixels to 20.12 units by multiplying by 172.
local units=4096/172
function Particles.add(anim,cart,event,delay,source,target)
  if not event.bank then return end
  local set=Particles.bank(cart,event.bank)
  local e=set.emitters[event.id]
  if not e then return end
  local at=event.at+delay+e.offset
  local sourceSide=event.callback==3 or event.callback==18 or event.anchor==1
  local origin=sourceSide and source or target
  if event.field then origin={x=128+e.x*units,y=96+e.y*units} end
  local motion=event.anchor==2 or event.callback==18
  local endAt=at+min(90,e.span)+min(65,e.life)
  anim.clouds[#anim.clouds+1]={set=set,e=e,at=at,origin=origin,source=source,
    target=target,motion=motion,ball=event.bank>=2000,untilFrame=endAt,field=event.field}
  if not event.field then anim.length=max(anim.length,endAt) end
end

-- Discrete integration of MoveParticle in spl_emitter.c. Compute from age
-- so a skipped render frame can't change the path or advance the battle RNG.
local function displacement(e,age)
  local drag=e.resist
  if drag==1 then return age,age*(age+1)/2 end
  local sum=drag*(1-drag^age)/(1-drag)
  return sum,(age-sum)/(1-drag)
end

-- spl_calc_magnet and spl_calc_spin: Balls draw their sparks back in while
-- they turn. Returns the offset from the emitter.
function Particles.swirl(e,x,y,vx,vy,age)
  local pull=e.pull
  local turn=e.turn or 0
  local c,s=math.cos(turn),math.sin(turn)
  for _=1,age do
    local ax=pull and pull.mag*(pull.x-x-vx) or 0
    local ay=(pull and pull.mag*(pull.y-y-vy) or 0)+(e.gravity or 0)
    x,y=x*c+y*s,y*c-x*s
    vx,vy=vx*e.resist+ax,vy*e.resist+ay
    x,y=x+vx,y+vy
  end
  return x,y
end

local function drawCloud(g,c,time)
  local e=c.e
  local t=time-c.at
  local total=min(96,floor((floor(min(t,e.span-1)/e.interval)+1)*e.count))
  if total<1 then return end
  for i=1,total do
    local age=t-(math.ceil(i/e.count)-1)*e.interval
    if age>=0 and age<e.life then
      local frac=age/e.life
      local tick=floor(255*frac)
      local alpha=e.alpha*(e.opacity and curve(e.opacity,tick) or 1)
      local k=e.size and curve(e.size,tick) or 1
      local seed=i+e.life
      local angle=(e.kind==3 and i/e.count or random(seed))*2*math.pi
      local distance,gravity=displacement(e,age+1)
      local radius=e.radius+e.speed*distance
      -- A spherical burst projects into a disk, not a hollow ring.
      if e.kind==1 then radius=radius*math.sqrt(1-(2*random(seed+57)-1)^2) end
      local x,y=c.origin.x,c.origin.y
      local dx,dy=math.cos(angle)*radius,math.sin(angle)*radius
      if c.motion then
        local f=min(1,frac*1.22)
        x=c.source.x+(c.target.x-c.source.x)*f
        y=c.source.y+(c.target.y-c.source.y)*f-math.sin(f*math.pi)*15
      else
        dx,dy=dx+distance*e.drift*e.dx,dy+distance*e.drift*e.dy
      end
      if c.ball and (e.pull or e.turn) then
        local ux,uy=math.cos(angle),math.sin(angle)
        local flat=radius/(e.radius+e.speed*distance)
        if flat~=flat then flat=1 end
        dx,dy=Particles.swirl(e,ux*e.radius*flat,uy*e.radius*flat,
          ux*e.speed*flat+e.drift*e.dx,uy*e.speed*flat+e.drift*e.dy,age+1)
      elseif e.gravity and not c.motion then dy=dy+gravity*e.gravity end
      local id=e.tex
      if e.frames and #e.frames>0 then
        local j=e.randomFrame and floor(random(seed+3)*#e.frames) or min(#e.frames-1,floor(tick/e.spacing))
        id=e.frames[j+1]
      end
      local tex=Particles.texture(g,c.set,id)
      if tex and alpha>0 and k>0 then
        tintParticle(g,e,tick,alpha)
        local rotation=((e.randomAngle and random(seed+6) or e.angle)+e.spin*age)*math.pi*2
        if e.pointed then
          -- spl_draw_dbb: the top of the picture points where it is going.
          rotation=math.atan2(math.sin(angle)*e.speed+e.drift*e.dy,math.cos(angle)*e.speed+e.drift*e.dx)+math.pi/2
        end
        -- Many textures are only a quadrant of a flash. Repeat/mirror
        -- that quadrant across the full polygon before applying rotation.
        local key=e.repeatX*16+e.repeatY
        local w,h=tex.width*e.repeatX,tex.height*e.repeatY
        tex.quads[key]=tex.quads[key] or g.newQuad(0,0,w,h,tex.width,tex.height)
        local size=2*units*e.scale*(1-random(seed+13)*e.variance)
        local sx=size*e.aspect*(e.scaleAxes==2 and 1 or k)
        local sy=size*(e.scaleAxes==1 and 1 or k)
        x,y=floor(x+dx*units+.5),floor(y+dy*units+.5)
        g.draw(tex.image,tex.quads[key],x,y,rotation,sx/w,sy/h,w/2,h/2)
        if e.core and e.core.tex==id then
          local rgb,s=e.core.color,e.core.scale
          g.setColor(rgb[1],rgb[2],rgb[3],alpha)
          g.draw(tex.image,tex.quads[key],x,y,rotation,sx*s/w,sy*s/h,w/2,h/2)
        end
      end
    end
  end
end

function Particles.draw(g,anim)
  for _,c in ipairs(anim.clouds) do
    if anim.frame>=c.at and anim.frame<c.untilFrame then drawCloud(g,c,floor(anim.frame+1e-6)) end
  end
  g.setColor(1,1,1)
end
-- One tick of a particle system, from the rows of anim/Spl's list.
function Particles.show(g,set,list,transform,before)
  for i=1,#list,14 do
    local tex=Particles.texture(g,set,list[i])
    if tex and list[i+9]>0 then
      local s,t=list[i+7],list[i+8]
      local w,h=tex.width*math.abs(s),tex.height*math.abs(t)
      local key=s*64+t
      tex.quads[key]=tex.quads[key] or g.newQuad(0,0,w,h,tex.width,tex.height)
      local ax,ay,bx,by=list[i+3],list[i+4],list[i+5],list[i+6]
      local x,y=list[i+1]-ax+bx,list[i+2]-ay+by
      if s<0 then x,y,ax,ay=x+2*ax,y+2*ay,-ax,-ay end
      if t<0 then x,y,bx,by=x-2*bx,y-2*by,-bx,-by end
      transform:setMatrix(2*ax/w,-2*bx/h,0,x, 2*ay/w,-2*by/h,0,y, 0,0,1,0, 0,0,0,1)
      if before then before(i) end
      g.setColor(list[i+10]/31,list[i+11]/31,list[i+12]/31,list[i+9]/31)
      g.draw(tex.image,tex.quads[key],transform)
    end
  end
  g.setColor(1,1,1,1)
end

return Particles
