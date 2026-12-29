-- Moves shared by many move pictures (src/battle/battle_anim_funcs.c): shaking,
-- sliding, fading and stretching battlers, and moving particles between them.
-- Each function reads its numbers from the script and starts a task.
local System=require("src.core.game4.battle.anim.System")
local Sprites=require("src.core.game4.battle.anim.Sprites")
local Emitter=require("src.core.game4.battle.anim.Emitter")
local U=require("src.core.game4.battle.anim.Util")
local F,S=System.functions,System.spriteFunctions
local floor,max=math.floor,math.max
local FX=4096
local s16,div=U.s16,U.div
local has=System.has

local Funcs={}
-- Whole-number halves of one packed value.
local function high(v) return s16(floor(v/65536)) end
local function low(v) return v%65536 end
Funcs.high,Funcs.low=high,low

local function resetScale(pic) pic.w,pic.h=256,256 end
-- Gives a picture the size of a motion, and keeps its lower edge still.
local function setScale(pic,m) pic.w,pic.h=m.x,m.y end
local function align(pic,y,height,m,mode) pic.y=U.scaledY(y,height,m.cy/FX,mode) end
Funcs.resetScale,Funcs.setScale,Funcs.align=resetScale,setScale,align
local function offset(height,m) return U.scaleOffset(height,m.cy/FX) end
Funcs.offset=offset

F[36]=function(sim,a) -- shakes battlers, their copies or the scenery
  local flags=a[4]
  local targets,copies={},false
  if has(flags,256) then targets=sim:pictures(flags)
  elseif has(flags,512) then targets,copies=sim:copies(flags),true end
  local ax,ay,interval,count=s16(a[0]),s16(a[1]),s16(a[2]),s16(a[3])
  local shake,done
  sim:task(function()
    if not shake then shake=U.shake(ax,ay,interval,count) return end
    if done then return true end
    if not U.shakeStep(shake) then done=true return end
    for _,target in ipairs(targets) do
      local thing=target.pic or target.sprite
      if thing then
        thing.x,thing.y=shake.x+target.x,shake.y+target.y
        if copies then Sprites.advance(thing) end
      end
    end
    if copies then sim:drawSprites("battler") end
    if has(flags,1024) then sim.bg3.x=shake.x end
  end)
end

-- A picture slides over the whole screen on layer 2.
local function slidingBg(fixed)
  return function(sim,a)
    local x,y,dx,dy=s16(a[1]),s16(a[2]),s16(a[3]),s16(a[4])
    local full,slow=low(a[6]),low(a[7])
    if a[5]~=0 and sim:enemy(sim.attacker) then x,y,dx,dy=-x,-y-84,-dx,-dy else y=y+84 end
    local files=sim:table(0x19128,0x49C)
    local at=a[0]*5
    local bg=sim.bg2
    bg.image={char=files[at],palette=files[at+1],screen=files[at+(sim:enemy(sim.attacker) and 3 or 2)],id=a[0]}
    bg.shown,bg.x,bg.y=false,x,y
    local bank=sim.palettes.move
    bank.amount,bank.gray,bank.cycle=0,false,nil
    local eva,evb,state,timer,gone=0,fixed and 16 or 31,0,0,false
    sim:task(function()
      if state==0 then bg.shown,state=true,1 end
      if state==1 then
        local done=0
        if fixed then
          if eva<16 then eva=eva+2 else done=done+1 end
          if evb>4 then evb=evb-2 else done=done+1 end
          if done==2 then eva,evb,state=16,4,2 end
        else
          if eva<full-2 then eva=eva+2 else done=done+1 end
          if evb>9 then evb=evb-2 else done=done+1 end
          if done==2 then eva,evb,state=full,7,2 end
        end
        sim:setBlend("all",eva,evb)
      elseif state==2 then if gone then state=3 end
      elseif state==3 then
        local done=0
        if eva>2 then eva=eva-2 else done=done+1 end
        if evb<(fixed and 16 or 29) then evb=evb+2 else done=done+1 end
        if done==2 then eva,evb,state=0,31,4 end
        sim:setBlend("all",eva,evb)
      else
        bg.shown=false
        return true
      end
      if dy>0 and y>=512 or dy<0 and y<=-412 then gone=true end
      x,y=s16(x+dx),s16(y+dy)
      if slow<timer then
        dx=dx<0 and dx+1 or 0
        dy=dy<0 and dy+1 or 0
        timer=0
      else timer=timer+1 end
      bg.x,bg.y=x,y
    end)
  end
