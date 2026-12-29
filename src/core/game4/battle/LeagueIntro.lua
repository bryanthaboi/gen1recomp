-- The Elite Four's and Lance's battles begin with the player and the
-- opponent sliding in from both sides (encounter_effect_leaders.c), over a
-- still picture of the room. Numbers are DS pixels and field updates.
local Animation=require("src.import.gen5.Animation")
local Art=require("src.core.game4.UiArt")
local Font=require("src.core.game4.Font")
local Movement=require("src.core.game4.field.Movement")
local Particles=require("src.core.game4.battle.Particles")
local Intro={}
Intro.__index=Intro
local floor,min=math.floor,math.min
local path="a/1/0/9"

-- By trainer class: the first of four files of the portrait, the colors of
-- the bands behind both portraits, and how long they shake.
local opponents={[87]={131,47,32},[89]={135,51,32},[112]={139,52,32},[88]={143,53,32},[86]={147,54,9}}
local plates,versus={48,49,50},{60,61,62}
-- Brightness over the flash. The lower screen turns white meanwhile.
local flash={0,0,0,5,10,16,16,16,11,6,0,0}

-- EncounterEffectQuadInterp: a start speed that evens out to reach the end.
local function ease(from,to,speed,n)
  local bend=(to-from-speed*n)/(n*n)
  return function(f) return from+speed*f+bend*f*f end
end

local function emitters(self,member)
  local ok,set=pcall(function() return Particles.decode(self.game.cart:member(path,member)) end)
  local burst={frame=0,clouds={},length=0}
  if not ok then return burst end
  -- The newest emitter is drawn first, as in every particle system.
  for i=#set.emitters,0,-1 do
    local e=set.emitters[i]
    local last=e.offset+e.span+e.life
    burst.clouds[#burst.clouds+1]={set=set,e=e,at=e.offset,origin={x=128,y=96},untilFrame=last}
    burst.length=math.max(burst.length,last)
  end
  return burst
end

-- Three copies of the VS sign shrink onto the last one, three updates apart.
local function sign(self)
  local v=self.versus
  local done=v.count==4
  if not done then
    v.timer=v.timer-1
    if v.timer<=0 then v.timer,v.count=3,v.count+1 end
  end
  for i=1,v.count do
    local f=v.ages[i]
    v.scales[i]=i==4 and 1 or f<6 and 2-f/6 or nil
    if f<6 then done=false end
    v.ages[i]=min(6,f+1)
  end
  return done
end

-- One pass of the effect, a field update at a time.
local function play(self,shake)
  local step=coroutine.yield
  for _=1,3 do step() end
  for i,white in ipairs(flash) do
    self.white,self.below=white,min(16,2*(i-1))
    step()
  end
  step()
  self.shown,self.dark=true,true
  self.ally,self.foe={x=-128,y=92},{x=384,y=92}
  step()
  local left,right=ease(-128,56,80,6),ease(384,200,-80,6)
  for f=0,6 do
    if f==2 then self.front,self.named=emitters(self,151),true end
    if f>2 then sign(self) end
    self.ally.x,self.foe.x=left(f),right(f)
    step()
  end
  repeat
    local ready=sign(self) and self.front.frame>=self.front.length
    step()
  until ready
  self.front=nil
  for f=0,3 do self.white=floor(16*f/3); if f<3 then step() end end
  self.dark,self.glow=false,0
  step()
  self.back=emitters(self,152)
  step()
  for f=0,6 do self.white=16-floor(16*f/6); step() end
  for _=1,9 do step() end
  local ax,ay,fx,fy=self.ally.x,self.ally.y,self.foe.x,self.foe.y
  for f=0,shake do
    local v=-2*f*f/(shake*shake)
    if floor((f+1)/2)%2==1 then v=-v end
    self.ally.x,self.ally.y,self.foe.x,self.foe.y=ax+v,ay+v,fx-v,fy-v
    step()
  end
  self.named=false
  ax,ay,fx,fy=self.ally.x,self.ally.y,self.foe.x,self.foe.y
  local away=ease(0,192,24,16)
  for f=0,8 do
    self.white=2*f
    self.ally.x,self.ally.y,self.foe.x,self.foe.y=ax-away(f),ay-away(f),fx+away(f),fy+away(f)
    step()
  end
end

-- nil for everybody else.
function Intro.new(game,trainer,snapshot)
  local who=opponents[trainer.class]
  if not who then return end
  local self=setmetatable({game=game,name=trainer.name,who=who,tick=0,
    image=snapshot(game.canvas),lower=game.dualScreen and snapshot(game.bottom),
    white=0,below=0,cells={},
    versus={timer=0,count=0,ages={0,0,0,0},scales={}}},Intro)
  self.run=coroutine.create(play)
  return self
end

function Intro:update(dt)
  self.tick=self.tick+dt*Movement.rate
  while self.tick>=1-1e-6 do
    self.tick=self.tick-1
    for _,burst in pairs({self.front or false,self.back or false}) do
      if burst then burst.frame=burst.frame+1 end
    end
    if self.glow then self.glow=self.glow+2 end
    assert(coroutine.resume(self.run,self,self.who[3]))
    if coroutine.status(self.run)=="dead" then
      for _,image in pairs({self.image or false,self.lower or false}) do if image then image:release() end end
      self.image,self.lower=nil,nil
      return true
    end
  end
  return false
end

function Intro:cell(colors,files,index)
  local key=colors*32+index
  self.cells[key]=self.cells[key] or Art.cell(self.game.cart,path,files[1],files[2],index,colors)
  return self.cells[key]
end

function Intro:portrait(first,at)
  local g=love.graphics
  local shade=self.dark and 2/16 or 1
  g.setColor(shade,shade,shade)
  self:cell(first,{first+1,first+2},0)(floor(at.x),floor(at.y))
  g.setColor(1,1,1)
end

function Intro:plate(sequence,x,y)
  local cart=self.game.cart
  self.shine=self.shine or assert(Animation.nanr(Art.member(cart,path,plates[3])))
  local frame=Animation.frame(self.shine,sequence,self.glow or 0)
  self:cell(self.who[2],plates,frame.cell_id)(floor(x),floor(y))
end

local function cover(g,white)
  if white<=0 then return end
  g.setColor(1,1,1,white/16)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1,1)
