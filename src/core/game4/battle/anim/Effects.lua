-- Moves that only a few move pictures use (src/battle/battle_anim_effects.c):
-- ripples of a battler's picture, props beside the battlers and pushes.
local System=require("src.core.game4.battle.anim.System")
local Sprites=require("src.core.game4.battle.anim.Sprites")
local Funcs=require("src.core.game4.battle.anim.Moves")
local U=require("src.core.game4.battle.anim.Util")
local F,S=System.functions,System.spriteFunctions
local floor,min,max=math.floor,math.min,math.max
local FX=4096
local WHITE=0x7FFF
local setScale,resetScale,align,sized=Funcs.setScale,Funcs.resetScale,Funcs.align,Funcs.sized
local function place(thing,m) thing.x,thing.y=m.x,m.y end
local function moveBy(thing,m,x,y) thing.x,thing.y=x+m.x,y+m.y end
-- Puts a sprite in front of the battlers.
local function front(sprite,mode) sprite.priority,sprite.bg,sprite.mode=100,1,mode or sprite.mode end
local function melt(sim,eva,evb,evaTo,evbTo,duration)
  sim:setBlend(false,eva,evb)
  return Funcs.blendMotion(sim,eva,evaTo,evb,evbTo,duration)
end
-- Counts down; true on the tick it runs out.
local function countdown(ticks) return function() ticks=ticks-1 return ticks<0 or nil end end

-- ------- a battler's picture on layer 2

-- The layer passes in front of a partner that stands behind the battler.
local function raise(sim,battler)
  local type=sim.types[battler]
  local over=type==3 or type==4
  if over then sim.bg2.priority=0 end
  return over
end
local function clearLayer(sim)
  sim:clearLayer2()
  sim.bg2.priority,sim.bg2.lines,sim.bg2.rows=1,nil,nil
end
local function hide(sim,battler,pic,hidden) if not sim.battlers[battler].away then pic.vanished=hidden end end

F[12]=function(sim) -- leans the attacker's picture out of shape
  local pic,bg=sim.pics[sim.attacker],sim.bg2
  if not pic then return end
  local x,y=pic.x-40,pic.y-pic.shadowH-40
  local top,bottom=max(0,y-8),min(191,y+88)
  pic.vanished=true
  local slide,blend=U.linear(0,80,0,40,24),nil
  slide.sx=slide.sx*sim:sign(sim.attacker)
  raise(sim,sim.attacker)
  local function lean()
    local moving,lines,rows=U.linearStep(slide),{},{}
    for i=0,191 do lines[i],rows[i]=-x,-y end
    for i=top,bottom do
      lines[(i-1)%192]=-x-U.div((top+40-i)*slide.x,100)
      rows[(i-1)%192]=-y-U.div((bottom-i)*slide.y,100)
    end
    bg.lines,bg.rows=lines,rows
    return moving
  end
  lean()
  local timer=0
  sim:stages({
    function()
      if lean() then return end
      sim:setBlend(true,31,0)
      blend=Funcs.blendMotion(sim,31,0,0,31,16)
      return true
    end,
    function()
      lean()
      if blend.done then bg.lines,bg.rows=nil,nil return true end
    end,
    function()
      bg.x,bg.y=-x,-y
      timer=timer+1
      if timer>8 then blend=Funcs.blendMotion(sim,0,31,31,0,16) return true end
    end,
    function() if blend.done then pic.vanished=false return true end end},
    nil,function() clearLayer(sim) end)
end

F[20]=function(sim) -- a ripple of the target melts in and out
  local battler=sim.defender
  local pic,sprite,bg=sim.pics[battler],sim.copySprites[0],sim.bg2
  if not pic or not sprite then return end
  local top=pic.y-pic.shadowH-40
  sim:setBlend(true,0,16)
  local blend=Funcs.blendMotion(sim,0,8,16,8,24)
  if raise(sim,battler) or not sim.double then sprite.shown=false
  else sprite.shown,sprite.bg=true,2 end
  bg.x,bg.y=40-pic.x,-top
  local stop=Funcs.wave(sim,bg,910,0x5000,100,max(0,top),min(191,top+80))
  sim:blendBanks(0x100,8,0)
  local hold,first=countdown(32),true
  sim:stages({
    function()
      if first then
        if sprite.shown then hide(sim,battler,pic,true) end
        first=false
      end
      return blend.done
    end,
    function()
      if not hold() then return end
      blend=Funcs.blendMotion(sim,8,0,8,16,24)
      return true
    end,
    function() if blend.done then stop() return true end end,
    function() return true end},
    nil,function() hide(sim,battler,pic,false) clearLayer(sim) end)