end
F[44],F[45]=slidingBg(false),slidingBg(true)

F[4]=function(sim,a) -- turns a battler and back
  local mode=a[3]
  local battler=(mode==0 or mode==2) and sim.defender or sim.attacker
  local pic,from,duration=sim.pics[battler],a[0],a[2]
  if not pic then return end
  local m,state=U.value(from,a[1],duration),0
  local sign=sim:sign(battler)
  m.by=m.by*sign
  if mode==2 then sign=-sign end
  if mode==1 then pic.px,pic.py=s16(a[4]),s16(a[5]) else pic.px,pic.py=40*sign,40 end
  sim:task(function()
    if state<2 then
      if U.valueStep(m) then pic.rz=m.value%65536 return end
      m,state=U.value(m.value,from,duration),state+1
      return
    end
    pic.px,pic.py,pic.rz=0,0,0
    return true
  end)
end

F[10]=function(sim,a) -- moves a battler round
  local pic=sim.pics[sim:named(a[2])]
  if not pic then return end
  local m=U.circle(a[0],a[1])
  if a[2]<8 then m.ampX=-m.ampX end
  local x,y=pic.x,pic.y+8
  sim:task(function()
    if U.sinStep(m) then pic.x,pic.y=x+m.x,y+m.y return end
    pic.x,pic.y,pic.rz=x,y-8,0
    return true
  end)
end

S[10]=function(sim,_,manager,sprite) -- pops up twice beside the target
  local pic=sim.pics[sim.defender]
  local x,y,side=pic.x,pic.y,sim:sign(sim.attacker)
  sprite.shown=false
  local state,wait,m,back=0,4,nil,nil
  local function start(px,py)
    sprite.shown,sprite.x,sprite.y,back=true,px,py,false
    m=U.scale(10,10,14,4)
  end
  local function pop()
    local running=U.scaleStep(m)
    sprite.sx,sprite.sy=m.x/256,m.y/256
    if running then return false end
    if back then sprite.shown=false return true end
    back,m=true,U.scale(14,10,12,2)
    return false
  end
  sim:task(function()
    if state==0 then start(x+side*24,y-16) state=1
    elseif state==1 then if pop() then state=2 end
    elseif state==2 then
      wait=wait-1
      if wait<0 then state=3 start(x-side*24,y-24) end
    elseif state==3 then if pop() then state=4 end
    elseif state==4 then state=5
    else sim:removeSprite(sprite) return true end
    sim:drawSprites(manager)
  end)
end

local masks={[0]=0xFF,0x100,0x200}
F[33]=function(sim,a) -- fades the scenery's colours
  sim:fadeBanks(masks[a[0]] or 0xFF,a[1],a[2],a[3],a[4]%65536)
  sim:task(function() return sim.fade==nil end)
end

F[34]=function(sim,a) -- fades a battler to a colour and back
  local role=a[0]
  if (role==4 or role==16) and not sim.double then return end
  local pic=sim.pics[sim:named(role)]
  if not pic then return end
  local delay,count,color,strength,hold=a[1],a[2],a[3]%65536,a[4],a[5]
  local state=0
  sim:task(function()
    if state==0 then sim:fadePic(pic,0,strength,delay,color) state=1 return end
    if state==1 then if not pic.fading then state=2 end return end
    if state==2 then
      if hold~=0 then hold=hold-1 return end
      sim:fadePic(pic,strength,0,delay,color)
      state=3
      return
    end
    if state==3 then
      if pic.fading then return end
      count=count-1
      state=count<=0 and 4 or 0
      return
    end
    return true
  end)
