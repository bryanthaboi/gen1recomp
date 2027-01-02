local Particles = require("src.core.game4.battle.Particles")
local Motion = require("src.core.game5.battle.Motion")
local Capture = require("src.core.game5.battle.Capture")
local Effects = {}
Effects.__index = Effects

function Effects.new(cart)
  return setmetatable({cart=cart,banks={},balls={}},Effects)
end

local function ticks(age)
  return math.floor(age*60+1e-6)
end

-- SPLUtil_DrawXYPlane uses the resource's polygonY offset as a local
-- pivot. Each Ball's release has one such texture.
local pivots={}
for i,tex in ipairs({3,3,2,2,2,2,4,3,2,2,3,3,2,3,2,2,2,2,2,2,2,2,2,2,2}) do pivots[2+i]={[tex]=1} end
local function projectedGraphics(set,offsets)
  local g=love.graphics
  local function draw(image,quad,x,y,r,sx,sy,ox,oy)
    for i,offset in pairs(offsets) do
      if set.textures[i].image==image then oy=oy*(1+offset) break end
    end
    g.draw(image,quad,x,y,r,sx,sy,ox,oy)
  end
  return setmetatable({draw=draw},{__index=g})
end

-- Unbatched CmdStartParticleEffect calls consume a tick apiece. Keep
-- their launch order separate from the startDelay in each SPL resource.
local launch={[149]={[0]=1},[195]={1}}

