-- The teams of Block Smash: the own Pokémon at the stack and the two that
-- wait, the other teams above it, and how those play
-- (pokeathlon_block_smash_teams.c).
local Binary=require("src.import.gen5.Binary")
local Kit=require("src.core.game4.dex.Kit")
local Data=require("src.core.game4.pokeathlon.Data")
local Mons=require("src.core.game4.pokeathlon.Mons")
local Sprite=require("src.core.game4.pokeathlon.events.BlockSmashSprite")
local Course -- loaded late, it loads the events
local floor=math.floor
local Teams={}
local sounds={smoke=2228,throw=2229,open=2230,tired=2192,full=2239,charge=2240}
-- What a hit costs, by the frames since the one before.
local costs={[0]=0,4,4,4,3,3,3,2,2,2}
local function rounded(v) return v<0 and math.ceil(v) or floor(v) end
local function count(self,member,name) Course.count(self.course,self.team,member,name) end

-- ------- strength

-- Power, stamina and the kind of the weak spot, from the stars.
function Teams.members(ui,course,team)
  Course=Course or require("src.core.game4.pokeathlon.Course")
  local r,out=Binary.reader(ui.cart:member("a/1/7/0",5)),{}
  local function row(n,star) return r.u32((n*5+star)*4) end
  for i,mon in ipairs(course.teams[team].mons) do
    out[i]={power=row(0,mon.stats[Data.power]),most=row(1,mon.stats[Data.skill]),kind=row(2,mon.stats[Data.speed])}
    out[i].stamina=out[i].most
  end
  return out
end
-- Those who wait get 5 back every second, the one at the stack 8 every two.
local function rest(members,frames,active)
  if frames==0 then return end
  for i,m in ipairs(members) do
    if m.stamina<m.most then
      if i==active then m.stamina=m.stamina+(frames%60==0 and 8 or 0)
      elseif frames%30==0 then m.stamina=m.stamina+5 end
      m.stamina=math.min(m.most,m.stamina)
    end
  end
end
local function tire(member,since) member.stamina=math.max(0,member.stamina-costs[since]) end
-- Below 40 percent the marks of tiredness show, faster with less left.
local function tired(sprite,stamina,most)
  local percent=floor(floor(stamina*4096/most+.5)*100/4096)
  if percent>40 then return false end
  sprite.speed=floor((100-percent)*2*4096/100)/4096
  return true
end
-- The glow from a gauge of 50 on, faster the fuller it is.
local function glow(ui,sprite,gauge,loud)
  sprite.speed=math.max(2457,floor((gauge-50)*4096/10))/4096
  sprite:keep(17)
  if loud and not sprite.shown then ui:effect(sounds.charge) end
  sprite.shown=true
end

-- ------- the own team

local Own={}
Own.__index=Own
Teams.Own=Own

function Own.new(ui,course,main,sub)
  local sheet=ui:sprites("a/2/3/2",15,16,17,18)
  local self=setmetatable({ui=ui,course=course,team=1,kit=Kit.new(ui.cart,ui),mode="ready",active=1,age=0,frames=0,
    gauge=0,gaugeAge=0,members=Teams.members(ui,course,1),
    body=Sprite.new(sheet,136,112,0),aura=Sprite.new(main,136,112,17,true),sweat=Sprite.new(main,136,88,24,true),
    smoke=Sprite.new(main,136,112,15,true),ball=Sprite.new(main,136,112,27,true)},Own)
  self.body.member=1
  -- The next one waits below, the last one above it.
  self.upper={x=40,y=48,member=3,sweat=Sprite.new(sub,40,24,17,true)}
  self.lower={x=40,y=136,member=2,sweat=Sprite.new(sub,40,112,17,true)}
  return self
end

function Own:canSwitch() return self.mode=="ready" or self.mode=="hit" end
function Own:canHit() return self.mode=="ready" or self.mode=="hit" and self.age>=2 end
function Own:member() return self.members[self.active] end

local function emptied(self)
  self.full,self.gaugeAge,self.gauge=false,0,0
  self:member().stamina=10
  self.aura.shown=false
end
function Own:enter(mode)
  if mode=="exhausted" then
    count(self,self.active,"failures")
    self:member().stamina,self.frames=0,0
  elseif mode=="switch" then
    count(self,self.active,"switches")
    self.since=0
    self.gauge=math.max(0,self.gauge-10)
    if self.full then emptied(self) end
    self.active=self.active%3+1
  end
  self.mode,self.stage,self.age=mode,1,0