end

F[35]=function(sim,a) -- grows and shrinks a see-through copy
  local battler=a[0]==0 and sim.attacker or sim.defender
  local pic,sprite=sim.pics[battler],sim.copySprites[a[7]]
  if not pic or not sprite then return end
  local height,y=sim:height(battler),pic.y-pic.shadowH
  local from,to,divisor,count,times=s16(a[2]),s16(a[3]),s16(a[4]),a[5],a[6]
  sprite.priority,sprite.bg,sprite.mode=100,1,1
  sim:setBlend(false,a[1],16-a[1])
  local state,m=0,nil
  local function step(next)
    local running=U.scaleStep(m)
    sprite.sx,sprite.sy=m.x/256,m.y/256
    if running then sprite.y=U.scaledY(y,height,m.cy/FX) else next() end
  end
  sim:task(function()
    if state==0 then
      m,state=U.scale(from,divisor,to,floor(times/65536)),1
      sprite.sx,sprite.sy=m.x/256,m.y/256
    elseif state==1 then step(function() state=2 end)
    elseif state==2 then m,state=U.scale(to,divisor,from,low(times)),3
    elseif state==3 then
      step(function()
        count=count-1
        state=count<=0 and 4 or 0
      end)
    else return true end
    sim:drawSprites("battler")
  end)
end

F[42]=function(sim,a) -- stretches a battler and lets it go
  local role=a[0]
  if role<0x800 and (role%256==4 or role%256==16) and not sim.double then return end
  local pic=sim.pics[sim:named(role)]
  if not pic then return end
  local y,height=pic.y,pic.shadowH+16
  local x0,x1,y0,y1,divisor,times=s16(a[1]),s16(a[2]),s16(a[3]),s16(a[4]),s16(a[5]),a[7]
  local count,hold=low(a[6]),floor(a[6]/65536)
  local state,m=0,nil
  sim:taskNow(function()
    if state==0 then
      m=U.scaleXY(x0,x1,y0,y1,divisor,floor(times/65536))
      U.scaleStep(m)
      setScale(pic,m)
      state=1
    elseif state==1 then
      if U.scaleStep(m) then setScale(pic,m) align(pic,y,height,m)
      else setScale(pic,m) state=2 end
    elseif state==2 then
      if hold~=0 then hold=hold-1 return end
      m=U.scaleXY(x1,x0,y1,y0,divisor,low(times))
      U.scaleStep(m)
      setScale(pic,m)
      state=3
    elseif state==3 then
      local running=U.scaleStep(m)
      setScale(pic,m)
      if running then align(pic,y,height,m)
      else
        count=count-1
        state=count<=0 and 4 or 0
      end
    else resetScale(pic) return true end
  end)
end

-- Changes how see-through copies are; the step comes before other tasks.
function Funcs.blendMotion(sim,eva0,eva1,evb0,evb1,duration)
  local m,blend=U.linear(eva0,eva1,evb0,evb1,duration),{}
  sim:free(function()
    if not U.linearStep(m) then blend.done=true return true end
    sim:setBlend(sim.blend.over,m.x,m.y)
  end,0)
  return blend
end
function Funcs.setBlend(sim,eva,evb) sim:setBlend(false,eva==-1 and 26 or eva,evb==-1 and 5 or evb) end

F[38]=function(sim,a)
  for i=0,3 do
    if has(a[0],2^i) and sim.copySprites[i] then sim.copySprites[i].mode=1 end
  end
  Funcs.setBlend(sim,a[1],a[3])
  local blend=Funcs.blendMotion(sim,s16(a[1]),s16(a[2]),s16(a[3]),s16(a[4]),a[5])
  sim:task(function()
    if blend.done then return true end
    sim:drawSprites("battler")
  end)
