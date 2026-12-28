-- Block Smash: one Pokémon of the team breaks a stack of blocks with every
-- tap, the others wait to take its place. The most blocks in 30 seconds win
-- (pokeathlon_block_smash.c).
--
-- What the other teams have done is seen two frames later: it goes to the
-- host first and comes back with the scores of all.
local Course -- loaded late, it loads the events
local Hud=require("src.core.game4.pokeathlon.Hud")
local Stylus=require("src.core.game4.pokeathlon.Stylus")
local Sprite=require("src.core.game4.pokeathlon.events.BlockSmashSprite")
local Stack=require("src.core.game4.pokeathlon.events.BlockSmashStack")
local Teams=require("src.core.game4.pokeathlon.events.BlockSmashTeams")
local floor=math.floor
local Event={number=3,built=true}
local Scene={}
Scene.__index=Scene
local art="a/2/3/2"
local sounds={change=2203,refused=2204}

function Event.new(ui,course)
  Course=Course or require("src.core.game4.pokeathlon.Course")
  local main,sub=ui:sprites(art,7,8,9,10),ui:sprites(art,11,12,13,14)
  local self=setmetatable({ui=ui,course=course,phase="stack",timer=900,rivals={},minds={},rows={},
    stack=Stack.new(ui,main),own=Teams.Own.new(ui,course,main,sub),button=Sprite.new(main,32,16,19),scroll=16,push=0},Scene)
  for team=2,4 do
    self.rivals[team]=Teams.Rival.new(ui,course,team,main)
    self.minds[team]=Teams.Mind.new(ui,course,team)
  end
  for team=1,4 do
    local row={member=1,icon=true,bars={},slabs={},x=88+team*32}
    for i=1,20 do row.bars[i]=Sprite.new(sub,row.x,140-i*4,team*3-1,true) end
    for i=1,5 do row.slabs[i]=Sprite.new(sub,row.x+6,132-i*16,team*3,true) end
    self.rows[team]=row
  end
  self.report=self:write()
  self.sent={reports=self:collect()}
  self.stylus=Stylus.new(ui,{x=120,y=126,speed=1})
  self.hud=Hud.new(ui,{event=3,start={{120,132}}})
  ui.light.top,ui.light.bottom=1,1
  ui:dim(0,6)
  return self
end

function Scene:write()
  local own=self.own
  return {score=self.stack.score,stamina=own:member().stamina,gauge=own.gauge,full=own.full,active=own.active,
    switching=own.mode=="switch"}
end
function Scene:collect()
  local out={self.report}
  for team=2,4 do out[team]=self.minds[team]:report() end
  return out
end

-- ------- the upper screen

-- A bar for every five blocks. After twenty the row begins again before five
-- dark slabs, each as high as four bars.
function Scene:board(reports)
  for team,row in ipairs(self.rows) do
    local report=reports[team]
    local bars=floor(report.score/5)
    if bars>20 then
      if not row.slabs[1].shown then
        for _,s in ipairs(row.slabs) do s.shown=true end
        for _,s in ipairs(row.bars) do s.shown=false end
      end
      bars=math.min(20,bars-20)
    end
    for i=1,bars do
      local bar=row.bars[i]
      if not bar.shown then bar:restart();bar.shown=true end
    end
    if report.switching then row.member=report.active end
    row.icon=not report.switching
  end
end

-- ------- a frame of the game

-- The next one is called with the button, or by lifting the Pokémon: a quick
-- stroke up from it.
function Scene:switching(pen,onBlock)
  local own,x,y=self.own,floor(pen.x),floor(pen.y)
  local swipe=self.swipe
  if pen.began then
    if onBlock or x>=96 and x<=176 and y>=72 and y<=152 then self.swipe={from=y,y=y,frames=1} end
  elseif swipe and not pen.down then
    if swipe.from-swipe.y>=32 and own:canSwitch() then own:enter("switch") end
    self.swipe=nil
  elseif swipe then
    swipe.y,swipe.frames=y,swipe.frames+1
    if swipe.frames>=10 then self.swipe=nil end
  end
  local pressed=self.pressed or pen.began and x<64 and y>=8 and y<32
  self.pressed=nil
  if pen.began or pressed or not pen.down then
    local can=own:canSwitch()
    if pressed then
      self.ui:effect(can and sounds.change or sounds.refused)
      if can then own:enter("switch") end
    end
    self.button:keep(pressed and (can and 20 or 22) or not own:canSwitch() and 21 or own.isTired and 23 or 19)
  end
end

function Scene:strike(pen)
  local own=self.own
  local x,y,member=floor(pen.x),floor(pen.y),own:member()
  local spot,active=self.stack:onSpot(x,y,member.kind),own.active
  local broken,cleared=self.stack:hit(x,y,member.power,spot,own.full)
  if broken>0 then Course.count(self.course,1,active,"points",broken) end
  own:struck(spot)
  if spot then self.shake={by=16,less=2,side=-1}
  elseif cleared or own.full then self.shake={by=4,less=1,side=-1} end
end

