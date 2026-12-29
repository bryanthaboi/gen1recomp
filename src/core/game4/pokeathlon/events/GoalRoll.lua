-- Goal Roll: four teams kick two balls into the goals in the corners for a
-- minute and a half (pokeathlon_goal_roll.c, pokeathlon_goal_roll_display.c).
-- The game itself is in GoalRollField.
--
-- What is on the screen is one frame behind: the event plays, and shows what
-- it had sent out to all players the frame before.
local Hud=require("src.core.game4.pokeathlon.Hud")
local Stylus=require("src.core.game4.pokeathlon.Stylus")
local Field=require("src.core.game4.pokeathlon.events.GoalRollField")
local Sprite=require("src.core.game4.pokeathlon.events.BlockSmashSprite")
local Course -- loaded late, it loads the events
local floor=math.floor
local Event={number=9,built=true}
local Scene={}
Scene.__index=Scene

local art="a/2/3/4"
local sounds={out=2192,own=2246,shot=2247,small=2249,big=2250,goal=2251,dash=2252}
-- The sequences of the pictures on the field.
local seqs={goal=1,mark=2,small=10,big=11,tired=12,danger=13,trail=14,flash=15,out=16,banner={17,18,17,18},label=19}

function Event.new(ui,course)
  Course=Course or require("src.core.game4.pokeathlon.Course")
  local self=setmetatable({ui=ui,course=course,phase="count",input={},scores={0,0,0,0},leads={},points=0,board=0,
    seconds=Field.time/30,sprites={},runners={},balls={},goals={},plates={}},Scene)
  self.field=Field.new(ui,course,function(team,member,name) Course.count(course,team,member,name) end)
  local sheet,t=ui:sprites(art,15,18,17,16),self.field.t
  local function sprite(x,y,seq,hidden)
    local s=Sprite.new(sheet,x,y,seq,hidden)
    self.sprites[#self.sprites+1]=s
    return s
  end
  local own={}
  for i=0,11 do
    local p=self.field.runners[i]
    p.mon:pose("walk",p.dir-1)
    if p.team==1 then own[p.member]={floor(p.x/4096),floor(p.y/4096)} end
    self.runners[i]={p=p,sign=sprite(0,0,0,true),trail={},next=0,pause=0}
    for n=0,2 do self.runners[i].trail[n]=sprite(0,0,seqs.trail,true) end
  end
  for i=1,2 do self.balls[i]={ball=sprite(128,104,seqs.small,i==2),danger=sprite(128,104,seqs.danger,true)} end
  for i=1,4 do
    local at,label=t.goals[i-1],t.labels[i-1]
    self.goals[i]={goal=sprite(at[1],at[2],seqs.goal),label=sprite(at[1],at[2],0,true),
      banner=sprite(label[1],label[2],0,true),marks={}}
    self.goals[i].goal.look={speed=1,turn=t.turns[i-1]}
    for k=0,1 do
      local post=t.posts[i-1+k*4]
      self.goals[i].marks[k]=sprite(post.x/4096,post.y/4096,seqs.mark+(i-1)*2+k)
    end
    self.plates[i]={palette=1}
  end
  self.stylus=Stylus.new(ui,{x=72,y=72,speed=5})
  self.shown=self.field:packet()
  self.hud=Hud.new(ui,{event=9,start=own})
  ui:reveal(6)
  return self
end

-- ------- the four plates with the names

function Scene:flash(team,text) self.plates[team].text,self.plates[team].state=text,"start" end
-- They blink for a second when a team wins or loses a point.
function Scene:blink()
  for i,plate in ipairs(self.plates) do
    if plate.state=="start" then
      plate.said,plate.state,plate.timer,plate.wait,plate.odd=plate.text,"flash",0,0,false
    elseif plate.state then
      plate.timer=plate.timer+1
      if plate.timer>30 then plate.state,plate.said,plate.palette,plate.lead=nil,nil,1,self.leads[i]
      elseif plate.wait==0 then
        plate.odd,plate.wait=not plate.odd,5
        plate.palette=self.field.t.flash[(plate.said==309 and 1 or 3)+(plate.odd and 1 or 0)]
      else plate.wait=plate.wait-1 end
    end
  end
end

-- Who leads is told by colour, but not in the last ten seconds.
function Scene:lead()
  local best=0
  if self.field.timer>300 then best=math.max(unpack(self.scores)) end
  for i=1,4 do self.leads[i]=best>0 and self.scores[i]==best end
end
function Scene:score(now)
  self.scores[now.team]=now.points
  if now.team==1 then self.points=now.points end
end

-- ------- what the players get to see

function Scene:goal(v,big)
  local ui,goal=self.ui,self.goals[v.goal]
  goal.goal:play(seqs.flash)
  if v.scorer~=v.goal then self:flash(v.scorer,big and 308 or 307) end
  self:flash(v.goal,309)
  if v.scorer~=1 or v.goal==1 then return ui:effect(sounds.own) end
  goal.banner.shown,goal.label.shown=true,true
  goal.banner:play(seqs.banner[v.goal])
  goal.label:play(seqs.label+v.goal-1)
  ui:effect(sounds.goal)
end

function Scene:runner(r,at)
  local ui,p=self.ui,r.p
  r.sign.shown=at.mode=="tired" or at.mode=="out"
  if r.sign.shown then r.sign:keep(seqs[at.mode]) end
  if at.mode=="out" and not ui:playing(sounds.out) then ui:effect(sounds.out) end
  r.sign.x,r.sign.y=at.x,at.y-(p.tall==3 and 16 or 8)
  if at.mode=="dash" then
    if r.pause==0 then
      local dust=r.trail[r.next]
      dust.x,dust.y=p:ground(at.x,at.y)
      dust.shown=true
      dust:play(seqs.trail)
      r.next,r.pause=(r.next+1)%3,5
      if p.team==1 then ui:effect(sounds.dash) end
    else r.pause=r.pause-1 end
  end
  if at.mode=="out" then p.mon:pose("turn") else p.mon:pose("walk",at.dir-1) end
end

function Scene:ball(i,v,now)
  local ui,b,big=self.ui,self.balls[i],i==1 and now.big
  if v.state=="scored" then
    b.ball.shown,b.danger.shown=false,false
    if v.goal and not b.scored then
      b.scored=true
      self:goal(v,big)
    end
  else
    b.scored=nil
    b.ball.shown=i==1 or now.second
    b.danger.shown=v.state=="kicked"
    if b.danger.shown and b.state~="kicked" then ui:effect(sounds.shot) end
    b.ball:keep(big and seqs.big or seqs.small)
  end
  b.state,b.air=v.state,v.air
  if v.state=="waiting" then
    if not b.coming then b.coming=true;ui:effect(big and sounds.big or sounds.small) end
  else b.coming=nil end
  b.ball.x,b.ball.y,b.danger.x,b.danger.y=v.x,v.y,v.x,v.y
end

function Scene:show(now)
  self:lead()
  for i=0,11 do self:runner(self.runners[i],now.mons[i]) end
  for i=1,2 do self:ball(i,now.balls[i],now) end
  for _,goal in ipairs(self.goals) do if not goal.banner:active() then goal.label.shown=false end end
  self:score(now)
  self.board=self.points
  local left=self.field.timer
  if left<=900 then self.wind=true else self.seconds=floor(left/30) end
  for i,plate in ipairs(self.plates) do if not plate.state then plate.lead=self.leads[i] end end
end

-- A touch that is over before the next frame still counts for one.
function Scene:touch(x,y) self.tap={x=x,y=y} end
function Scene:tick()
  if next(self.ui.fades) then return end
  local phase,now=self.phase,self.sent or self.shown
  self.ui.held,self.tap=self.ui.held or self.tap,nil
  local pen=self.stylus:tick()
  if not self.still then
    for _,s in ipairs(self.sprites) do s:step() end
    for i=0,11 do self.field.runners[i].mon:step() end
    self.age=self.ui.tick
  end
  if phase=="count" then
    if self.hud:begin() then self.phase="play" end
  elseif phase=="play" then
    self.sent=self.field:tick(self.input.x,self.input.y)
    self.input.x,self.input.y=nil,nil
    if now.over then self.phase,self.still="finish",true
    else
      if pen.began then self.course.instructions=math.min(9999,self.course.instructions+1) end
      if pen.down then self.input.x,self.input.y=floor(pen.x),floor(pen.y) end
      self.shown=now
      self:show(now)
    end
  elseif phase=="finish" then
    self.sent=self.field:tick()
    self:score(now)
    if self.hud:finish(function() self.told=self.points;return self.points end) then
      self.phase="out"
      self.ui:dim(-1,6)
    end
  elseif phase=="out" then
    self.result={unpack(self.field.scores)}
    self.done=true
    return
  end
  self:blink()
end

-- ------- the picture

function Scene:names()
  local g,ui=love.graphics,self.ui
  local quads=ui.shared.goalPlates
  if not quads then
    quads={}
    for i=1,4 do quads[i]=g.newQuad((i-1)*64,0,64,16,256,192) end
    ui.shared.goalPlates=quads
  end
  local colors=ui:palette(art,19)
  for i,plate in ipairs(self.plates) do
    local bank=1-plate.palette
    if bank~=0 then g.draw(ui:image(art,1,2,0,{bank=bank,key="plate"..bank}),quads[i],(i-1)*64,0) end
    local ink=plate.lead and not plate.said and 3 or 1
    ui:message(309,plate.said or 306,{self.course.teams[i].name},(i-1)*64,0,64,{font=ui.bold,colors=colors,ink=ink,shade=ink+1})
  end
end

function Scene:bottom()
  local g,ui,now=love.graphics,self.ui,self.shown
  g.draw(ui:image(art,3,4,0,{opaque=true}))
  g.draw(ui:image(art,1,2,0))
  self:names()
  for _,goal in ipairs(self.goals) do goal.marks[0]:draw();goal.marks[1]:draw() end
  for _,goal in ipairs(self.goals) do goal.label:draw() end
  -- The own three stand before all others, and lower ones before higher ones.
  local order={}
  for i=0,11 do
    local r,at=self.runners[i],now.mons[i]
    local x,y=r.p:ground(at.x,at.y)
    order[i+1]={r=r,p=r.p,x=x,y=y,depth=at.y}
  end
  table.sort(order,function(a,b)
    if (a.p.team==1)~=(b.p.team==1) then return b.p.team==1 end
    if a.depth~=b.depth then return a.depth<b.depth end
    return a.p.slot>b.p.slot
  end)
  local shared,age=ui:hud(),self.age or 0
  for _,v in ipairs(order) do
    if not v.p.mon.buried then shared.shadow:draw(v.p.mon.art.large and 1 or 0,0,v.x,v.y) end
  end
  for i=0,11 do for n=0,2 do self.runners[i].trail[n]:draw() end end
  for _,b in ipairs(self.balls) do if not b.air then b.ball:draw() end end
  for _,b in ipairs(self.balls) do b.danger:draw() end
  for _,v in ipairs(order) do shared.ring:draw(v.p.team-1,age,v.x,v.y) end
  for _,v in ipairs(order) do v.p.mon:draw(v.x,v.y,{shadow=false}) end
  for _,v in ipairs(order) do v.r.sign:draw() end
  for _,b in ipairs(self.balls) do if b.air then b.ball:draw() end end
  for _,goal in ipairs(self.goals) do goal.goal:draw() end
  for _,goal in ipairs(self.goals) do goal.banner:draw() end
  for _,v in ipairs(order) do
    if v.p.team==1 then shared.mark:draw(0,age,v.x,v.y+v.p.mon.lift-v.p.mon.half) end
  end
  if self.told then ui:message(309,165,{self.told},0,160,256,{font=ui.bold,ink=15,shade=14}) end
  self.hud:bottom()
  self.stylus:draw()
end

-- The own points in large digits, where the board itself shows 88.
function Scene:number()
  local g,ui=love.graphics,self.ui
  local board,digits=ui:image(art,7,9,5),ui:image(art,7,10,5)
  local quads=ui.shared.goalDigits
  if not quads then
    quads={around={}}
    for i=0,9 do quads[i]=g.newQuad(i%5*32,floor(i/5)*64,32,64,digits:getDimensions()) end
    for i,r in ipairs{{0,0,256,80},{0,80,48,64},{112,80,144,64},{0,144,256,48}} do
      quads.around[i]={g.newQuad(r[1],r[2],r[3],r[4],256,192),r[1],r[2]}
    end
    ui.shared.goalDigits=quads
  end
  for _,q in ipairs(quads.around) do g.draw(board,q[1],q[2],q[3]) end
  g.draw(digits,quads[floor(self.board/10)],48,80)
  g.draw(digits,quads[self.board%10],80,80)
end

function Scene:top()
  local g,ui=love.graphics,self.ui
  local sprites,digits=ui:sprites(art,11,14,13,12),ui:hud().topTimer
  g.setColor(0,0,0);g.rectangle("fill",0,0,256,192);g.setColor(1,1,1)
  self:number()
  g.draw(ui:image(art,6,8,5))
  ui:write(self.course.teams[1].name,64,144,{ink=15,shade=14})
  sprites:draw(1,0,54,152)
  if self.wind then ui:message(309,311,nil,152,112,80,{ink=15,shade=14})
  else
    sprites:draw(5,0,176,128)
    digits:draw(floor(self.seconds/10)+1,0,192,128)
    digits:draw(self.seconds%10+1,0,208,128)
  end
  self.hud:top()
end

function Event.words(ui,score) return ui:text(309,300,{score}) end

return Event