end

F[40]=function(sim,a) -- hides battlers or shows them, but none that is away
  for _,target in ipairs(sim:pictures(a[0])) do
    if a[1]~=0 or not sim.battlers[target.battler].away then target.pic.vanished=a[1]~=0 end
  end
end

F[50]=function(sim,a) -- blinks the attacker
  local pic,count,interval,timer=sim.pics[sim.attacker],a[0]*2,a[1],0
  if not pic then return end
  sim:task(function()
    if timer<interval then timer=timer+1 return end
    if count==0 then pic.vanished=false return true end
    pic.vanished=not pic.vanished
    count,timer=count-1,0
  end)
end

-- Straight moves by some pixels, mirrored for a foe.
local function moveBy(sim,role,duration,dx,dy,first)
  if (role%256==4 or role%256==16) and not sim.double then return end
  local battler=sim:named(role)
  local pic=sim.pics[battler]
  if not pic then return end
  local by=sim:sign(battler)
  dx,dy=dx*by,dy*by
  local x,y,m,done=pic.x,pic.y,nil,false
  local function run()
    if done then return true end
    if not m then
      m=U.linear(x,x+dx,y,y+dy,duration)
      if not first then return end
    end
    if not U.linearStep(m) then done=true end
    pic.x=m.x
    if dy~=0 or first=="both" then pic.y=m.y end
  end
  if first then sim:taskNow(run) else sim:task(run) end
end
F[51]=function(sim,a) moveBy(sim,a[2],a[0],s16(a[1]),0) end
F[52]=function(sim,a) moveBy(sim,a[2],a[0],s16(a[1]),0,true) end
F[57]=function(sim,a) moveBy(sim,a[3],a[0],s16(a[1]),s16(a[2]),"both") end

-- Shakes the attacker while it changes size, waits, then on and back.
local function shakeAndScale(sim,pic,y,height,m,delay,again)
  local shake,state,timer=U.shake(2,0,0,10),0,0
  local function size()
    setScale(pic,m)
    pic.y=y+offset(height,m)
  end
  sim:task(function()
    if state==0 then
      if U.scaleStep(m) then
        U.shakeStep(shake)
        size()
        pic.x=pic.x+shake.x
      else state=1 end
    elseif state==1 then
      timer=timer+1
      if timer>delay then m,state=again(),2 end
    elseif state==2 or state==3 then
      if U.scaleStep(m) then size()
      else
        if state==3 then resetScale(pic) pic.y=y end
        state=state+1
      end
    else return true end
  end)
end
F[53]=function(sim,a)
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  -- The second size is read again when it is needed.
  shakeAndScale(sim,pic,pic.y,sim:height(sim.attacker),U.scale(100,100,s16(a[0]),a[2]),a[4]%256,function()
    return U.scale(s16(sim.args[0]),100,s16(sim.args[1]),sim.args[3])
  end)
end
F[54]=function(sim,a)
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  local height=sim:height(sim.attacker)
  local _,y=sim:coord(sim.attacker)
  local x2,y2,duration=a[3],a[4],a[5]
  shakeAndScale(sim,pic,y+height,height,U.scaleXY(high(a[0]),a[0]%256,high(a[1]),a[1]%256,100,a[2]),a[6]%256,function()
    return U.scaleXY(high(x2),x2%256,high(y2),y2%256,100,duration)
  end)
end

F[56]=function(sim) -- one tick of scenery seen through the first copy
  local sprite=sim.copySprites[0]
  if sprite then sprite.mode,sprite.sx,sprite.sy=2,1.2,1.2 end
  sim:task(function() sim:clearLayer2() sim.bg2.x,sim.bg2.y=0,0 return true end)
end

