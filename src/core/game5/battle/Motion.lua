-- Tick-based choreography for the singles battles in Black.
local Camera = require("src.core.game5.battle.Camera")
local Capture = require("src.core.game5.battle.Capture")
local Timing = require("src.core.game5.battle.Timing")
local Turntable = require("src.core.game5.battle.Turntable")
local Motion = {challenge=80/60,go=52/60,shift=24/60,turn=1}
local floor, min, max = math.floor, math.min, math.max
function Motion.ramp(value)
  return min(1,max(0,value))
end

function Motion.isMulti(b)
  return b and ((b.format and b.format~=0)
    or (b.allies and #b.allies>1) or (b.enemies and #b.enemies>1)) or false
end

function Motion.slotOf(b,mon)
  if not b or not mon then return nil end
  local fmt=b.format or 0
  if b.allies then
    local count=fmt==2 and 3 or #b.allies
    for i,candidate in ipairs(b.allies) do
      if candidate==mon then
        local lane=(b.shown and b.shown[mon] or b.lanes and b.lanes[mon]) or i
        return true,lane,count,i
      end
    end
  end
  if b.enemies then
    local count=fmt==2 and 3 or #b.enemies
    for i,candidate in ipairs(b.enemies) do
      if candidate==mon then
        local lane=(b.shown and b.shown[mon] or b.lanes and b.lanes[mon]) or i
        return false,lane,count,i
      end
    end
  end
  if mon==b.hero then return true,1,1,1 end
  if mon==b.foe then return false,1,1,1 end
end

function Motion.slotCamera(b,mon,camera)
  local back,lane,count=Motion.slotOf(b,mon)
  if back==nil then return nil end
  if not Motion.isMulti(b) then
    return {
      x=back and camera.heroX or camera.foeX,
      y=back and camera.heroY or camera.foeY,
      w=back and camera.heroW or camera.foeW,
      back=back,lane=1,count=1,
    }
  end
  local s=Camera.slot(camera,back,lane,count,b.format or 0)
  s.back,s.lane,s.count=back,lane,count
  return s
end

function Motion.speaking(e)
  return e and (e.kind=="trainer" or e.kind=="victory" or e.kind=="prize")
end

-- a/0/6/7 members 3 and 8. Wait for the trainer's NMAR track, then
-- the flight and the trainer's alpha tween, before opening the Ball.
function Motion.throw(e)
  return (e.firstThrow and 90 or e.targets and (#e.targets>2 and 38 or 20) or 6)/60
end

function Motion.members(e) return e.targets or {e.target} end

-- Pokémon sent out together: the second Ball opens one tick later for a
-- foe and four for the player.
function Motion.lag(e,mon)
  if e.targets and not e.wild then
    for i,one in ipairs(e.targets) do if one==mon then return (#e.targets>2 and (e.wide and e.firstThrow and 2*i-2 or math.min(2,2*i-2)) or (i-1)*(e.firstThrow and 4 or 1))/60 end end
  end
  return 0
end

function Motion.panel(e)
  local more=e.targets and #e.targets>2 and (e.wide and (e.firstThrow and 3 or 31) or e.firstThrow and 13 or 14) or 0
  if e.firstThrow then return ((e.targets and 280 or 272)+more)/60 end
  return ((e.targets and 165 or 144)+more)/60
end

function Motion.release(e)
  if e.kind=="release" then return 0 end
  if e.wild then return 31/60 end
  return (e.firstThrow and (e.targets and #e.targets>2 and 166 or 156) or e.targets and (#e.targets>2 and 70 or 50) or 36)/60
end

function Motion.landing(e)
  if e.kind=="release" then return 58/60 end
  return (e.firstThrow and (e.targets and #e.targets>2 and 254 or 230) or e.targets and (#e.targets>2 and 158 or 140) or 128)/60
end

-- The cry comes first, then the sprite sinks.
function Motion.sink(e) return e.cry or 35/60 end

function Motion.duration(e)
  if e.kind=="challenge" then return 344/60 end
  if e.kind=="faint" then return Motion.sink(e)+(e.wide and 72 or 36)/60 end
  if e.kind=="shift" then return Motion.shift end
  if e.kind=="rotate" then return Motion.turn+2/60 end
  if e.kind=="critical" then return 18/60 end
  if e.kind=="enter" or e.kind=="release" then
    if e.wild then return 230/60 end
    if e.kind=="release" then return 76/60 end
    if e.targets then
      local three=#e.targets>2
      return (e.firstThrow and (three and (e.wide and 305 or 315) or 302) or three and (e.wide and 207 or 190) or 176)/60
    end
    return (e.firstThrow and 288 or 154)/60
  end
end

-- a/0/6/6 CmdSetupCamera 9 targets the attacker, 11 the defender.
-- Single battles ignore views 14-16. The projectile scripts delay their
-- pan while the first emitters are active at the attacking side.
local focusSource={[43]=true,[45]=true,[116]=true,[117]=true}
local panDelay={[22]=10,[55]=26,[165]=48}
local function moveView(b,from,e,t)
  local length=Timing.pan(e)*60
  local multi=Motion.isMulti(b)
  local rest=Camera.action
  if length==0 then return Camera.pan(from,rest,t,7) end
  local id=Timing.shown(e)
  local target=focusSource[id] and e.source or e.target
  local view
  if multi and target~=e.source and e.targets and #e.targets>1 then
    local sides={}
    for _,mon in ipairs(e.targets) do sides[Motion.slotOf(b,mon) and 1 or 2]=true end
    view=sides[1] and (sides[2] and Camera.wide or Camera.hero) or Camera.foe
  elseif multi then
    local back,lane=Motion.slotOf(b,target)
    -- Surf and the like, which reach the user's own side first.
    if target~=e.source and e.kind=="hit" and back~=nil and back==Motion.slotOf(b,e.source) then
      view=Camera.wide
    elseif back~=nil then
      view=Camera.view(b.format,lane,back)
    else
      view=target==b.hero and Camera.hero or Camera.foe
    end
  else
    view=target==b.hero and Camera.hero or Camera.foe
  end
  local retract=Timing.retract(e)*60
  if t<retract then
    t=t-(panDelay[id] or 0)
    -- Most scripts move in 16 steps, halving the step size at 8.
    local steps=id==44 and 10 or id==46 and 26 or 16
    return Camera.pan(from,view,t,steps,2*steps-length+1)
  end
  local steps=(id==44 or id==43 or id==45) and 10 or 16
  return Camera.pan(view,rest,t-retract,steps,id==46 and 12 or 8)
end

function Motion.trainerTick(b)
  return floor(b.elapsed*60+1e-6)-(b.effect.kind=="victory" and not b.trainerOnStage and 40 or 0)
end

-- The move and target pages of doubles and triples show the whole field.
local picking={moves=true,target=true}
local plain,whole,ring={1,1},{0xa66/4096,0xb9a/4096},{0.75,0.75}
-- The view behind the menus, how far it has moved, and the size of the
-- sprites, ours and theirs, before and after.
function Motion.menuView(b,from,t)
  local commands=Camera.commands[b.format]
  if not commands then return Camera.pan(from,Camera.command,t,7),1,plain,plain end
  local _,lane=Motion.slotOf(b,b.hero)
  local goal=commands[lane or 1]
  if b.format==3 then
    t=t-(b.cameraWait or 0)
    return Camera.pan(from,goal,t,16),Motion.ramp(t/16),b.pageBefore=="message" and plain or ring,ring
  end
  local back,here=picking[b.pageBefore],picking[b.mode]
  if here then
    if back then return Camera.wide,1,whole,whole end
    return Camera.pan(from,Camera.wide,t-19,16),Motion.ramp((t-19)/16),plain,whole
  end
  if not back then return Camera.pan(from,goal,t,7),1,plain,plain end
  if b.heroBefore==b.hero then
    return Camera.pan(from,goal,t-19,16),Motion.ramp((t-19)/16),whole,plain
  end
  if t<17 then return from,0,whole,plain end
  return Camera.pan(Camera.action,goal,t-43,7),1,plain,plain
end

local function menuSize(b,back,t)
  local _,share,old,new=Motion.menuView(b,Camera.action,t)
  local i=back and 1 or 2
  return (back and 2 or 1)*(old[i]+(new[i]-old[i])*share)
end

local function view(b,e,t)
  local multi=Motion.isMulti(b)
  local baseAction=Camera.action
  local from=b.cameraStart or baseAction
  if e and e.kind=="tutorialBag" then
    return Camera.pan(from,Camera.command,t-110,7)
  end
  if b.mode~="message" and b.mode~="done" or e and e.kind=="tutorialFight" then
    if b.mode=="commands" and not multi and t>540 then return Camera.idle((t-540)%1133) end
    return (Motion.menuView(b,from,t))
  end
  if picking[b.pageBefore] and (b.format==1 or b.format==2) then from=baseAction end
  if b.caught then return Camera.capture(Camera.action,60) end
  if e then
    if e.kind=="challenge" then return Camera.intro(t,false) end
    if e.wild then return Camera.intro(t,true) end
    if Motion.speaking(e) then return Camera.pan(from,Camera.quote,Motion.trainerTick(b),16) end
    if e.lead and t<0 then return Camera.pan(from,baseAction,t+e.lead*60,16) end
    if e.kind=="throw" then return Camera.capture(e.lead and baseAction or from,t) end
    if e.kind=="release" then return Camera.pan(from,baseAction,t,40) end
    if e.kind=="shift" or e.kind=="rotate" then
      return Camera.pan(from,baseAction,t,10)
    end
    if e.kind=="faint" and b.format==1 then return Camera.pan(from,baseAction,t,7) end
    if e.kind=="faint" and b.format==2 then
      local since=t-Motion.sink(e)*60
      if since<90 then return Camera.pan(from,Camera.wide,since,18) end
      return Camera.pan(Camera.wide,baseAction,since-90,7)
    end
    if e.kind=="faint" and e.back then
      local back=t-Motion.sink(e)*60-28
      if back<0 then return Camera.pan(from,Camera.faint,t,10,3) end
      return Camera.pan(Camera.faint,baseAction,back,10,8)
    end
    if e.firstThrow then
      -- a/0/6/7[1] pulls out. Script 3 returns to the action view only
      -- after the landing, the cry and five more ticks of rest.
      if t<250 then return Camera.pan(from,Camera.distant,t,32,32) end
      return Camera.pan(Camera.distant,baseAction,t-250,10,8)
    end
    if e.move then
      if b.p.noScene or e.follow then return baseAction end
      return moveView(b,baseAction,e,t)
    end
  end
  return Camera.pan(from,baseAction,t,7)
end

local single=Camera.project(Camera.compact)
function Motion.camera(b,compact)
  if compact then return single end
  local e=b.effect
  local t=floor(b.elapsed*60+1e-6)
  local pose=view(b,e,t)
  if e and e.kind=="enter" and not e.wild then
    pose=Camera.land(pose,t-floor(Motion.landing(e)*60+0.5))
  end
  local c=Camera.project(pose)
  -- Capture switches to a 2D Ball at the end of the pan.
  if b.caught or e and e.kind=="throw" and t>=Capture.open then
    c.foeX,c.foeY,c.foeW=128,133,18.6
  end
  return c
end

-- Targeted position and scale tweens in a/0/6/6. Tackle stretches the
-- recipient on contact, then the ordinary damage blink follows the pan.
local squash={
  [1]={0.1,-0.1,2,1},[22]={0.2,-0.2,12,1},[33]={0.3,-0.3,4,1},
  [35]={-0.3,0.3,12,5},[43]={-0.2,0.2,20,1},[52]={0.3,-0.2,6,1},
  [55]={0.3,-0.1,4,6},[346]={0.2,-0.2,4,4},
}
local function hitTarget(e,mon)
  if not e or not mon then return false end
  if e.target==mon then return true end
  if e.targets then
    for _,t in ipairs(e.targets) do if t==mon then return true end end
  end
  return false
end

local function movePose(p,e,mon,back,t)
  local id=Timing.shown(e)
  local dt=t-floor(Timing.start(e)*60+0.5)
  local dir=back and 1 or -1
  if e.follow then dt=-1 end
  if e.source==mon then
    if id==33 or id==165 then
      local a=id==33 and dt+8 or dt-30
      local half=id==33 and 8 or 12
      if a>=0 and a<=2*half then p.x=p.x+dir*p.unit*(1-math.abs(a-half)/half) end
    elseif id==316 and dt>=60 and dt<68 then
      p.x=p.x+dir*0.5*p.unit*math.sin(math.pi*(dt-60)/8)
    elseif id==39 and dt>=0 and dt<64 then
      p.x=p.x+dir*p.unit*math.sin(math.pi*dt/8)
    elseif id==22 and t<20 and not e.follow then
      p.y=p.y-p.unit*math.sin(math.pi*t/20)
    end
  elseif hitTarget(e,mon) then
    local tween=squash[id]
    local phase=dt
    if id==55 then phase=dt-24 elseif id==346 then phase=dt-98
    elseif id==43 then phase=dt-32 end
    if tween and phase>=0 and phase<2*tween[3]*tween[4] then
      local f=1-math.abs(phase/tween[3]%2-1)
      p.sx,p.sy=1+tween[1]*f,1+tween[2]*f
    end
    if id==316 and dt>=0 and dt<32 then
      p.x=p.x+dir*3*p.unit*math.sin(math.pi*dt/2)
    elseif id==43 or id==44 or id==45 or id==46 then
      local age=dt-(id==44 and 10 or 32)
      if age>=0 and age<24 then p.x=p.x+dir*0.3*p.unit*math.sin(math.pi*age/2) end
    end
    if id==52 and dt>=0 and dt<46 then p.color={1,0,0,0.75*min(1,dt/6,(46-dt)/6)} end
    if e.kind=="hit" then
      local blink=t-floor(Timing.impact(e)*60+0.5)
      if blink>=0 and blink<36 then
        if blink%12<4 then p.light=0.075
        elseif blink%12<8 then p.alpha=0 end
      end
    end
  end
end

-- Map the projected stage to each battler's orthographic billboard. Near
-- the ordinary action and command positions, MCSS locks these at 2x/1x.
function Motion.actor(b,mon,back,camera,compact,slotIndex,slotCount)
  local e=b.effect
  local t=floor(b.elapsed*60+1e-6)
  local multi=Motion.isMulti(b)
  local unit=back and camera.heroW or camera.foeW
  local x=back and camera.heroX or camera.foeX
  local ground=back and camera.heroY or camera.foeY
  if multi then
    local _,lane,count=Motion.slotOf(b,mon)
    lane=slotIndex or lane or 1
    count=slotCount or count or (b.format==2 and 3 or 2)
    local fmt=b.format or 0
    local projected=Camera.slot(camera,back,lane,count,fmt)
    x,ground,unit=projected.x,projected.y,projected.w
    if e and (e.kind=="shift" or e.kind=="rotate") and t>=0 then
      local fromLane
      if e.source==mon and e.from then fromLane=e.from
      elseif e.target==mon and e.to then fromLane=e.to
      elseif e.swapped and e.swapped[mon] then fromLane=e.swapped[mon] end
      if e.kind=="rotate" then
        if fromLane then x,ground,unit=camera.at(Turntable.place(b,back,fromLane)) end
      elseif fromLane and fromLane~=lane then
        local origin=Camera.slot(camera,back,fromLane,count,fmt)
        local u=Motion.ramp(b.elapsed/Motion.shift)
        local s=u*u*(3-2*u)
        x=origin.x+(x-origin.x)*s
        ground=origin.y+(ground-origin.y)*s
        unit=origin.w+(unit-origin.w)*s
        ground=ground-math.sin(math.pi*u)*unit*0.6
      end
    end
  end
  local scale=back and 2 or 1
  if not compact and multi and b.mode~="message" and b.mode~="done" then
    scale=menuSize(b,back,t)
  elseif not compact then
    local _,lane=Motion.slotOf(b,mon)
    local size=Camera.sizes[multi and b.format or 0][multi and lane or 1][back and 1 or 2]
    scale=unit*size/65536
    if back then scale=min(2,scale) end
    if not back and not multi and math.abs(scale-1)<0.06 then scale=1 end
  elseif multi then
    scale=back and min(1.5,unit*3400/65536) or min(0.95,unit*3800/65536)
  end
  local p={x=x,y=ground,ground=ground,unit=unit,scale=scale,alpha=1,light=1,sx=1,sy=1,
    clock=max(0,b.age-(b.appeared[mon] or 0))}
  if not e then return p end
  if e.firstThrow and not multi then
    -- The outgoing and incoming MCSS scales are animated independently
    -- of depth, ultimately halving the front and back sprites.
    local u=min(Motion.ramp(t/36),Motion.ramp((260-t)/10))
    p.scale=(back and 2 or 1)*(1-0.5*u)
    p.y=p.y-(back and 0 or 2*u)
    p.x=p.x+(back and -1 or 1)*u
    scale=p.scale
  end
  if e.wild and not back and (not e.target or e.target==mon) then
    p.light=0.25+0.75*Motion.ramp((t-31)/12)
  elseif (e.kind=="enter" or e.kind=="release") and hitTarget(e,mon) then
    t=t-floor(Motion.lag(e,mon)*60+0.5)
    local age=t-floor(Motion.release(e)*60+0.5)
    -- Script 3/8: grow in a white palette, resolve the colours over 16
    -- ticks, drop one unit, then the remaining three units on landing.
    local peak=e.firstThrow and 1.4 or 1.2
    local drop=floor(Motion.landing(e)*60+0.5)-t
    local fade=Motion.ramp((age-32)/16)
    p.scale=scale*(peak*Motion.ramp(age/32)-(peak-1)*fade)
    p.y=ground-unit*(4-fade-3*Motion.ramp(1-drop/10))
    p.color={1,1,1,1-fade}
    p.noShadow=drop>0 or e.firstThrow and t<250
  elseif e.move and not b.p.noScene and t>=0 then
    -- In the close-up the billboard feet sit slightly above the centre
    -- of the projected platform, most visibly for back-facing sprites.
    local focus=focusSource[Timing.shown(e)] and e.source or e.target
    if not multi and focus==mon then
      local u=back and Motion.ramp((camera.heroX-62)/57) or Motion.ramp((unit-14.6)/7.25)
      local lift=u*(back and 10 or 3)
      p.y,p.ground=p.y-lift,p.ground-lift
    end
    movePose(p,e,mon,back,t)
  elseif e.kind=="critical" and hitTarget(e,mon) and not b.p.noScene and t>=0 then
    local f=Motion.ramp(1-t/18)
    p.color={1,0.92,0.4,0.65*f}
    p.sx,p.sy=1+0.12*f,1-0.12*f
  elseif e.kind=="heal" and hitTarget(e,mon) and not b.p.noScene and t>=0 then
    local f=math.sin(math.pi*Motion.ramp(t/34))
    p.color={0.35,1,0.55,0.45*f}
  elseif e.kind=="status" and hitTarget(e,mon) and not b.p.noScene and t>=0 then
    local f=math.sin(math.pi*Motion.ramp(t/28))
    p.color=e.up and {0.95,0.35,0.25,0.4*f} or {0.25,0.55,0.95,0.4*f}
  elseif e.kind=="faint" and e.target==mon then
    local age=t-floor(Motion.sink(e)*60+0.5)
    -- Clip each row as it crosses the stage. Snivy descends by its
    -- full height in about ten ticks, while its palette is fading.
    p.sink=Motion.ramp(age/10)
    p.alpha=1-Motion.ramp(age/16)
    p.noShadow=age>=0
  elseif e.kind=="throw" and not back and (not e.target or e.target==mon) then
    local f=Motion.ramp((t-Capture.absorb)/(Capture.close-Capture.absorb))
    p.scale=scale*(1-f)
    p.y=ground-46*unit/18.6*f
    p.color={1,1,1,Motion.ramp((t-Capture.absorb+10)/12)}
    p.noShadow=t>=Capture.open
  end
  return p
end

-- ov094/btlv_b_gauge.c. The frame travels 16 pixels per tick.
-- Balls leave the same point six ticks apart, overshoot by 2*i and
-- settle together once the last ball has arrived.
function Motion.partyBall(t,back,i)
  local tick=floor(t*60+1e-6)
  local dir=back and -1 or 1
  if i==0 then
    return (back and 184 or 56)-dir*max(0,128-16*tick)
  end
  local base=back and 166 or 90
  local home=base-dir*(i-1)*15
  local travel=max(0,tick-i*6)*12-128
  local goal=i*2-(i-1)*15
  if travel<goal then return base+dir*travel,true end
  return home+dir*max(0,i*2-2*max(0,tick-43)),false
end

return Motion
