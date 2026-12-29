local T=require("tests.harness")
love=require("tests.love_stub")
local Game5=require("src.core.Game5")
local floor=math.floor

local function printed(speed,speaker,talkAt)
  local g=setmetatable({time=5,speaker=speaker,talkAt=talkAt,player={speed=speed}},{__index=Game5})
  g.font={wrap=function(_,s) return {s} end}
  local co=coroutine.create(function() g:say(("a"):rep(40)) end)
  assert(coroutine.resume(co))
  local frames={}
  for frame=1,300 do
    g.printTime=g.printTime+1/60
    local n=floor(g.printTime*g.printRate+1e-6)
    if n>0 and not frames[n] then frames[n]=frame end
    if n>=40 then break end
  end
  return frames,g
end

local slow=printed(1)
T.eq(slow[21]-slow[11],40,"slow text takes four frames a letter")
local mid=printed(2)
T.eq(mid[21]-mid[11],20,"mid text takes two")
local fast=printed(3)
T.eq(fast[40]-fast[20],10,"fast text prints two a frame")

-- The A press is one frame before the script starts.
for speed=1,3 do
  local frames,g=printed(speed,"actor",5)
  T.eq((frames[1] or frames[2])+1,16,"the first letter prints on frame 16, speed "..speed)
  T.check(math.abs(g.pageAt-5.1)<1e-9,"the balloon waits for the actor to turn")
end
local later=printed(2,"actor")
T.eq(later[1]+1,10,"no such wait later in the talk")
T.finish("Black text speed")
