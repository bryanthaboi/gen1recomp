-- Snow Throw: four teams around a field of snow (pokeathlon_snow_throw.c). A
-- tap on one of the player's three makes its snowball bigger, a flick away
-- from it and up the screen throws it. Every hit is a point.
--
-- The field is on the upper screen here and the player's own three, from
-- behind, on the touch screen. A snowball flies from one to the other over a
-- gap of 96 pixels. SnowThrowField has the rules.
local Data=require("src.core.game4.pokeathlon.Data")
local Hud=require("src.core.game4.pokeathlon.Hud")
local Mons=require("src.core.game4.pokeathlon.Mons")
local Portrait=require("src.core.game4.battle.Portrait")
local Stylus=require("src.core.game4.pokeathlon.Stylus")
local Math=require("src.core.game4.pokeathlon.events.RingDropMath")
local Field=require("src.core.game4.pokeathlon.events.SnowThrowField")
local floor,min,max=math.floor,math.min,math.max
local Event={number=8,built=true}
local Scene={}
Scene.__index=Scene

local art="a/2/1/7"
local sounds={hit=2191,struck=2224,stunned=2192,throw=2220,bigger=2225,burst=2227}
local below=288 -- the top of the touch screen
-- The other nine: where they stand, how they look, who is in front of whom.
local places={{246,170},{248,130},{249,100},{199,70},{175,70},{150,70},{82,100},{63,130},{37,170}}
local facing={2,1,3}
local order={6,5,4,7,3,8,2,9,1}
-- Which of two snowballs at the same height is in front.
local front={[0]=11,10,9,8,7,6,3,4,5,2,1,0}

function Event.words(ui,score) return ui:text(309,299,{score}) end

function Event.new(ui,course)
  local self=setmetatable({ui=ui,course=course,phase="fade",field=Field.new(ui,course),time=0,own={},others={},shown={},
    shaking=0,score=0,seconds=60},Scene)
  local start={}
  for i,mon in ipairs(course.teams[1].mons) do
    local y=88+Portrait.lift(ui.cart,Portrait.of(mon),true,mon.gender==1)
    self.own[i]={mon=mon,x=i*50-34,y=y,seq=1,at=0,size=0}
    start[i]={self.own[i].x,y}
  end
  for i,at in ipairs(places) do
    local team,n=floor((i-1)/3)+2,(i-1)%3+1
    local mon=Mons.new(ui,course.teams[team].mons[n],team)
    self.others[i]={mon=mon,x=at[1],y=at[2],dir=facing[team-1],mark=at[2]-(mon.art.large and 40 or 25),pose="walk"}
    mon:pose("walk",facing[team-1])
  end
  for i=0,11 do self.shown[i]={} end
  self.stylus=Stylus.new(ui,{x=26,y=112,speed=5})
  -- The two screens have changed places, so the numbers go to the upper one.
  self.hud=Hud.new(ui,{event=8,startTop=start})
  ui:reveal(6)
  return self
end

-- ------- the player

function Scene:control()
  -- With the pad a flick has to be as long as one with the stylus.
  self.stylus.speed=self.stylus.down and 12 or 5
  local pen=self.stylus:tick()
  local x,y=floor(pen.x),floor(pen.y)
  local field=self.field
  if pen.began then
    self.course.instructions=min(9999,self.course.instructions+1)
    local i,fx,fz=Field.find(x,y)
    if i and field:hold(i) then self.held,self.from={i=i,x=fx,z=fz},y end
  elseif pen.ended and self.held then
    local held=self.held
    local i,fx,fz=Field.find(self.lastX,self.lastY)
    if i==held.i then field:tap(i)
    elseif self.lastY<=self.from then field:throw(held.i,fx-held.x,fz-held.z) end
    self.held=nil
  end
  if pen.down then self.lastX,self.lastY=x,y end
end

-- ------- what is seen of a tick

local function change(look,seq,time) if look.seq~=seq then look.seq,look.at=seq,time end end

function Scene:loop(id) if not self.ui:playing(id) then self.ui:effect(id) end end

