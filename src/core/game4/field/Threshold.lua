-- Door and gate warps. Keep map coordinates legal at all times. Only
-- cast() walks over the thresholds, with the map switch at full black.
local Door=require("src.core.game4.field.Door")
local Maps=require("src.core.game4.Maps")
local Movement=require("src.core.game4.field.Movement")
local Passage=require("src.core.game4.field.Passage")
local PartnerBall=require("src.core.game4.field.PartnerBall")
local TitleCard=require("src.core.game4.field.TitleCard")
local Threshold={}
Threshold.__index=Threshold
local fade,walk=6,8
local function progress(t,duration) return math.max(0,math.min(1,t/duration)) end
local function at(game,map,x,z)
  local tile=game.world:tile(map,x,z)
  if tile and tile%256==105 then return Door.load(game,map,x,z) end
end

local function depart(self,game)
  if self.door then
    local elapsed=self.tick-self.pan
    if elapsed>=0 then
      if not self.door.clip then self.door:play(game,true) end
      self.door:seek(elapsed)
    end
  elseif self.tick>=self.fadeAt-(self.leave=="circle" and 1.5 or 0) and not self.sounded then
    self.sounded=true
    game:effect(1538)
  end
  local gone=math.floor(self.tick-self.fadeAt)
  if self.leave=="circle" and gone>=0 then self.wipe,self.wiped="circle",gone end
  self.opacity=progress(self.tick-self.fadeAt,fade)
end

function Threshold.new(game,dest,foot,ticks,turning)
  local p=game.player
  local door=at(game,p.map,dest.fromX,dest.fromZ)
  local path=door and Passage.path(door.id)
  local pan=path and 24 or 0
  local leave=not door and Passage.leaving(p.map,dest.map) or nil
  local stepAt=door and pan+door.open.frames or 0
  local approach=door and walk or ticks
  if p.x==dest.fromX and p.z==dest.fromZ then approach=0 end
  -- The field tasks turn, play the door and finish the step before
  -- fading. A mat exit already starts on the warp, with no step in.
  local lead=door and pan==0 and 9.5 or approach==0 and (turning and 7 or 4) or 0
  local settle=door and 2 or leave=="circle" and (approach>0 and 5.5 or 1.5) or 0
  local self=setmetatable({
    heading=p.dir,dest=dest,foot=foot,tick=-lead,pan=pan,path=path,door=door,
    leave=leave,pale=leave=="light" or nil,x=p.x,z=p.z,map=p.map,
    stepAt=stepAt,approach=approach,fadeAt=stepAt+approach+settle,
  },Threshold)
  depart(self,game)
  return self
end

local function cross(self,game)
  local d,p=self.dest,game.player
  local from=p.map
  -- Present the destination under a full blackout before the first
  -- reveal step, even when several logic updates share a display frame.
  self.tick=self.tick-self.fadeAt-fade
  game.clock:endFrame()
  self.entering,self.wipe=true,nil
  p.map,p.x,p.z,p.y,p.dir=d.map,d.x,d.z,d.y,d.dir
  game:place()
  game.motion=TitleCard.new(game,from,d,self.heading) or self
  if game.motion~=self then return end
  local door=at(game,d.map,d.toX,d.toZ)
  -- Cartridge map loads leave a black interval before the six-tick
  -- reveal. Include its first opaque tick in the measured intervals of
  -- 87 refreshes at home, 94 in Elm's lab and 99 on exiting outdoors.
  local hold=door and 48.5 or self.door and (d.map==61 and 46 or 42.5) or 0
  self.tick=self.tick-hold
  if game.areaTimer then game.areaTimer=game.areaTimer+hold/Movement.rate end
  self.door=door
  self.map=d.map
  self.pale=Passage.arriving(from,d.map)=="light" or nil
  self.arrive=not door and (self.pale and "light" or game.world:tile(d.map,d.toX,d.toZ)%256~=105 and Passage.arriving(from,d.map,d.dir)) or nil
  self.stepAt=door and door.open.frames+1 or self.arrive=="light" and 1 or self.arrive=="down" and 7 or 0
  self.closeAt=self.stepAt+walk
  self.onMat=d.x==d.toX and d.z==d.toZ
  self.finishAt=self.onMat and fade or self.closeAt+(door and door.close.frames or 0)
  if self.arrive and not self.pale then self.finishAt=math.max(12,self.finishAt) end
end