end

-- Smoke, the ball goes up, those who wait move down by one, and the next one
-- comes out of the ball.
local steps={
  function(self)
    self.smoke:restart();self.smoke.shown=true
    self.ui:effect(sounds.smoke)
    return true
  end,
  function(self)
    self.since=self.since+1
    if self.since<2 then return end
    self.ball:restart()
    self.ball.moving,self.ball.shown=false,true
    self.body.shown,self.aura.shown,self.sweat.shown=false,false,false
    self.since=0
    return true
  end,
  function(self)
    local ball,lower=self.ball,self.lower
    local step=rounded((-64-ball.y)/4)
    if ball.y<=-52 or step==0 then
      lower.member,lower.x,lower.y=(self.active+1)%3+1,40,-40
      return true
    end
    ball.y=ball.y+step
    lower.y=math.min(216,lower.y+floor(math.abs(272-lower.y)/4))
  end,
  function(self)
    local upper,lower=self.upper,self.lower
    if upper.y<136 then
      local step=math.max(1,floor((136-upper.y)/2))
      upper.y,lower.y=upper.y+step,lower.y+step
    end
    self.since=self.since+1
    if self.since<4 then return end
    self.upper,self.lower=lower,upper
    self.upper.y,self.lower.y=48,136
    self.ball.x,self.ball.y=136,-8
    self.ui:effect(sounds.throw)
    self.since=0
    return true
  end,
  function(self)
    local ball=self.ball
    ball.y=ball.y+floor(math.abs(-24-ball.y)/2)+2
    if ball.y<112 then return end
    self.ui:effect(sounds.open)
    ball.x,ball.y,ball.moving=136,112,true
    self.smoke:restart()
    return true
  end,
  function(self)
    self.since=self.since+1
    if self.since<2 then return end
    self.ball.shown=false
    self.body.member,self.body.shown=self.active,true
    self.since=0
    return true
  end,
}
local modes={}
function modes:ready(dropping) if not dropping and not self.body:active() then self.body:play(1) end end
function modes:hit()
  self.age=self.age+1
  if self.age>=10 then self:enter("ready") end
end
function modes:exhausted() if self:member().stamina>=8 then self:enter("ready") end end
function modes:switch()
  if not steps[self.stage] then return self:enter("ready") end
  if steps[self.stage](self) then self.stage=self.stage+1 end
end

local function gauge(self)
  if self.mode=="switch" then return end
  if self.full then
    self.gaugeAge=self.gaugeAge+1
    if self.gaugeAge>=90 then emptied(self) end
  elseif self.gauge>0 then
    self.gaugeAge=self.gaugeAge+1
    if self.gaugeAge>=2 then self.gaugeAge,self.gauge=0,self.gauge-1 end
    if self.gauge>=50 then glow(self.ui,self.aura,self.gauge,true) end
  else self.aura.shown=false end
end
local function marks(self)
  if self.mode=="switch" then return end
  self.isTired=false
  for i,m in ipairs(self.members) do
    local own=i==self.active
    local sprite=own and self.sweat or (i==self.active%3+1 and self.lower or self.upper).sweat
    if m.stamina==0 then
      sprite:keep(26)
      sprite.shown=true
      if not self.ui:playing(sounds.tired) then self.ui:effect(sounds.tired) end
    elseif tired(sprite,m.stamina,m.most) then
      sprite:keep(own and 24 or 17)
      sprite.shown=true
      if own then self.isTired=true end
    else sprite.shown,sprite.speed=false,1 end
  end
end

function Own:tick(dropping)
  modes[self.mode](self,dropping)
  if not dropping then gauge(self) end
  marks(self)
  rest(self.members,self.frames,self.active)
  self.frames=self.frames+1
  if self.body:active() then
    local x,y=self.body:place()
    self.aura.x,self.aura.y,self.sweat.x,self.sweat.y=x,y,x,y-24
  end
end

function Own:struck(spot)
  if self.mode=="hit" then
    tire(self:member(),self.age)
    if self:member().stamina==0 then return self:enter("exhausted") end
  end
  if not self.full then
    if spot then self.gauge=math.min(100,self.gauge+30) end
    if self.gauge>=100 then
      self.full,self.gaugeAge,self.aura.speed=true,0,1
      self.aura:play(16)
      self.ui:effect(sounds.full)
    end
  end
  self.body:play(2)
  count(self,self.active,"tackles")
  self:enter("hit")
end