function Scene:showOwn(i,look)
  local ui,mon,ball=self.ui,self.field.mons[i-1],self.field.balls[i-1]
  look.condition=mon.condition
  local kind
  if mon.condition=="stunned" then
    kind=10
    self:loop(sounds.stunned)
    if mon.wasHit then ui:effect(sounds.struck) end
  elseif mon.wasHit then
    kind=7
    ui:effect(sounds.struck)
    self.shaking=1
  elseif ball.state=="flies" and not look.threw then
    kind,look.threw=4,true
    ui:effect(sounds.throw)
  elseif look.kind==10 or self:pictures():over(look.seq,self.time-look.at) then kind=1 end
  if kind then look.kind=kind;change(look,kind+i-1,self.time) end
  if ball.state~="flies" then look.threw=false end
end

function Scene:showOther(k,look)
  local i=k+2
  local mon,ball,body=self.field.mons[i],self.field.balls[i],look.mon
  look.condition=mon.condition
  local at=Field.homes[i]
  local pose
  if mon.condition=="stunned" then
    pose="turn"
    self:loop(sounds.stunned)
  elseif mon.wasHit then pose="knocked"
  -- By now the snowball has mostly left, so this is rarely seen.
  elseif ball.state=="flies" and floor(ball.x/4096)==at[1] and floor(ball.z/4096)==at[2] then pose="jump"
  elseif look.pose=="turn" or body:over() then pose="walk" end
  if pose then look.pose=pose;body:pose(pose,look.dir) end
end

function Scene:showBall(i,look)
  local ball=self.field.balls[i]
  if ball.state=="flies" or ball.state=="held" then
    look.state,look.burst=ball.state,nil
    local x,y=Field.seen(max(1,min(64,floor(ball.x/4096))),max(1,min(64,floor(ball.z/4096))))
    -- Farther away is smaller.
    look.x,look.ground,look.y=x,y,y-8-Math.int(y/20)
    look.scale=(y+312)/752*(1+ball.size/3)
    local own=self.own[i+1]
    if own and own.size~=ball.size then self.ui:effect(sounds.bigger);own.size=ball.size end
  else
    look.state=nil
    if ball.state=="splash" and not look.burst then
      look.burst=self.time
      if i<3 then self.ui:effect(sounds.burst);self.own[i+1].size=0 end
    end
  end
end

function Scene:show()
  local field=self.field
  self.seconds=floor(field.timer/30)
  self.score=field:score(1)
  for i=0,2 do
    local ball=field.balls[i]
    if ball.hit then
      local x,y=Field.seen(max(1,min(64,floor(ball.x/4096))),max(1,min(64,floor(ball.z/4096))))
      self.own[i+1].mark={x=x,y=y-8-Math.int(y/20),at=self.time}
      self.ui:effect(sounds.hit)
    end
  end
  for i,look in ipairs(self.own) do self:showOwn(i,look) end
  for k,look in ipairs(self.others) do self:showOther(k,look) end
  for i=0,11 do self:showBall(i,self.shown[i]) end
  -- The last seconds are counted from one that has only begun.
  self.hud:left(floor((field.timer+30)/30)*30)
end

-- ------- the event

-- A touch shorter than a tick still counts as one.
function Scene:touch(x,y) self.tap={x=x,y=y} end
function Scene:tick()
  local ui,phase=self.ui,self.phase
  ui.held,self.tap=ui.held or self.tap,nil
  if phase~="finish" and phase~="out" then
    self.time=self.time+1
    for _,look in ipairs(self.others) do look.mon:step() end
  end
  if self.shaking>0 then self.shaking=self.shaking<10 and self.shaking+1 or 0 end
  if phase=="fade" then
    if next(ui.fades) then return end
    self.phase,phase="count","count"
  end
  if phase=="count" then
    if self.hud:begin() then self.phase="play" end
  elseif phase=="play" then
    self:control()
    self.field:tick()
    -- The last tick counts, but only the result shows it.
    if self.field.timer==0 then self.phase="finish" else self:show() end
  elseif phase=="finish" then
    if self.hud:finish(function() self.total=self.field:score(1);return self.total end) then
      self.phase="out"
      ui:dim(-1,6)
    end
  elseif not next(ui.fades) then
    self.result,self.done={},true
    for team=1,Data.teams do self.result[team]=self.field:score(team) end
  end
end

-- ------- the picture

function Scene:common() return self.ui:sprites(art,18,21,20,19) end
function Scene:marks() return self.ui:sprites(art,14,17,16,15) end
function Scene:pictures() return self.ui:sprites(art,10,13,12,11) end