end

F[37]=function(sim) -- the target's picture bends like rubber
  local battler,bg=sim.defender,sim.bg2
  local pic=sim.pics[battler]
  if not pic then return end
  hide(sim,battler,pic,true)
  local x,center=pic.x-40,pic.y-pic.shadowH
  local top,way,phase,timer=center-40,1,1,0
  raise(sim,battler)
  local phases={{5,16},{-5,-16},{10,20}}
  local first,last=max(0,top-8),min(192,top+88)
  local function bend()
    local slope,size,lines=phases[phase][1],phases[phase][2]*FX,{}
    way=-way
    for i=0,191 do lines[i]=-x end
    for line=first,last-1 do
      local amplitude=size+(floor(line/2)%2==1 and way or -way)*FX
      local offset=floor(U.mul(U.sinIdx((0x7FFF+(line-first)*409)%65536),amplitude)/FX)
      lines[(line-1)%192]=-x+offset+U.div((line-center)*slope,10)
    end
    bg.lines=lines
  end
  bg.x,bg.y=-x,-top
  sim:stages({
    function() bend() timer=16 return true end,
    function()
      timer=timer-1
      bend()
      if timer>=0 then return end
      phase=phase+1
      return phase<=3 and 1 or true
    end},
    nil,function() hide(sim,battler,pic,false) clearLayer(sim) end)
end

F[41]=function(sim) -- darkness closes in, then the scenery flashes white
  local m,wait=U.linear(127,0,0,0,8),countdown(7)
  local function faded() return not sim.fade or nil end
  sim:stages({
    function() sim.window={x0=0,y0=0,x1=255,y1=191,hideOut={bg3=true}} return true end,
    function() if wait() then sim:fadeBanks(0xFF,0,0,16,WHITE) return true end end,
    function()
      if not U.linearStep(m) then return true end
      sim.window.x0,sim.window.x1=127-m.x,m.x+128
    end,
    function()
      if sim.fade then return end
      sim.window=nil
      sim:fadeBanks(0xFF,0,16,0,WHITE)
      return true
    end,
    faded})
end

-- A pattern runs over a copy of a battler, within its shape.
local function pattern(speed)
  return function(sim,a)
    local sprites,bg={sim.copySprites[0],sim.copySprites[1],sim.copySprites[2]},sim.bg2
    if #sprites<2 then return end
    local type=sim.types[a[1]==0 and sim.attacker or sim.defender]
    sprites[1].bg,sprites[2].bg,sprites[2].mode=2,2,2
    if sprites[3] then
      if not sim.double then sprites[3].shown=false
      else sprites[3].bg=(type==3 or type==4) and 3 or 1 end
    end
    sim.window={obj=true,hideIn={battlers=true,bg3=true},hideOut={bg2=true}}
    local eva,evb,y,timer=12,4,0,0
    sim:stages({
      function()
        local files=sim:table(0x1A9EC,0x4C)
        local at=a[0]*4
        bg.image={char=files[at],palette=files[at+1],screen=files[at+2],bank="copy"}
        bg.priority,bg.shown=1,true
        sim.palettes.copy.amount,sim.palettes.copy.gray=0,false
        return true
      end,
      function() sim:setBlend("all",eva,evb) return true end,
      function() if timer>20 then return true end timer=timer+1 end,
      function()
        eva,evb=max(0,eva-1),min(16,evb+1)
        sim:setBlend("all",eva,evb)
        if eva>0 or evb<16 then return end
        sim:clearLayer2()
        for _,sprite in ipairs(sprites) do sprite.shown=false end
        return true
      end},
      function()
        y=y+speed
        bg.x,bg.y=0,y
        sim:drawSprites("battler")
      end,
      function() sim.window,bg.x,bg.y=nil,0,0 end)
  end
end
F[80],F[81],F[82],F[83]=pattern(3),pattern(-3),pattern(3),pattern(-6)

-- ------- battlers

F[17]=function(sim) -- a large copy melts in and shrinks to the battler
  local sprite=sim.copySprites[0]
  if not sprite then return end
  local m,blend,timer=U.scale(14,10,10,8),U.valueFx(0,16,8),0
  front(sprite,1)
  sim:setBlend(false,0,31)
  sprite.sx,sprite.sy=1.4,1.4
  sim:stages({
    function()
      local running=U.valueFxStep(blend)
      sim:setBlend(false,blend.value,31-blend.value)
      return not running or nil
    end,
    function() timer=timer+1 return timer>32 or nil end,
    function()
      local running=U.scaleStep(m)
      sized(sprite,m)
      if not running then sprite.shown=false return true end
    end},
    function() sim:drawSprites("battler") end)