end

function Intro:draw()
  if not self.image then return end
  local g=love.graphics
  g.push("all")
  g.setColor(1,1,1,1)
  if self.lower then
    self.game:screen(2)
    g.draw(self.lower,0,0)
    g.push();g.scale(2);cover(g,self.below);g.pop()
    self.game:screen(1)
  end
  g.draw(self.image,0,0)
  g.scale(2)
  -- Paint the bands' 24 colorings one by one before they are needed.
  self.painted=self.painted or 0
  if self.painted<24 then self:cell(self.who[2],plates,self.painted);self.painted=self.painted+1 end
  if self.back then Particles.draw(g,self.back) end
  if self.shown then
    local a,b=self.ally,self.foe
    self:plate(1,b.x-16,b.y+4)
    self:plate(0,a.x+16,a.y+4)
    self:portrait(self.who[1],b)
    self:portrait(self.game.player.sprite==97 and 211 or 207,a)
  end
  if self.named then
    self.font=self.font or Font.new(self.game.cart,0)
    self.font:draw(self.name,168,104,{color={1,1,1},shadow={74/255,82/255,82/255}})
  end
  if self.front then Particles.draw(g,self.front) end
  for i=4,1,-1 do
    local scale=self.versus.scales[i]
    if scale then
      g.push()
      g.translate(128,96);g.scale(scale)
      self:cell(59,versus,i==4 and 0 or 1)(0,0)
      g.pop()
    end
  end
  cover(g,self.white)
  g.pop()
end

return Intro
