local Art = require("src.core.game5.battle.Art")
local Font = require("src.core.game5.Font")
local Controls = require("src.core.game5.battle.Controls")
local Gauge = require("src.core.game5.battle.Gauge")
local Motion = require("src.core.game5.battle.Motion")
local Timing = require("src.core.game5.battle.Timing")
local Effects = require("src.core.game5.battle.Effects")
local View = {}
View.__index = View

local floor = math.floor
local clamp = Motion.ramp
local white = {1,1,1}

function View.new(cart,battle)
  local self=setmetatable({art=Art.new(cart),font=Font.new(cart),small=Font.new(cart,1),
    medium=Font.new(cart,2),battle=battle,effects=Effects.new(cart)},View)
  self.controls=Controls.new(self,cart)
  return self
end

function View:sprite(...)
  love.graphics.setColor(1,1,1)
  self.art:sprite(...)
end

local function anchor(camera,back)
  if back then return {x=camera.heroX-4,y=camera.heroY-55*camera.heroW/28} end
  return {x=camera.foeX-4,y=camera.foeY-42*camera.foeW/21.86}
end

-- Palette blends operate on the sprite's nontransparent texels only.
local function palette(view,color)
  local g=love.graphics
  if not color or color[4]<=0 then return end
  view.palette=view.palette or g.newShader([[
    extern vec4 tint;
    vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
      vec4 c=Texel(tex,uv)*color;
      return vec4(mix(c.rgb,tint.rgb,tint.a),c.a);
    }
  ]])
  view.palette:send("tint",color)
  g.setShader(view.palette)
end

-- The back trainer is a screen-space sprite. The camera pulls back while
-- the trainer walks on, before sequence 1 begins its five-map throw.
local function sendTrainer(view,b)
  local t=b.elapsed*60
  if t<10 or t>=138 then return end
  local id=b.kind=="tutorial" and "juniper" or b.p.gender=="girl" and "girl" or "boy"
  local x=45-95*(1-clamp((t-10)/20))
  local fade=clamp((t-122)/16)
  love.graphics.setColor(1-fade,1-fade,1-fade,1-fade)
  view.art:sprite(id,x,200,1,math.max(0,t-52)/60,true,true)
end

local function trainer(view,b,camera,speaking)
  local id=b.kind
  if id=="trainer" then
    -- Some special classes have no matching front actor in the archive.
    if b.opponent.class*8+7>=b.cart:archive("a/0/7/2").count then return end
    id="class"..b.opponent.class
  end
  local t=b.elapsed*60
  local x,y,scale=camera.trainerX,camera.trainerY,camera.trainerScale
  if scale<=0 then return end
  local age
  local alpha,light=1,1
  if speaking then
    local f=b.trainerOnStage and 1 or clamp(Motion.trainerTick(b)/16)
    x,y,scale=226+105*(1-f),104,1
    alpha=0.25+0.75*f
    age=b.elapsed
  elseif b.effect.kind=="enter" then
    local f=clamp((t-6)/20)
    x,y=x+15*f,y-14*f
    scale,alpha=scale*(1-0.2*f),1-f
    age=b.age
  else
    light=clamp((t-38)/22)
    age=math.max(0,t-64)/60
  end
  if alpha<=0 then return end
  love.graphics.setColor(0,0,0,0.5*alpha)
  view.art:shadow(id,x,y,scale,age,false,speaking)
  love.graphics.setColor(light,light,light,alpha)
  view.art:sprite(id,x,y,scale,age,false,true,speaking)
end

local function drawActor(view,mon,p,back)
  if p.scale<=0 or p.alpha<=0 then return end
  local g=love.graphics
  if not p.noShadow then
    g.setColor(0,0,0,0.5*p.alpha)
    view.art:shadow(mon.id,p.x,p.ground,p.scale,p.clock,back,nil,p.sx,p.sy)
  end
  g.push("all")
  if p.sx~=1 or p.sy~=1 then
    g.translate(p.x,p.y)
    g.scale(p.sx,p.sy)
    g.translate(-p.x,-p.y)
  end
  palette(view,p.color)
  g.setColor(p.light,p.light,p.light,p.alpha)
  view.art:sprite(mon.id,p.x,p.y,p.scale,p.clock,back,true,nil,p.sink)
  g.pop()
  g.setColor(white)
end

local function creature(view,b,mon,back,compact,camera)
  local e,t=b.effect,b.elapsed
  if back and e and e.kind=="enter" and e.target==b.foe and not e.replacement then return end
  if mon.hp==0 and not (e and e.target==mon) then return end
  if not back and b.caught then return mon.hp end
  local p=Motion.actor(b,mon,back,camera,compact)
  drawActor(view,mon,p,back)
  if e and (e.kind=="enter" or e.kind=="release") and e.target==mon and not e.wild then
    local x,y=p.x,p.ground-p.unit*4
    if e.firstThrow then x,y=125,77
    elseif not back and b.trainer then x,y=185,39 end
    view.effects:sendOut(e,t,x,y,back)
  elseif e and not b.p.noScene and t>=0 then
    local size=back and 1 or 0.75
    local center=anchor(camera,back)
    if e.move and (e.kind=="hit" and e.target==mon or e.kind=="move" and e.source==mon) then
      view.effects:move(e,t,center.x,center.y,size,
        anchor(camera,e.source==b.hero),anchor(camera,e.target==b.hero))
    elseif e.kind=="status" and e.target==mon and e.changed then
      view.effects:draw(e.up and 153 or 154,t,center.x,center.y+(e.up and 24 or -24),size)
    elseif e.kind=="level" and back then
      view.effects:draw(149,t,center.x,center.y,size)
    end
  end
  if p.sink and p.sink>=1 then return end
  if e and e.target==mon then
    if e.kind=="hit" then
      local damage=math.max(0,floor((t-Timing.impact(e,b.p.noScene))*30+1e-6))
      return math.max(mon.hp,e.old-damage)
    elseif e.kind=="heal" then
      return math.ceil(e.old+(mon.hp-e.old)*clamp((t-0.18)/0.38))
    end
  end
  return mon.hp
