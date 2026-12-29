local DSHooks = require("src.mods.DSHooks")
local BattleParty=require("src.core.game5.battle.BattleParty")
local Art = require("src.core.game5.battle.Art")
local Camera = require("src.core.game5.battle.Camera")
local Font = require("src.core.game5.Font")
local Controls = require("src.core.game5.battle.Controls")
local Gauge = require("src.core.game5.battle.Gauge")
local Motion = require("src.core.game5.battle.Motion")
local Timing = require("src.core.game5.battle.Timing")
local Message = require("src.core.game5.battle.Message")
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

function View:lean(...) return self.art:lean(...) end

function View:still(...)
  love.graphics.setColor(1,1,1)
  self.art:still(...)
end

local function slotAnchor(b,mon,camera,back)
  if Motion.isMulti(b) and mon then
    local s=Motion.slotCamera(b,mon,camera)
    if s then
      if s.back then return {x=s.x-4,y=s.y-55*s.w/28} end
      return {x=s.x-4,y=s.y-42*s.w/21.86}
    end
  end
  if back then return {x=camera.heroX-4,y=camera.heroY-55*camera.heroW/28} end
  return {x=camera.foeX-4,y=camera.foeY-42*camera.foeW/21.86}
end

local function isTargeted(e,mon)
  if not e or not mon then return false end
  if e.target==mon then return true end
  if e.targets then
    for _,t in ipairs(e.targets) do if t==mon then return true end end
  end
  return false
end

local function targetHighlight(x,y,unit,time)
  local g=love.graphics
  local pulse=0.65+0.35*math.sin((time or 0)*10)
  local half=math.max(14,math.floor(unit*1.2))
  local top=y-math.max(24,math.floor(unit*2.2))
  g.setColor(1,0.88,0.22,pulse)
  g.rectangle("line",x-half,top,half*2,math.max(18,y-top+2))
  g.setColor(1,1,1,1)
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

local function trainerId(b,who)
  if not who then
    local id=b.kind
    if id=="trainer" then
      local cls=b.opponent and b.opponent.class
      if not cls then return nil end
      id="class"..cls
    end
    return Art.hasTrainer(b.cart,id) and id or nil
  end
  local id="class"..tostring(who.class)
  return Art.hasTrainer(b.cart,id) and id or nil
end

local function drawTrainerActor(view,id,x,y,scale,age,alpha,light,speaking)
  if not id or scale<=0 or alpha<=0 then return end
  love.graphics.setColor(0,0,0,0.5*alpha)
  view.art:shadow(id,x,y,scale,age,false,speaking,nil,nil,scale*16/1.1875)
  love.graphics.setColor(light,light,light,alpha)
  view.art:sprite(id,x,y,scale,age,false,true,speaking)
end

local function trainer(view,b,camera,speaking)
  local paired=not speaking and b.partner~=nil and b.opponent~=nil
  local t=b.elapsed*60
  if speaking then
    local who=b.opponent
    if b.partner and b.trainer==b:owner(b.partner) then who=b.partner end
    local id=b.kind=="trainer" and trainerId(b,who) or trainerId(b)
    if not id then return end
    local f=b.trainerOnStage and 1 or clamp(Motion.trainerTick(b)/16)
    drawTrainerActor(view,id,226+105*(1-f),104,1,b.elapsed,0.25+0.75*f,1,true)
    return
  end
  local spots=Camera.trainers(camera,paired)
  local ids=paired and {trainerId(b,b.opponent),trainerId(b,b.partner)} or {trainerId(b)}
  for i,spot in ipairs(spots) do
    local id=ids[i]
    if id and spot.scale>0 then
      local x,y,scale=spot.x,spot.y,spot.scale
      local age,alpha,light
      if b.effect and b.effect.kind=="enter" then
        local f=clamp((t-6)/20)
        x,y=x+15*f,y-14*f
        scale,alpha,light=scale*(1-0.2*f),1-f,1
        age=b.age
      else
        alpha,light=1,clamp((t-38)/22)
        age=math.max(0,t-64)/60
      end
      drawTrainerActor(view,id,x,y,scale,age,alpha,light,false)
    end
  end