end

F[18]=function(sim) -- the target shakes and goes black
  local battler=sim.defender
  local pic,sprite=sim.pics[battler],sim.copySprites[1]
  if not pic then return end
  local x,y,shake=pic.x,pic.y,U.shake(4,0,1,4)
  shake.x=shake.x+sim:sign(battler)
  sim:fadePic(pic,0,16,0,0)
  local from,to=sim.types[sim.attacker],sim.types[battler]
  -- The copy keeps a partner in front of the attacker.
  local copy=sprite and (from==2 and to==4 or from==5 and to==3)
  local function dim(a,b)
    local palette=sprite.palette
    sim:paletteBlend(function(amount) palette.amount,palette.color=amount,0 end,0,2,a,b,1100)
  end
  if copy then dim(0,16) hide(sim,battler,pic,true) end
  local function step()
    U.shakeStep(shake)
    moveBy(pic,shake,x,y)
    if copy then sprite.x,sprite.y=pic.x,pic.y-pic.shadowH end
  end
  sim:stages({
    function()
      step()
      if pic.fading then return end
      sim:fadePic(pic,16,0,0,0)
      if copy then dim(16,0) end
      return true
    end,
    function()
      step()
      if pic.fading then return end
      pic.x,pic.y=x,y
      if copy then
        hide(sim,battler,pic,false)
        sprite.x,sprite.y=x,y-pic.shadowH
      end
      return true
    end})
end

F[23]=function(sim) -- a copy circles while it fades, then the battler is back
  local pic,sprite=sim.pics[sim.attacker],sim.copySprites[0]
  if not pic or not sprite then return end
  local x,y,m=pic.x,pic.y+8-pic.shadowH,U.circle(2,16)
  m.ampX=m.ampX*sim:sign(sim.attacker)
  sprite.mode,pic.vanished=1,true
  local wait,blend=countdown(16),melt(sim,16,0,0,16,32)
  sim:drawSprites("battler")
  sim:stages({
    function() if U.sinStep(m) then moveBy(sprite,m,x,y) return end return true end,
    function() if wait() then blend=Funcs.blendMotion(sim,0,16,16,0,32) return true end end,
    function() if blend.done then sprite.shown,pic.vanished=true,false return true end end},
    function() sim:drawSprites("battler") end)
end

F[25]=function(sim,a) -- waddles four steps on the spot
  local pic=sim.pics[a[0]==0 and sim.attacker or sim.defender]
  if not pic then return end
  local x,y,left,steps=pic.x,pic.y,sim:enemy(sim.attacker),0
  pic.py=50
  local tilt,hop,state
  local function start()
    tilt,state=U.valueFx(0,0xAAA,3),0
    if left then tilt.by=-tilt.by end
    pic.px=left and 16 or -16
  end
  local function lean() pic.rz=tilt.value%65536 end
  local function step()
    if state==0 then
      U.valueFxStep(tilt)
      lean()
      hop,state=U.linear(x,x,y,y+2,2),1
    elseif state==1 then
      if U.valueFxStep(tilt) then lean() end
      if U.linearStep(hop) then place(pic,hop)
      else tilt,hop,state=U.valueFx(tilt.value,0,3),U.linear(x,x,y+2,y,2),2 end
    elseif state==2 then
      if U.linearStep(hop) then place(pic,hop) end
      if U.valueFxStep(tilt) then lean() else pic.x,pic.y,pic.rz,state=x,y,0,3 end
    else return true end
  end
  start()
  sim:stages({function()
    if not step() then return end
    steps=steps+1
    if steps>=4 then return true end
    left=not left
    start()
    step()
  end})
end

F[29]=function(sim) -- sinks and rises twice
  local pic,leg,m=sim.pics[sim.attacker],0,nil
  if not pic then return end
  local x,y=pic.x,pic.y
  sim:stages({
    function() m=leg%2==0 and U.linear(0,0,0,32,6) or U.linear(0,0,32,0,6) return true end,
    function()
      if U.linearStep(m) then moveBy(pic,m,x,y) return end
      leg=leg+1
      return leg<4 and 1 or true
    end})
end

