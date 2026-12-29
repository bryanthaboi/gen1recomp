-- Warp panels (warp_spin.c). The player spins up from one and comes down on the
-- other, looking at the camera. The partner stays in its Ball meanwhile.
local Movement=require("src.core.game4.field.Movement")
local PartnerBall=require("src.core.game4.field.PartnerBall")
local Panel={}
Panel.__index=Panel
local spin,fade,sound=20,6,1614
-- A quarter turn anticlockwise.
local turn={up="left",left="down",down="right",right="up"}
local function progress(t,duration) return math.max(0,math.min(1,t/duration)) end

function Panel.new(game,dest,foot,ticks)
  return setmetatable({heading=game.player.dir,dest=dest,foot=foot,approach=ticks,tick=-ticks,opacity=0},Panel)
end

function Panel:update(game,dt)
  dt=PartnerBall.hold(game,self,dt)
  if not dt then return end
  local tick=self.tick+dt*Movement.rate
  if tick>=0 and not self.sounded then
    self.sounded,game.follower=true,nil
    if game.audio.leave then game.audio:leave(self.dest.map) end
    game:effect(sound)
  end
  if not self.entering and tick>=spin+fade then
    local d,p=self.dest,game.player
    self.entering,tick=true,tick-spin-fade
    p.map,p.x,p.z,p.y,p.dir=d.map,d.x,d.z,d.y,d.dir
    game:place()
    game.motion=self
    game:effect(sound)
  end
  self.tick=tick
  if self.entering then
    self.opacity=1-progress(math.floor(tick)-1,fade)
    if tick>spin then game:finishWarp() end
  else self.opacity=progress(math.floor(tick)-spin,fade) end
end

function Panel:position(hero)
  local d,t=self.dest,self.tick
  if t<0 then
    local f=progress(t+self.approach,self.approach)
    hero.x,hero.z=hero.x+(d.fromX-hero.x)*f,hero.z+(d.fromZ-hero.z)*f
    hero.frame=Movement.pose(t+self.approach,self.approach,self.foot)
    if self.runStart then hero.runTick=self.runStart+t+self.approach end
    return f
  end
  local n=self.entering and math.max(0,spin-t) or t
  hero.x,hero.z=self.entering and d.x or d.fromX,self.entering and d.z or d.fromZ
  hero.jump,hero.frame=n*(n/2+2.2),0
  hero.dir=self.heading
  for _=1,math.floor((t+1)/2)%4 do hero.dir=turn[hero.dir] end
  return 1
end

return Panel