function Own:step()
  for _,s in ipairs({self.body,self.aura,self.sweat,self.smoke,self.ball,self.upper.sweat,self.lower.sweat}) do s:step() end
end
local function picture(self,member,x,y)
  local mon=self.course.teams[1].mons[member]
  love.graphics.draw(self.kit:picture(mon.species,mon.form,false,mon.gender==1,mon.shiny,nil,mon.pid),x-40,y-40)
end
function Own:drawBody()
  if self.body.shown then picture(self,self.body.member,self.body:place()) end
end
function Own:drawMarks()
  self.aura:draw();self.sweat:draw();self.ball:draw();self.smoke:draw()
end
function Own:drawWaiting()
  for _,w in ipairs({self.lower,self.upper}) do picture(self,w.member,w.x,w.y) end
  for _,w in ipairs({self.lower,self.upper}) do w.sweat.x,w.sweat.y=w.x,w.y-24;w.sweat:draw() end
end

-- ------- the other teams as the player sees them

local Rival={}
Rival.__index=Rival
Teams.Rival=Rival

function Rival.new(ui,course,team,main)
  local x=(team-2)*64+72
  local self=setmetatable({ui=ui,team=team,x=x,active=1,shown=1,score=0,mons={},most={},
    pile=Sprite.new(main,x,56,12),falling=Sprite.new(main,x,56,5,true),sweat=Sprite.new(main,x,40,24,true),
    aura=Sprite.new(main,x,40,16,true),smoke=Sprite.new(main,x,40,14,true),ball=Sprite.new(main,x,40,27,true)},Rival)
  self.aura.look={speed=1,scale=.7}
  for i,m in ipairs(Teams.members(ui,course,team)) do
    self.most[i],self.mons[i]=m.most,Mons.new(ui,course.teams[team].mons[i],team)
    self.mons[i]:pose("walk",1)
  end
  return self
end

local swap={
  function(self) self.smoke:restart();self.smoke.shown=true;return true end,
  function(self)
    self.since=self.since+1
    if self.since<2 then return end
    self.shown=nil
    self.ball:play(27)
    self.ball.moving,self.ball.shown=false,true
    self.since=0
    return true
  end,
  function(self)
    local step=rounded((-64-self.ball.y)/4)
    if self.ball.y<=-64 or step==0 then return true end
    self.ball.y=self.ball.y+step
  end,
  function(self)
    self.since=self.since+1
    if self.since>=4 then self.since=0;return true end
  end,
  function(self)
    local ball=self.ball
    ball.y=ball.y+floor(math.abs(-24-ball.y)/2)+2
    if ball.y<48 then return end
    ball.y,ball.moving=48,true
    self.smoke:restart()
    return true
  end,
  function(self)
    self.since=self.since+1
    if self.since<2 then return end
    self.ball.shown=false
    self.active,self.shown,self.since=self.coming,self.coming,0
    return true
  end,
}

local function status(self,report)
  local aura,sweat,mon=self.aura,self.sweat,self.mons[self.active]
  if report.full then aura:keep(16);aura.shown=true
  elseif report.gauge>=50 then glow(self.ui,aura,report.gauge)
  else aura.shown=false end
  local function mark(seq)
    sweat.y=mon.art.large and 24 or 40
    sweat:keep(seq)
    sweat.shown=true
  end
  if report.stamina==0 then
    mark(26)
    aura.shown=false
    mon:pose("stand",1)
  elseif tired(sweat,report.stamina,self.most[self.active]) then mark(24);mon:pose("walk",1)
  elseif report.full then mon:pose("dash",1)
  else sweat.shown=false;mon:pose("run",1) end
end

function Rival:tick(report)
  if self.active==report.active then status(self,report)
  else self.sweat.shown,self.aura.shown=false,false end
  if self.score~=report.score then
    local over=report.score%10
    self.pile:keep(over==0 and 13 or 12-floor(over/2))
    self.falling.y=floor(over/2)*3+48
    self.falling:play(5)
    self.falling.shown=true
    self.score=report.score
  end
  if not self.stage and self.active~=report.active then self.stage,self.since,self.coming=1,0,report.active end
  if self.stage then
    if not swap[self.stage] then self.stage=nil
    elseif swap[self.stage](self) then self.stage=self.stage+1 end
  end
end
function Rival:halt()
  self.mons[self.active]:pose("stand",1)
  self.stage=nil
end
function Rival:step()
  for _,m in ipairs(self.mons) do m:step() end
  for _,s in ipairs({self.pile,self.falling,self.sweat,self.aura,self.smoke,self.ball}) do s:step() end