F[30]=function(sim) -- winds up in a circle and knocks the target back
  local pic,target=sim.pics[sim.attacker],sim.pics[sim.defender]
  if not pic or not target then return end
  local by,x,y,tx=sim:sign(sim.attacker),pic.x,pic.y,target.x
  local m
  local function push(thing,next)
    return function()
      if U.linearStep(m) then thing.x=m.x return end
      next()
      return true
    end
  end
  sim:stages({
    function() m=U.circle(1,64) m.ampX=m.ampX*by return true end,
    function()
      if U.sinStep(m) then moveBy(pic,m,x,y+8) return end
      pic.x,pic.y=x,y
      m=U.linear(x,x+32,0,0,2)
      m.sx=m.sx*by
      U.linearStep(m)
      pic.x=m.x
      return true
    end,
    push(pic,function() pic.last=m.x m=U.linear(tx,tx+by*32,0,0,2) end),
    push(target,function() target.last=m.x m=U.linear(pic.last,x,0,0,8) end),
    push(pic,function() pic.x=x m=U.linear(target.last,tx,0,0,8) end),
    push(target,function() target.x=tx end)})
end

F[31]=function(sim) -- stretches up for a moment
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  local y,height,m=pic.y,sim:height(sim.attacker),U.scale(10,10,15,8)
  local hold,rest=countdown(4),countdown(16)
  local function step()
    if not U.scaleStep(m) then return true end
    setScale(pic,m)
    align(pic,y,height,m)
  end
  sim:stages({step,function() if hold() then m=U.scale(15,10,10,8) return true end end,step,
    function() resetScale(pic) return true end,rest})
end

F[32]=function(sim) -- a dark copy leaps up and another lands on the target
  local from,to=sim.pics[sim.attacker],sim.pics[sim.defender]
  local copies=sim.copySprites
  if not from or not to or not copies[0] or not copies[1] then return end
  local y,height=from.y-from.shadowH,sim:height(sim.attacker)
  local up,down=copies[0],copies[1]
  front(up,1)
  front(down,1)
  up.x,up.y,up.shown=from.x,y,false
  down.x,down.y,down.shown,down.ox,down.oy=to.x,to.y-to.shadowH,false,0,40
  -- The other two stand for partners in front.
  local flags=sim:table(0x1A9E0,0xC,"u16")
  local function partner(index,battler)
    if copies[index] then copies[index].shown=battler~=nil and flags[sim.types[battler]]~=0 end
  end
  partner(2) partner(3)
  local blend,m,n,drop,timer
  local function darken(sprite) sprite.palette.amount,sprite.palette.color=8,0 end
  local function rise(width)
    up.sx,up.sy=(width or m.x)/256,m.y/256
    up.y=U.scaledY(y,height,m.cy/FX)
  end
  local wait=countdown(2)
  sim:stages({
    function() blend=melt(sim,0,16,8,8,8) return true end,
    function()
      if not blend.done then return end
      m,n,timer=U.scaleXY(10,10,10,20,10,8),U.scale(10,10,1,4),6
      partner(2,sim.attacker)
      up.shown=true
      sized(up,m)
      darken(up)
      return true
    end,
    function()
      U.scaleStep(m)
      rise()
      timer=timer-1
      if timer<0 then m=U.scaleXY(10,1,20,20,10,4) return true end
    end,
    function()
      U.scaleStep(m)
      if U.scaleStep(n) then rise(n.x) return end
      partner(2)
      up.shown=false
      return true
    end,
    function()
      if not wait() then return end
      drop,m,timer=U.linear(down.x,down.x,down.y-64,down.y,8),U.scaleXY(2,10,20,10,10,8),6
      sized(down,m)
      U.linearStep(drop)
      place(down,drop)
      partner(3,sim.defender)
      down.shown=true
      darken(down)
      return true
    end,
    function()
      timer=timer-1
      if U.linearStep(drop) then place(down,drop) end
      return timer<0 or nil
    end,
    function()
      if U.linearStep(drop) then place(down,drop) end
      local running=U.scaleStep(m)
      sized(down,m)
      if running then return end
      blend=Funcs.blendMotion(sim,8,0,8,16,8)
      return true
    end,
    function() return blend.done end},
    function() sim:drawSprites("battler") end,function() sim:drawSprites("battler") end)
end

