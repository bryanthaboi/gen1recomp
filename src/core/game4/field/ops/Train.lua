-- The Magnet Train: 722. The film plays between two black screens, and the
-- script goes on at the other station.
local Movement=require("src.core.game4.field.Movement")
local TrainRide=require("src.core.game4.TrainRide")
local dirs={[0]="up","down","left","right"}

return {ops={
  [722]={"MagnetTrainRide","bbhhh",run=function(s,way,dir,map,x,z)
    s:flush()
    local game,p,fade=s.game,s.p,6/Movement.rate
    game.shade={time=0,length=fade,out=true}
    if game.audio.fadeMusic then game.audio:fadeMusic(0,6) end
    coroutine.yield("wait",fade+1/Movement.rate)
    if game.audio.stopMusic then game.audio:stopMusic() end
    TrainRide.start(game,way)
    coroutine.yield("wait",0)
    p.map,p.x,p.z,p.y,p.dir=map,x,z,nil,dirs[dir]
    s.object=nil
    game:place()
    game.shade={time=0,length=fade}
    coroutine.yield("wait",fade)
  end},
}}