F[60]=function(sim,a) -- half the round of function 10
  local targets=sim:pictures(a[0])
  local target=targets[1]
  if not target then return end
  local m=U.circle(a[1],a[2])
  m.ampX,m.ampY=div(m.ampX,2),div(m.ampY,2)
  sim:task(function()
    local pic=target.pic
    if U.sinStep(m) then pic.x,pic.y=target.x+m.x,target.y+8+m.y return end
    pic.x,pic.y=target.x,target.y
    return true
  end)
end

-- Off the screen on the battler's own side, or back.
local function offscreen(sim,role,duration,home)
  local battler=sim:named(role)
  local pic=sim.pics[battler]
  if not pic then return end
  local out=sim:enemy(battler) and 336 or -80
  local from,to=pic.x,out
  if home then from,to=out,(sim:coord(battler)) end
  local m,done=U.linear(from,to,pic.y,pic.y,duration),false
  sim:task(function()
    if done then return true end
    if not U.linearStep(m) then done=true end
    pic.x,pic.y=m.x,m.y
  end)
end
F[61]=function(sim,a) offscreen(sim,a[0],a[1]) end
F[77]=function(sim,a) offscreen(sim,a[1],a[2],a[0]~=0) end

F[62]=function(sim,a)
  local pic=sim.pics[sim:named(a[0])]
  if pic then pic.x,pic.y=pic.home.x,pic.home.y end
end

F[63]=function(sim,a) -- fades a copy's colours
  local target=sim:copies(a[0])[1]
  if not target or not target.sprite then return end
  local palette,color=target.sprite.palette,a[5]%65536
  local blend=sim:paletteBlend(function(amount) palette.amount,palette.color=amount,color end,
    a[1],a[2],a[3],a[4],1100)
  sim:task(function()
    if blend.active then return end
    sim:finish(blend.task)
    return true
  end)
end

F[64]=function(sim,a) -- sinks a battler into the ground or raises it
  local battler=sim:named(a[0])
  local pic=sim.pics[battler]
  if not pic then return end
  local growing,step,interval=a[1]~=0,s16(a[3]),a[4]
  local y,height=pic.y,growing and pic.ch or 80-pic.ch
  if not growing then step=-step end
  sim:cropPic(pic,0,0,80,80-sim:height(battler))
  local timer,done=0,false
  sim:task(function()
    if done then resetScale(pic) return true end
    timer=timer+1
    if timer<interval then return end
    timer=0
    if growing then height=math.min(height,80) done=height==80
    else height=max(height,0) done=height==0 end
    pic.ch,pic.y=height,y
    y,height=y-step,height+step
  end)
end

F[67]=function(sim,a) -- shows a battler row by row
  local battler=sim:named(a[0])
  local pic=sim.pics[battler]
  if not pic then return end
  local step,interval,timer,done=s16(a[3]),a[4],0,false
  local full=80-sim:height(battler)
  local function ready()
    timer=timer+1
    if timer<interval then return false end
    timer=0
    return true
  end
  if a[5]~=0 then
    local top,shown=full,0
    sim:cropPic(pic,0,top,80,0)
    sim:task(function()
      if done then pic.cropped=false resetScale(pic) return true end
      if not ready() then return end
      top,shown=top-step,shown+step
      if top<0 then top,done=0,true end
      sim:cropPic(pic,0,top,80,shown)
    end)
    return
  end
  local home,y=pic.y,pic.y
  local height=step>0 and full or 0
  if step<=0 then y=y+full pic.y=y end
  sim:cropPic(pic,0,0,80,height)
  sim:task(function()
    if done then
      pic.cropped,pic.y,pic.ch=false,home,full
      resetScale(pic)
      return true
    end
    if not ready() then return end
    y,height=y+step,height-step
    pic.y=y
    if step>0 and height<0 then height,done=0,true
    elseif step<=0 and height>full then height,done=full,true end
    pic.ch=height
  end)
end