F[43]=function(sim) -- squeezes the shaking target tall and thin
  local pic=sim.pics[sim.defender]
  if not pic then return end
  local x,y,height,shake,m=pic.x,pic.y,sim:height(sim.defender),U.shake(2,0,1,2),nil
  local function step()
    if U.shakeStep(shake) then moveBy(pic,shake,x,y) end
    local running=U.scaleStep(m)
    if running then setScale(pic,m) end
    align(pic,y,height,m)
    return running
  end
  local function run() return not step() or nil end
  sim:stages({
    function() m=U.scaleXY(10,7,10,30,10,4) step() return true end,run,
    function() m=U.scaleXY(7,10,30,10,10,3) step() return true end,run},
    nil,function() pic.x,pic.y=x,y resetScale(pic) end)
end

-- Shakes, goes some way and comes back; the two halves of one blow.
F[47]=function(sim)
  local pic=sim.pics[sim.attacker]
  if not pic then return end
  local x,y,by,shake,m=pic.x,pic.y,sim:sign(sim.attacker),nil,nil
  local wait=countdown(8)
  sim:stages({
    function() shake=U.shake(4,0,1,4) return true end,
    function()
      if U.shakeStep(shake) then moveBy(pic,shake,x,y) return end
      m=U.linear(x,x+by*40,y,y-by*7,4)
      return true
    end,
    function() if U.linearStep(m) then place(pic,m) return end return true end,
    function() if wait() then m=U.linear(x+by*40,x,y-by*7,y,4) return true end end,
    function() if U.linearStep(m) then place(pic,m) return end return true end},
    nil,function() pic.x,pic.y=x,y end)
end
F[48]=function(sim)
  local pic=sim.pics[sim.defender]
  if not pic then return end
  local x,y,by,shake,m=pic.x,pic.y,sim:sign(sim.defender),nil,nil
  sim:stages({
    function() m=U.linear(x,x-by*40,y,y+by*16,4) return true end,
    function()
      if U.linearStep(m) then place(pic,m) return end
      shake=U.shake(4,0,1,4)
      return true
    end,
    function()
      if U.shakeStep(shake) then moveBy(pic,shake,pic.x,pic.y) return end
      m=U.linear(x-by*40,x,y+by*16,y,4)
      return true
    end,
    function() if U.linearStep(m) then place(pic,m) return end return true end},
    nil,function() pic.x,pic.y=x,y end)
end

-- ------- cell sprites

S[4]=function(sim,_,manager,sprite) -- grows beside the attacker and waves
  local by=sim:sign(sim.attacker)
  local x,y=sim:coord(sim.attacker)
  front(sprite)
  sprite.x,sprite.y,sprite.ox,sprite.oy=x+by*40,y,by*-12,12
  Sprites.play(sprite,by<0 and 1 or 0)
  local m,rocks=U.scale(1,10,10,8),5
  local turn=by>0 and U.value(0xFF48,0xE38D,4) or U.value(0,0x1C71,4)
  local before=by>0 and 0xFF48 or 0
  sim:stages({
    function()
      if U.scaleStep(m) then sized(sprite,m) return end
      m=U.scale(10,10,1,8)
      return true
    end,
    function()
      local running=U.valueStep(turn)
      sprite.turn=turn.value%65536
      if running then return end
      if rocks<=0 then return true end
      rocks=rocks-1
      local now=turn.value
      turn,before=U.value(now,before,4),now
    end,
    function() if U.scaleStep(m) then sized(sprite,m) return end return true end},
    function() sim:drawSprites(manager) end,function() sim:removeSprite(sprite) end)
end

S[5]=function(sim,_,manager,sprite) -- four stacked round the target
  local pic=sim.pics[sim.defender]
  if not pic then sim:removeSprite(sprite) return end
  local x,y,shake=pic.x,pic.y,U.shake(4,0,1,1)
  local rings,timer,index={},0,0
  for i,one in ipairs(Funcs.group(sim,manager,sprite,4)) do
    front(one)
    one.x,one.y,one.shown,one.sx=x,y+16-(i-1)*10,false,i%2==0 and -1 or 1
    rings[i]={sprite=one,m=U.scale(10,10,8,8),left=3,from=8,to=10,by=one.sx}
  end
  local function pulse(ring)
    if U.scaleStep(ring.m) then ring.sprite.sx,ring.sprite.sy=ring.by*ring.m.x/256,1 return true end
    if ring.left<=0 then return false end
    ring.left=ring.left-1
    ring.m=U.scale(ring.from,10,ring.to,8)
    ring.from,ring.to=ring.to,ring.from
    return true
  end
  sim:stages({
    function()
      local go
      if timer>=4 then
        timer,index=0,index+1
        rings[index].sprite.shown,rings[index].sprite.animate=true,true
        go=index>=4 or nil
      end
      timer=timer+1
      return go
    end,
    function() if U.shakeStep(shake) then moveBy(pic,shake,x,y) return end return true end,
    function()
      local running
      for _,ring in ipairs(rings) do running=pulse(ring) end
      return not running or nil
    end},
    function() sim:drawSprites(manager) end,
    function()
      pic.x,pic.y=x,y
      for _,ring in ipairs(rings) do sim:removeSprite(ring.sprite) end
    end)