-- The snowballs, on the screen that begins at top.
function Scene:balls(top)
  local sprites=self:common()
  local list={}
  for i=0,11 do
    local look=self.shown[i]
    if look.state=="flies" then sprites:draw(1,0,look.x,look.ground-top,{scale=look.scale}) end
    if look.state then list[#list+1]={i=i,look=look} end
  end
  table.sort(list,function(a,b)
    if a.look.ground~=b.look.ground then return a.look.ground<b.look.ground end
    return front[a.i]>front[b.i]
  end)
  for _,v in ipairs(list) do sprites:draw(0,0,v.look.x,v.look.y-top,{scale=v.look.scale}) end
end
function Scene:bursts(top)
  for i=0,11 do
    local look=self.shown[i]
    if look.burst and look.x then
      self:common():draw(3,self.time-look.burst,look.x,look.y-top,{scale=look.scale})
    end
  end
end

function Scene:digits(value)
  local g,sheet=love.graphics,self.ui:image(art,5,9,3,{width=160,height=160})
  if not self.quads then
    self.quads={}
    for d=0,9 do self.quads[d]=g.newQuad(d%5*32,floor(d/5)*64,32,64,sheet:getDimensions()) end
    self.colour=g.newQuad(0,128,32,32,sheet:getDimensions())
  end
  for i,digit in ipairs{floor(value/100),floor(value/10)%10,value%10} do g.draw(sheet,self.quads[digit],120+i*32,128) end
  g.draw(sheet,self.colour,0,144)
end

function Scene:bottom()
  local g,ui=love.graphics,self.ui
  g.draw(ui:image(art,4,6,3,{opaque=true}))
  self:balls(below)
  local pictures=self:pictures()
  for i=3,1,-1 do
    local look=self.own[i]
    local pose=pictures:pose(look.seq,self.time-look.at)
    local corner=pictures.cells[pose.cell_id+1].oams[1]
    local mon=look.mon
    g.draw(Portrait.get(ui.cart,Portrait.of(mon),true,1,mon.gender==1,mon.shiny),
      look.x+pose.translate_x+corner.draw_x,look.y+pose.translate_y+corner.draw_y)
  end
  self:bursts(below)
  for _,look in ipairs(self.own) do
    if look.condition=="stunned" then self:common():draw(2,self.time,look.x,look.y-16)
    elseif look.condition=="tired" then pictures:draw(0,self.time,look.x,look.y-16) end
  end
  g.push()
  if self.shaking%2==1 then g.translate(0,8) end
  g.draw(ui:image(art,5,7,3))
  g.draw(ui:image(art,5,8,3))
  self:digits(self.score)
  ui:write(self.course.teams[1].name,40,152,{ink=15,shade=14})
  g.pop()
  self.hud:top()
  self.stylus:draw()
end

function Scene:top()
  local ui=self.ui
  local marks=self:marks()
  love.graphics.draw(ui:image(art,1,2,0,{opaque=true}))
  for _,look in ipairs(self.others) do look.mon:draw(look.x,look.y,{hidden=true}) end
  for _,k in ipairs(order) do
    local look=self.others[k]
    look.mon:draw(look.x,look.y,{shadow=false})
  end
  self:balls(0)
  self:bursts(0)
  for _,look in ipairs(self.others) do
    if look.condition=="stunned" then self:common():draw(2,self.time,look.x,look.mark)
    elseif look.condition=="tired" then marks:draw(0,self.time,look.x,look.mark) end
  end
  for i=1,3 do marks:draw(i+1,self.time,272-i*88,24) end
  marks:draw(5,self.time,8,8)
  local timer=ui:hud().timer
  timer:draw(floor(self.seconds/10)+1,0,24,8)
  timer:draw(self.seconds%10+1,0,40,8)
  for i=1,3 do ui:write(self.course.teams[i+1].name,280-i*88,16,{ink=15,shade=14}) end
  for _,look in ipairs(self.own) do
    if look.mark then marks:draw(6,self.time-look.mark.at,look.mark.x,look.mark.y) end
  end
  if self.total then ui:message(309,164,{self.total},0,160,256,{font=ui.bold,ink=15,shade=14}) end
  self.hud:bottom()
end

return Event
