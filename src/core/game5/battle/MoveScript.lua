-- Black's move scripts (a/0/6/6, one member per move) and the machine that
-- runs them, overlay 94 BTLV_EFFVM. One step is one tick, sixty a second.
-- Lengths are in 4096ths of a unit, as in the scripts.
local Binary=require("src.import.gen5.Binary")
local Camera=require("src.core.game5.battle.Camera")
local Spl=require("src.core.game4.battle.anim.Spl")
local Script={archive="a/0/6/6",particles="a/0/0/6",pictures="a/0/9/5"}
Script.__index=Script
local floor,ceil,min,max,abs=math.floor,math.ceil,math.min,math.max,math.abs
local FX=4096
local SEVERAL=0xff

local function trunc(v) return v<0 and ceil(v) or floor(v) end
-- FX_Div
local function round(v) return floor(v+0.5) end
local function vec(v) return {x=floor(v.x*FX+0.5),y=floor(v.y*FX+0.5),z=floor(v.z*FX+0.5)} end
local function wave(angle) return math.sin(angle*math.pi/32768) end

-- ------- reading

-- Arguments of each command, 02209e88. The moves use these only.
local arguments={[0]=5,[1]=10,[3]=6,[4]=2,[6]=1,[7]=11,[8]=15,[9]=11,[11]=1,[12]=11,[13]=13,[14]=11,
  [16]=10,[18]=7,[19]=9,[21]=7,[22]=6,[23]=6,[26]=2,[27]=5,[28]=2,[29]=2,[36]=1,[37]=6,[42]=5,[43]=2,
  [51]=2,[52]=9,[54]=8,[55]=9,[56]=1,[57]=1,[58]=1,[59]=4,[67]=7,[72]=1,[74]=1,[77]=0}

local function read(cart,id)
  local r=Binary.reader(cart:member(Script.archive,id))
  return {r=r,count=r.u32(0),id=id}
end

-- ------- moving a value, 0x021f9260

-- keys names the values that move together. to is where they end for kinds
-- 1, 4 and 5, and how far they swing for kinds 2 and 3.
local function tween(kind,value,keys,to,steps,wait,count)
  steps=max(1,steps)
  local m={kind=kind,value=value,keys=keys,to=to,by={},from={},wait=wait or 0,timer=0,steps=steps,left=steps}
  for _,k in ipairs(keys) do
    m.from[k]=value[k]
    if kind==2 or kind==3 then m.by[k]=round(to[k]/steps)
    else
      local d=to[k]-value[k]
      m.by[k]=round(d/steps)
      if m.by[k]==0 and d~=0 then m.by[k]=d<0 and -1 or 1 end
    end
  end
  m.count=kind==2 and count*2 or kind==3 and count*4 or 0
  return m
end

local function travel(m)
  if m.timer>0 then m.timer=m.timer-1 return true end
  m.timer=m.wait
  local v=m.value
  if m.kind==2 or m.kind==3 then
    if m.count<=0 then return false end
    for _,k in ipairs(m.keys) do v[k]=v[k]+m.by[k] end
    m.left=m.left-1
    if m.left==0 then
      m.left,m.count=m.steps,m.count-1
      if m.count<=0 then
        for _,k in ipairs(m.keys) do v[k]=m.from[k] end
        return false
      end
      if m.kind==2 or m.count%2==1 then for _,k in ipairs(m.keys) do m.by[k]=-m.by[k] end end
    end
    return true
  end
  local moving=false
  for _,k in ipairs(m.keys) do
    local by,to=m.by[k],m.to[k]
    local at=v[k]+by
    if by>0 and at>to or by<0 and at<to then at=to end
    v[k]=at
    moving=moving or at~=to
  end
  return moving
end