end

S[6]=function(sim,_,manager,sprite) -- thrown and caught again
  local pic,target=sim.pics[sim.attacker],sim.pics[sim.defender]
  if not pic or not target then sim:removeSprite(sprite) return end
  local by,x,y=sim:sign(sim.attacker),pic.x,pic.y
  local lean,flight=U.linear(0,by*-16,0,0,4),U.arc(x,target.x,y,target.y,10,0x20000)
  local visible=false
  front(sprite)
  sprite.animate=true
  local function leaning(next)
    return function() if U.linearStep(lean) then moveBy(pic,lean,x,y) return end next() return true end
  end
  local function home() pic.x,pic.y=x,y end
  sim:stages({
    leaning(function() lean=U.linear(lean.x,0,0,0,2) end),
    leaning(function() home() lean,visible=U.linear(0,-by*32,0,0,4),1 end),
    function()
      visible=2
      if U.arcStep(flight) then place(sprite,flight) return end
      flight=U.arc(target.x,x,target.y,y,10,-0x20000)
      return true
    end,
    function() if U.arcStep(flight) then place(sprite,flight) return end sprite.shown=false return true end,
    leaning(function() lean=U.linear(lean.x,0,0,0,4) end),
    leaning(home)},
    function() if visible==2 then sim:drawSprites(manager) end end,
    function() sim:removeSprite(sprite) end)
end

S[7]=function(sim,_,manager,sprite) -- rises beside the attacker, who stretches
  local pic=sim.pics[sim.attacker]
  if not pic then sim:removeSprite(sprite) return end
  local by=sim:sign(sim.attacker)
  local x,y,m,state=pic.x+by*32,pic.y,U.scale(10,10,15,12),1
  local rise,grow,blend=U.linear(0,0,0,by<0 and 8 or -24,32),U.scale(5,10,12,32),nil
  front(sprite,1)
  sprite.animate=true
  sim:setBlend(false,31,26)
  sim:stages({
    function()
      if state<3 then
        if U.scaleStep(m) then pic.h=m.y
        elseif state==1 then m,state=U.scale(15,10,10,12),2
        else pic.h,state=256,3 end
      end
      if not blend then
        if U.scaleStep(grow) then sized(sprite,grow) end
        if U.linearStep(rise) then moveBy(sprite,rise,x,y)
        else blend=Funcs.blendMotion(sim,16,0,14,16,8) end
      elseif not sprite.shown then return true
      elseif blend.done then sprite.shown=false end
    end},
    function() sim:drawSprites(manager) end,function() sim:removeSprite(sprite) end)
end

-- Lines one after the other from where the sprite stands.
local function zigzag(sprite,legs,duration,pause,after)
  local x,y,leg,timer,m=sprite.x,sprite.y,1,0,nil
  return function()
    timer=timer+1
    if timer<=pause then return end
    m,timer=U.linear(0,legs[leg][1],0,legs[leg][2],duration),0
    return true
  end,function()
    if U.linearStep(m) then moveBy(sprite,m,x,y) return end
    leg=leg+1
    if not legs[leg] then after() return true end
    x,y=x+m.x,y+m.y
    return 1
  end
end
S[8]=function(sim,_,manager,sprite) -- cuts across the target
  local pic,blend=sim.pics[sim.defender],nil
  if not pic then sim:removeSprite(sprite) return end
  front(sprite)
  local start,run=zigzag(sprite,{{40,40},{0,-80},{-80,80},{0,-80},{80,80},{-40,-40}},8,4,function()
    sprite.mode,blend=1,Funcs.blendMotion(sim,16,0,0,16,16)
    sim:setBlend(false,16,0)
    sim:fadePic(pic,0,10,0,WHITE)
  end)
  sim:stages({start,run,
    function()
      if blend.done then sprite.shown=false end
      if pic.fading then return end
      sim:fadePic(pic,10,0,0,WHITE)
      return true
    end,
    function() return not pic.fading or nil end},
    function() sim:drawSprites(manager) end,function() sim:removeSprite(sprite) end)
