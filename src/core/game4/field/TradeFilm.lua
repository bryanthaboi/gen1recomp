-- The film of a trade (npc_trade_task.c, trade_sequence*.c): one Pokémon goes
-- away in its Ball and the other comes. Seven scenes run as one coroutine that
-- yields once per 30 Hz update. What goes on beside them are tasks, as in the
-- original: "main" and "late" ones once per update, "blank" ones and the
-- cells of sprites twice, once for every picture on the screens.
-- Lengths are 1/4096 units and angles 1/65536 turns, so that every division
-- drops the same remainder. Main is the screen with the Ball, first the lower
-- one: a Ball that leaves it at the top comes into the upper one from below.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Portrait = require("src.core.game4.battle.Portrait")
local Roster = require("src.core.game4.battle.Roster")
local Sound = require("src.core.game4.field.Sound")
local View = require("src.core.game4.field.TradeView")
local Film = {}
Film.__index = Film

local path, rate = "a/0/8/9", 30
local yield, floor, min = coroutine.yield, math.floor, math.min
local music, received = 1012, 1188
local FLASH, PASS, APPROACH, RECEDE, VANISH, PULSE, STREAK, LAND = 1703,1704,1706,1707,1708,1709,1711,1510
local bank = 179

local function fx(n) return n*4096 end
local function div(a,b) local n=a/b;return n<0 and math.ceil(n) or floor(n) end
local function turn(n) return n%65536/65536*2*math.pi end

-- ------- time

local function wait(updates) for _=1,updates do yield() end end
local function await(done) repeat yield() until done() end

