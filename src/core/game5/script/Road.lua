-- Members 428 and 272 overlap camera and actor tracks with timed waits.
-- A wait advances the existing track, it does not start another one.
local Scenes=require("src.core.game5.Scenes")
local rate=require("src.core.game5.field.Movement").rate
local Road={}

local function exit(s) return s.member==428 and s.entry==1 end
local function arrival(s) return s.member==272 and s.entry==6 end

local function begin(s)
  local g=s.g
  local name={script=s.r,commands=s.moves,pan=s.camera,reverse=s.reverse,roadExit=exit(s)}
  g.field:animate(g.player,name,0)
  local pose=g.field:pose(g.player)
  g.roadTrack={pose=pose,start=g.time}
  s.moves,s.camera,s.reverse={},nil,nil
  return pose
end

function Road.update(g)
  local track=g.roadTrack
  local elapsed=math.max(0,g.time-track.start)
  if track.stage then
    require("src.core.game5.script.Stage").update(g,track,elapsed)
  elseif track.drop then
    track.drop.elapsed=math.min(elapsed,track.drop.duration)
  else
    local pose=track.pose
    local ticks=math.min(pose.duration,elapsed*rate+1e-8)
    pose:update(g.player,math.max(0,ticks-pose.time)/rate)
  end
end

-- Overlay 10 +0x9254 tests the count before taking one off.
function Road.wait(s,ticks)
  local g=s.g
  if s.dropActor then
    local actor=s.dropActor
    local m=actor.drop
    assert(ticks==16 and m.duration==ticks/rate,"unexpected slide duration")
    g.roadTrack={drop=m,start=g.time}
    Scenes.timed(g,"wipe",m.duration)
    actor.rail,actor.x,actor.y=m.target.rail,m.target.x,m.target.y
    actor.drop,s.dropActor,g.roadTrack=nil,nil,nil
  elseif exit(s) then
    local p=g.player
    assert(ticks==48 and p.rail==60 and p.y==-3 and p.x>=0 and p.x<=4,
      "unexpected road approach")
    begin(s)
    Scenes.timed(g,"wipe",(ticks+1)/rate)
  elseif arrival(s) then
    if s.reverse then
      -- The player starts walking during the final 20 camera ticks.
      assert(s.reverse==60 and ticks==40,"unexpected camera return")
      s.walkDelay=ticks
    else
      assert(s.camera and ticks==96,"unexpected arrival pan")
      begin(s)
      Scenes.timed(g,"wipe",(ticks+1)/rate)
    end
  else
    Scenes.timed(g,"wipe",(ticks+1)/rate)
  end
end

function Road.finish(s)
  local g=s.g
  if s.walkDelay then
    local delay=s.walkDelay
    s.walkDelay=nil
    local pose=begin(s)
    for _,step in ipairs(pose.player.track) do
      step.start,step.stop=step.start+delay,step.stop+delay
    end
    pose.duration=math.max(pose.duration,pose.player.finish+delay)
  end
  if not g.roadTrack then return false end
  local pose=g.roadTrack.pose
  local left=pose.duration-pose.time
  if left>1e-6 then Scenes.timed(g,"wipe",left/rate) end
  if pose.time<pose.duration then pose:update(g.player,(pose.duration-pose.time)/rate) end
  g.roadTrack=nil
  return true
end

function Road.drop(s)
  local id=s:value()
  assert(s.member==428 and s.entry==4 and id==5,"unsupported cliff actor")
  local g=s.g
  local pose=assert(g.field:pose(g.player),"missing cliff scene")
  for _,a in ipairs(pose.list) do
    if a.id==id and not a.hidden then
      a.drop=assert(require("src.core.game5.field.VictoryRoad").drop(g.field,a),"blocked cliff landing")
      s.dropActor,s.transientActor=a,id
      return
    end
  end
  error("missing cliff actor")
end

function Road.banner(s)
  s.g.banner,s.g.scriptBanner=s.g.time,true
end

function Road.transfer(s,id,x,height,y,dir)
  local g=s.g
  assert(exit(s) and s.nextEntry==6 and id==136 and x==32 and height==0 and y==60
    and dir==0 and g.blackHold and g.player.rail==60 and g.player.y==-10,
    "unsupported road transfer")
  local map=g.field:mapName(id)
  s.target=assert(g.field:zone(map),"missing League entrance")
  -- The supplied starting position is outside the walkable plaza.
  -- Keep control in the script until entry 6 has walked onto the floor.
  g:place({map=map,x=x,y=y,dir="up"})
  s.roadArrival=true
end

function Road.landed(s)
  local p=s.g.player
  assert(arrival(s) and p.map=="zone:136" and p.x==32 and p.y==57 and p.dir=="up"
    and not p.rail and s.g.field:tile(p,p.x,p.y)=="floor","blocked League arrival")
  s.roadArrival=nil
end

return Road