end
S[9]=function(sim,_,manager,sprite) -- cuts, waits and flashes
  front(sprite,1)
  sprite.x,sprite.y=sprite.x-40,sprite.y-40
  sim:setBlend(false,31,26)
  local timer,blinks,shown=0,4,false
  local start,run=zigzag(sprite,{{80,80},{0,-80},{-80,80},{40,-40}},4,1,function()
    timer,sprite.animate=8,true
    Sprites.play(sprite,1)
  end)
  local wait=-16
  local function flash(from,to,pic0)
    sim:fadeBanks(0xFF,-8,from,to,WHITE)
    for battler=0,3 do if sim.pics[battler] then sim:fadePic(sim.pics[battler],pic0,to,0,WHITE) end end
  end
  sim:stages({
    function() if wait<0 then wait=wait+1 return end return start() end,run,
    function() timer=timer-1 if timer<0 then flash(0,16,14) return true end end,
    function() if not sim.fade then flash(16,0,2) return true end end,
    function() if not sim.fade then timer=4 return true end end,
    function()
      timer=timer-1
      if timer>=0 then return end
      timer,blinks=4,blinks-1
      if blinks<0 then return true end
      sprite.shown,shown=shown,not shown
    end},
    function() sim:drawSprites(manager) end,function() sim:removeSprite(sprite) end)
end

-- All but the sprites flash white.
local function brighten(sim,from,to,steps)
  local count=0
  local done={}
  sim.bright,sim.brightAll=from,true
  sim:free(function()
    count=count+1
    sim.bright=from+U.div((to-from)*count,steps)
    if count>=steps then done.done=true return true end
  end,0)
  return done
end
S[11]=function(sim,_,manager,sprite) -- beats faster and faster, then bursts
  front(sprite,1)
  Sprites.go(sprite,4)
  local left,duration,small,large=3,400,1500,1000
  local m,blend,count,state,timer,light=nil,nil,0,0,30,nil
  local function size(from,to) return U.scale(floor(from/100),10,floor(to/100),floor(duration/100)) end
  local function pulse()
    if state==0 or state==1 then
      if U.scaleStep(m) then sized(sprite,m) return end
      if state==0 then m,state=size(large,small),1
      else
        count=count+1
        if count<2 then m,state=size(small,large),0 else state=2 end
      end
    else return blend.done end
  end
  sim:stages({
    function()
      m,count,state=size(small,large),0,0
      blend=melt(sim,16,0,10,6,floor(duration/100)*2)
      pulse()
      return true
    end,
    function()
      if not pulse() then return end
      left=left-1
      if left>=0 then
        duration=duration-floor(duration/3)
        small,large=small-floor(small/3),large-floor(large/3)
        return 1
      end
      Sprites.play(sprite,0)
      sprite.animate,sprite.sx,sprite.sy=true,1,1
      blend=Funcs.blendMotion(sim,0,16,16,0,4)
      return true
    end,
    function()
      if timer==0 then light,timer=brighten(sim,0,16,8),-1
      elseif timer>0 then timer=timer-1 end
      if timer==-1 and light.done then light,timer=brighten(sim,16,0,8),-2 end
      return not Sprites.playing(sprite) or nil
    end,
    function()
      if light and not light.done then return end
      blend=melt(sim,16,0,0,16,8)
      return true
    end,
    function() if blend.done then sprite.shown=false return true end end},
    function() sim:drawSprites(manager) end,
    function() sim.bright,sim.brightAll=0,nil sim:removeSprite(sprite) end)
end

