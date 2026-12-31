-- Black's effect scripts load SPL resources from archive 6. These are
-- the CmdLoadParticleResource keys in a/0/6/6 for the early moves. The
-- common effects in a/0/6/7 also select a bank by the kind of Ball.
local Particles = require("src.core.game4.battle.Particles")
local Motion = require("src.core.game5.battle.Motion")
local Capture = require("src.core.game5.battle.Capture")
local Timing = require("src.core.game5.battle.Timing")
local Effects = {}
Effects.__index = Effects

local animations={
  [1]=161,[22]=184,[33]=195,[35]=197,[43]=204,[44]=205,[45]=206,
  [46]=207,[52]=213,[55]=216,[116]=282,[117]=283,[165]=331,[346]=519,
}

function Effects.new(cart)
  return setmetatable({cart=cart,banks={},balls={}},Effects)
end

local function ticks(age)
  return math.floor(age*60+1e-6)
end

-- SPLUtil_DrawXYPlane uses the resource's polygonY offset as a local
-- pivot. A ray expands out from its narrow end and each jaw of Bite is
-- hinged at the opposite edge. The groups below share a pivot by texture.
local pivots={
  [6]={[2]=1},[205]={[2]=-1,[3]=1},[282]={[2]=1},[519]={[2]=1},
}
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
local launch={
  [149]={[0]=1},[161]={1},[184]={1,3},[195]={1},
  [197]={[2]=1,[3]=2,[4]=3},[204]={1,2},[205]={1,2,3,4},
  [206]={1},[207]={1},[282]={1},[283]={1},[331]={1},
}

-- Preserve the local offset of each emitter. The paired jaws of Bite,
-- for example, are separated in Y and pulled towards a shared origin.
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
  anim.frame=id==60 and math.floor(tick%16*100/16+0.5) or tick
  local g=love.graphics
  g.push()
  g.translate(x,y)
  g.scale(scale,scale)
  Particles.draw(bank.graphics or g,anim)
  g.pop()
end

-- ov094 BTLV_EFFVM_ParticleMotionStep. Kind 1 has zero amplitude
-- (Water Gun); kind 2 follows a half ellipse for the Ball throw.
local function travel(f,x1,y1,x2,y2,arc)
  local phase=math.pi*math.min(1,f)
  local u=(1-math.cos(phase))*0.5
  return x1+(x2-x1)*u,y1+(y2-y1)*u-arc*math.sin(phase)
end

-- In a/0/6/6[55], CmdStartParticleEffectOffset + WaitFrames(1)
-- takes three ticks including the wait callback (arm9/vm.c VM_Control).
-- The two splash emitters start as the jet reaches the defender.
local jetTicks={0,3,7,10,13,16,19,23,25,27,31,35,38,42,45}
local function waterGun(view,tick,source,target,scale)
  for _,at in ipairs(jetTicks) do
    local age=tick-at
    if age>=0 and age<30 then
      local x,y=travel(age/30,source.x,source.y,target.x,target.y,0)
      view:draw(216,age/60,x,y,scale,1)
    end
  end
  for i=30,34,4 do view:draw(216,(tick-i)/60,target.x,target.y,scale,0) end
end

function Effects:move(e,t,x,y,scale,source,target)
  local id=Timing.shown(e)
  local bank=animations[id]
  if not bank and e.kind~="hit" then return end
  local age=t-Timing.start(e)
  local tick=ticks(age)
  if tick<0 then return end
  -- The contact flash is projected at the close-up camera's scale.
  if id==33 or id==1 then scale=scale*(e.back and 1.33 or 1.28) end
  if id==55 then
    waterGun(self,tick,source,target,scale)
  elseif id==35 then
    -- Wrap starts a second set of coils after 60 ticks. Emitter 1
    -- belongs to another animation and is omitted by this move.
    for i=0,1 do
      for j=4,0,-1 do
        if j~=1 then self:draw(bank,age-i,x,y,scale,j) end
      end
    end
  elseif id==46 then
    self:draw(bank,age,x,y,scale,0)
    local g=love.graphics
    g.push()
    g.translate(x,y)
    g.rotate(math.atan2(target.y-y,target.x-x))
    self:draw(bank,age,0,0,scale,1)
    g.pop()
  elseif id==117 then
    -- Bide's charging variant uses anchor 9 (attacker), even though
    -- the move is classified as a physical hit in the move table.
    self:draw(bank,age,source.x,source.y,e.back and 0.75 or 1)
  elseif id==346 then
    self:draw(bank,age,x,y,scale*0.5,2)
    self:draw(bank,age,x,y,scale*0.5,1)
    self:draw(bank,age-88/60,target.x,target.y,scale*0.5,0)
  elseif id==165 then
    self:draw(bank,age-50/60,x,y,scale)
    self:draw(bank,age-70/60,x,y,scale)
  else
    if id==43 then y=y-5*scale end
    self:draw(bank or 195,age,x,y,scale)
  end
end

-- BTLV_EFFVM_ResolveParticleKey for a standard Poké Ball (item 4)
-- maps the release to 6, suction to 32 and flying Ball to 60.
function Effects:sendOut(e,t,x,y,back)
  local age=ticks(t-Motion.release(e))
  if age<0 then
    local flight=t-Motion.throw(e)
    if ticks(flight)<0 or age>=-10 then return end
    -- Member 8 uses a stationary emitter at the rival's platform.
    -- Member 3 sends the partner's Ball from the trainer's hand.
    local bx,by=x,y
    if back then bx,by=travel(flight*60/32,50,90,x,y,29) end
    self:draw(60,flight,bx,by,back and 0.64 or 0.56)
  else
    self:draw(6,age/60,x,y,back and 0.62 or 0.56)
  end
end

function Effects:reaction(e,t,x,y,scale)
  if not e or t<0 then return end
  if e.kind=="status" and e.changed then
    self:draw(e.up and 153 or 154,t,x,y+(e.up and 24 or -24),scale)
  elseif e.kind=="level" or e.kind=="heal" then
    self:draw(149,t,x,y,scale)
  elseif e.kind=="critical" then
    self:draw(195,t,x,y,scale*1.2)
  elseif e.kind=="shift" then
    self:draw(6,t,x,y,scale*0.45)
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
  local y=ground-46*scale
  if tick<Capture.open then
    local age=tick-Capture.launch
    local bx,by,size=Capture.flight(camera,age)
    self:draw(60,age/60,bx,by,size*172/4096)
  elseif tick<Capture.close then
    local age=(tick-Capture.open)/60
    self:draw(32,age,x,y,0.5*scale)
    self:draw(61,age,x,y,0.9*scale)
  elseif tick<Capture.fall then
    -- Retain the Ball as the closing flash resolves into the CLAct cell.
    local age=tick-Capture.close
    self:draw(58,math.min(29,math.floor(age/2))/60,x,y,0.9*scale)
  else
    local ballId=(b.effect and b.effect.ballId) or b.ballId or 4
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