function Scene:play(pen)
  local now=self.sent
  self.sent={reports=self:collect()}
  self.report=self:write()
  self:board(now.reports)
  if now.over then
    self.phase="finish"
    for team=2,4 do self.rivals[team]:halt() end
    return
  end
  if pen.began or self.pressed then self.course.instructions=math.min(9999,self.course.instructions+1) end
  self.seconds,self.next=floor(self.timer/30),self.own.active%3+1
  self.stack:tick()
  local ready=not self.stack.falling
  self.own:tick(not ready)
  for team=2,4 do self.minds[team]:tick() end
  for team=2,4 do self.rivals[team]:tick(now.reports[team]) end
  local onBlock=pen.began and self.stack:touched(floor(pen.x),floor(pen.y))
  self:switching(pen,onBlock)
  if onBlock and ready and self.own:canHit() then self:strike(pen) end
  self.timer=math.max(0,self.timer-1)
  self.hud:left(self.timer)
  if self.timer==0 then self.sent.over=true end
end

-- The screen jumps up and down, the pictures against the floor.
function Scene:shaking()
  local s=self.shake
  if not s then return end
  self.scroll=s.by*s.side
  self.push=self.scroll
  s.by,s.side=s.by-s.less,-s.side
  if s.by<=0 then self.shake,self.scroll,self.push=nil,16,0 end
end

function Scene:animate()
  local still=self.phase=="finish" or self.phase=="out"
  if not still then
    self.stack:step();self.own:step();self.button:step()
    if self.hud.started then for team=2,4 do self.rivals[team]:step() end end
  end
  for _,row in ipairs(self.rows) do
    for _,s in ipairs(row.bars) do s:step() end
  end
end

function Scene:key(name) if name=="x" and self.phase=="play" then self.pressed=true end end
-- A touch that is over before the next frame still counts for one.
function Scene:touch(x,y) self.tap={x=x,y=y} end
function Scene:tick()
  if next(self.ui.fades) then return end
  self:animate()
  local phase=self.phase
  self.ui.held,self.tap=self.ui.held or self.tap,nil
  -- With the pad the hand moves a pixel at first, to find the weak spots.
  local ui,pen=self.ui,self.stylus
  local moving=ui:down("up") or ui:down("down") or ui:down("left") or ui:down("right")
  self.moved=moving and (self.moved or 0)+1 or 0
  pen.speed=self.moved<=5 and 1 or 4
  pen:tick()
  if phase=="stack" then
    self.stack:tick()
    if not self.stack.falling then self.phase="count" end
  elseif phase=="count" then
    if self.hud:begin() then self.phase="play" end
  elseif phase=="play" then self:play(pen)
  elseif phase=="finish" then
    if self.hud:finish(function() self.told=self.stack.score;return self.told end) and not self.shake then
      self.phase="out"
      ui:dim(-1,6)
    end
  elseif phase=="out" then
    self.result={self.stack.score}
    for team=2,4 do self.result[team]=self.minds[team]:report().score end
    self.done=true
    return
  end
  self:shaking()
end

-- ------- the picture

function Scene:bottom()
  local g,ui=love.graphics,self.ui
  local floorboard=ui:image(art,1,2,0,{opaque=true,height=256})
  g.draw(floorboard,0,-self.scroll)
  if self.scroll<0 then g.draw(floorboard,0,-256-self.scroll) end
  g.push()
  g.translate(0,self.push)
  self.own:drawBody()
  g.pop()
  ui:write(ui:text(309,301),48,176-self.push,{ink=15,shade=14})
  g.push()
  g.translate(0,self.push)
  for team=2,4 do self.rivals[team]:draw() end
  self.own:drawMarks()
  self.stack:draw()
  local shared=ui:hud()
  self.button:draw()
  self.button.sheet:draw(25,0,192,184)
  local seconds=(self.seconds or floor(self.timer/30))%100
  shared.timer:draw(floor(seconds/10)+1,0,212,184)
  shared.timer:draw(seconds%10+1,0,228,184)
  shared.last:number(self.stack.score,40,176,3,16,{first=1,zeros=true})
  self.stack:drawEffects()
  g.pop()
  if self.told then ui:message(309,159,{self.told},0,160,256,{font=ui.bold,ink=15,shade=14}) end
  g.push()
  g.translate(0,self.push)
  self.hud:bottom()
  g.pop()
  self.stylus:draw()
end

function Scene:top()
  local g,ui=love.graphics,self.ui
  local sub=ui:sprites(art,11,12,13,14)
  g.draw(ui:image(art,4,5,3,{opaque=true}))
  for team,row in ipairs(self.rows) do
    for _,s in ipairs(row.slabs) do s:draw() end
    for _,s in ipairs(row.bars) do s:draw() end
    if row.icon then ui:icon(self.course.teams[team].mons[row.member],row.x-16,136,0)
    else sub:draw(18,0,row.x,152) end
  end
  self.own:drawWaiting()
  g.draw(ui:image(art,4,6,3))
  local name=self.course.teams[1].mons[self.next or 2].nickname
  ui:write(ui:text(309,154,{name}),0,176,{ink=15,shade=14})
  self.hud:top()
end

function Event.words(ui,score) return ui:text(309,294,{score}) end

return Event
