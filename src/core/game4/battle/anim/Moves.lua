-- Moves that only a few move pictures use (src/battle/battle_anim_move_effects.c):
-- hops, afterimages, flashes and sprites round the battlers.
local System=require("src.core.game4.battle.anim.System")
local Sprites=require("src.core.game4.battle.anim.Sprites")
local Funcs=require("src.core.game4.battle.anim.Funcs")
local U=require("src.core.game4.battle.anim.Util")
local F,S=System.functions,System.spriteFunctions
local floor,min,max=math.floor,math.min,math.max
local FX=4096
local s16=U.s16
local WHITE=0x7FFF
local setScale,resetScale,align=Funcs.setScale,Funcs.resetScale,Funcs.align

-- Rows of a table of small steps beside the program's code.
local function rows(sim,offset,size,width,kind)
  local words,out=sim:table(offset,size,kind or "u8"),{}
  for i=0,floor(#words/width+1/width)-1 do
    local row={}
    for k=1,width do row[k]=words[i*width+k-1] end
    out[i+1]=row
  end
  return out
end
local function sizeStep(row) return U.scaleXY(row[1],row[2],row[3],row[4],100,row[5]) end
local function sized(sprite,m) sprite.sx,sprite.sy=m.x/256,m.y/256 end
local function place(sprite,m) sprite.x,sprite.y=m.x,m.y end
-- Blends in single steps, as the original writes them each tick.
local function fader(sim,eva,evb)
  local f={eva=eva,evb=evb}
  function f.set() sim:setBlend(false,f.eva,f.evb) end
  function f.out()
    f.eva,f.evb=max(0,f.eva-1),min(15,f.evb+1)
    f.set()
    return f.eva==0 and f.evb==15
  end
  function f.into()
    f.eva,f.evb=min(15,f.eva+1),max(0,f.evb-1)
    f.set()
    return f.eva==15 and f.evb==0
  end
  f.set()
  return f
end
Funcs.rows,Funcs.sized,Funcs.fader=rows,sized,fader
-- count sprites: the one the script made and copies of it.
local function group(sim,manager,sprite,count)
  local out={sprite}
  for i=2,count do out[i]=sim:cloneSprite(manager,sprite) end
  return out
end
local function removeAll(sim,sprites)
  for _,sprite in ipairs(sprites) do sim:removeSprite(sprite) end
end
local function advanceAll(sprites)
  for _,sprite in ipairs(sprites) do if sprite.shown then Sprites.advance(sprite) end end
end
Funcs.group,Funcs.removeAll,Funcs.advanceAll=group,removeAll,advanceAll
-- A layer whose rows from first to last swing from side to side.
function Funcs.wave(sim,layer,step,amplitude,speed,first,last)
  first,last=first or 0,last or 160
  local x=layer.x
  local wave,phase,stopped={},0,false
  for i=0,191 do wave[i]=floor(U.mul(U.sinIdx(i*step%65536),amplitude)/FX) end
  sim:free(function()
    if stopped then layer.lines=nil return true end
    local lines={}
    for i=0,191 do lines[i]=x+(i>=first and i<=last and wave[(floor(phase/100)+i)%192] or 0) end
    layer.lines=lines
    phase=(phase+speed)%19200
  end,0)
  return function() stopped,layer.lines=true,nil end
end

F[78]=function(sim,a) -- keeps the copies on the screen
  local order,timer=sim:table(0x1BA90,16),a[0]==0 and 3 or a[0]
  for i=0,3 do if sim.copySprites[i] then sim.copySprites[i].priority=order[i] end end
  sim:taskNow(function()
    if timer==0 then return true end
    timer=timer-1
    sim:drawSprites("battler")
  end)
end

F[74]=function(sim,a) -- the scenery without its colours
  local bank=sim.palettes.battle
  bank.gray,bank.amount=a[0]~=0,0
end

F[75]=function(sim,a) -- a copy falls out of a window in uneven steps
  local sprite=sim.copySprites[a[0]]
  if not sprite then return end
  local duration,mode=a[1],a[4]
  if a[2]~=0xFF then sprite.bg=({[0]=0,1,3})[a[2]] or 1 end
  if a[3]~=0xFF then sprite.priority=a[3] end
  if mode>=2 and not sim.double then sprite.shown=false return end
  if sim.double and a[3]~=0xFF then
    local type=sim.types[sim:battler(mode)]
    local far=type==2 or type==5
    if mode>=2 then far=not far end
    sprite.priority=far and 20 or 10
  end
  local stepwise,n,fallStart,drops=a[5]~=0,0,0,0
  local window=a[6]==0 and {x0=0,y0=160,x1=128,y1=192} or {x0=128,y0=86,x1=256,y1=192}
  window.hideIn={obj=true}
  local function drop(pixels) drops,sprite.y=drops+1,sprite.y+pixels end
  local function fall()
    if n==0 then sim.window,fallStart=window,sim.random:top(16)%5+35 return end
    if n==5 or n==6 then if drops==0 and sim.random:top(16)%2==0 then drop(4) end
    elseif n==7 then if drops<1 then drop(4) end
    elseif n==10 or n==11 then if drops==1 and sim.random:top(16)%2==0 then drop(4) end
    elseif n==12 then if drops<2 then drop(4) end
    elseif n==15 or n==16 then if drops==2 and sim.random:top(16)%2==0 then drop(4) end
    elseif n==17 then if drops<3 then drop(4) end
    elseif n==22 or n==23 then if drops==3 and sim.random:top(16)%2==0 then drop(8) end
    elseif n==24 then if drops<4 then drop(8) end
    elseif n>fallStart then
      if drops<20 then drop(4) end
      if sprite.y>130 or drops>=20 then sprite.shown=false end
    end
  end
  sim:task(function()
    if stepwise then fall() end
    n=n+1
    if n>=duration then
      sprite.shown,sim.window=false,nil
      sim:drawSprites("battler")
      return true
    end
    sim:drawSprites("battler")
  end)
end

F[76]=function(sim,a) -- the scenery swings
  local timer,stop=0,nil
  sim:task(function()
    if not stop then stop=Funcs.wave(sim,sim.bg3,341,32*FX,200) return end
    timer=timer+1
    if timer>=a[0] then stop() return true end
  end)
end

-- ------- the attacker's picture

F[5]=function(sim,a) -- grows, flashes red three times and shrinks
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  local y,height,flashes=pic.y,sim:height(sim.attacker),0
  local m,shake=U.scale(100,100,s16(a[0]),a[2]),U.shake(2,0,0,10)
  local function size() setScale(pic,m) align(pic,y,height,m) end
  sim:stages({
    function()
      if not U.scaleStep(m) then return true end
      U.shakeStep(shake)
      size()
      pic.x=pic.x+shake.x
    end,
    function() sim:fadePic(pic,0,10,0,31) return true end,
    function()
      if pic.fading then return end
      sim:fadePic(pic,10,0,0,31)
      return true
    end,
    function()
      if pic.fading then return end
      flashes=flashes+1
      if flashes<3 then return 2 end
      m=U.scale(s16(sim.args[0]),100,s16(sim.args[1]),sim.args[3])
      return true
    end,
    function() if U.scaleStep(m) then size() return end return true end,
    function()
      if U.scaleStep(m) then size() return end
      resetScale(pic)
      pic.y=y
      return true
    end})
end

-- Goes through sizes one after the other; the lower edge stays.
local function sizes(sim,list,gap)
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  local y,height,step=pic.y,sim:height(sim.attacker),1
  local m=gap and nil or sizeStep(list[1])
  sim:task(function()
    if step>#list then return true end
    if gap then
      if not m then m=sizeStep(list[step]) return end
      if not U.scaleStep(m) then m,step=nil,step+1 end
      if m then setScale(pic,m) align(pic,y,height,m) end
      return
    end
    if U.scaleStep(m) then setScale(pic,m) align(pic,y,height,m) return end
    step=step+1
    if list[step] then m=sizeStep(list[step]) else resetScale(pic) pic.y=y end
  end)
end
F[6]=function(sim)
  sizes(sim,{{100,150,100,50,10},{150,50,50,150,10},{50,100,150,100,5},{100,150,100,150,5},{150,100,150,100,5}})
end
F[14]=function(sim) sizes(sim,rows(sim,0x1A8F3,0xF,5),true) end

F[7]=function(sim) -- four copies pass each other, faster and faster
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  local passes=rows(sim,0x1A912,0x18,3,"s16")
  local x,y,sprites,ours=pic.x,pic.y-pic.shadowH,{},not sim:enemy(sim.attacker)
  local blend=fader(sim,8,6)
  for i=1,4 do
    local sprite=sim.copySprites[i-1]
    if not sprite then return end
    sprites[i],sprite.mode,sprite.bg=sprite,1,1
    sprite.priority=(i<=2)==ours and 10 or 20
  end
  -- Those behind the attacker are lighter.
  sprites[1].palette.tone,sprites[3].palette.tone=ours and 0x80 or 0xC4,ours and 0xC4 or 0x80
  local count,motions=0,nil
  sim:stages({
    function()
      local row,delay=count%2*2,floor((count+1)/2)
      motions={}
      for i=0,1 do
        local pass=passes[row+i+1]
        for k=0,1 do
          local by=k==0 and 1 or -1
          motions[i*2+k+1]=U.linear(x+pass[1]*by,x+pass[2]*by,y,y,pass[3]-delay)
        end
      end
      count=count+1
      return "next"
    end,
    function()
      local done=0
      for i,sprite in ipairs(sprites) do
        if U.linearStep(motions[i]) then place(sprite,motions[i]) else done=done+1 end
      end
      if done==4 then return count==9 and true or 1 end
    end,
    function() return blend.out() or nil end},
    function() sim:drawSprites("battler") end)
end

F[8]=function(sim) -- circles with two copies behind it
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  local x,y,m,trail=pic.x,pic.y+8,U.circle(1,8),U.circle(1,10)
  local by,sprites=sim:sign(sim.attacker),{}
  m.ampX,trail.ampX=m.ampX*by,trail.ampX*by
  for i=0,1 do
    local sprite=sim.copySprites[i]
    if sprite then
      sprites[#sprites+1],sprite.priority,sprite.bg,sprite.mode=sprite,100,1,1
    end
  end
  local sequence=U.sequence(trail,U.sinStep,x,y-pic.shadowH,2,false,sprites)
  Funcs.setBlend(sim,-1,-1)
  sim:task(function()
    local moving=U.sinStep(m)
    if moving then pic.x,pic.y=x+m.x,y+m.y end
    local running=U.sequenceStep(sequence)
    sim:drawSprites("battler")
    if moving or running then return end
    pic.x,pic.y=x,y-8
    return true
  end)
end

F[9]=function(sim) -- jumps back, leans and stands up again
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  local x,y,timer=pic.x,pic.y,0
  local m,turn=U.linear(0,-32,0,0,3),U.value(0,0xE38,8)
  local by=sim:sign(sim.attacker)
  m.sx,turn.by=m.sx*by,turn.by*by
  by=sim:sign(sim.defender)
  if sim:enemy(sim.attacker)==sim:enemy(sim.defender) then by=-by end
  pic.px,pic.py=40*by,40
  local function slide() if U.linearStep(m) then pic.x,pic.y=x+m.x,y+m.y return true end end
  local function lean() if U.valueStep(turn) then pic.rz=turn.value%65536 return true end end
  local function hold() timer=timer-1 return timer<0 or nil end
  sim:stages({
    function() if slide() then return end m=U.linear(m.x,0,0,0,2) return true end,
    function() if lean() then return end turn,timer=U.value(turn.value,0,4),2 return true end,
    hold,
    function() if slide() then return end timer=32 return true end,
    hold,
    function() if not lean() then return true end end},
    nil,function() pic.x,pic.y,pic.rz=x,y,0 end)
end

F[13]=function(sim) -- pulses white
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  local steps,white,count,m=rows(sim,0x1A8AC,6,3),false,0,nil
  sim:stages({
    function()
      local row=steps[white and 2 or 1]
      m=U.scale(row[1],100,row[2],row[3])
      sim:fadePic(pic,white and 6 or 0,white and 0 or 6,0,WHITE)
      white,count=not white,count+1
      return true
    end,
    function()
      local running=U.scaleStep(m)
      setScale(pic,m)
      if not running and not pic.fading then return count<4 and 1 or true end
    end})
end

F[15]=function(sim) -- crouches and leaps out of the screen
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  local steps=rows(sim,0x1A8CB,0xA,5)
  local home,y,height,m=pic.y,pic.y,sim:height(sim.attacker),nil
  local function size(mode)
    return function()
      local running=U.scaleStep(m)
      setScale(pic,m)
      align(pic,y,height,m,mode)
      return not running or nil
    end
  end
  sim:stages({
    function() m=sizeStep(steps[1]) return true end,
    size(0),
    function() m=U.linear(0,0,pic.y,0,5) return true end,
    function()
      local running=U.linearStep(m)
      pic.y=m.y
      return not running or nil
    end,
    function() m,y=sizeStep(steps[2]),pic.y return true end,
    size(1)},
    nil,function() pic.y,pic.vanished=home,true resetScale(pic) end)
end

F[16]=function(sim) -- a black shape in front of white
  local pic,timer=sim.pics[sim.attacker],0
  if not pic then return end
  local function fade(from,to)
    return function() sim:fadeBanks(0xFF,-2,from,to,WHITE) sim:fadePic(pic,from,to,0,0) return true end
  end
  local function faded() return not sim.fade and not pic.fading or nil end
  sim:stages({fade(0,16),faded,function() timer=timer+1 return timer>5 or nil end,fade(16,0),faded})
end

F[19]=function(sim) -- hops three times
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  local offsets,steps=rows(sim,0x1A8B8,9,3),rows(sim,0x1A8D5,0xF,5)
  local y,height,hop,round,m,line=pic.y,sim:height(sim.attacker),0,0,nil,nil
  sim:stages({
    function()
      hop=hop+1
      m=sizeStep(steps[hop])
      line=U.linear(0,0,y+offsets[hop][1],y+offsets[hop][2],offsets[hop][3])
      return true
    end,
    function()
      local sizing,moving=U.scaleStep(m),U.linearStep(line)
      setScale(pic,m)
      align(pic,line.y,height,m)
      if sizing or moving then return end
      if hop<3 then return 1 end
      round,hop=round+1,0
      -- The next round begins as this state again, on a finished motion.
      if round>=3 then return true end
    end})
end

F[21]=function(sim) -- a grey copy, and its shape cut out of all else
  local sprites,timer={sim.copySprites[0],sim.copySprites[1]},0
  if #sprites<2 then return end
  sim.window={obj=true,hideIn={battlers=true,bg2=true,bg3=true}}
  sprites[1].palette.tone=0x100
  sprites[1].shown,sprites[2].shown=false,false
  sim:stages({
    function() timer=timer+1 if timer>=10 then timer=0 return true end end,
    function()
      sprites[1].shown,sprites[2].shown,sprites[2].mode=true,true,2
      return true
    end,
    function()
      timer=timer+1
      if timer>=10 then
        sim.window.hideIn=nil
        sprites[1].shown,sprites[2].shown,timer=false,false,0
        return true
      end
    end},
    function() sim:drawSprites("battler") end,function() sim.window=nil end)
end

F[22]=function(sim) -- three copies shrink into the ground three times
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  local delays,y,height=sim:table(0x1A8A8,4,"u8"),pic.y-pic.shadowH,sim:height(sim.attacker)
  local list,round,blend={},0,fader(sim,12,6)
  for i=0,2 do
    local sprite=sim.copySprites[i]
    if not sprite then return end
    sprite.mode,sprite.priority,sprite.sx,sprite.sy=1,i+1,1,1
    list[i+1]={sprite=sprite,state=0,timer=0}
  end
  blend.set()
  local function step(copy)
    if not U.scaleStep(copy.m) then return false end
    sized(copy.sprite,copy.m)
    copy.sprite.y=U.scaledY(y,height,copy.m.cy/FX)
    return true
  end
  sim:stages({
    function() pic.cropped=true return true end,
    function()
      local done=0
      for i,copy in ipairs(list) do
        if copy.state==0 then
          copy.timer=copy.timer+1
          if copy.timer>=delays[i-1] then copy.m,copy.state=U.scale(100,100,5,5),1 end
        elseif copy.state==1 then
          if not step(copy) then copy.state=2 end
        else done=done+1 end
      end
      if done<3 then return end
      round=round+1
      if round>=3 then return true end
      for _,copy in ipairs(list) do
        copy.sprite.y,copy.sprite.sx,copy.sprite.sy,copy.state,copy.timer=y,1,1,0,0
      end
      return 1
    end,
    function()
      for _,copy in ipairs(list) do copy.sprite.mode,copy.m=0,U.scale(5,100,100,5) end
      return true
    end,
    function()
      local done=0
      for _,copy in ipairs(list) do if not step(copy) then done=done+1 end end
      return done>=3 or nil
    end},
    function() sim:drawSprites("battler") end,function() pic.cropped=false end)
end

F[59]=function(sim) -- steps forward and back with two grey copies
  local pic=sim.pics[sim.attacker]
  local one,two=sim.copySprites[0],sim.copySprites[1]
  if not pic or not one or not two then return end
  fader(sim,8,8)
  local x,y,leg,a,b,c=pic.x,pic.y,0,nil,nil,nil
  local low=y-pic.shadowH
  for _,sprite in ipairs({one,two}) do sprite.bg,sprite.palette.tone,sprite.mode=2,196,1 end
  sim:stages({
    function()
      local from,to=leg==0 and x or x+48,leg==0 and x+48 or x
      a,b,c=U.linear(from,to,y,y,3),U.linear(from,to,low,low,6),U.linear(from,to,low,low,leg==0 and 8 or 9)
      leg=leg+1
      return true
    end,
    function()
      local running=false
      if U.linearStep(b) then place(one,b) running=true end
      if U.linearStep(a) then place(pic,a) running=true end
      if U.linearStep(c) then place(two,c) running=true end
      if not running then return leg==1 and 1 or true end
    end},
    function() sim:drawSprites("battler") end)
end

-- ------- shaking

F[24]=function(sim) -- everything shakes under flashes
  local steps,targets=sim:table(0x1A902,0x10,"s16"),sim:pictures(sim.double and 64 or 10)
  local count,frames,white,shake=0,0,false,nil
  sim:stages({
    function() sim:fadeBanks(0xFF,1,0,10,0) return true end,
    function() if not sim.fade then return "next" end end,
    function()
      shake=U.shake(steps[count],0,0,5)
      sim:blendBanks(0xFF,10,white and WHITE or 0)
      frames,white,count=3,not white,count+1
      return "next"
    end,
    function()
      local running=U.shakeStep(shake)
      if frames>0 then
        frames=frames-1
        if frames==0 then sim:blendBanks(0xFF,0,0) end
      end
      for _,target in ipairs(targets) do target.pic.x=shake.x+target.x end
      sim.bg3.x=shake.x
      if not running then return count>=8 and true or 3 end
    end})
end

F[27]=function(sim,a)
  local pic,target=sim.pics[sim.attacker],sim.pics[sim.defender]
  if pic then pic.py=100 end
  if a[0]==0 then -- rocks from side to side, less each time
    if not pic then return end
    local steps,back,at,m=rows(sim,0x1A92C,0x28,2,"s32"),false,1,nil
    sim:stages({
      function()
        local angle=steps[at][1]
        m=U.value(back and angle or -angle,back and -angle or angle,steps[at][2])
        if back then at=at+1 end
        back=not back
        return "next"
      end,
      function()
        if U.valueStep(m) then pic.rz=m.value%65536 return end
        return at>5 and true or 1
      end},
      nil,function() pic.rz=0 end)
    return
  end
  if not target then return end
  local shake=U.shake(s16(a[1]),s16(a[2]),s16(a[3]),s16(a[4]))
  sim:stages({
    function() return true end,
    -- Each shake starts where the last one left the picture.
    function()
      if not U.shakeStep(shake) then return true end
      target.x,target.y=target.x+shake.x,target.y+shake.y
    end})
end

local amplitudes={[150]=6,[110]=5,[90]=4,[70]=3,[50]=2,[30]=1}
F[28]=function(sim) -- shakes everything by the power of the quake
  local size,targets,shake=amplitudes[sim.power] or 0,{},nil
  for battler=0,3 do
    local pic=sim.pics[battler]
    if pic then targets[#targets+1]={pic=pic,x=pic.x} end
  end
  sim:stages({
    function() shake=U.shake(size+2,size,0,10) return true end,
    function()
      if not U.shakeStep(shake) then return true end
      for _,target in ipairs(targets) do target.pic.x=shake.x+target.x end
      sim.bg3.x,sim.bg3.y=shake.x,shake.y
    end})
end

F[11]=function(sim) -- shakes the target under a trembling copy
  local pic,sprite=sim.pics[sim.defender],sim.copySprites[0]
  if not pic or not sprite then return end
  local x,y,shake,tremble=pic.x,pic.y,U.shake(2,0,1,6),1
  local m=U.scaleXY(10,12,10,15,10,7)
  sprite.mode,sprite.priority,sprite.bg=1,100,1
  Funcs.setBlend(sim,28,15)
  local function step()
    U.shakeStep(shake)
    local running=U.scaleStep(m)
    pic.x,pic.y=x+shake.x,y+shake.y
    sprite.x,sprite.y=x+shake.x,y+shake.y-pic.shadowH
    sprite.sx,sprite.sy=m.x/256+tremble*0.1,m.y/256
    tremble=-tremble
    return running
  end
  sim:stages({
    function() if step() then return end m=U.scaleXY(12,10,15,10,10,4) return true end,
    function()
      if step() then return end
      pic.x,pic.y=x,y
      sprite.mode,sprite.x,sprite.y,sprite.sx,sprite.sy=0,x,y-pic.shadowH,1,1
      return true
    end},
    function() sim:drawSprites("battler") end)
end

-- ------- copies and backgrounds

F[26]=function(sim,a) -- a copy drifts away and fades
  local battler=a[0]==0 and sim.defender or sim.attacker
  local pic,sprite=sim.pics[battler],sim.copySprites[0]
  if not pic or not sprite then return end
  local x,y,by=pic.x,pic.y-pic.shadowH,sim:sign(battler)
  local m,shake=U.linear(x,x-20*by,y,y+20*by,20),false
  Funcs.setBlend(sim,-1,-1)
  Funcs.blendMotion(sim,31,0,0,31,15)
  sprite.mode=1
  sim:task(function()
    if shake then return true end
    if not U.linearStep(m) then shake=true end
    place(sprite,m)
    sim:drawSprites("battler")
  end)
end

F[49]=function(sim) -- a tall sprite rises beside the attacker and sinks
  local one,two=sim.slotSprites[0],sim.slotSprites[1]
  if not one or not two then return end
  Funcs.setBlend(sim,-1,-1)
  local eva,evb,held=0,31,0
  local x,y,sprite
  if sim:enemy(sim.attacker) then
    sprite,one.shown,x,y=two,false,144,64
    Sprites.play(sprite,1)
  else
    sprite,two.shown,x,y,one.bg=one,false,76,120,2
    Sprites.play(sprite,0)
  end
  sprite.mode=1
  local m=U.scaleXY(100,100,100,5,100,1)
  local function size() sized(sprite,m) sprite.x,sprite.y=x,y+U.scaleOffset(16,m.cy/FX) end
  U.scaleStep(m)
  size()
  sim:stages({
    function() m=U.scaleXY(100,60,5,150,100,12) return true end,
    function()
      if not U.scaleStep(m) then m=U.scaleXY(60,150,150,10,100,12) return true end
      size()
      eva,evb=min(31,eva+1),max(4,evb-1)
      sim:setBlend(false,eva,evb)
    end,
    function() held=held+1 return held>=4 or nil end,
    function()
      if not U.scaleStep(m) then return true end
      size()
      eva,evb=max(0,eva-1),min(31,evb+1)
      sim:setBlend(false,eva,evb)
    end},
    function() Sprites.advance(sprite) sim:drawSprites(sprite.manager) end,
    function() sim:removeSprite(one) sim:removeSprite(two) end)
end

F[55]=function(sim) -- the attacker turns into a ripple of the scenery
  local shape,sprite=sim.copySprites[0],sim.copySprites[1]
  local pic=sim.pics[sim.attacker]
  if not pic or not shape or not sprite then return end
  shape.mode,sprite.mode=2,1
  sim.window={obj=true,hideIn={bg3=true},hideOut={bg2=true}}
  sim:setBlend(false,16,2)
  local blend=Funcs.blendMotion(sim,16,2,2,16,16)
  sim.bg2.image,sim.bg2.shown="battle",true
  local timer,stop=0,nil
  sim:stages({
    function() pic.vanished=true return true end,
    function()
      if not blend.done then return end
      timer,stop=0,Funcs.wave(sim,sim.bg2,364,0xC000,200)
      return true
    end,
    function()
      timer=timer+1
      if timer<120 then return end
      stop()
      blend=Funcs.blendMotion(sim,2,16,16,2,16)
      return true
    end,
    function() if blend.done then pic.vanished=false return true end end},
    function() sim:drawSprites("battler") end,
    function() sim.window=nil sim:clearLayer2() sim.bg2.x,sim.bg2.y=0,0 end)
end

F[58]=function(sim) -- a copy of the target shrinks
  local pic=sim.pics[sim.defender]
  local sprites={sim.copySprites[0],sim.copySprites[1],sim.copySprites[2]}
  if not pic or #sprites<3 then return end
  local type=sim.types[sim.defender]
  local order=(type==3 or type==4) and {30,50,70} or {60,70,50}
  for i,sprite in ipairs(sprites) do sprite.bg,sprite.priority=1,order[i] end
  local y,height,m=pic.y,sim:height(sim.defender),U.scale(100,100,20,10)
  sim:task(function()
    if not U.scaleStep(m) then
      sprites[1].shown,sprites[2].shown=false,false
      return true
    end
    sized(sprites[1],m)
    sprites[1].y=U.scaledY(y,height,m.cy/FX)
    sim:drawSprites("battler")
  end)
end

F[70]=function(sim) -- a copy beside the attacker is squashed flat
  local one,two,three=sim.copySprites[0],sim.copySprites[1],sim.copySprites[2]
  if not one or not two or not three then return end
  local attacker=sim.attacker
  local _,y=sim:typePosition(sim.types[attacker])
  local at=sim.swap and sim.swap(attacker,0,sim.defender)
  one.x,one.y=two.x-32*sim:sign(attacker),at and at.y or y
  one.sx,one.sy,one.shown,one.priority=1,1,true,0
  one.bg=sim:enemy(attacker) and 2 or 1
  local function whiten(sprite,from,to)
    local palette=sprite.palette
    return sim:paletteBlend(function(amount) palette.amount,palette.color=amount,WHITE end,0,1,from,to,1100)
  end
  local first,second=whiten(one,0,15),whiten(three,0,15)
  local eva,evb,timer,steps=0,15,0,0
  sim:setBlend(false,eva,evb)
  sim:taskNow(function(_,task)
    task.stage=task.stage or 1
    if task.stage==1 then
      if timer>14 then
        steps=steps+1
        if steps==5 then one.shown,task.stage=false,2
        else one.sx,one.sy=1+steps*0.2,1-steps*0.2 end
      else
        eva,evb,timer=eva+1,evb-1,timer+1
        sim:setBlend(false,eva,evb)
      end
    elseif task.stage==2 then
      if not second.active then
        sim:finish(first.task)
        sim:finish(second.task)
        second,task.stage=whiten(three,15,0),3
      end
    elseif not second.active then
      sim:finish(second.task)
      return true
    end
    sim:drawSprites("battler")
  end)
end

F[71]=function(sim,a) -- leaves the screen, passes the target and comes back changed
  local target=sim:pictures(a[0])[1]
  if not target then return end
  local pic,attacker,defender=target.pic,sim.attacker,sim.defender
  local x0,y0=sim:typePosition(sim.types[attacker])
  local _,y1=sim:typePosition(sim.types[defender])
  local dy,ours,same=pic.y-y0,not sim:enemy(attacker),sim:enemy(attacker)==sim:enemy(defender)
  local xs=ours and {335,-80,x0} or {-80,335,x0}
  local ys={y0+dy,y1+dy,y0+dy}
  -- Near the eye, then far away behind all battlers.
  local depths=ours and {"near","far"} or {"far","near"}
  local leg,x,m=1,target.x,nil
  sim:stages({
    function()
      m=U.linear(x,xs[leg],ys[leg],ys[leg],15)
      pic.place=depths[leg]
      return "next"
    end,
    function()
      local go
      if not U.linearStep(m) then
        leg=leg+1
        if leg>3 then go=true
        else
          if not same then
            if leg==3 then sim:restorePic(attacker) else sim:changePic(3) end
          end
          go=1
        end
        x=pic.x
      end
      pic.x,pic.y=m.x,m.y
      return go
    end})
end

F[79]=function(sim) -- rubs the target out, two rows at a time
  local pic,type=sim.pics[sim.defender],sim.types[sim.defender]
  if not pic then return end
  if type==3 or type==4 then sim.bg2.priority=0 end
  local top=pic.y-pic.shadowH+40
  local bottom,left,alpha,count,width,right=top,pic.x-40,pic.alpha,0,0,false
  pic.alpha=8
  local window={x0=left,y0=top,x1=left+80,y1=bottom,hideOut={bg2=true}}
  sim.window=window
  local function open()
    top,bottom=top-1,bottom+1
    window.y0,window.y1=top,bottom
  end
  sim:stages({
    function()
      width=width+79
      if width>=80 then right,width=not right,0 return true end
      sim:cropPic(pic,right and 80-width or 0,80-(count+2)*2,width,2)
    end,
    function() open() return true end,
    function() open() count=count+1 return count<=38 and 1 or true end,
    function() pic.cropped=false return true end},
    nil,function() sim.window,pic.alpha=nil,alpha end)
end

-- ------- cell sprites

S[1]=function(sim,a,manager,sprite) -- blink in, grow and fade
  local steps,count=rows(sim,0x1A8B2,6,2),a[0]
  local sprites,timers,timer=group(sim,manager,sprite,count),{},0
  local x,y=sim:typePosition(sim:enemy(sim.defender) and 1 or 0)
  Funcs.setBlend(sim,-1,-1)
  local blend=fader(sim,15,0)
  for i,one in ipairs(sprites) do timers[i],one.x,one.y,one.mode=0,x,y+32-(i-1)*4,1 end
  local m
  sim:stages({
    function()
      timer=timer+1
      for i,one in ipairs(sprites) do
        if timer>=steps[i][1] then
          timers[i]=timers[i]+1
          if timers[i]>=steps[i][2] then timers[i],one.shown=0,not one.shown end
        else one.shown=false end
      end
      if timer<45 then return end
      for _,one in ipairs(sprites) do one.shown=true end
      timer=0
      return true
    end,
    function() m=U.scaleXY(100,60,100,100,100,10) return true end,
    function()
      if U.scaleStep(m) then for _,one in ipairs(sprites) do sized(one,m) end return end
      timer=timer+1
      return timer>=45 or nil
    end,
    function() return blend.out() or nil end},
    function() for _,one in ipairs(sprites) do Sprites.advance(one) end sim:drawSprites(manager) end,
    function() removeAll(sim,sprites) end,0x1000)
end

S[2]=function(sim,_,manager,sprite) -- round the attacker with two more behind
  local x,y=sim:coord(sim.attacker)
  local function rider(one)
    one.x,one.y,one.priority,one.bg,one.mode=x,y,100,1,1
    local orbit=U.sinFromStep(0x3FFF,0xBFFF,0x3FFF,0xBFFF,-sim:sign(sim.attacker)*0x20000,-8*FX,0x71C)
    return {sprite=one,state=0,orbit=orbit,speed=U.cos(0,0xFFFF,-FX,orbit.left),base=orbit.sx}
  end
  local function update(r)
    if not r.active then return true end
    if r.state>=2 then return false end
    if U.sinStep(r.orbit) then
      U.cosStep(r.speed)
      r.orbit.sx=r.base+r.speed.value
      r.sprite.x,r.sprite.y=x+r.orbit.x,y+r.orbit.y
    else
      if r.state==0 then
        local o=r.orbit
        r.orbit=U.sinFromStep(o.ax,0x7FFF,o.ax,0x7FFF,o.ampX,o.ampY,0x71C)
        r.speed=U.cos(0,0xFFFF,-FX,r.orbit.left)
      end
      r.state=r.state+1
    end
    return true
  end
  local main,trail=rider(sprite),{}
  main.active=true
  for i=1,2 do
    local one=sim:cloneSprite(manager,sprite)
    trail[i]=rider(one)
    one.shown=false
  end
  local timer,index,blend=8,1,0
  local function show() sim:setBlend(false,floor(blend/10),31-floor(blend/10)) end
  show()
  sim:stages({
    function() update(main) return true end,
    function()
      blend=blend+10
      show()
      if blend>=310 then sprite.mode=0 return true end
    end,
    function() sim:setBlend(false,31,31) return true end,
    function()
      if timer<=0 then
        trail[index].active,trail[index].sprite.shown=true,true
        index,timer=index+1,8
      end
      if index<=2 then timer=timer-1 end
      local active=update(main)
      for _,r in ipairs(trail) do
        local moving=update(r)
        if moving then active=true else r.sprite.shown=false end
      end
      return not active or nil
    end,
    function()
      Sprites.advance(sprite)
      if not Sprites.playing(sprite) then sprite.mode=1 return true end
    end,
    function() blend=blend-10 show() return blend<=0 or nil end},
    function() sim:drawSprites(manager) end,
    function() for _,r in ipairs(trail) do sim:removeSprite(r.sprite) end sim:removeSprite(sprite) end)
end

S[3]=function(sim,a,manager,sprite) -- two change places above a squashed attacker
  local pic=sim.pics[sim.attacker]
  local steps,signs=rows(sim,0x1A8E4,0xF,5),rows(sim,0x1A8C1,0xA,2)
  local sprites=group(sim,manager,sprite,a[0])
  local y,height=pic and pic.y or 0,sim:height(sim.attacker)
  local round,timer,eva,evb,m,arcs=0,0,0,16,nil,nil
  Funcs.setBlend(sim,-1,-1)
  sim:setBlend(false,eva,evb)
  for _,one in ipairs(sprites) do one.mode,one.bg=1,2 end
  local one,two=sprites[1],sprites[2]
  one.x,one.y,two.x,two.y=100,54,180,39
  local function lower() if one.y>104 then return true end one.y,two.y=one.y+2,two.y+2 end
  sim:stages({
    function() round=round+1 m=sizeStep(steps[round]) return true end,
    function()
      if U.scaleStep(m) then
        if pic then setScale(pic,m) align(pic,y,height,m) end
        return
      end
      return round>=3 and true or 1
    end,
    function() round=0 return true end,
    lower,
    function()
      local landed=lower()
      timer=timer+1
      eva,evb=16,0
      sim:setBlend(false,eva,evb)
      if timer==10 then one.y=one.y+16 end
      if timer==12 then two.y=two.y+16 end
      return landed
    end,
    function() return true end,
    function()
      round=round+1
      local sign=signs[round]
      local x0,y0,x1,y1=one.x,one.y,two.x,two.y
      arcs={U.arc(x0,x1,y0,y1,10,40*FX*U.s8(sign[1])),U.arc(x1,x0,y1,y0,10,40*FX*U.s8(sign[2]))}
      return true
    end,
    function()
      local done=0
      for i,arc in ipairs(arcs) do
        if U.arcStep(arc) then place(sprites[i],arc) else done=done+1 end
      end
      if done==2 then return round==5 and true or 7 end
    end,
    function()
      eva,evb=max(0,eva-2),min(16,evb+2)
      sim:setBlend(false,eva,evb)
      return eva==0 and evb==16 or nil
    end},
    function(at)
      for _,each in ipairs(sprites) do each.bg=(each.y<80 or each.x>128) and 1 or 2 end
      if at>=5 then advanceAll(sprites) sim:drawSprites(manager) end
    end,
    function() removeAll(sim,sprites) end)
end

S[17]=function(sim,a,manager,sprite) -- thrown at the target
  local from,to=sim.pics[sim.attacker],sim.pics[sim.defender]
  local by=sim:sign(sim.attacker)
  local x0,y0,x1,y1=0,0,0,0
  if from then x0,y0=from.x,from.y end
  if to then x1,y1=to.x,to.y end
  local m=U.arc(x0,x1+s16(a[0])*by,y0,y1+s16(a[1])*by,a[2],s16(a[3])*FX)
  local own,other=sim.types[sim.attacker],sim.types[sim.defender]
  if own==4 and other==2 or own==5 and other==3 then by=-by end
  local turn=U.value((by>0 and 0xE38 or 0x3FFF)*by,0x5C71*by,10)
  sprite.turn=turn.value%65536
  U.arcStep(m)
  place(sprite,m)
  Sprites.advance(sprite)
  sim:task(function()
    if not U.arcStep(m) then sim:removeSprite(sprite) return true end
    place(sprite,m)
    if U.valueStep(turn) then sprite.turn=turn.value%65536 end
    Sprites.advance(sprite)
    sim:drawSprites(manager)
  end)
end

S[19]=function(sim,a,manager,sprite) -- fades in and out mid screen
  local sprites,timer=group(sim,manager,sprite,a[0]),0
  local blend=fader(sim,0,15)
  local foe=sim:enemy(sim.defender)
  -- The picture leans towards the target, or the other way at a partner.
  Sprites.play(sprite,(foe==(sim:enemy(sim.attacker)==foe)) and 1 or 0)
  sprite.x,sprite.y=128,80
  for _,one in ipairs(sprites) do one.mode=1 end
  sim:stages({
    function() blend.into() timer=timer+1 return timer>=45 or nil end,
    function() return blend.out() or nil end},
    function() for _,one in ipairs(sprites) do Sprites.advance(one) end sim:drawSprites(manager) end,
    function() removeAll(sim,sprites) end)
end

S[20]=function(sim,a,manager,sprite) -- pairs slide together
  local places,targets=rows(sim,0x1A976,0x18,2,"s16"),rows(sim,0x1A98E,0x20,4,"s16")
  local times,sprites=sim:table(0x1A954,4,"u8"),group(sim,manager,sprite,a[0])
  local blend,pair,one,two,m,n=fader(sim,0,15),0,nil,nil,nil,nil
  local shapes,pairsOf={0,0,1,1,2,3},{{1,4},{2,3},{5,6},{5,6}}
  for i,each in ipairs(sprites) do
    Sprites.play(each,shapes[i] or 0)
    each.flipH,each.animate,each.mode=i==1 or i==4,true,1
    each.x,each.y=places[i][1],places[i][2]
    each.shown=i==1 or i==4
  end
  sim:stages({
    function() return blend.into() or nil end,
    function()
      pair=pair+1
      one,two=sprites[pairsOf[pair][1]],sprites[pairsOf[pair][2]]
      one.shown,two.shown=true,true
      local to=targets[pair]
      m=U.linear(one.x,to[1],one.y,to[2],times[pair-1])
      n=U.linear(two.x,to[3],two.y,to[4],times[pair-1])
      return true
    end,
    function()
      local first,second=U.linearStep(m),U.linearStep(n)
      if first then place(one,m) end
      if second then place(two,n) end
      if first or second then return end
      if pair>3 then return true end
      one.shown,two.shown=false,false
      return 2
    end,
    function() return blend.out() or nil end},
    function(at)
      if at<4 then for _,each in ipairs(sprites) do Sprites.advance(each) end end
      sim:drawSprites(manager)
    end,
    function() removeAll(sim,sprites) end)
end

S[21]=function(sim,_,manager,sprite) -- twelve pop up, then fly apart
  local areas,targets=rows(sim,0x1A9AE,0x30,4,"s16"),rows(sim,0x1A95E,0x18,2,"s16")
  local sprites,status=group(sim,manager,sprite,12),{}
  local function random(n) return sim.random:top(16)%n end
  Funcs.setBlend(sim,-1,-1)
  for i,one in ipairs(sprites) do
    local delay,target,size,timer,m=i-1+random(10)+10,targets[random(6)+1],1,0,nil
    local area=areas[(i-1)%6+1]
    one.x=area[2]+random(area[4])
    one.y=area[1]+random(area[3])
    one.shown,status[i]=false,0
    local function after(ticks) timer=timer+1 if timer>=ticks then timer=0 return true end end
    local function grow(by)
      return function()
        if after(4) then return true end
        size=size+by
        one.sx,one.sy=size,size
      end
    end
    sim:stages({
      function() delay=delay-1 return delay<=10 or nil end,
      function() if after(3) then one.shown=true return true end end,
      grow(0.1),grow(-0.1),
      function() delay=delay-1 if delay<=10 then status[i],timer=1,0 return true end end,
      function() return after(31) or status[i]==2 or nil end,
      function() m=U.linear(one.x,target[1],one.y,target[2],random(10)+10) return true end,
      function()
        if U.linearStep(m) then place(one,m) return end
        one.shown=false
        return "next"
      end},
      function() Sprites.advance(one) end,function() status[i]=3 end,1099)
  end
  local function all(value)
    return function()
      for i=1,12 do if status[i]~=value then return end end
      return true
    end
  end
  sim:stages({all(1),function() for i=1,12 do status[i]=2 end return true end,all(3),
    function() removeAll(sim,sprites) return true end},
    function() sim:drawSprites(manager) end,nil,1101)
end

S[22]=function(sim,_,manager,sprite) -- four round the target, two of them later
  local sprites,delay,timer=group(sim,manager,sprite,4),10,0
  local places={{-32,0},{-32,32},{32,0},{32,32}}
  for i,one in ipairs(sprites) do
    one.flipH=i<=2
    one.x,one.y=one.x+places[i][1],one.y+places[i][2]
  end
  sim:task(function()
    if delay<=0 then Sprites.advance(sprites[3]) Sprites.advance(sprites[4]) else delay=delay-1 end
    Sprites.advance(sprites[1])
    Sprites.advance(sprites[2])
    timer=timer+1
    if timer>=40 then removeAll(sim,sprites) return true end
    sim:drawSprites(manager)
  end)
end

S[23]=function(sim,_,manager,sprite) -- four round the attacker flash white
  local sprites,timers=group(sim,manager,sprite,4),{0}
  for i=2,4 do timers[i]=(i-1)*5+sim.random:top(16)%4 end
  local pic,ours=sim.pics[sim.attacker],not sim:enemy(sim.attacker)
  local x,y=pic and pic.x or 0,ours and 140 or 84
  local places={{-32,0},{40,4},{32,0},{-40,4}}
  for i,one in ipairs(sprites) do
    one.flipH=i==2 or i==3
    one.x,one.y=x+places[i][1],y+places[i][2]
    one.priority=(i%2==1)==ours and 10 or 18
  end
  local palette,blend=sprite.palette,nil
  sim:task(function()
    for i,one in ipairs(sprites) do
      timers[i]=timers[i]+1
      if timers[i]>=20 then Sprites.advance(one) end
    end
    local time=timers[1]
    if time>=50 and time<=100 and time%10==0 then
      local up=time%20==10
      sim:paletteBlend(function(amount) palette.amount,palette.color=amount,WHITE end,-2,2,up and 0 or 14,up and 14 or 0,1002)
    end
    if time>=110 then
      if not blend then
        for _,one in ipairs(sprites) do one.mode=1 end
        blend=fader(sim,15,0)
      end
      if blend.out() then removeAll(sim,sprites) return true end
    end
    sim:drawSprites(manager)
  end)
end

S[24]=function(sim,_,manager,sprite) -- eight on the way to the target
  local sprites,timers=group(sim,manager,sprite,8),{}
  local from,to=sim.pics[sim.attacker],sim.pics[sim.defender]
  local m=U.linear(from and from.x or 0,to and to.x or 0,from and from.y or 0,to and to.y or 0,20)
  local ours=not sim:enemy(sim.attacker)
  -- One on every other step; a foe leaves the first out.
  local frame,count,skip,active=0,0,not ours,true
  while active do
    active=U.linearStep(m)
    if frame%2==1 then
      if skip then skip=false
      elseif count<8 then count=count+1 place(sprites[count],m) end
    end
    frame=frame+1
  end
  for i,one in ipairs(sprites) do
    one.flipH=i%2==0
    timers[i]=(9-i)*4
    one.bg=(i<=4)==ours and 3 or 1
    one.priority=9-i
  end
  sim:task(function()
    local hidden=0
    for i,one in ipairs(sprites) do
      timers[i]=timers[i]+1
      if timers[i]>=32 then
        if one.shown then Sprites.advance(one) end
        if timers[i]>=160 then one.shown,hidden=false,hidden+1 end
      end
    end
    if hidden==8 then removeAll(sim,sprites) return true end
    sim:drawSprites(manager)
  end)
end
return Funcs