local function start(self,group,step)
  self.tasks[#self.tasks+1]={group=group,step=step}
end
local function glide(self,group,...)
  local m=tween(...)
  start(self,group,function() return travel(m) end)
end
local function busy(self,group)
  for _,task in ipairs(self.tasks) do if task.group==group then return true end end
  return false
end
local function stop(self,group)
  for i=#self.tasks,1,-1 do if self.tasks[i].group==group then table.remove(self.tasks,i) end end
end

-- ------- who and where

-- Overlay 94 02209e34: the neighbours of slots 0 to 3 in a triple battle.
local near={{4,5,7},{4,5,6},{3,4,5},{2,4,5}}

local function targets(self)
  local a,format=self.attacker,self.format
  if self.defender~=SEVERAL then return {self.defender} end
  local range=self.range
  if format==0 or format==3 then
    if range==8 or range==10 then return {a,a%2==0 and a+1 or a-1} end
    return {a%2==0 and a+1 or a-1}
  end
  local out={}
  local function each(test)
    for slot=0,7 do if self.present[slot] and test(slot) then out[#out+1]=slot end end
  end
  if range==4 and format==2 and a~=4 and a~=5 then
    for _,slot in ipairs(near[a%2+(a>3 and 2 or 0)+1]) do if self.present[slot] then out[#out+1]=slot end end
  elseif range==4 then each(function(s) return s~=a end)
  elseif range==6 or range==12 then each(function(s) return s%2==a%2 end)
  elseif range==8 or range==10 then each(function() return true end)
  else each(function(s) return s%2~=a%2 end) end
  return out
end

local function other(slot) return slot%2==0 and slot+1 or slot-1 end

-- 0x021fca04
local function who(self,code)
  if code<14 then return {code} end
  if code==14 then return {self.attacker} end
  if code==15 then return {other(self.attacker)} end
  if code==16 then return targets(self) end
  if code==17 then return {other(targets(self)[1] or self.attacker)} end
  local out={}
  for slot=0,7 do
    if self.present[slot] and (code==18 or code==19 and slot%2==0 or code==20 and slot%2==1) then out[#out+1]=slot end
  end
  return out
end

local function first(self) return targets(self)[1] or other(self.attacker) end

function Script.lane(slot)
  return slot%2==0,slot<2 and 1 or floor(slot/2)
end
local function home(self,slot)
  local back,lane=Script.lane(slot)
  return vec(Camera.slotWorld(back,lane,nil,self.format))
end

local function actor(self,slot)
  local m=self.actors[slot]
  if not m then
    m=home(self,slot)
    m.home={x=m.x,y=m.y,z=m.z}
    m.sx,m.sy,m.turn,m.alpha,m.level,m.color=FX,FX,0,31,0,0
    m.dx,m.dy,m.dz=0,0,0
    m.hidden=self.hidden[slot] or false
    self.actors[slot]=m
  end
  return m
end

-- ------- the camera

local function preset(a,b,c,d,e,f)
  return {eye={x=a,y=b,z=c},target={x=d,y=e,z=f}}
end
-- Overlay 94 0x021f9b34 builds these two itself.
local corner=preset(39731,27443,70861,12288,10650,0)
local ring=preset(27443,31539,126157,0,14746,55296)
local fixed={[0x12]=corner,[0x13]=ring}

-- 0x021f9b34. Nothing means that the camera stays.
local function view(self,code)
  local a,format=self.attacker,self.format
  local several=format==1 or format==2
  local wide=0xe
  if code==9 or code==10 then code=a
  elseif code==11 or code==12 then
    local range=self.range
    if range==4 or range==8 or range==10 then code=several and wide or other(a)%2
    elseif range==6 or range==12 then code=a%2
    elseif range==11 then code=other(a)%2
    else code=self.defender==SEVERAL and other(a%2) or self.defender end
  elseif code==14 or code==20 then
    if not several then return end
    code=wide
  elseif code==15 or code==16 then
    if format==0 then return end
    local slot=code==15 and a or first(self)
    if format==3 then
      if slot~=4 and slot~=6 then return end
      code=0x13
    elseif slot==2 then code=2
    elseif slot==3 then code=format==2 and 0x12 or 8
    elseif slot==4 then code=format==1 and 4 or 8
    elseif slot==5 then code=8
    elseif slot==6 then code=format==1 and 8 or 6
    else return end
  elseif code==17 then
    if not several then return end
    code=8
  elseif code==21 then
    code=not several and a or a%2==1 and 1 or wide
  end
  if format==3 and (code==4 or code==6) then code=0x13 end
  if fixed[code] then return fixed[code] end
  local v=Camera.action
  if code==wide then v=Camera.wide
  elseif code==0 then v=Camera.hero
  elseif code==1 then v=Camera.foe
  elseif code<8 then
    local back,lane=Script.lane(code)
    v=Camera.view(format,lane,back)
  end
  return {eye=vec(v.eye),target=vec(v.target)}
end

local axes={"x","y","z"}
-- BTLV_CAMERA_StepMove
local function pan(self,to,steps,wait,brake)
  stop(self,"camera")
  local c=self.camera
  local pairs3={}
  steps=max(1,steps)
  for _,part in ipairs({"eye","target"}) do
    for _,k in ipairs(axes) do
      pairs3[#pairs3+1]={v=c[part],k=k,to=to[part][k],by=round((to[part][k]-c[part][k])/steps)}
    end
  end
  local timer=wait
  start(self,"camera",function()
    if timer>0 then timer=timer-1 return true end
    timer=wait
    local halve=false
    if brake>0 then
      brake=brake-1
      halve=brake==0
    end
    local moving=false
    for _,p in ipairs(pairs3) do
      if halve and floor(p.by/2)~=0 then p.by=floor(p.by/2) end
      local d=p.to-p.v[p.k]
      if p.by==0 and d~=0 then p.by=d<0 and -1 or 1 end
      if abs(d)<=abs(p.by) then p.v[p.k]=p.to else p.v[p.k]=p.v[p.k]+p.by moving=true end
    end
    return moving
  end)
end

local function place(self,to)
  stop(self,"camera")
  for part,v in pairs(to) do for k,n in pairs(v) do self.camera[part][k]=n end end
end

-- ------- particles

local function bank(self,id)
  for _,s in ipairs(self.systems) do if s.id==id then return s end end
  local s=Spl.new(self.cart,Script.particles,id,self.random)
  self.systems[#self.systems+1]=s
  return s
end

-- 0x021fbd6c turns the emitter's axis from its own heading to the path's.
local function aim(m,v,negate)
  local ax,az=m.ax,m.az
  if (ax~=0 or az~=0) and (v.x~=0 or v.z~=0) then
    local turn=math.atan2(v.x,v.z)-math.atan2(ax,az)
    local c,s=math.cos(turn),math.sin(turn)
    ax,az=ax*c+az*s,az*c-ax*s
  end
  local size=math.sqrt(ax*ax+m.ay*m.ay+az*az)
  if size>0 then
    local by=FX/size*(negate and -1 or 1)
    m.ax,m.ay,m.az=floor(ax*by+0.5),floor(m.ay*FX/size+0.5),floor(az*by+0.5)
  end
end

local function steer(m,v)
  local angle=floor(math.atan2(v.z,v.x)*32768/math.pi+0.5)%65536
  local along=angle<0x2000 or angle>0x6000 and angle<0xa000 or angle>0xe000
  for _,f in ipairs(m.fields) do
    if f.kind=="magnet" or f.kind=="converge" then f.x,f.y,f.z=v.x,v.y,v.z
    elseif f.kind=="spin" then f.axis=along and 0 or 2 end
  end
end

local function times(v,by) return floor(v*by/FX) end
local function size(m,radius,life,scale,speed)
  if radius~=0 then m.radius,m.length=times(m.radius,radius),times(m.length,radius) end
  if life~=0 then m.particleLife=times(m.particleLife,life) end
  if scale~=0 then m.scale=times(m.scale,scale) end
  if speed~=0 then m.velocity,m.along=times(m.velocity,speed),times(m.along,speed) end
end

-- A point of the field on the flat screen, which shows eight units by six.
local function onScreen(self,p)
  local c=self:project()
  local x,y=c.at(p.x/FX,p.y/FX,p.z/FX)
  return {x=floor((x-128)*128),y=floor((96-y)*128),z=-floor(p.z)}
end
local function flatten(system)
  system.zoom,system.flat=32/FX,true
end

local function spot(self,slot,y)
  local p=home(self,slot)
  return {x=p.x,y=p.y+(y or 0),z=p.z+0x500}
end

-- The slots an emitter starts from, 0x021fb5bc.
local function sources(self,code,to)
  if code<8 then return {code} end
  if (to==code or to==8) and (code==11 or code==12) then return targets(self) end
  if code==9 or code==10 then
    if (to==code or to==8) and self.range==12 then
      local out={}
      for slot=0,7 do if self.present[slot] and slot%2==self.attacker%2 then out[#out+1]=slot end end
      return out
    end
    return {self.attacker}
  end
  return {first(self)}
end
local function target(self,code)
  if code<8 then return code end
  if code==9 or code==10 then return self.attacker end
  return first(self)
end

local function set(m,p) m.x,m.y,m.z=p.x+m.res.x,p.y+m.res.y,p.z+m.res.z end

local function burst(self,system,index,from,p,to,q,scale)
  local m=system:emit(index)
  if not m then return end
  set(m,p)
  if q then
    local v={x=q.x-p.x,y=q.y-p.y,z=q.z-p.z}
    steer(m,v)
    aim(m,v,to==10 or to==12)
  end
  if scale then size(m,scale[1],scale[2],scale[3],scale[4]) end
  return m
end

-- BTLV_EFFVM_ParticleMotionStep
local function path(self,m,kind,from,to,frames,height,turns)
  local v={x=to.x-from.x,y=to.y-from.y,z=to.z-from.z}
  local length=math.sqrt(v.x*v.x+v.y*v.y+v.z*v.z)
  local base=kind==4 and to or from
  local flat=math.sqrt(v.x*v.x+v.z*v.z)
  local cy,sy=1,0
  if flat>0 then cy,sy=v.x/flat,v.z/flat end
  local cp,sp=1,0
  if length>0 then cp,sp=flat/length,v.y/length end
  local phase,second,age,pace,lag,left=0,0,0,0,0,0
  local each=frames>0 and trunc((kind==3 and 0x6000 or 0x8000)*FX/frames) or 0
  local spin=frames>0 and trunc(0x10000*FX/frames*turns/FX) or 0
  if kind==1 or kind==4 then height=0 end
  local function at()
    local x=wave(phase+0xc000)*length/2+length/2
    local y,z=wave(phase)*height,0
    if kind==5 then y=wave(second)*height
    elseif kind==6 then y,z=0,wave(second+0x4000)*height end
    -- x runs along the path.
    local px,py=x*cp-y*sp,x*sp+y*cp
    set(m,{x=floor(base.x+px*cy-z*sy),y=floor(base.y+py),z=floor(base.z+px*sy+z*cy)})
  end
  at()
  m.guide=function()
    if age*FX>=frames then m.guide=nil return end
    if kind==3 and left>0 then left=left-1 return end
    age=age+1
    phase,second=phase+each,second+spin
    if kind==3 then
      pace=pace+12
      lag=lag+pace
      left=floor(lag/FX)
    end
    at()
  end
end

-- ------- commands

local commands={}

commands[0]=function(self,a)
  local to=view(self,a[2])
  if not to then return end
  if a[1]==0 then place(self,to) else pan(self,to,a[3],a[4],a[5]) end
end

commands[1]=function(self,a)
  local to=preset(a[2],a[3],a[4],a[5],a[6],a[7])
  if a[1]==2 then
    for part,v in pairs(to) do for k in pairs(v) do v[k]=v[k]+self.camera[part][k] end end
  end
  pan(self,to,a[8],a[9],a[10])
end

commands[3]=function(self,a)
  stop(self,"shake")
  self.shake.x,self.shake.y=0,0
  local key=a[1]==1 and "x" or "y"
  glide(self,"shake",3,self.shake,{key},{[key]=a[2]},a[4],a[5],a[6])
end

commands[4]=function() end

commands[6]=function(self,a)
  bank(self,a[1])
  local left=2
  return function() left=left-1 return left<=0 end
end

commands[11]=function(self,a)
  for i,s in ipairs(self.systems) do if s.id==a[1] then table.remove(self.systems,i) return end end
end

commands[7]=function(self,a)
  local system=bank(self,a[1])
  local to=a[4]
  for _,slot in ipairs(sources(self,a[3],to)) do
    local q
    if to~=8 and to~=a[3] then q=spot(self,target(self,to),a[5]) end
    burst(self,system,a[2],a[3],spot(self,slot,a[5]),to,q,{a[8],a[9],a[10],a[11]})
  end
end

commands[8]=function(self,a)
  local p={x=a[3],y=a[4]+a[9],z=a[5]}
  burst(self,bank(self,a[1]),a[2],8,p,8,nil,{a[12],a[13],a[14],a[15]})
end

commands[9]=function(self,a)
  local system=bank(self,a[1])
  flatten(system)
  for _,slot in ipairs(sources(self,a[3],a[4])) do
    local function point(s)
      local p=spot(self,s)
      return onScreen(self,{x=p.x+a[5],y=p.y+a[6],z=p.z+a[7]})
    end
    local q
    if a[4]~=8 and a[4]~=a[3] then q=point(target(self,a[4])) end
    burst(self,system,a[2],a[3],point(slot),a[4],q,slot%2==1 and {a[8],a[9],a[10],a[11]} or nil)
  end
end

local function flying(self,system,index,kind,p,to,q,frames,height,radius,life,scale,speed,turns)
  local m=burst(self,system,index,9,p,to,q,{radius,life,scale,speed})
  if m then path(self,m,kind,p,q,frames,height,turns) end
end

commands[12]=function(self,a)
  local from=a[4]<8 and a[4] or target(self,a[4])
  for _,slot in ipairs((a[5]==11 or a[5]==12) and targets(self) or {target(self,a[5])}) do
    flying(self,bank(self,a[1]),a[2],a[3],spot(self,from,a[6]),a[5],spot(self,slot,a[6]),a[7],a[8],0,a[9],0,a[10],a[11])
  end
end

commands[13]=function(self,a)
  local p={x=a[4],y=a[5]+a[8],z=a[6]}
  flying(self,bank(self,a[1]),a[2],a[3],p,a[7],spot(self,target(self,a[7]),a[8]),a[9],a[10],0,a[11],0,a[12],a[13])
end

commands[14]=function(self,a)
  local system=bank(self,a[1])
  flatten(system)
  local p=onScreen(self,spot(self,target(self,a[4]),a[6]))
  local q=onScreen(self,spot(self,target(self,a[5]),a[6]))
  p.z,q.z=0,0
  flying(self,system,a[2],a[3],p,a[5],q,a[7],a[8],0xc00,a[9],0xc00,a[10],a[11])
end

commands[16]=function(self,a)
  local m=bank(self,a[1]):emit(a[2])
  if not m then return end
  local slot=a[3]<2 and self.attacker or first(self)
  local c=spot(self,slot,a[6])
  local angle,by=slot%2==1 and 0x8000 or 0,trunc(0x10000/a[7])
  if a[3]%2==1 then by=-by end
  local timer,ticks,count,rest=a[8],0,a[9],0
  local function at() set(m,{x=floor(c.x+wave(angle)*a[4]),y=c.y,z=floor(c.z+wave(angle+0x4000)*a[5])}) end
  at()
  m.guide=function()
    if rest>0 then rest=rest-1 return end
    if timer>0 then timer=timer-1 return end
    timer=a[8]
    angle=angle+by
    at()
    ticks=ticks+1
    if ticks==a[7] then
      ticks,count,rest=0,count-1,a[10]
      if count<=0 then m.guide=nil end
    end
  end
end

local function side(slot,v) return slot%2==1 and -v or v end

commands[18]=function(self,a)
  for _,slot in ipairs(who(self,a[1])) do
    local m=actor(self,slot)
    local kind,x,y=a[2],side(slot,a[3]),a[4]
    if kind==6 then m.x,m.y,m.z=m.home.x,m.home.y,m.home.z
    elseif kind==5 then glide(self,"actor",1,m,axes,m.home,a[5],a[6])
    elseif kind==1 then glide(self,"actor",1,m,{"x","y"},{x=m.x+x,y=m.y+y},a[5],a[6])
    else glide(self,"actor",kind,m,{"x","y"},{x=x,y=y},a[5],a[6],a[7]) end
  end
end

-- 0x021fdf2c
commands[19]=function(self,a)
  for _,slot in ipairs(who(self,a[1])) do
    local m=actor(self,slot)
    local axis,quarter,rx,ry=a[2],a[3],a[4],a[5]
    if slot%2==1 and not ((axis<2 or axis==4 or axis==5) and quarter>1) then quarter=quarter%2==0 and quarter+1 or quarter-1 end
    local frames,wait,loops=floor(a[6]/FX),floor(a[7]/FX),floor(a[8]/FX)
    local by=trunc(0x10000/max(1,frames))
    local angle,timer,ticks,rest=0,0,0,0
    if axis%2==1 then angle,by=0x10000,-by end
    start(self,"actor",function()
      if rest>0 then rest=rest-1 return true end
      if timer>0 then timer=timer-1 return true end
      timer=wait
      angle=angle+by
      ticks=ticks+1
      local s,c=wave(angle),wave(angle+0x4000)
      local p,q
      if quarter==0 then p,q=rx-c*rx,s*ry
      elseif quarter==1 then p,q=c*rx-rx,-s*ry
      elseif quarter==2 then p,q=-s*rx,ry-c*ry
      else p,q=s*rx,c*ry-ry end
      local plane=floor(axis/2)
      m.dx,m.dy,m.dz=0,0,0
      if plane==0 then m.dz,m.dy=p,q elseif plane==1 then m.dx,m.dz=p,q else m.dx,m.dy=p,q end
      if ticks<frames then return true end
      ticks,loops,rest=0,loops-1,a[9]
      angle=by<0 and 0x10000 or 0
      m.dx,m.dy,m.dz=0,0,0
      return loops>0
    end)
  end
end

local function vary(keys,odd)
  return function(self,a)
    for _,slot in ipairs(who(self,a[1])) do
      local m,to=actor(self,slot),{}
      for i,k in ipairs(keys) do to[k]=odd and a[2]~=1 and side(slot,a[2+i]) or a[2+i] end
      local at=2+#keys
      if a[2]==0 then for k,v in pairs(to) do m[k]=v end
      else glide(self,"actor",a[2],m,keys,to,a[at+1],a[at+2],a[at+3]) end
    end
  end
end
commands[21]=vary({"sx","sy"})
commands[22]=vary({"turn"},true)
commands[23]=vary({"alpha"})

commands[26]=function(self,a)
  for _,slot in ipairs(who(self,a[1])) do actor(self,slot).still=a[2]==1 end
end

local function levels(self,group,m,from,to,wait)
  local timer=0
  m.level=from
  start(self,group,function()
    if timer>0 then timer=timer-1 return true end
    m.level=from
    if from==to then return false end
    from=from+(from<to and 1 or -1)
    timer=wait
    return true
  end)
end

commands[27]=function(self,a)
  for _,slot in ipairs(who(self,a[1])) do
    local m=actor(self,slot)
    m.color=a[5]
    levels(self,"actor",m,a[2],a[3],a[4])
  end
end

commands[28]=function(self,a)
  for _,slot in ipairs(who(self,a[1])) do actor(self,slot).hidden=a[2]==3 end
end

commands[29]=function(self,a)
  for _,slot in ipairs(who(self,a[1])) do actor(self,slot).noShadow=a[2]==1 end
end

commands[36]=function(self,a)
  self.picture=a[1]
  self.scroll.x,self.scroll.y=0,0
end

commands[37]=function(self,a)
  local s=self.scroll
  if a[1]==4 then
    local x,y,left=self.attacker%2==1 and -a[2] or a[2],a[3],a[4]+1
    start(self,"scroll",function()
      s.x,s.y,left=s.x+x,s.y+y,left-1
      return left>0
    end)
  elseif a[1]==1 then glide(self,"scroll",1,s,{"x","y"},{x=s.x+a[2],y=s.y+a[3]},a[4],a[5])
  else glide(self,"scroll",a[1],s,{"x","y"},{x=a[2],y=a[3]},a[4],a[5],a[6]) end
end

local covers={[0]={"stage"},{"field"},{"stage","field"},{"picture"},{"stage","field","picture"}}
commands[42]=function(self,a)
  for _,name in ipairs(covers[a[1]]) do
    self.layers[name].color=a[5]
    levels(self,"fade",self.layers[name],a[2],a[3],a[4])
  end
end

local layers={[0]="stage","field","picture"}
commands[43]=function(self,a) self.layers[layers[a[1]]].hidden=a[2]==1 end

commands[51]=function() end

-- ------- sound

local function cue(self,kind,at,values)
  values.kind,values.tick=kind,self.tick+at
  self.cues[#self.cues+1]=values
end
local function pansTo(self,code)
  if code==0 then return 0 end
  local slot=code==14 and self.attacker or code==16 and first(self)
  if not slot then return 0 end
  return slot%2==1 and 127 or -128
end
local silence=1376

commands[52]=function(self,a)
  local at,pitch=a[4],a[5]
  cue(self,"sound",at,{id=a[1],player=a[2],panned=a[3]~=2,pan=pansTo(self,a[3]),pitch=pitch,volume=a[6],depth=a[7],speed=a[8]})
  self.sounds[a[2]]={at=self.tick+at,id=a[1]~=silence and a[1] or nil,speed=2^(pitch/768)}
end

commands[54]=function(self,a)
  cue(self,"slide",a[5],{player=a[1],what="pan",from=pansTo(self,a[3]),to=pansTo(self,a[4]),steps=a[6],wait=a[7],back=a[2]==1,count=a[8]})
end

local slides={[0]="pitch","volume","pan"}
commands[55]=function(self,a)
  cue(self,"slide",a[6],{player=a[1],what=slides[a[3]],from=a[4],to=a[5],steps=a[7],wait=a[8],back=a[2]==1,count=a[9]})
end

commands[67]=function(self,a)
  for _,slot in ipairs(who(self,a[1])) do
    local reverse=a[6]==1
    local speed=reverse and a[2]/32768 or 2^(a[2]/768)
    cue(self,"cry",a[7],{slot=slot,speed=speed,volume=a[3],length=a[4],reverse=reverse})
    local ends=self.cryLength and ceil(60*self.cryLength(slot)/speed) or 0
    if a[4]>0 then ends=min(ends,a[4]) end
    self.cry=max(self.cry or 0,self.tick+a[7]+ends)
  end
end

-- ------- order

local function dust(self)
  for _,s in ipairs(self.systems) do if #s.emitters>0 then return true end end
  return false
end
local function silent(self,player)
  for p,s in pairs(self.sounds) do
    if not player or p==player then
      s.ends=s.ends or s.at+(s.id and self.duration and ceil(60*self.duration(s.id)/s.speed) or 0)
      if s.ends>self.tick then return false end
    end
  end
  return true
end
local waits={
  [0]=function(self)
    return not (busy(self,"camera") or busy(self,"shake") or busy(self,"actor") or busy(self,"scroll")
      or busy(self,"fade") or dust(self))
  end,
  [1]=function(self) return not (busy(self,"camera") or busy(self,"shake")) end,
  [2]=function(self) return not dust(self) end,
  [3]=function(self) return not busy(self,"actor") end,
  [5]=function(self) return not busy(self,"scroll") end,
  [8]=function(self) return not busy(self,"fade") end,
  [10]=function(self) return silent(self) end,
  [11]=function(self) return silent(self,1) end,
  [16]=function(self) return (self.cry or 0)<=self.tick end,
}
commands[56]=function(self,a)
  local done=assert(waits[a[1]],"unknown wait in move script")
  return function() return done(self) end
end
commands[57]=function(_,a)
  local left=a[1]
  return function() left=left-1 return left<=0 end
end
commands[58]=function(self,a) self.batch=a[1] end

local compare={[0]=function(a,b) return a==b end,function(a,b) return a~=b end}
commands[59]=function(self,a)
  local v
  if a[1]==19 then v=self.attacker%2 elseif a[1]==39 then v=self.format else error("unknown value in move script") end
  if assert(compare[a[2]],"unknown test in move script")(v,a[3]) then self.at=self.at+a[4] end
end
commands[72]=function(self,a) self.at=self.at+a[1] end

local function open(self,id)
  self.script=read(self.cart,id)
  local variant=self.turn<self.script.count and self.turn or 0
  self.at=self.script.r.u32(4+variant*0x38)
end
commands[74]=function(self,a) open(self,a[1]) end

commands[77]=function(self)
  self.done=true
  self.systems={}
  for _,m in pairs(self.actors) do
    if m.x~=m.home.x or m.y~=m.home.y or m.z~=m.home.z then m.hidden=true end
  end
end

-- ------- running

-- o: move, turn, attacker, defender (0xff for several), range, format,
-- present and hidden by slot, camera, duration(sound), cryLength(slot).
function Script.new(cart,o)
  local from=o.camera or Camera.action
  local self=setmetatable({cart=cart,turn=o.turn or 0,attacker=o.attacker,defender=o.defender,range=o.range,
    format=o.format or 0,present=o.present,hidden=o.hidden or {},duration=o.duration,cryLength=o.cryLength,
    tick=0,batch=1,tasks={},systems={},actors={},cues={},sounds={},shake={x=0,y=0},scroll={x=0,y=0},
    layers={stage={level=0,color=0},field={level=0,color=0},picture={level=0,color=0}},
    camera={eye=vec(from.eye),target=vec(from.target)},random=Spl.random(o.move)},Script)
  open(self,o.move)
  return self
end

function Script:pose()
  local e,t,s=self.camera.eye,self.camera.target,self.shake
  return {eye={x=(e.x+s.x)/FX,y=(e.y+s.y)/FX,z=e.z/FX},target={x=(t.x+s.x)/FX,y=(t.y+s.y)/FX,z=t.z/FX}}
end
function Script:project() return Camera.project(self:pose()) end

local function run(self)
  if self.wait then
    if self.wait() then self.wait=nil end
    return
  end
  local limit=0
  while not self.done do
    local r=self.script.r
    local op=r.u16(self.at)
    local n=assert(arguments[op],"unknown command in move script")
    local a={}
    for i=1,n do a[i]=r.s32(self.at-2+i*4) end
    self.at=self.at+2+n*4
    self.wait=commands[op](self,a)
    if self.wait or self.batch==1 then return end
    limit=limit+1
    assert(limit<500,"endless move script")
  end
end

function Script:step()
  if self.done then return false end
  run(self)
  if self.done then return false end
  local kept={}
  for _,task in ipairs(self.tasks) do if task.step() then kept[#kept+1]=task end end
  self.tasks=kept
  for _,system in ipairs(self.systems) do
    for _,m in ipairs(system.emitters) do if m.guide then m.guide() end end
    system:update()
  end
  for _,m in pairs(self.actors) do if m.still then m.held=(m.held or 0)+1 end end
  self.tick=self.tick+1
  return true
end

-- How many ticks a script takes, its sounds in order, and how it leaves the
-- camera and the battlers.
function Script.measure(cart,o)
  local self=Script.new(cart,o)
  while self:step() do assert(self.tick<3000,"endless move script") end
  local order={}
  for i,c in ipairs(self.cues) do order[c]=i end
  table.sort(self.cues,function(a,b)
    if a.tick~=b.tick then return a.tick<b.tick end
    return order[a]<order[b]
  end)
  return self.tick,self.cues,self:pose(),self.actors
end

return Script