end

local function drawActor(view,mon,p,back)
  if p.scale<=0 or p.alpha<=0 then return end
  local g=love.graphics
  if not p.noShadow then
    g.setColor(0,0,0,0.5*p.alpha)
    view.art:shadow(mon,p.x,p.ground,p.scale,p.clock,back,nil,p.sx,p.sy,p.unit)
  end
  g.push("all")
  if p.sx~=1 or p.sy~=1 then
    g.translate(p.x,p.y)
    g.scale(p.sx,p.sy)
    g.translate(-p.x,-p.y)
  end
  palette(view,p.color)
  g.setColor(p.light,p.light,p.light,p.alpha)
  view.art:sprite(mon,p.x,p.y,p.scale,p.clock,back,true,nil,p.sink,nil,"battle")
  g.pop()
  g.setColor(white)
end

local function creature(view,b,mon,back,compact,camera,slotIndex,slotCount)
  local e,t=b.effect,b.elapsed
  if back and e and e.kind=="enter" and e.target==b.foe and not e.replacement then return end
  if b.fallen and b.fallen[mon] and not (e and isTargeted(e,mon)) then return end
  if not back and b.caught and mon==b.foe then return mon.hp end
  local p=Motion.actor(b,mon,back,camera,compact,slotIndex,slotCount)
  drawActor(view,mon,p,back)
  local targeted=e and isTargeted(e,mon)
  if e and (e.kind=="enter" or e.kind=="release") and targeted and not e.wild then
    local x,y=p.x,p.ground-p.unit*4
    if e.firstThrow and not e.targets then x,y=125,77
    elseif not back and b.trainer and not Motion.isMulti(b) then x,y=185,39 end
    view.effects:sendOut(e,t-Motion.lag(e,mon),x,y,back)
  elseif e and not b.p.noScene and not e.follow and t>=0 then
    local size=back and 1 or 0.75
    local center=slotAnchor(b,mon,camera,back)
    if e.move and (e.kind=="hit" and targeted or e.kind=="move" and e.source==mon) then
      local srcBack=Motion.slotOf(b,e.source)
      local dstBack=Motion.slotOf(b,mon)
      view.effects:move(e,t,center.x,center.y,size,
        slotAnchor(b,e.source,camera,srcBack~=nil and srcBack or e.source==b.hero),
        slotAnchor(b,mon,camera,dstBack~=nil and dstBack or mon==b.hero))
    elseif (e.kind=="status" and targeted and e.changed)
        or (e.kind=="heal" and targeted)
        or (e.kind=="critical" and targeted)
        or (e.kind=="level" and back and (not e.target or e.target==mon))
        or ((e.kind=="shift" or e.kind=="rotate") and (e.source==mon or e.target==mon)) then
      view.effects:reaction(e,t,center.x,center.y,size)
    end
  end
  if p.sink and p.sink>=1 then return end
  if e and targeted then
    if e.kind=="hit" then
      local old=(e.olds and e.olds[mon]) or e.old or mon.hp
      return Gauge.drained(mon,old,floor((t-Timing.impact(e,b.p.noScene))*60+1e-6)),p
    elseif e.kind=="heal" or e.kind=="drain" then
      local old=(e.olds and e.olds[mon]) or e.old or mon.hp
      return Gauge.drained(mon,old,floor(t*60+1e-6)),p
    end
  end
  return mon.hp,p
end