function Threshold:update(game,dt)
  dt=PartnerBall.hold(game,self,dt)
  if not dt then return end
  self.tick=self.tick+dt*Movement.rate
  if not self.entering then
    if (self.door or self.tick>=self.approach) and game.audio and game.audio.leave then game.audio:leave(self.dest.map) end
    depart(self,game)
    if self.tick<self.fadeAt+fade then return end
    cross(self,game)
    if game.motion~=self then return end
  end
  local door=self.door
  self.opacity=1-progress(math.floor(self.tick),fade)
  if self.tick<0 then return end
  self.wipe,self.wiped=self.arrive~="light" and self.arrive or nil,math.floor(self.tick)
  if door then
    if not door.clip then door:play(game,true) end
    -- FadeFunc_09 uncovers both halves of the main screen from the
    -- center, 16 scanlines at each edge per field tick.
    self.shutter=not self.pale and 16*math.max(0,fade-math.floor(self.tick)) or nil
    if self.tick>=self.closeAt then
      if door.clip~=door.close then door:play(game,false) end
      door:seek(self.tick-self.closeAt)
    else door:seek(self.tick) end
  end
  if self.tick>=self.finishAt then game:finishWarp() end
end

-- The camera of the map, base, on the way through.
function Threshold:camera(base)
  local door=self.door
  local still=door and Passage.still(self.map,door.id)
  local tick=math.floor(self.tick)
  if self.entering then
    if still or not door and not self.arrive then return base end
    return Passage.narrow(base,Passage.wider(tick,not self.pale and (door and 7 or 6) or 0))
  end
  if self.path then return tick>0 and Passage.along(base,self.path,tick) or base end
  if self.leave=="circle" then return tick>=self.fadeAt-1.5 and Passage.narrow(base,12) or base end
  local k=math.floor(self.tick-(door and 0 or self.fadeAt))
  if k<0 or still or not door and not self.leave then return base end
  return Passage.narrow(base,Passage.closer(k))
end

-- Where the camera stays while the player walks into a door.
-- src/field/door_transition.c:212
function Threshold:rest()
  if self.door and not self.entering and self.tick>=self.pan and not Passage.still(self.map,self.door.id) then
    return self.x,self.z
  end
end

function Threshold:position(hero)
  local t=self.tick-self.stepAt
  local d=self.dest
  if self.entering then
    if self.onMat then return 1 end
    local f=progress(t,walk)
    hero.x,hero.z=d.toX+(d.x-d.toX)*f,d.toZ+(d.z-d.toZ)*f
    hero.frame=Movement.pose(t,walk,1)
    hero.hidden=t<0
    return f
  end
  -- On a mat no one takes another step before the fade. Keep the
  -- follower on its own tile until the destination is loaded.
  local f=self.approach==0 and 0 or progress(t,self.approach)
  hero.x,hero.z=hero.x+(d.fromX-hero.x)*f,hero.z+(d.fromZ-hero.z)*f
  hero.frame=Movement.pose(t,self.approach,self.foot)
  hero.hidden=self.door and f==1 or self.leave=="light" and self.tick>=self.fadeAt
  if self.runStart and not self.door and t>=0 then hero.runTick=self.runStart+math.min(t,self.approach) end
  return f
end

-- WarpArrowEffect. The original model is one horizontal 16-unit
-- square, two units above the floor, with its point facing south.
local rotations={up=math.pi,down=0,left=math.pi/2,right=-math.pi/2}
function Threshold.drawArrow(hud,game)
  local p,m=game.player,game.motion
  if m and (m.approach~=0 or m.entering) then return end
  if p.frame or game.world:exitDirection(p.map,p.x,p.z)~=p.dir then return end
  if not hud.warpArrow then
    local Nitro=require("src.core.game4.Nitro")
    local set=Nitro.textures(game.cart:member("a/1/0/3",85))
    local tex=set.textureByIndex[0]
    local raw=Nitro.pixels(set,tex,set.paletteByIndex[0])
    local data=love.image.newImageData(tex.width,tex.height,"rgba8",raw)
    hud.warpArrow=love.graphics.newImage(data)
    hud.warpArrow:setFilter("nearest","nearest")
    data:release()
  end
  local angle=(65536-Maps.cameras[game.world:camera(p.map)].angle)*math.pi/32768
  local zoom=game.scene.zoom or 1
  local sin,cos=math.sin(angle),math.cos(angle)
  local view=game.scene.view
  if view and view.tilted then sin,cos=view.sin,view.cos end
  local shift=math.floor((game.time-(game.matTime or 0))*Movement.rate/16)%2
  local g=love.graphics
  g.push()
  g.translate(128,96-2*cos*zoom)
  g.scale(zoom,zoom*sin)
  g.rotate(rotations[p.dir])
  g.draw(hud.warpArrow,0,16+shift*2,0,1,1,8,8)
  g.pop()
end

return Threshold