local function addCloud(bank,set,i,e)
  local units=4096/172
  local cloud={set=set,e=e,at=e.offset,untilFrame=e.offset+e.life+e.span,
    origin={x=e.x*units,y=e.y*units},ball=e.pull or e.turn}
  bank.clouds[#bank.clouds+1]=cloud
  local group=bank[i].clouds
  group[#group+1]=cloud
end

function Effects:bank(id)
  if self.banks[id] then return self.banks[id] end
  local set=Particles.decode(self.cart:member("a/0/0/6",id))
  local bank={clouds={}}
  if pivots[id] then bank.graphics=projectedGraphics(set,pivots[id]) end
  for i=#set.emitters,0,-1 do
    local e=set.emitters[i]
    bank[i]={clouds={}}
    if launch[id] then e.offset=e.offset+(launch[id][i] or 0) end
    if e.pull then
      e.pull.x=e.pull.x-e.x
      e.pull.y=e.pull.y-e.y
    end
    if id==28 then
      -- Project the three success stars separately in the ground plane.
      e.count,e.radius,e.speed,e.gravity,e.drift,e.y=1,0,0,0,0,0
    end
    addCloud(bank,set,i,e)
    -- In Black the one-tick highlights often use another texture. Give
    -- them their parent's motion and seed, retaining the child palette.
    local core=e.core
    if core and core.tex~=e.tex then
      local tex=set.textures[core.tex]
      local child=setmetatable({tex=core.tex,core=false,frames=false,tint=false,
        color=core.color,scale=e.scale*core.scale,repeatX=tex.wrapX=="mirroredrepeat" and 2 or 1,
        repeatY=tex.wrapY=="mirroredrepeat" and 2 or 1},{__index=e})
      addCloud(bank,set,i,child)
    end
  end
  self.banks[id]=bank
  return bank
end

function Effects:draw(id,age,x,y,scale,only)
  local tick=ticks(age)
  if tick<0 or tick>=120 then return end
  local bank=self:bank(id)
  local anim=only and bank[only] or bank
  -- The flying Ball repeats the eight textures every 16 ticks.
  anim.frame=id>=48 and id<=144 and id%4==0 and math.floor(tick%16*100/16+0.5) or tick
  local g=love.graphics
  g.push()
  g.translate(x,y)
  g.scale(scale,scale)
  Particles.draw(bank.graphics or g,anim)
  g.pop()
end

-- ov094 BTLV_EFFVM_ParticleMotionStep
local function travel(f,x1,y1,x2,y2,arc)
  local phase=math.pi*math.min(1,f)
  local u=(1-math.cos(phase))*0.5
  return x1+(x2-x1)*u,y1+(y2-y1)*u-arc*math.sin(phase)
end

-- BTLV_EFFVM_ResolveParticleKey. The scripts name the effects of the
-- standard Poké Ball (item 4): the release 6, the suction 32, the closing
-- flash 58, the flying Ball 60 and the opening 61. Every Ball has its own.
function Effects.ball(id,ball)
  ball=ball or 4
  if id==6 then return 2+ball end
  if id==32 then return ball==25 and 45 or ball>16 and 32 or 28+ball end
  return id+4*(ball-4)
end

function Effects:sendOut(e,t,x,y,back,ball)
  local age=ticks(t-Motion.release(e))
  if age<0 then
    local flight=t-Motion.throw(e)
    if ticks(flight)<0 or age>=-10 then return end
    -- Member 8 uses a stationary emitter at the rival's platform.
    -- Member 3 sends the partner's Ball from the trainer's hand.
    local bx,by=x,y
    if back then bx,by=travel(flight*60/32,50,90,x,y,29) end
    self:draw(Effects.ball(60,ball),flight,bx,by,back and 0.64 or 0.56)
  else
    self:draw(Effects.ball(6,ball),age/60,x,y,back and 0.62 or 0.56)
  end
end

function Effects:reaction(e,t,x,y,scale,ball)
  if not e or t<0 then return end
  if e.kind=="status" and e.changed then
    self:draw(e.up and 153 or 154,t,x,y+(e.up and 24 or -24),scale)
  elseif e.kind=="level" or e.kind=="heal" then
    self:draw(149,t,x,y,scale)
  elseif e.kind=="critical" then
    self:draw(195,t,x,y,scale*1.2)
  elseif e.kind=="shift" then
    self:draw(Effects.ball(6,ball),t,x,y,scale*0.45)
  end
end

function Effects:capture(b,camera)
  local tick=b.caught and Capture.finish(b.critical)+32 or ticks(b.elapsed)
  if tick<Capture.launch then return end
  local x,ground,width=camera.foeX,camera.foeY,camera.foeW
  if Motion.isMulti(b) then
    local target=(b.effect and b.effect.target) or b.foe
    local slot=Motion.slotCamera(b,target,camera)
    if slot and slot.w>0 then x,ground,width=slot.x,slot.y,slot.w end
  end
  local scale=width/18.6
  -- The last Ball of a stack changes b.ballId before this is over.
  local ballId=b.effect and b.effect.ballId or b.caught and b.foe and b.foe.ball or b.ballId or 4
  local y=ground-46*scale
  if tick<Capture.open then
    local age=tick-Capture.launch
    local bx,by,size=Capture.flight(camera,age)
    self:draw(Effects.ball(60,ballId),age/60,bx,by,size*172/4096)
  elseif tick<Capture.close then
    local age=(tick-Capture.open)/60
    self:draw(Effects.ball(32,ballId),age,x,y,0.5*scale)
    self:draw(Effects.ball(61,ballId),age,x,y,0.9*scale)
  elseif tick<Capture.fall then
    -- Retain the Ball as the closing flash resolves into the CLAct cell.
    local age=tick-Capture.close
    self:draw(Effects.ball(58,ballId),math.min(29,math.floor(age/2))/60,x,y,0.9*scale)
  else
    self.balls=self.balls or {}
    local actor=self.balls[ballId]
    if not actor then
      actor=Capture.actor(self.cart,ballId)
      self.balls[ballId]=actor
    end
    self.ball=actor
    local shakes=b.caught and 3 or b.effect.shakes
    actor(tick,shakes,x,ground,b.critical)
    local age=tick-Capture.finish(b.critical)
    if age>=0 and age<32 and shakes==3 then
      local rise=age*(1.55-age*0.03)
      for i=-1,1 do
        self:draw(28,age/60,x+i*(12+age*0.65),ground-10-rise-4*i*i,1.15)
      end
    end
  end
end

return Effects
