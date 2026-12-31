local T=require("tests.harness")
local Capture=require("src.core.game5.battle.Capture")
local Effects=require("src.core.game5.battle.Effects")
local Timing=require("src.core.game5.battle.Timing")
local Motion=require("src.core.game5.battle.Motion")

local hit={kind="hit",move={id=33},scene={length=87}}
local tail={kind="move",move={id=39},scene={length=70}}
T.eq(Timing.impact(hit),91/60,"damage follows the script")
T.eq(Timing.restored(hit),88/60,"the gauges return before the blink")
T.eq(Timing.impact(hit,true),0,"scenes off skips the script")
T.eq(Timing.duration(hit,true),33/60,"scenes off retains damage feedback")
T.eq(Timing.duration(tail),74/60,"a status move ends with its script")
T.eq(Timing.duration(tail,true),0,"scenes off skips the tail motion")

T.eq(Capture.height(Capture.fall),40,"Ball drops from its closing position")
for i,tick in ipairs(Capture.bounces) do
  T.eq(Capture.height(tick),0,"Ball is on the ground for bounce cue "..i)
end
T.eq(Capture.height(Capture.fall+25),10,"first bounce apex")
T.eq(Capture.height(Capture.fall+43),4,"second bounce apex")
T.eq(Capture.sequence(Capture.fall,3),4,"the drop starts the spin")
for i,tick in ipairs(Capture.shakes) do
  T.eq(Capture.duration(i-1),tick,"breakout skips shake "..i)
  local seq,age=Capture.sequence(tick,3)
  T.eq(seq,i,"shake track "..i)
  T.eq(age,0,"new shake starts at first cell")
end
T.eq(Capture.duration(3),Capture.stars+32,"caught waits for the last star")

local calls={}
local recorder={draw=function(_,id,age,x,y,scale,only)
  if age>=0 then calls[#calls+1]={id=id,x=x,y=y,scale=scale,only=only} end
end}
local enter={kind="enter",firstThrow=true}
Effects.sendOut(recorder,enter,Motion.throw(enter)-1/60,129,76,true)
T.eq(#calls,0,"no Ball before windup")
Effects.sendOut(recorder,enter,Motion.throw(enter),129,76,true)
Effects.sendOut(recorder,enter,Motion.release(enter),129,76,true)
T.eq(calls[1].id,60,"throw starts with the spinning Ball")
T.eq(calls[1].x,50,"throw begins in the trainer's hand")
T.eq(calls[2].id,6,"release switches to the burst")
local rival={kind="enter"}
Effects.sendOut(recorder,rival,Motion.throw(rival),185,39,false)
T.eq(calls[3].x,185,"rival Ball stays over the platform")

local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  -- Exercise the real NARCs without a display or advancing the battle RNG.
  local previous,random=love,math.random
  local count,depth=0,0
  local function noop() end
  local function draw(_,x)
    count=count+1
    if type(x)=="number" then assert(x==x) end
  end
  love={graphics={
    push=function() depth=depth+1 end,pop=function() depth=depth-1 end,
    translate=noop,scale=noop,rotate=noop,setColor=noop,draw=draw,
    newImage=function() return {setFilter=noop,setWrap=noop} end,
    newQuad=function() return {} end,
  },image={newImageData=function(w,h,fmt,data)
    assert(#data==w*h*4 and fmt=="rgba8")
    return {release=noop}
  end}}
  math.random=function() error("effects consumed a battle roll") end
  local fx=Effects.new(cart)
  local Animation=require("src.import.gen5.Animation")
  local bank=assert(Animation.nanr(require("src.import.gen5.Lz").decode(cart:member("a/0/9/5",130))))
  -- Relative ticks from the Route 1 tutorial. Between shakes the
  -- animation returns to cell 0 rather than wrapping around.
  for _,sample in ipairs({{99,11},{118,16},{136,0},{173,14},{192,12},{210,0},{265,15},{284,0}}) do
    local seq,age=Capture.sequence(Capture.fall+sample[1],3)
    T.eq(Animation.frame(bank,seq,age).cell_id,sample[2],"capture cell at drop+"..sample[1])
  end
  local flash=fx:bank(195)
  T.eq(#flash[0].clouds,2,"Tackle spark retains its differently textured core")
  T.eq(flash[1].clouds[1].at,1,"impact flash follows the spark emitter")
  for _,id in ipairs({6,149,153,154}) do
    local before=count
    for tick=0,90 do fx:draw(id,tick/60,125,77,1) end
    T.check(count>before,"renders common effect "..id)
  end
  local b={mode="message",effect={kind="throw",shakes=3}}
  for tick=0,Capture.duration(3) do
    local before=count
    b.elapsed=tick/60
    fx:capture(b,Motion.camera(b))
    if tick>=Capture.launch then assert(count>before,"invisible Ball on frame "..tick) end
  end
  local before=count
  b.elapsed,b.caught,b.effect=0,true,{kind="caught"}
  fx:capture(b,Motion.camera(b))
  T.eq(count-before,2,"caught message keeps the Ball and shadow without replaying stars")
  T.eq(depth,0,"all graphics transforms restored")
  love,math.random=previous,random
end
T.finish("Black battle effects")