local function task(self,queue,run)
  local list=self.tasks[queue]
  list[#list+1]=run
end
-- A task ends when it returns true. One that another starts still runs in the
-- same update.
local function work(list)
  local i=1
  while list[i] do
    if list[i]() then table.remove(list,i) else i=i+1 end
  end
end

-- BeginNormalPaletteFade: level is 16 for a white screen and -16 for a black
-- one. The last update only cleans up.
local function fade(self,from,to,steps,mainOnly)
  self.fading={at=0,from=from,to=to,steps=steps}
  self.level.main=from
  if not mainOnly then self.level.sub=from end
  self.fading.both=not mainOnly
end
local function advance(self)
  local f=self.fading
  if not f then return end
  f.at=f.at+1
  if f.at>f.steps then self.fading=nil;return end
  local level=f.at==f.steps and f.to or div(f.from*128+div((f.to-f.from)*128,f.steps)*f.at,128)
  self.level.main=level
  if f.both then self.level.sub=level end
end

local function effect(self,id) Sound.effect(self.game,id) end

-- Counts a value from one number to another over so many runs of its queue.
local function ramp(self,queue,from,to,frames,set)
  local value,step=fx(from),div(fx(to)-fx(from),frames)
  local state={}
  set(from)
  task(self,queue,function()
    frames=frames-1
    if frames>0 then
      value=value+step
      set(floor(value/4096))
    else
      set(to)
      state.done=true
      return true
    end
  end)
  return state
end

-- ------- sprites

local function play(self,name,seq,x,y)
  local anim=self.anims[name].animations[seq+1]
  self.sprites[name]={seq=seq,x=x,y=y,tick=0,length=anim.duration}
end
local function played(self,name)
  local sprite=self.sprites[name]
  return sprite.tick>=sprite.length
end

-- ------- the camera and the Ball

local function look(self)
  local c=self.camera
  c.sin,c.cos=math.sin(turn(-c.pitch)),math.cos(turn(c.pitch))
end
-- The camera circles its target, or turns where it stands.
local function aim(self,pitch)
  local c=self.camera
  c.pitch=pitch%65536
  look(self)
  c.y,c.z=300*c.sin,300*c.cos
end
local function tilt(self,by)
  local c=self.camera
  c.pitch=(c.pitch+by)%65536
  look(self)
end
-- Half the angle that fits in the height of a screen.
local function lens(self,angle,flat)
  self.camera.tan=math.tan(turn(angle))
  self.camera.flat=flat
end

local function ball(self,x,y,z)
  self.camera={}
  aim(self,0)
  lens(self,4004)
  self.ball={x=x,y=y,z=z,rx=0,ry=0,rz=0,scale=4096,alpha=31}
  return self.ball
end

local box = {39324,39172,39172} -- half its size, from the model's header
-- TradeSequence_IsModelInView: false once a side of the view has the whole box
-- outside it.
local function inView(self)
  local b,c=self.ball,self.camera
  local ax,ay,az=View.axes(b)
  local out={0,0,0,0,0}
  for i=0,7 do
    local p={}
    for k=1,3 do p[k]=(floor(i/2^(k-1))%2*2-1)*box[k]*b.scale/4096 end
    local x=(ax[1]*p[1]+ax[2]*p[2]+ax[3]*p[3]+b.x)/4096
    local y=(ay[1]*p[1]+ay[2]*p[2]+ay[3]*p[3]+b.y)/4096-c.y
    local z=(az[1]*p[1]+az[2]*p[2]+az[3]*p[3]+b.z)/4096-c.z
    local up,depth=y*c.cos-z*c.sin,-(y*c.sin+z*c.cos)
    local high=(c.flat and 300 or depth)*c.tan
    local wide=high*4/3
    for k,beyond in ipairs({x>wide,x<-wide,up>high,up<-high,depth<0}) do
      if beyond then out[k]=out[k]+1 end
    end
  end
  for _,n in ipairs(out) do if n==8 then return false end end
  return true
end

-- ------- the light in the cable

-- Every half second a white ring starts, and moves on every other update.
local function pulses(self,forward)
  local lights={on={},count=0,running=true}
  self.lights=lights
  local slots,slot,timer={},0,0
  local function start()
    if slots[slot] then return end
    local mine,at,frames=slot,forward and -1 or 15,0
    slots[mine],lights.count,slot=true,lights.count+1,(slot+1)%8
    task(self,"main",function()
      frames=frames+1
      if frames<2 then return end
      frames=0
      if forward then
        lights.on[at],at=nil,at+1
        if at<15 then lights.on[at]=true;return end
      else
        lights.on[at+1]=nil
        if at>=0 then lights.on[at]=true;at=at-1;return end
      end
      slots[mine],lights.count=nil,lights.count-1
      return true
    end)
  end
  task(self,"late",function()
    if lights.stop then
      if lights.count==0 then lights.running=false;return true end
      return
    end
    timer=timer-1
    if timer<=0 then
      effect(self,PULSE)
      timer=30
      start()
    end
  end)
end

-- The sky grows or shrinks around a point, faster and faster.
local function zoom(self,from,to,center)
  local speed,state=1,{}
  self.sky.scale,self.sky.center=from,center
  task(self,"blank",function()
    local amount=div(floor(self.sky.scale*speed/4096),32)
    local scale=self.sky.scale+(from<to and amount or -amount)
    if from<to and scale<to or from>to and scale>to then
      self.sky.scale,speed=scale,speed+0x128
    else
      self.sky.scale,state.done=to,true
      return true
    end
  end)
  return state
end

-- ------- 1: the Pokémon goes into its Ball

local function say(self,id)
  self.text=id and self.game.dialogue:message(bank,id,self.values) or nil
end
local function greet(self)
  local mon=self.mon
  mon.at=self.tick
  local cry=floor(Portrait.timing(self.game.cart,mon.record.species,false).cryDelay*rate)
  task(self,"late",function()
    cry=cry-1
    if cry<0 then Sound.cry(self.game,mon.record.species);return true end
  end)
end
local function glow(self,from,to,frames)
  return ramp(self,"blank",from,to,frames,function(v) self.glow=v end)
end

local function bounce(self)
  local b,state=self.ball,{count=0}
  local speed,spin,frames=0x2F60,0,0
  task(self,"main",function()
    if not state.landed then
      b.y=b.y+speed
      local falling=speed<0
      speed=speed-1920
      if falling and b.y<=fx(-4) then
        b.y=fx(-4)
        speed=-div(speed*44,100)
        if speed<4000 then state.landed=true end
        effect(self,LAND)
        state.count=state.count+1
        if state.count==1 then spin=176 elseif state.count==3 then spin=spin+80 end
      end
    end
    b.rx,b.rz=b.rx+spin,b.rz-spin
    b.x,b.z=b.x+spin*5,b.z+spin*5
    if state.landed then
      spin,frames=spin-14,frames+1
      if frames>30 then state.done=true;return true end
    end
  end)
  return state
end

local function send(self)
  self.view,self.upper="stage",false
  self.mon={record=self.sent}
  local b=ball(self,0,floor(fx(26.5)),floor(fx(115.5)))
  b.ry=-0x1000
  self.level.sub=0
  fade(self,-16,0,16)
  local function faded() return not self.fading end
  await(faded)
  play(self,"stand",1,128,100)
  wait(1+11)
  say(self,0)
  wait(61)
  greet(self)
  say(self,1)
  wait(61)
  say(self)
  wait(21+1)
  effect(self,FLASH)
  local lit=glow(self,0,16,12)
  await(function() return lit.done end)
  self.mon=nil
  play(self,"flash",0,128,90)
  await(function() return played(self,"flash") end)
  b.visible=true
  glow(self,16,0,16)
  local hop=bounce(self)
  await(function() return hop.count>=2 or hop.done end)
  fade(self,0,-16,24)
  await(function() return not self.fading and hop.done end)
  wait(2)
end

-- ------- 2: up through the cable

-- The Ball circles a point while its height and its turns change.
local function flight(self)
  local b=self.ball
  local f={x=b.x,z=b.z,height=b.y,speed=div(fx(-8)-b.y,30),frames=30,radiusX=0,radiusZ=0,stepX=0,stepZ=0,
    angle=0,turning=0x4000,spins={}}
  for i=1,3 do f.spins[i]={speed=0,step=0,target=0,frames=0} end
  function f:turns(target,frames)
    self.turnStep=div(target-self.turning,frames)
    self.turning=self.turning+self.turnStep
    self.turnTarget,self.turnFrames=target,frames
  end
  function f:radius(x,z,frames)
    self.stepX,self.stepZ=div(x-self.radiusX,frames),div(z-self.radiusZ,frames)
    self.radiusX,self.radiusZ=self.radiusX+self.stepX,self.radiusZ+self.stepZ
    self.targetX,self.targetZ,self.radiusFrames=x,z,frames
  end
  function f:spin(axis,target,frames)
    local s=self.spins[axis]
    s.step,s.target,s.frames=div(target-s.speed,frames),target,frames
  end
  function f:move()
    if self.turnFrames>0 then
      self.turnFrames=self.turnFrames-1
      self.turning=self.turnFrames>0 and self.turning+self.turnStep or self.turnTarget
    end
    self.angle=self.angle+self.turning
    local degrees=math.rad(floor(self.angle%65536/182)%360)
    if self.radiusFrames>0 then
      self.radiusFrames=self.radiusFrames-1
      self.radiusX,self.radiusZ=self.radiusX+self.stepX,self.radiusZ+self.stepZ
      if self.radiusFrames==0 then self.radiusX,self.radiusZ=self.targetX,self.targetZ end
    end
    b.x=self.x+floor(math.cos(degrees)*self.radiusX+.5)
    b.z=self.z+floor(math.sin(degrees)*self.radiusZ+.5)
    for _,s in ipairs(self.spins) do
      if s.frames>0 then
        s.frames=s.frames-1
        s.speed=s.frames>0 and s.speed+s.step or s.target
      end
    end
    b.rx=b.rx+self.spins[1].speed
    b.ry=b.ry+self.turning+self.spins[2].speed
    b.rz=b.rz+self.spins[3].speed
    b.y=self.height
  end
  f:turns(0xD00,30)
  f:radius(fx(41),fx(20),30)
  return f
end

-- Up to its place and once around, and then away over the edge.
local function takeOff(self,f)
  local b,acceleration=self.ball,512
  task(self,"main",function()
    if f.away then
      f.speed=f.speed+acceleration
      f.height=f.height+f.speed
      f:move()
      if not inView(self) then b.visible,f.out=false,true;return true end
      return
    end
    f.height=f.height+f.speed
    f.frames=f.frames-1
    if f.frames<=0 then
      f.speed,f.away=0,true
      f:radius(fx(4),fx(4),60)
      f:spin(1,-0x800,30)
    end
    f:move()
  end)
end

-- On the other screen it rises, waits, sinks back and shoots off.
local function climb(self,f)
  local b=self.ball
  lens(self,4004,true)
  aim(self,0)
  f.out,f.speed,f.frames=nil,0x58CC,20
  f.height=f.speed-fx(128)
  f:radius(0,0,20)
  f:spin(2,-f.turning,30)
  f:spin(3,0x100,50)
  b.y,b.scale,b.visible=f.height,fx(2),true
  local stage="rise"
  task(self,"main",function()
    if stage=="rise" or stage=="sink" then
      f:move()
      f.height=f.height+f.speed
      b.y=f.height
      f.frames=f.frames-1
      if f.frames==0 then stage=stage=="rise" and "hover" or "pause" end
    elseif stage=="hover" then
      f:move()
      f.frames=f.frames+1
      if f.frames>110 then
        f.speed,f.frames,stage=div(floor(fx(-58.5))-f.height,53),53,"sink"
      end
    elseif stage=="pause" then
      f:move()
      f.frames=f.frames+1
      if f.frames>1 then f.speed,stage=fx(32),"leave" end
    else
      f:move()
      f.height=f.height+f.speed
      b.y=f.height
      if not inView(self) then f.out=true;return true end
    end
  end)
end

-- MTRandom from the seed of the scene, for the places of the streaks.
local function random(seed)
  local bit=require("bit")
  local function u(n) return n%4294967296 end
  local function times(a,b) return u(u(floor(a/65536)*b)%65536*65536+a%65536*b) end
  local s={[0]=seed}
  for i=1,623 do
    s[i]=u(times(u(bit.bxor(s[i-1],bit.rshift(s[i-1],30))),1812433253)+i)
  end
  local at=-1
  return function()
    at=at+1
    local v=bit.bor(bit.band(s[at],0x80000000),bit.band(s[at+1],0x7fffffff))
    v=bit.bxor(s[at+397],bit.rshift(v,1),v%2==1 and 0x9908b0df or 0)
    v=bit.bxor(v,bit.rshift(v,11))
    v=bit.bxor(v,bit.band(bit.lshift(v,7),0x9d2c5680))
    v=bit.bxor(v,bit.band(bit.lshift(v,15),0xefc60000))
    return u(bit.bxor(v,bit.rshift(v,18)))
  end
end
Film.random=random

local function streaks(self)
  local list,next=self.streaks,random(0x35947D1)
  for i=1,20 do
    local x=next()%232+12
    list[i]={x=x,y=next()%452-28}
  end
end
local function fall(self)
  local delay,revealed=0,0
  task(self,"main",function()
    delay=delay+1
    if delay>12 then
      delay=0
      if revealed<20 then
        revealed=revealed+1
        self.streaks[revealed].due=true
      end
    end
    for _,s in ipairs(self.streaks) do
      s.y=s.y+33
      if s.y>=424 then
        s.y=s.y-452
        s.visible=s.due
      end
    end
  end)
end

local function depart(self)
  self.view,self.upper="cable",false
  self.sky={map=0,main=0,sub=-256,rings="main",ringsY=0,scale=4096,center=0}
  pulses(self,true)
  local grown=zoom(self,0x480,4096,144)
  local b=ball(self,0,floor(fx(-55.5)),0)
  aim(self,0xEBE0)
  b.scale=fx(1.75)
  self.streaks={}
  streaks(self)
  fade(self,-16,0,8)
  await(function() return not self.fading end)
  await(function() return grown.done end)
  wait(1+9)
  ramp(self,"main",0,31,24,function(v) b.alpha=v end)
  local f=flight(self)
  takeOff(self,f)
  b.visible=true
  await(function() return f.away end)
  await(function() return f.out end)
  yield()
  -- The cable goes on from the lower screen to the upper one.
  task(self,"late",function()
    self.sky.main,self.sky.sub,self.sky.rings,self.upper=-256,0,"sub",true
    return true
  end)
  yield()
  climb(self,f)
  wait(3)
  self.lights.stop=true
  await(function() return not self.lights.running end)
  local speed,distance,main,sub=0,0,self.sky.main,self.sky.sub
  task(self,"blank",function()
    if distance>=fx(512) then return end
    speed=speed+0x120
    distance=distance+speed
    self.sky.main,self.sky.sub=floor(main-distance/4096),floor(sub-distance/4096)
    if distance>=fx(128) and not self.falling then
      self.falling=true
      fall(self)
    end
  end)
  local timer=0
  await(function()
    timer=timer+1
    if timer==40 then effect(self,STREAK) end
    return f.out
  end)
  fade(self,0,16,4)
  await(function() return not self.fading end)
  wait(2)
end

-- ------- 3 and 5: through the open sky, away and back

-- The Ball winds around a line. way is 1 on its way out and -1 back.
local function winding(self,way,y,z,stepY,stepZ)
  local b=self.ball
  local w={y=y,z=z,angle=-10128,scale=4096,frames=0}
  b.rx,b.ry,b.rz=0x2000,-0x2000,0
  function w:go() self.y,self.z=self.y+stepY,self.z+stepZ end
  function w:to(x,y2,scale,frames)
    self.stepX,self.stepY,self.stepScale=div(x-self.radiusX,frames),div(y2-self.radiusY,frames),div(scale-self.scale,frames)
    self.target,self.frames={x,y2,scale},frames
  end
  function w:move()
    local degrees=math.rad(floor(self.angle%65536/182)%360)
    self.angle=self.angle-2736*way
    if self.frames>0 then
      self.frames=self.frames-1
      if self.frames==0 and way<0 then self.radiusX,self.radiusY,self.scale=unpack(self.target)
      else
        self.radiusX,self.radiusY=self.radiusX+self.stepX,self.radiusY+self.stepY
        self.scale=self.scale+self.stepScale
      end
      b.scale=self.scale
    end
    b.x=floor(math.cos(degrees)*self.radiusX+.5)
    b.y=self.y+floor(math.sin(degrees)*self.radiusY+.5)
    b.z=self.z
    b.rx=b.rx+0x300*way
  end
  return w
end

local function sky(self,upper)
  self.view,self.upper="sky",upper
  self.falling,self.streaks,self.lights=nil,nil,nil
  ball(self,0,0,0)
  aim(self,0x18E3)
  lens(self,2002)
end

local function recede(self)
  sky(self,false)
  local b,swap=self.ball
  task(self,"late",function()
    if not swap then return end
    tilt(self,0x1150)
    self.upper=true
    return true
  end)
  fade(self,16,0,3)
  wait(1+11)
  effect(self,RECEDE)
  local w=winding(self,1,-0xAF200,fx(226),0x134C4,-0xB2AA)
  w.radiusX,w.radiusY=fx(18.5),fx(24.75)
  w:move()
  b.visible=true
  local stage,elapsed,timer,gone="enter",0,0
  task(self,"main",function()
    elapsed=min(60,elapsed+1)
    if stage=="enter" then
      w:go();w:move()
      if inView(self) then stage="leave" end
    elseif stage=="leave" then
      if not inView(self) then swap,stage=true,"fly";return end
      w:go();w:move()
    elseif stage=="fly" then
      w:go();w:move()
      if elapsed>=60 then
        w:to(2048,2048,512,12)
        stage="shrink"
      end
    elseif stage=="shrink" then
      w:move()
      timer=timer+1
      if timer>=12 then b.visible,timer,stage=false,0,"end" end
    else
      timer=timer+1
      if timer>8 then gone=true;return true end
    end
  end)
  await(function() return gone end)
  effect(self,VANISH)
  play(self,"flash",3,128,96)
  await(function() return played(self,"flash") end)
  fade(self,0,16,16)
  await(function() return not self.fading end)
  wait(2)
end

local function approach(self)
  sky(self,true)
  tilt(self,0x1150)
  local b=self.ball
  fade(self,16,0,8)
  await(function() return not self.fading end)
  play(self,"flash",3,128,96)
  await(function() return played(self,"flash") end)
  effect(self,APPROACH)
  local w=winding(self,-1,floor(fx(982.75)),fx(-444),-0x10D3A,0x936D)
  w.radiusX,w.radiusY,w.scale=2048,2048,512
  w:to(75776,101376,4096,12)
  w:move()
  b.visible=true
  local stage,frames,timer,gone="start",0,0
  task(self,"main",function()
    if frames<70 then frames=frames+1 end
    if stage=="start" then
      w:move()
      frames=frames+1
      if frames>=12 then frames,stage=0,"leave" end
    elseif stage=="leave" then
      if inView(self) then w:go();w:move()
      else
        stage="fly"
        task(self,"late",function()
          tilt(self,-0x1150)
          self.upper=false
          return true
        end)
      end
    elseif stage=="fly" then
      w:go();w:move()
      if frames>=70 then b.visible,stage=false,"end" end
    else
      timer=timer+1
      if timer>8 then gone=true;return true end
    end
  end)
  await(function() return gone end)
  fade(self,0,16,16)
  await(function() return not self.fading end)
  wait(2)
end

-- ------- 4: the two pass each other

local function exchange(self)
  self.view,self.upper,self.ball="pass",true,nil
  self.pass={sent=80,received=-384}
  fade(self,16,0,8)
  await(function() return not self.fading end)
  local sent,come,frames,done=fx(-384),fx(80),60
  task(self,"blank",function()
    if frames>0 then
      frames,sent,come=frames-1,sent+0x5999,come-0x2222
      self.pass={sent=floor(sent/4096),received=floor(come/4096)}
    else
      self.pass,done={sent=-48,received=-48},true
      return true
    end
  end)
  await(function() return done end)
  effect(self,PASS)
  fade(self,0,16,16)
  await(function() return not self.fading end)
  wait(2)
end

-- ------- 6: down through the cable

local function arrive(self)
  self.view,self.upper="cable",true
  self.sky={map=1,main=-384,sub=-192,rings="main",ringsY=67,scale=4096,center=0}
  self.streaks,self.falling=nil,nil
  local b=ball(self,0,fx(140),0)
  lens(self,4004,true)
  b.scale,b.visible=fx(2),true
  -- It never stops turning. The original counts that with the drawing.
  local arriving=true
  task(self,"main",function()
    if not arriving then return true end
    b.ry=b.ry+0x1000
  end)
  fade(self,16,0,8)
  await(function() return not self.fading end)
  local step,left,lowered=div(fx(50)-b.y,16),16
  task(self,"main",function()
    if left>0 then b.y,left=b.y+step,left-1;return end
    b.y,lowered=fx(50),true
    return true
  end)
  wait(9)
  local main,sub,frames,still=fx(-384),fx(-192),40
  task(self,"blank",function()
    if frames>0 then
      main,sub,frames=main+0x9999,sub+0x9999,frames-1
      self.sky.main,self.sky.sub=floor(main/4096),floor(sub/4096)
    else
      self.sky.main,self.sky.sub,still=0,192,true
      return true
    end
  end)
  await(function() return still and lowered end)
  yield()
  pulses(self,false)
  wait(31)
  local thin=ramp(self,"main",31,0,40,function(v) b.alpha=v end)
  await(function() return thin.done end)
  self.lights.stop=true
  await(function() return not self.lights.running end)
  yield()
  local near=zoom(self,4096,1024,56)
  wait(14)
  fade(self,0,-16,8)
  await(function() return not self.fading and near.done end)
  arriving=false
  wait(2)
end

-- ------- 7: the new Pokémon

-- The Ball appears turning, slows down, drops and comes back up in the light.
local function land(self)
  local b,state=self.ball,{}
  local alpha,left,spin,step,frames,target=0,20,0x1000,0,0
  local stage,timer,speed,lit="appear",0,0
  b.alpha,b.visible=0,true
  task(self,"main",function()
    if frames>0 then
      spin,frames=spin+step,frames-1
      if frames==0 then spin=target end
    end
    b.ry=b.ry+spin
    if stage=="appear" then
      if left>0 then
        alpha,left=alpha+0x18CC,left-1
        b.alpha=floor(alpha/4096)
      else b.alpha,stage=31,"slow" end
    elseif stage=="slow" then
      -- The original never sets the speed for after these updates, so there
      -- it is whatever its memory held. This is what it was slowing down to.
      step,frames,target,stage=div(384-spin,30),30,384,"wait"
    elseif stage=="wait" then
      timer=timer+1
      if timer>10 then stage="fall" end
    elseif stage=="fall" then
      b.y,speed=b.y+speed,speed-1920
      if b.y<fx(-11) then
        effect(self,LAND)
        speed,stage=-speed,"rise"
        lit=glow(self,0,16,8)
      end
    elseif stage=="rise" then
      b.y=min(fx(19),b.y+speed)
      if b.y==fx(19) then stage="end" end
    elseif lit.done then
      state.done=true
      return true
    end
  end)
  return state
end

local function receive(self)
  self.view,self.upper,self.lights="stage",true,nil
  self.glow=0
  local b=ball(self,0,fx(19),fx(120))
  b.ry=-0x1000
  fade(self,-16,0,16,true)
  await(function() return not self.fading end)
  play(self,"stand",1,128,100)
  yield()
  local down=land(self)
  while not down.done do yield() end
  play(self,"flash",2,128,90)
  b.visible=false
  wait(11)
  self.mon={record=self.come}
  local lit=glow(self,16,0,12)
  await(function() return lit.done end)
  greet(self)
  wait(31)
  wait(1+11)
  say(self,2)
  local audio=self.game.audio
  if audio and audio.fanfare then audio:fanfare(received) end
  -- Both messages stay for two seconds, and until the jingle is over.
  local function read()
    wait(61)
    while audio and audio.fanfarePlaying and audio:fanfarePlaying() do yield() end
  end
  read()
  say(self,3)
  read()
  say(self)
  wait(11)
  fade(self,0,-16,16,true)
  await(function() return not self.fading end)
  wait(2)
end

-- ------- all of it

-- CallTask_FadeFromOverworld and back again: six steps each.
local function curtain(self,from,to)
  for i=1,6 do
    self.level.main=from+(to-from)*i/6
    self.level.sub=self.level.main
    yield()
  end
end

local function run(self)
  local game,p=self.game,self.game.player
  local audio=game.audio
  if self.slot then
    self.field=true
    curtain(self,0,-16)
    self.field=nil
    p.party[self.slot]=self.come
    Roster.prepare(game.cart,p)
    require("src.core.game4.dex.Seen").catch(p,self.come)
  else self.level.main,self.level.sub=-16,-16 end
  if audio then
    if audio.ambient then audio:ambient(nil) end
    if audio.play then audio:play(music,true) end
  end
  for i,scene in ipairs(self.arrives and {approach,arrive,receive} or {send,depart,recede,exchange,approach,arrive,receive}) do
    self.scene=i
    self.sprites={}
    scene(self)
    self.tasks={main={},blank={},late={}}
  end
  self.over=true
end

local function period()
  local h=os.date("*t").hour
  return h<4 and 2 or h<17 and 0 or h<20 and 1 or 2
end

-- Trades the Pokémon in a place of the party for a new one. The task is over
-- when the field is back.
local function make(game,sent,come,values)
  local self=setmetatable({game=game,sent=sent,come=come,values=values,
    period=period(),time=0,tick=0,glow=0,level={main=0,sub=0},tasks={main={},blank={},late={}},sprites={},
    thread=coroutine.create(run)},Film)
  self.anims={flash=assert(Animation.nanr(Art.member(game.cart,path,8)))}
  self.anims.stand=self.anims.flash
  return self
end

function Film.start(game,slot,record)
  local old=game.player.party[slot]
  local name=old.nickname or game.dialogue:message(237,old.species)
  local self=make(game,old,record,{name,record.nickname,record.ot})
  self.slot=slot
  game.pc=self
  return {update=function() return self.over end}
end

-- The film alone, for a screen that has traded already. arrives leaves out how
-- the other one goes. done is called when it is over.
function Film.show(game,sent,come,trainer,arrives,done)
  local function name(mon) return mon.nickname or game.dialogue:message(237,mon.species) end
  local self=make(game,sent,come,{name(sent),name(come),trainer})
  self.arrives,self.done=arrives,done
  return self
end

local function step(self)
  self.tick=self.tick+1
  local ok,problem=coroutine.resume(self.thread,self)
  if not ok then error(debug.traceback(self.thread,problem),0) end
  if self.over then
    local game=self.game
    if self.done then return self.done() end
    game.pc=nil
    if game.audio and game.audio.play then game.audio:play(game.player.map) end
    Sound.ambient(game)
    game.fade=0.22
    return
  end
  work(self.tasks.main)
  for _=1,2 do
    for _,sprite in pairs(self.sprites) do sprite.tick=sprite.tick+1 end
    work(self.tasks.blank)
  end
  advance(self)
  work(self.tasks.late)
end

function Film:update(dt)
  self.time=self.time+dt
  while not self.over and (self.tick+1)/rate<=self.time+1e-6 do step(self) end
end

-- Nothing stops or hurries a trade.
function Film:action() end
function Film:pointer() end

Film.draw = View.draw

return Film