end
local plain={shadow=false,ring=true}
function Rival:draw()
  if self.shown then self.mons[self.shown]:draw(self.x,48,plain) end
  self.sweat:draw();self.aura:draw();self.ball:draw();self.smoke:draw();self.pile:draw();self.falling:draw()
end

-- ------- how they play

local Mind={}
Mind.__index=Mind
Teams.Mind=Mind
local again={stamina={{100,100},{40,100},{20,100},{8,80},{0,60}},gauge={{100,100},{90,60},{80,20},{70,10}}}
local change={stamina={{5,85},{10,75},{15,10},{20,10},{30,0}},gauge={{90,-50},{80,-20},{70,-10}}}
local spotChance={[0]=4,8,16}

function Mind.new(ui,course,team)
  return setmetatable({ui=ui,course=course,team=team,members=Teams.members(ui,course,team),active=1,mode="ready",
    age=0,wait=0,frames=0,score=0,gauge=0,gaugeAge=0,health=100,since=0},Mind)
end
function Mind:report()
  return {score=self.score%256,stamina=self.members[self.active].stamina,gauge=self.gauge,full=self.full,
    active=self.active,switching=self.mode=="switch"}
end

local function atLeast(list,value) for _,v in ipairs(list) do if value>=v[1] then return v[2] end end return 0 end
function Mind:wantsMore()
  local roll=self.ui.random(0,99)
  return roll<atLeast(again.stamina,self.members[self.active].stamina)+atLeast(again.gauge,self.gauge)
end
function Mind:wantsChange()
  local roll,chance=self.ui.random(0,99),0
  for _,v in ipairs(change.stamina) do
    if self.members[self.active].stamina<v[1] then chance=v[2];break end
  end
  return roll<chance+atLeast(change.gauge,self.gauge)
end

function Mind:enter(mode)
  if mode=="switch" then
    self.gauge=math.max(0,self.gauge-10)
    self.active=self.active%3+1
  elseif mode=="exhausted" then self.frames=0 end
  self.mode,self.age=mode,0
end
-- However it ends, the one at the stack is left with a stamina of 10. That is
-- also so when it is called back.
function Mind:emptied()
  self.full,self.gaugeAge,self.gauge=false,0,0
  self.members[self.active].stamina=10
end

function Mind:hit(spot)
  local member,broken=self.members[self.active],0
  local power=member.power+(spot and 160 or 0)
  while true do
    self.health=self.health-power
    if self.health>0 then break end
    power,self.health,broken=-self.health,100,broken+1
    count(self,self.active,"points")
  end
  self.score=self.score+broken
  if not self.full then
    if self.recent then
      tire(member,self.since)
      if member.stamina==0 then
        count(self,self.active,"failures")
        return self:enter("exhausted")
      end
    end
    if spot then self.gauge=math.min(100,self.gauge+30) end
    if self.gauge>=100 then self.full,self.gaugeAge=true,0 end
  end
  if broken>0 and self.score%10==0 then self:enter("stack") end
  self.recent,self.since=true,0
  count(self,self.active,"tackles")
end

local plays={}
function plays:ready()
  self.age=self.age+1
  if self.age>=self.wait then
    if self:wantsChange() then
      self:emptied()
      count(self,self.active,"switches")
      self:enter("switch")
    else
      local spot=self.ui.random(0,99)<spotChance[self.members[self.active].kind]
      if not self.recent or self.since>=2 and self:wantsMore() then self:hit(spot) end
    end
    self.age,self.wait=0,self.ui.random(4,6)
  end
  if self.recent then
    self.since=self.since+1
    if self.since>=10 then self.since,self.recent=0,nil end
  end
end
function plays:switch() self.age=self.age+1;if self.age>=26 then self:enter("ready") end end
-- As long as it takes until ten new blocks have come down.
function plays:stack() self.age=self.age+1;if self.age>=42 then self:enter("ready") end end
function plays:exhausted() if self.members[self.active].stamina>=8 then self:enter("ready") end end

function Mind:tick()
  plays[self.mode](self)
  if self.mode~="stack" then
    if self.full then
      self.gaugeAge=self.gaugeAge+1
      if self.gaugeAge>=90 then self:emptied() end
    elseif self.gauge>0 then
      self.gaugeAge=self.gaugeAge+1
      if self.gaugeAge>=2 then self.gaugeAge,self.gauge=0,self.gauge-1 end
    end
  end
  rest(self.members,self.frames,self.active)
  self.frames=self.frames+1
end

return Teams