-- The gauges are OBJ layers over the 3D field. Hide both during a move
-- script and restore them before the recipient begins flashing.
local function gauge(view,b,mon,back,hp,compact,time)
  if not hp then return end
  local e,t,age=b.effect,b.elapsed
  if e and e.move and t>=0 and t<Timing.impact(e,b.p.noScene) then return end
  if e and e.kind=="faint" and e.target==mon and t>=0 then return end
  if back and (b.caught or e and e.kind=="throw" and t>=0) then return end
  if e and e.kind=="enter" and isTargeted(e,mon) then
    if e.wild then return end
    age=t-Motion.panel(e)
    if e.firstThrow and b.trainer and age<0 then
      if t>=0 and t<166/60 then view.controls:trainerBalls(b,true,t) end
      return
    end
  end
  view.gauge=view.gauge or Gauge.new(b.cart,view.controls,view.medium)
  local flash=e and e.kind=="hit" and isTargeted(e,mon) and not b.p.noScene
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
  if b.message=="" or e and e.again then return -1 end
  if not e then return Message.look(b) end
  if e.kind=="challenge" then return t-Motion.challenge end
  if e.firstThrow then return t<Motion.release(e) and t-Motion.go or -1 end
  if e.wild then return t-80/60 end
  if e.kind=="tutorialFight" then return -1 end
  return Message.look(b)
end

-- Compact HP strip for additional active combatants in doubles, triples and
-- rotation so every live ally and opponent remains readable during both
-- commands and attack/reaction animations without colliding with primary gauges.
local function miniGauge(view,b,mon,hp,p,back)
  if not hp or not p or p.scale<=0 or p.alpha<=0 then return end
  local e,t=b.effect,b.elapsed
  if e and e.move and t>=0 and t<Timing.impact(e,b.p.noScene) then return end
  if e and isTargeted(e,mon) and (e.kind=="faint" and t>=0
    or e.kind=="enter" and (e.wild or t<Motion.panel(e))) then return end
  local g=love.graphics
  local x=math.max(22,math.min(234,floor(p.x+0.5)))
  local limit=back and 136 or 92
  if back and b.mode=="commands" then limit=129 end
  local y=math.max(6,math.min(limit,floor(p.ground+(back and -2 or 2))))
  local frac=mon.maxHp>0 and math.max(0,math.min(1,hp/mon.maxHp)) or 0
  g.setColor(0.05,0.09,0.12,0.92)
  g.rectangle("fill",x-20,y,40,12)
  g.setColor(back and {0.2,0.55,0.85,0.9} or {0.75,0.22,0.25,0.9})
  g.rectangle("line",x-20,y,40,12)
  view.small:draw(b:label(mon):sub(1,7),x-18,y+1,{color=white,shadow={0,0,0}})
  g.setColor(0.15,0.18,0.22,0.95)
  g.rectangle("fill",x-18,y+8,36,3)
  g.setColor(frac<=0.2 and {0.95,0.25,0.35} or frac<=0.5 and {0.95,0.8,0.2} or {0.17,0.88,0.45})
  g.rectangle("fill",x-18,y+8,math.max(hp>0 and 1 or 0,floor(36*frac)),3)
  g.setColor(white)
end

local function aimed(b,mon)
  for _,one in ipairs(b.picks) do if one==mon then return true end end
end

