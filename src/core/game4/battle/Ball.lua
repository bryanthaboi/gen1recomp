-- Where a thrown Poké Ball is on each tick, from battle_anim_ball.c and
-- Task_ThrowPokeball. Times are 30 Hz ticks. Cells 0-7 turn the ball over,
-- 8 is squashed and 9 stands open.
local Ball={}
local floor,min,max=math.floor,math.min,math.max
local white=32767

-- gBallColors: the Pokémon is this color while it changes size.
local colors={[0]=0x0000,0x7297,0x3fff,0x7af0,0x7adf,0x53d7,0x67f5,0x7b2c,0x2b7e,0x431f,
  0x7bdd,0x2a3f,0x293f,0x45ce,0x731f,0x7f51,0x151e}
function Ball.color(id) return colors[id] or 0x7adf end

-- When the Pokémon starts to grow, and when the Ball is taken away. An
-- opponent's Ball waits on the ground, it is never seen in the air.
Ball.allyOpen,Ball.foeOpen=33,22
Ball.allyGone,Ball.foeGone=32,32
-- The trainer lets go on the fourth picture of the throw.
Ball.release=15

-- BallSealEffect_GetBasePosition in pixels: the light comes out of the Ball.
function Ball.light(back,slot)
  if slot then
    if back then return slot==2 and 83 or 38,slot==2 and 160 or 156 end
    return slot==2 and 175 or 212,slot==2 and 79 or 90
  end
  return back and 59 or 193,back and 153 or 89
end

-- BallThrow_InitThrowTarget and BallThrow_GetStartPosition.
function Ball.target(back,slot)
  if slot then
    if back then return slot==2 and 80 or 40,slot==2 and 152 or 144 end
    return slot==2 and 176 or 216,slot==2 and 80 or 88
  end
  return back and 64 or 192,back and 144 or 86
end

local spin={2,2,6,2,2,2,6,2}
local function turning(tick)
  tick=tick%24
  for i,length in ipairs(spin) do
    if tick<length then return i-1 end
    tick=tick-length
  end
end

local function arc(x0,y0,x1,y1,height,length,moves)
  local f=moves/length
  return floor(x0+(x1-x0)*f+1e-6),floor(y0+(y1-y0)*f-height*math.sin(math.pi*f)+1e-6)
end

-- BattleAnimTask_PaletteBlend raises the white by two sixteenths a tick.
local function flash(tick) return min(14,max(0,tick*2)) end

-- gBallThrowOffsets for the two player pictures, on the trainer's own ticks.
local function hand(tick)
  local x=64-5*tick
  if tick<4 then return end
  if tick<12 then return x-34,116 end
  return x-28,101
end

-- The spin starts at a random eighth of a turn. Take it from the clock, so a
-- picture never uses up one of the battle's random numbers.
local function eighth(time) return floor((time or 0)*60)%8 end

function Ball.start(a,pose,time)
  a.turn=eighth(time)
  a.thrown=pose and Ball.release or 0
  if pose then a.fromX,a.fromY=64-5*Ball.release+50,100
  else a.fromX,a.fromY=10,100 end
end

function Ball.send(a,back,frame)
  local tick=floor(frame+1e-6)
  if tick<0 or a.gone and tick>=a.gone then return end
  local k=tick-a.thrown
  if not back then
    if k<0 then return end
    return {x=a.toX,y=a.toY,cell=k<24 and 0 or 8,rotation=0,fade=flash(k-22),color=white}
  end
  if k<0 then
    local x,y=hand(tick)
    return x and {x=x,y=y,cell=0,rotation=0,fade=0,color=white}
  end
  -- Ten moves up, four ticks turning in the air, then ten moves down.
  local moves=min(20,k<11 and max(0,k-1) or max(10,k-5))
  local x,y=arc(a.fromX,a.fromY,a.toX,a.toY,48,20,moves)
  local eighths=a.turn+k+max(0,k-22)
  return {x=x,y=y,cell=turning(min(k,30)),rotation=k<26 and eighths%8*math.pi/4 or 0,
    fade=flash(k-22),color=white}
end

-- BallThrow_OpenInPlace: open at the feet of a partner that goes back.
function Ball.recall(a,frame)
  local t=floor(frame+1e-6)
  if t<0 or t>=a.closed then return end
  return {x=a.toX,y=a.toY,cell=t>=4 and t<17 and 9 or 8,rotation=0,fade=0,color=white}
end

-- Ticks of a throw at a wild Pokémon. burst is when the particles are over.
function Ball.capture(a,burst,time)
  a.turn=eighth(time)
  a.flash=max(a.absorb+10,burst+2)
  a.drop=a.flash+17
  a.bounce=a.drop+10
  a.shake=a.bounce+38
end

-- gBallThrowBounceSteps, added up, and the ticks that show the squashed ball.
local bounce={-7,-12,-15,-17,-15,-12,-7,0,-5,-8,-10,-8,-5,0,-2,-3,-2,0,-2,0}
local squashed={[1]=true,[8]=true,[9]=true,[14]=true,[19]=true,[20]=true}
local wobble={-2,-2,0,2,2,0}
Ball.rest={x=192,y=88}

function Ball.catch(a,frame)
  local t=floor(frame+1e-6)
  if t<0 then return end
  local p={x=192,y=88,cell=0,rotation=0,fade=0,color=white}
  if t<a.land then
    p.x,p.y=arc(a.fromX or -30,a.fromY or 160,192,56,64,16,min(16,max(0,t-1)))
    p.cell,p.rotation=turning(t),t<18 and (a.turn+t)%8*math.pi/4 or 0
  elseif t<a.flash then
    p.y,p.cell=56,t<a.land+10 and 0 or t<a.opened and 8 or 9
  elseif t<a.drop then
    local n=t-a.flash-5
    p.y,p.fade,p.color=56,max(0,n<5 and n*3 or (9-n)*3),0x037f
  elseif t<a.bounce then p.y=56+floor(3.2*(t-a.drop+1))
  elseif t<a.bounce+20 then
    local n=t-a.bounce+1
    p.y,p.cell=88+bounce[n],squashed[n] and 8 or 0
  elseif t>=a.result then
    if a.shakes==4 then p.fade,p.color=min(10,3*(t-a.result)),0
    elseif t>a.result+4 then return
    else p.cell,p.fade=9,flash(t-a.result) end
  elseif t>=a.shake and t<a.shake+min(3,a.shakes)*34 then
    local n=floor((t-a.shake)/34)
    local dx=(wobble[(t-a.shake)%34+1] or 0)*(n==0 and 1 or .5)
    p.x,p.rotation=192+dx,dx*2*math.pi/180
  end
  return p
end

return Ball