F[68]=function(sim,a) -- shakes a layer
  local bg=a[5]==0 and sim.bg3 or sim.bg2
  local ax,ay,interval,shakes,again=s16(a[0]),s16(a[1]),a[2],a[3],a[4]
  local state,count,shake,mx,my=0,0,nil,false,false
  sim:task(function()
    if state==2 then return true end
    if state==0 then shake,state=U.shake(ax,ay,interval,shakes),1 end
    if U.shakeStep(shake) then
      if shake.x~=0 then mx,bg.x=true,shake.x end
      if shake.y~=0 then my,bg.y=true,shake.y end
      return
    end
    state=count>=again and 2 or 0
    if mx then bg.x=0 end
    if my then bg.y=0 end
    count=count+1
  end)
end

F[69]=function(sim,a) -- blocks grow or shrink over a copy
  local sprite=sim.copySprites[a[0]]
  if not sprite then return end
  local step,size=s16(a[1]),a[2]
  local target=step<0 and 0 or 15
  sprite.shown=true
  sim:taskNow(function()
    if size==target then return true end
    size=size+step
    if step<0 and size<=0 or step>=0 and size>=15 then size=target end
    Sprites.advance(sprite)
    sprite.mosaic=size
    sim:drawSprites("battler")
  end)
end

-- ------- particles that travel

local PIXEL=172
local function alive(m)
  local last=m.particles[1]
  return last~=nil and last.age~=last.life
end
local function moveTo(m,x,y)
  m.x,m.y=x+m.res.x,y+m.res.y
end
-- The first and last tick to move on, packed; past the end it stands still.
local function between(sim,m,line,step,frames)
  local first,last=floor(frames/65536)%65536,low(frames)
  for _=1,first do step(line) end
  moveTo(m,line.x*PIXEL,line.y*PIXEL)
  return last==0 or last==255
end
local function travel(sim,m,line,step,moving,delay,wave,duration)
  local ps,counter,angle=sim.particles[sim.current],0,0
  sim:task(function()
    local active=alive(m)
    if counter<delay then counter=counter+1 return end
    if not step(line) and not active then ps:remove(m) return true end
    if not moving then return end
    local y=line.y*PIXEL
    if wave then
      angle=angle+div(360,duration)
      y=y+U.sinIdx(floor(angle*65536/360))
    end
    moveTo(m,line.x*PIXEL,y)
  end)
end
local function ends(sim,a)
  local from,to=sim.attacker,sim.defender
  if a[6]==1 then from,to=to,from end
  local by=sim:sign(sim.attacker)
  local x0,y0=Emitter.position(sim,from)
  local x1,y1=Emitter.position(sim,to)
  return div(x0,PIXEL),div(x1,PIXEL)+s16(a[1])*by,div(y0,PIXEL),div(y1,PIXEL)+s16(a[2])*by
end
F[65]=function(sim,a) -- from one battler to the other
  local m=sim.emitterSlots[a[0]]
  if not m then return end
  local x0,x1,y0,y1=ends(sim,a)
  local line=U.linear(x0,x1,y0,y1,a[4])
  local moving=between(sim,m,line,U.linearStep,a[7])
  travel(sim,m,line,U.linearStep,moving,s16(a[3]),a[8]~=0,a[4])
end
F[66]=function(sim,a) -- the same along an arc
  local m=sim.emitterSlots[a[0]]
  if not m then return end
  local x0,x1,y0,y1=ends(sim,a)
  local line=U.arc(x0,x1,y0,y1,a[4],-a[5]*FX)
  between(sim,m,line,U.arcStep,a[7])
  travel(sim,m,line,U.arcStep,true,0)
end
F[73]=function(sim,a) -- down from above a battler, or up
  local m=sim.emitterSlots[a[0]]
  if not m then return end
  local x,y=Emitter.position(sim,a[1]==0 and sim.attacker or sim.defender)
  local y0,y1=y,y
  if a[2]==0 then y0=0x68D0 else y1=0x68D0 end
  x=div(x,PIXEL)
  local line=U.linear(x,x,div(y0,PIXEL),div(y1,PIXEL),a[3])
  local moving=between(sim,m,line,U.linearStep,a[5])
  travel(sim,m,line,U.linearStep,moving,s16(a[4]))
