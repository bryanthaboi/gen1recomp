local T=require("tests.harness")
local Capture=require("src.core.game5.battle.Capture")
local Effects=require("src.core.game5.battle.Effects")
local Timing=require("src.core.game5.battle.Timing")
local Motion=require("src.core.game5.battle.Motion")

local hit={kind="hit",move={id=33}}
local tail={kind="move",move={id=39}}
T.eq(Timing.pan(tail),0,"Tail Whip keeps the singles view")
T.check(Timing.start(hit)>Timing.pan(hit),"Tackle flash waits for the defender pan")
T.check(Timing.impact(hit)>Timing.retract(hit),"Tackle damage follows the return pan")
T.eq(Timing.impact(hit,true),0,"scenes off skips the camera")
T.eq(Timing.duration(hit,true),33/60,"scenes off retains damage feedback")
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
local src,dst={x=56,y=144},{x=190,y=75}
Effects.move(recorder,hit,Timing.start(hit)-1/60,dst.x,dst.y,1,src,dst)
T.eq(#calls,0,"no flash during approach")
Effects.move(recorder,hit,Timing.start(hit),dst.x,dst.y,1,src,dst)
T.eq(calls[1].id,195,"Tackle uses archive 6 member 195")
calls={}
local water={kind="hit",move={id=55}}
Effects.move(recorder,water,15/60,dst.x,dst.y,1,src,dst)
T.eq(#calls,5,"Water Gun staggers the first five jets without an early splash")
T.eq(math.floor(calls[1].x+0.5),(src.x+dst.x)/2,"first jet crosses midpoint at frame fifteen")
calls={}
Effects.move(recorder,water,30/60,dst.x,dst.y,1,src,dst)
T.eq(calls[#calls].x,dst.x,"splash lands on defender")
T.eq(calls[#calls].only,0,"splash is emitter zero")
calls={}
local bide={kind="hit",move={id=117}}
Effects.move(recorder,bide,Timing.start(bide),dst.x,dst.y,0.75,src,dst)
T.eq(calls[1].x,src.x,"Bide charges on the attacker")
calls={}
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
  local jaws=fx:bank(205)
  T.check(jaws[1].clouds[1].origin.y<0 and jaws[3].clouds[1].origin.y>0,
    "Bite emitters straddle the target")
  for _,id in ipairs({1,22,33,35,43,44,45,46,52,55,116,117,165,346}) do
    local before=count
    local e={kind="hit",move={id=id}}
    for tick=-1,math.ceil(Timing.duration(e)*60) do
      fx:move(e,tick/60,dst.x,dst.y,1,src,dst)
    end
    T.check(count>before,"renders move "..id)
  end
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