local function drawTeam(view,b,team,back,compact,camera,time)
  local list,fmt={},b.format or 0
  local count=fmt==2 and 3 or #team
  for i,mon in ipairs(team) do
    local lane=(b.lanes and b.lanes[mon]) or i
    local slot=Camera.slot(camera,back,lane,count,fmt)
    list[#list+1]={mon=mon,lane=lane,count=count,depth=slot.w}
  end
  -- Farther combatants (smaller projected unit) draw behind closer ones.
  table.sort(list,function(a,c)
    if a.depth~=c.depth then return a.depth<c.depth end
    return a.lane<c.lane
  end)
  local selected=b.picks and b.picks[b.cursor]
  local selectedMon=type(selected)=="table" and (selected.hp and selected or selected.mon) or nil
  local focusHp,extras=nil,{}
  local focus=back and b.hero or b.foe
  for _,item in ipairs(list) do
    local hp,pose=creature(view,b,item.mon,back,compact,camera,item.lane,item.count)
    if (selectedMon==item.mon or b.whole and aimed(b,item.mon)) and pose and pose.scale>0 then
      targetHighlight(pose.x,pose.ground,pose.unit,time)
    end
    if item.mon==focus then focusHp=hp
    elseif hp then extras[#extras+1]={mon=item.mon,hp=hp,pose=pose} end
  end
  return focusHp,extras
end

local function drawScreen(self,b,time,screen)
  local g=love.graphics
  local e=b.effect
  if screen==2 then return self.controls:lower(b,time) end
  local message=b.mode=="message" or b.mode=="done" or b.mode=="wait"
  local compact=not screen and not message
  if compact and BattleParty.owns(b.mode) then return BattleParty.draw(self.controls,b,time) end
  if compact and b.mode=="bag" then return self.controls:bag(b) end
  local camera=Motion.camera(b,compact)
  self.art:background(b,b.age,camera)
  if e and e.kind=="challenge" then
    trainer(self,b,camera,false)
    if b.elapsed>=Motion.challenge then self.controls:trainerBalls(b,false,b.elapsed-Motion.challenge) end
  else
    if e and e.kind=="enter" and b.trainer and e.target==b.foe and not e.replacement then
      trainer(self,b,camera,false)
      if b.elapsed<0 then self.controls:trainerBalls(b,false) end
    end
    local multi=Motion.isMulti(b) and b.allies and b.enemies
    local foeHp,heroHp,enemyExtras,allyExtras
    if multi then
      foeHp,enemyExtras=drawTeam(self,b,b.enemies,false,compact,camera,time)
      if Motion.speaking(e) then trainer(self,b,camera,true) end
      if e and e.firstThrow then sendTrainer(self,b) end
      heroHp,allyExtras=drawTeam(self,b,b.allies,true,compact,camera,time)
    else
      foeHp=creature(self,b,b.foe,false,compact,camera)
      if Motion.speaking(e) then trainer(self,b,camera,true) end
      if e and e.firstThrow then sendTrainer(self,b) end
      heroHp=creature(self,b,b.hero,true,compact,camera)
    end
    if b.caught or e and e.kind=="throw" and b.elapsed>=0 then self.effects:capture(b,camera) end
    local panels=DSHooks.statusVisible(b)
    if panels and enemyExtras then
      for _,row in ipairs(enemyExtras) do miniGauge(self,b,row.mon,row.hp,row.pose,false) end
    end
    if panels and allyExtras then
      for _,row in ipairs(allyExtras) do miniGauge(self,b,row.mon,row.hp,row.pose,true) end
    end
    if panels then
      gauge(self,b,b.foe,false,foeHp,false,time)
      gauge(self,b,b.hero,true,heroHp,compact,time)
    end
  end
  if not DSHooks.bottomVisible(b) then
    g.setColor(white)
    return
  end
  if message then
    local age,shown=messageAge(b,e)
    if b.mode=="done" or e and e.kind=="stats" then self.controls:message(b.message,true)
    elseif age>=0 or shown and shown>0 then
      local alpha=shown or 1
      if e and e.kind=="challenge" then
        alpha=clamp(((Motion.duration(e)-b.elapsed)*60-6)/6)
      end
      self.controls:message(b.message,true,age,alpha)
    end
    if e and e.kind=="stats" then self.controls:stats(b,e) end
  elseif b.mode=="ask" then
    self.controls:message(b.question,true,b.elapsed)
    if not screen then self.controls:answers(b,false) end
  elseif screen==1 then
    self.controls:message(b:msg(15,69,b:label(b.hero)),true)
  elseif b.mode=="target" then
    self.controls:targets(b,false)
  elseif b.mode=="commands" then
    self.controls:commands(b)
  elseif b.script then
    self.controls:moves(b)
  end
  g.setColor(white)
end

function View:draw(b,time,screen)
  drawScreen(self,b,time,screen)
  if screen~=1 and b.tape and b.tape.playing then self.controls:quit() end
  if screen~=2 and b.duel then self.controls:clock(b) end
  if screen~=2 then DSHooks.overlay(b) end
end

return View