end
F[72]=function(sim,a) -- round a battler
  local m,ps=sim.emitterSlots[a[0]],sim.particles[a[9]]
  if not m or not ps then return end
  local x,y=Emitter.position(sim,a[8]==0 and sim.attacker or sim.defender)
  local function angle(v) return low(div(v*0xFFFF,360)) end
  local line=U.sin(angle(a[1]),angle(a[2]),angle(a[3]),angle(a[4]),a[5]*FX,a[6]*FX,a[7])
  U.sinStep(line)
  moveTo(m,x+line.x*PIXEL,y+line.y*PIXEL)
  sim:task(function()
    local active=alive(m)
    if not U.sinStep(line) and not active then ps:remove(m) return true end
    moveTo(m,x+line.x*PIXEL,y+line.y*PIXEL)
  end)
end

-- ------- cell sprites

-- Plays the sprite once, then takes it away.
local function playOnce(sim,manager,sprite)
  sim:task(function()
    if not Sprites.playing(sprite) then sim:removeSprite(sprite) return true end
    Sprites.advance(sprite)
    sim:drawSprites(manager)
  end)
end
Funcs.playOnce=playOnce
S[25]=function(sim,a,manager,sprite)
  sprite.x,sprite.y=sprite.x+s16(a[0]),sprite.y+s16(a[1])
  playOnce(sim,manager,sprite)
end
S[27]=function(sim,_,manager,sprite)
  local ours=not sim:enemy(sim.defender)
  sprite.x=sim:coord(sim.defender)
  sprite.y=ours and 126 or 32
  Sprites.play(sprite,ours and 1 or 0)
  sprite.bg=3
  playOnce(sim,manager,sprite)
end

S[26]=function(sim,_,manager,sprite) -- round the target, then rocking
  local steps=sim:table(0x1A850,0x58)
  local swings={{0xE38,-0xE38,4},{-0xE38,0xE38,4},{0xE38,-0xE38,4},{-0xE38,0xE38,4},{0xE38,0,2}}
  local state,step,m=0,0,nil
  sprite.x,sprite.y=sim:coord(sim.defender)
  sprite.y=sprite.y+12
  Sprites.play(sprite,sim:enemy(sim.attacker) and 1 or 0)
  sim:task(function()
    if state==0 then
      local dx=steps[step]
      step=step+1
      if dx~=255 then
        if dx==0 then sprite.bg=sprite.bg==1 and 3 or 1 end
        sprite.x=sprite.x+dx
      else
        m,step,state=U.value(0,0xE38,4),0,1
        sprite.ox,sprite.oy=-8,16
      end
    elseif state==1 then
      if U.valueStep(m) then sprite.turn=m.value
      elseif step>5 then state=2
      else
        step=step+1
        if swings[step] then m=U.value(unpack(swings[step])) end
      end
    else sim:removeSprite(sprite) return true end
    Sprites.advance(sprite)
    sim:drawSprites(manager)
  end)
end

S[28]=function(sim,_,manager,sprite) -- thrown in from the lower left
  local state,m,eva,evb=0,nil,16,0
  sprite.x,sprite.y,sprite.bg=-30,160,3
  sim:task(function()
    if state==0 then m,state=U.arc(-30,112,160,112,21,64*FX),1
    elseif state==1 then
      if not U.arcStep(m) then state=2 end
      sprite.x,sprite.y=m.x,m.y
    elseif state==2 then
      if not Sprites.playing(sprite) then
        sprite.mode,state=1,3
        sim:setBlend(false,eva,evb)
      end
    elseif state==3 then
      eva,evb=max(0,eva-1),math.min(16,evb+1)
      sim:setBlend(false,eva,evb)
      if eva==0 then state=4 end
    else sim:removeSprite(sprite) return true end
    Sprites.advance(sprite)
    sim:drawSprites(manager)
  end)
end
return Funcs