S[12]=function(sim,_,manager,sprite) -- six open in a fan round the attacker
  local pic=sim.pics[sim.attacker]
  if not pic then sim:removeSprite(sprite) return end
  local x,y,height=pic.x,pic.y,sim:height(sim.attacker)
  local sprites,timers,index,m,beat,opened=Funcs.group(sim,manager,sprite,6),{},1,nil,1,false
  for i,one in ipairs(sprites) do
    local angle,first=floor((i-1)/2)*0x1555,i%2==1
    local dx=floor(U.mul(U.cosIdx(angle),48*FX)/FX)
    one.x,one.y=first and x+dx or x-dx,y-floor(U.mul(U.sinIdx(angle),48*FX)/FX)
    one.shown,one.flipH,timers[i]=false,first,i<=2 and 8 or 0
  end
  local beats={{10,9,10,8},{9,11,8,15},{11,10,15,10}}
  local function start(one)
    front(one)
    one.shown,one.animate,one.speed=true,true,2
    Sprites.play(one,0)
    Sprites.advance(one,55)
  end
  local function begin(i)
    beat=i
    local b=beats[i]
    m=b and U.scaleXY(b[1],b[2],b[3],b[4],10,2)
  end
  local function pulse()
    if beat>3 then return true end
    if U.scaleStep(m) then setScale(pic,m) align(pic,y,height,m) return false end
    begin(beat+1)
    if beat>3 then resetScale(pic) return true end
    return false
  end
  sim:stages({
    function() begin(1) start(sprites[index]) opened=false return true end,
    function()
      local beaten=pulse()
      opened=opened or not Sprites.playing(sprites[index])
      if beaten and opened then Sprites.play(sprites[index],1) return true end
    end,
    function()
      timers[index]=timers[index]-1
      if timers[index]>=0 then return end
      index=index+1
      return index<=6 and 1 or true
    end,
    function() for _,one in ipairs(sprites) do start(one) end return true end,
    function() return not Sprites.playing(sprites[6]) or nil end},
    function() sim:drawSprites(manager) end,function() Funcs.removeAll(sim,sprites) end)
end

S[13]=function(sim,_,manager,sprite) -- the attacker goes into it and it leaves
  local pic=sim.pics[sim.attacker]
  if not pic then sim:removeSprite(sprite) return end
  pic.vanished=false
  local x,y=sim:coord(sim.attacker)
  front(sprite)
  sprite.x,sprite.y=x,y
  local m,move
  sim:stages({
    function() sprite.animate=true return true end,
    function()
      if Sprites.playing(sprite) then return end
      sprite.animate,m,move=false,U.scale(10,10,0,8),U.linear(pic.x,x,pic.y,y,8)
      return true
    end,
    function()
      if U.linearStep(move) then place(pic,move) end
      if U.scaleStep(m) then setScale(pic,m) return end
      pic.vanished=true
      resetScale(pic)
      Sprites.play(sprite,1)
      sprite.speed,sprite.animate=1,true
      return true
    end,
    function()
      if Sprites.playing(sprite) then return end
      sprite.animate,m=false,U.linear(0,0,y,0,8)
      return true
    end,
    function() if U.linearStep(m) then sprite.x,sprite.y=x,m.y return end return true end},
    function() sim:drawSprites(manager) end,function() sim:removeSprite(sprite) end)
end

S[15]=function(sim,_,manager,sprite) -- six bob round the attacker
  local pic=sim.pics[sim.attacker]
  if not pic then sim:removeSprite(sprite) return end
  local x,y,by=pic.x,pic.y,sim:sign(sim.attacker)
  local sprites,paths=Funcs.group(sim,manager,sprite,6),{}
  for i,one in ipairs(sprites) do
    one.priority,one.mode,one.animate=100,1,true
    paths[i]=U.sin(0,0x7FFF,0,0,50*FX,0,48)
    paths[i].ax,paths[i].sx=(i-1)*0x2AAA,paths[i].sx*by
  end
  local function orbit()
    for i,one in ipairs(sprites) do
      local path=paths[i]
      U.sinStep(path)
      one.x=x+path.x
      one.y=y+floor(U.mul(U.sinIdx(path.ax*5%65536),10*FX*by)/FX)
      one.bg=path.ax>=0x3FFF and path.ax<=0xBF49 and 1 or 2
    end
  end
  local blend,wait=nil,countdown(28)
  sim:stages({
    function() blend=melt(sim,1,15,16,0,10) orbit() return true end,
    function() orbit() return blend.done end,
    function() orbit() if wait() then blend=Funcs.blendMotion(sim,16,1,0,15,10) return true end end,
    function() orbit() return blend.done end},
    function() sim:drawSprites(manager) end,function() Funcs.removeAll(sim,sprites) end)
end

S[18]=function(sim,_,manager,sprite) -- melts in, plays and melts out
  local blend
  sprite.animate,sprite.mode=true,1
  sim:stages({
    function() blend=melt(sim,0,16,16,0,8) return true end,
    function() return blend.done end,
    function()
      if Sprites.playing(sprite) then return end
      blend=Funcs.blendMotion(sim,16,0,0,16,8)
      return true
    end,
    function() return blend.done end},
    function() sim:drawSprites(manager) end,function() sim:removeSprite(sprite) end)
end
return Funcs
