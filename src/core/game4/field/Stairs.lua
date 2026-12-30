-- Field transitions 2, 3, 7 and 8. Keep the saved position on a legal
-- tile on either side of the fade. Only the rendered position travels
-- into the stairwell or through a floor.
local Actors = require("src.core.game4.Actors")
local Movement = require("src.core.game4.field.Movement")
local PartnerBall = require("src.core.game4.field.PartnerBall")
local TitleCard = require("src.core.game4.field.TitleCard")
local Stairs = {}
Stairs.__index = Stairs
local ride, fade = 16, 6
local function progress(t, length) return math.max(0,math.min(1,t/length)) end

function Stairs.new(game,dest,foot,walkTicks)
  local p=game.player
  local approach=(p.x~=dest.fromX or p.z~=dest.fromZ) and walkTicks or 0
  local ladder=dest.stairs>=60 and dest.stairs<=62
  local escalator=dest.stairs==106 or dest.stairs==107
  -- On side stairs the turn and the landing pause bracket the two
  -- 16-tick walks. Measured at 60 Hz, the screen stays black for 83
  -- refreshes, including the first field tick of the reveal.
  local side=dest.stairs==94 or dest.stairs==95
  return setmetatable({
    dest=dest, foot=foot, approach=approach, ladder=ladder, escalator=escalator,
    heading=p.dir, tick=-approach-(side and 9.5 or 0), hold=side and 40.5 or 0,
    settle=side and 14 or 0, landing=ladder and 8 or escalator and ride or 0,
    opacity=0,
  },Stairs)
end

function Stairs:update(game,dt)
  local d,p=self.dest,game.player
  dt=PartnerBall.hold(game,self,dt)
  if not dt then return end
  local tick=self.tick+dt*Movement.rate
  self.tick=tick
  if not self.entering and tick>=0 and game.audio and game.audio.leave then game.audio:leave(d.map) end
  if not self.sounded and tick>=(self.escalator and 0 or ride) then
    self.sounded=true
    game:effect(self.escalator and "escalator" or "stairs")
  end
  if not self.entering and tick>=ride+fade then
    self.entering=true
    tick=tick-ride-fade-self.hold
    self.tick=tick
    local from=p.map
    p.map,p.x,p.z,p.y,p.dir=d.map,d.x,d.z,d.y,d.dir
    game:place()
    game.motion=TitleCard.new(game,from,d,self.heading) or self
    if game.motion~=self then return end
    if self.escalator then game:effect("escalator") end
  end
  if self.entering then
    self.opacity=1-progress(math.floor(tick),fade)
    if tick>=ride+self.landing+self.settle then
      game:finishWarp()
      if self.escalator then game.audio:stopEffect("escalator") end
    end
  else self.opacity=progress(math.floor(tick)-ride,fade) end
end

-- The two escalator materials cycle every five field updates, and backwards
-- when leaving. Scene knows which way the escalator itself runs.
function Stairs:escalatorFrame()
  if not self.escalator or self.tick<0 or self.tick>=20 then return end
  local frame=math.floor(self.tick/5)
  return self.entering and 4-frame or frame+1
end

function Stairs:position(hero,scene)
  local d,t=self.dest,self.tick
  if t<0 and not self.entering then
    if self.approach==0 then return 0 end
    local f=progress(t+self.approach,self.approach)
    hero.x,hero.z=hero.x+(d.fromX-hero.x)*f,hero.z+(d.fromZ-hero.z)*f
    hero.frame=Movement.pose(t+self.approach,self.approach,self.foot)
    if self.runStart then hero.runTick=self.runStart+t+self.approach end
    return f
  end
  local f=progress(t,ride)
  local entering=self.entering
  local x,z=entering and d.toX or d.fromX,entering and d.toZ or d.fromZ
  local dir=entering and d.dir or self.heading
  local foot=entering and 1 or self.foot
  if entering and self.landing>0 and t>=ride then
    local step=progress(t-ride,self.landing)
    hero.x,hero.z=x+(d.x-x)*step,z+(d.z-z)*step
    hero.frame=Movement.pose(t-ride,self.landing,foot)
  elseif self.ladder then
    -- PlaceBelowFloor / PlaceAboveFloor shift by two tiles. The
    -- rear-facing ladder uses a shorter rise with a northward slide.
    hero.dir=not entering and d.stairs==61 and "down" or "up"
    hero.sprite=scene.world.player.sprite==Actors.female and 249 or 248
    hero.frame=math.floor(t)%24
    hero.x,hero.z=x,z
    hero.y=scene:height(scene.world.player.map,x,z,hero.floor)
    if not entering and d.stairs==61 then
      hero.y,hero.z=hero.y+8*f,z-1.5*f
    else
      hero.y=hero.y+(d.stairs==62 and -32 or 32)*(entering and f-1 or f)
    end
  else
    hero.x=x+(dir=="right" and 1 or -1)*(entering and f-1 or f)
    hero.z=z
    hero.frame=self.escalator and 0 or Movement.pose(t,ride,foot)
  end
  return self.approach>0 and 1 or f
end

return Stairs