end

-- The gauges are OBJ layers over the 3D field. Hide both during a move
-- script and restore them before the recipient begins flashing.
local function gauge(view,b,mon,back,hp,compact,time)
  if not hp then return end
  local e,t,age=b.effect,b.elapsed
  if e and e.move and t>=0 and t<Timing.impact(e,b.p.noScene) then return end
  if e and e.kind=="faint" and e.target==mon and t>=34/60 then return end
  if back and (b.caught or e and e.kind=="throw" and t>=0) then return end
  if e and e.kind=="enter" and e.target==mon then
    if e.wild then return end
    age=t-(e.firstThrow and 272/60 or 150/60)
    if e.firstThrow and b.trainer and age<0 then
      if t>=0 and t<166/60 then view.controls:trainerBalls(b,true,t) end
      return
    end
  end
  view.gauge=view.gauge or Gauge.new(b.cart,view.controls,view.medium)
  local flash=e and e.kind=="hit" and e.target==mon and not b.p.noScene
    and (t-Timing.impact(e))*60
  local g=love.graphics
  if flash and flash>=0 and flash<12 then
    g.push("all")
    palette(view,{0.6,0,0,0.48*math.sin(math.pi*flash/12)})
    view.gauge:draw(b,mon,back,compact,hp,time,age)
    g.pop()
  else
    view.gauge:draw(b,mon,back,compact,hp,time,age)
  end
end

local function messageAge(b,e)
  local t=b.elapsed
  if not e then return t end
  if e.kind=="challenge" then return t-Motion.challenge end
  if e.firstThrow then return t<Motion.release(e) and t-Motion.go or -1 end
  if e.wild then return t-80/60 end
  if e.kind=="tutorialFight" then return -1 end
  if e.lead then
    if t<0 or b.p.noScene or e.kind=="throw" then return t+e.lead end
    return -1
  end
  return t
end

-- Keep the camera focused on the current pair during attacks. In a team
-- command phase show the other active positions around that same pair.
local function teammates(view,b,team,focus,back)
  local slot=0
  for _,mon in ipairs(team) do
    if mon~=focus and mon.hp>0 then
      local x=back and 101+slot*38 or 152-slot*38
      local y=back and 123 or 66
      view:sprite(mon.id,x,y,0.54,b.age,back,true)
      love.graphics.setColor(0.05,0.09,0.12,0.95)
      love.graphics.rectangle("fill",x-16,y,32,5)
      love.graphics.setColor(0.17,0.88,0.45)
      love.graphics.rectangle("fill",x-15,y+1,math.max(1,math.floor(30*mon.hp/mon.maxHp)),3)
      slot=slot+1
    end
  end
end

function View:draw(b,time,screen)
  local g=love.graphics
  local e=b.effect
  if screen==2 then return self.controls:lower(b,time) end
  local message=b.mode=="message" or b.mode=="done"
  local compact=not screen and not message
  if compact and b.mode=="party" then return self.controls:party(b.p,b.cursor,time,b:msg(18,9)) end
  local camera=Motion.camera(b,compact)
  self.art:background(b.inside,b.age,camera,b.season,b)
  if e and e.kind=="challenge" then
    trainer(self,b,camera,false)
    if b.elapsed>=Motion.challenge then self.controls:trainerBalls(b,false,b.elapsed-Motion.challenge) end
  else
    if e and e.kind=="enter" and b.trainer and e.target==b.foe and not e.replacement then
      trainer(self,b,camera,false)
      if b.elapsed<0 then self.controls:trainerBalls(b,false) end
    end
    local foeHp=creature(self,b,b.foe,false,compact,camera)
    if Motion.speaking(e) then trainer(self,b,camera,true) end
    if e and e.firstThrow then sendTrainer(self,b) end
    local heroHp=creature(self,b,b.hero,true,compact,camera)
    if b.allies and not message then
      teammates(self,b,b.enemies,b.foe,false)
      teammates(self,b,b.allies,b.hero,true)
    end
    if b.caught or e and e.kind=="throw" and b.elapsed>=0 then self.effects:capture(b,camera) end
    gauge(self,b,b.foe,false,foeHp,false,time)
    gauge(self,b,b.hero,true,heroHp,compact,time)
  end
  if message then
    local age=messageAge(b,e)
    if b.mode=="done" or e and e.kind=="stats" then self.controls:message(b.message,true)
    elseif age>=0 then
      local alpha=1
      if e and e.kind=="challenge" then
        alpha=clamp(((Motion.duration(e)-b.elapsed)*60-6)/6)
      elseif e and e.kind=="enter" and e.lead then
        alpha=clamp(-b.elapsed*60/6)
      end
      self.controls:message(b.message,true,age,alpha)
    end
    if e and e.kind=="stats" then self.controls:stats(b,e) end
  elseif screen==1 then
    self.controls:message(b:msg(15,69,b:label(b.hero)),true)
  elseif b.picks then
    self.controls:targets(b,false)
  elseif b.mode=="commands" then
    self.controls:commands(b)
  elseif b.mode=="bag" then
    self.controls:bag(b)
  elseif b.script then
    self.controls:moves(b)
  end
  g.setColor(white)
end

return View
