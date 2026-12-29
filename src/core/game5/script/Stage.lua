-- Member 106: the guitarist, Meloetta and the camera move at once while
-- the song plays. Overlay 10 +0x15640 raises an actor, +0x15724 circles it.
local Scenes=require("src.core.game5.Scenes")
local rate=30
local Stage={}

local function on(s) return s.member==106 and s.entry==1 end

local function track(s)
  local g=s.g
  if g.roadTrack then return g.roadTrack end
  g.field:animate(g.player,{script=s.r,commands={}},0)
  g.roadTrack={stage=true,pose=g.field:pose(g.player),start=g.time}
  return g.roadTrack
end

-- Three laps: two while widening to three tiles, one there, one closing in.
function Stage.circle(tick)
  local turn,radius
  if tick<=110 then turn,radius=2*tick/110,3*tick/110
  elseif tick<=190 then turn,radius=(tick-110)/80,3
  else turn,radius=(tick-190)/80,3*(270-tick)/80 end
  return radius*math.cos(turn*2*math.pi),radius*math.sin(turn*2*math.pi)
end

function Stage.update(g,t,elapsed)
  local tick=math.floor(elapsed*rate+1e-6)
  local pose=t.pose
  if tick>pose.time then pose:update(g.player,(tick-pose.time)/rate) end
  local rise,circle=t.rise,t.circle
  if rise then
    local n=math.min(rise.frames,tick-rise.start)
    rise.actor.lift=rise.from+rise.height*n/rise.frames
    if n==rise.frames then t.rise=nil end
  end
  if circle then
    local n=math.min(270,tick-circle.start)
    local dx,dy=Stage.circle(n)
    circle.actor.x,circle.actor.y=circle.x+dx,circle.y+dy
    if n==270 then circle.actor.x,circle.actor.y,t.circle=circle.x,circle.y,nil end
  end
end

local function wait(s,ticks)
  local g=s.g
  if ticks>0 then Scenes.timed(g,"wipe",ticks/rate) end
  if g.roadTrack then Stage.update(g,g.roadTrack,math.max(0,g.time-g.roadTrack.start)) end
end

function Stage.install(C)
  local function wrap(op,run)
    local base=C[op]
    C[op]=function(s) if on(s) then return run(s) end return base(s) end
  end
  wrap(0x03,function(s) wait(s,s:word()+1) end)
  wrap(0x64,function(s)
    local id,target=s:value(),s:relative()
    assert(target>=s.base and target<=s.r.size-4,"invalid movement destination")
    track(s).pose:queue(id,s.at)
  end)
  wrap(0x65,function(s)
    local t=s.g.roadTrack
    if not t then return end
    wait(s,t.pose.duration-t.pose.time)
    s.g.roadTrack=nil
  end)
  wrap(0x143,function(s)
    local pose=track(s).pose
    pose:look(s.at)
    s.pc=s.pc+22
  end)
  wrap(0x147,function(s) track(s).pose:lookBack(s:word()) end)
  wrap(0x145,function(s)
    local t=s.g.roadTrack
    local pan=t and t.pose.pan
    if pan then wait(s,pan.start+pan.duration-t.pose.time) end
  end)
  C[0x225]=function(s)
    assert(on(s),"unsupported rising actor")
    local id,height,frames=s:value(),s:value()*8,s:value()
    local t=track(s)
    local actor=assert(t.pose:find(id),"missing actor "..id)
    local from=actor.lift or 0
    t.rise={actor=actor,from=from,height=height-from,frames=frames,start=t.pose.time}
    wait(s,frames)
  end
  C[0x226]=function(s)
    assert(on(s),"unsupported circling actor")
    local t=track(s)
    local actor=assert(t.pose:find(s:value()),"missing dancer")
    t.circle={actor=actor,x=actor.x,y=actor.y,start=t.pose.time}
    wait(s,270)
  end
end

return Stage
