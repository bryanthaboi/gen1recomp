-- Lamp Jump: the three stand on a trampoline; dragging one down and letting
-- it go throws it up at the lamps on both screens (pokeathlon_lamp_jump.c).
--
-- Places here go over both screens: the upper one is 0 to 191, the touch
-- screen 192 to 383, with nothing between them. Heights count from the
-- trampoline, 64 to a pixel, and are whole numbers as on the cartridge.
local Binary=require("src.import.gen5.Binary")
local Data=require("src.core.game4.pokeathlon.Data")
local Hud=require("src.core.game4.pokeathlon.Hud")
local Mons=require("src.core.game4.pokeathlon.Mons")
local Stylus=require("src.core.game4.pokeathlon.Stylus")
local Course -- loaded late, it loads the events
local floor,min,max,sqrt=math.floor,math.min,math.max,math.sqrt
local Event={number=5,built=true}
local Scene={}
Scene.__index=Scene

local art="a/1/6/8"
local one=4096
local ground=288
local ticks=1800
local columns=128
local radius=80 -- how near a touch has to be
local held=7 -- so many ticks later it is let go by itself
local left,right=32*one,223*one
local deepest=-6144
local lampRadius=8
local lamps={{16,8},{4,11},{12,11},{20,11},{28,11},{8,14},{16,14},{24,14},{4,17},{12,17},{20,17},{28,17},{8,20},{16,20},
  {24,20},{4,23},{12,23},{20,23},{28,23},{8,25},{16,25},{24,25},{4,28},{12,28},{20,28},{28,28},{8,31},{16,31},{24,31}}
local relight,lit=240,25
-- How much higher each further lamp of one jump sounds.
local pitches={0,128,256,320,448}
local sounds={pull=2242,flat=1523,bounce=1622,lamp=2189,bump=2211,stunned=2192}

-- C divides toward zero.
local function int(v) return v<0 and -floor(-v) or floor(v) end
local function limit(v,low,high) return v<low and low or v>high and high or v end
local function length(x,y) return sqrt(x*x+y*y) end

function Event.words(ui,score) return ui:text(309,296,{score}) end

function Event.new(ui,course)
  Course=Course or require("src.core.game4.pokeathlon.Course")
  local cart=ui.cart
  local self=setmetatable({ui=ui,course=course,phase="count",clock=0,timer=ticks,mons={},lamps={},relight=0,effects={},
    nextEffect=0,flat={},marks={0,0,0,0},held=0},Scene)
  local rows=Binary.reader(cart:member("a/1/7/0",6))
  local bumps=Binary.reader(cart:member("a/1/7/0",16))
  local start={}
  for i,mon in ipairs(course.teams[1].mons) do
    local wide,x=mon.file.wide,64*i
    local v={mon=Mons.new(ui,mon,1),x=x*one,shownX=x*one,column=x/2,height=0,velocity=0,launch=0,aside=0,score=0,combo=0,
      fresh=true,touching={},stun=0,dent={},
      bounce=rows.s32(mon.stats[Data.jump]*4),stunTicks=rows.s32((5+mon.stats[Data.skill])*4),
      flick=rows.s32((10+mon.stats[Data.speed])*4),
      offset=bumps.s32((wide-1)*8),radius=bumps.s32((wide-1)*8+4)%256}
    v.mon:pose("walk",1)
    self.mons[i]=v
    start[i]={x,floor(v.mon:middle(ground))-192}
  end
  for i,at in ipairs(lamps) do self.lamps[i]={x=at[1]*8,y=at[2]*8} end
  for i=1,columns do self.flat[i]=0 end
  for _,v in ipairs(self.mons) do for i=1,columns do v.dent[i]=0 end end
  self.surface=self.flat
  self:lines()
  -- The other teams are only reckoned: how good each is, and who of it.
  self.others={}
  for team=2,Data.teams do
    local other={team=team,jump=0,speed=0,upTo={}}
    for i,mon in ipairs(course.teams[team].mons) do
      other.jump,other.speed=other.jump+mon.stats[Data.jump],other.speed+mon.stats[Data.speed]
      other.upTo[i]=other.jump
    end
    self.others[team-1]=other
  end
  self.turn,self.wait=1,0
  self.stylus=Stylus.new(ui,{x=128,y=72,speed=6})
  self.hud=Hud.new(ui,{event=5,start=start})
  ui:reveal(6)
  return self
end

function Scene:count(member,name,n) Course.count(self.course,1,member,name,n) end
function Scene:score()
  local sum=0
  for _,v in ipairs(self.mons) do sum=sum+v.score end
  return min(Data.maxTotal,sum)
end

-- ------- the trampoline

-- Pressed down at one column, the cloth goes straight up to both edges.
function Scene:press(v,depth)
  local n,negative=v.column,-depth
  for i=0,n-1 do v.dent[i+1]=-int(negative*(i+1)/(n+1)) end
  v.dent[n+1]=depth
  for i=0,126-n do v.dent[n+2+i]=-int((127-n-i)*negative/(128-n)) end
end

-- Between two that press it down it is a straight line. Line 1 starts at the
-- first Pokémon, 2 at the second, 3 at the third.
function Scene:lines()
  self.line={}
  for n=1,3 do
    local a,b=self.mons[n],self.mons[n%3+1]
    if a.column>b.column then a,b=b,a end
    local from,span=a.dent[a.column+1],b.column-a.column
    local delta=b.dent[b.column+1]-from
    self.line[n]={from=a.column,to=b.column,base=from,delta=delta,span=span}
  end
end
local function lineAt(line,column)
  if column<=line.from or column>=line.to then return 0 end
  return line.base+int(line.delta*(column-line.from)/line.span)
end
function Scene:stretch()
  self:lines()
  local surface={}
  for i=1,columns do
    local low=0
    for n,v in ipairs(self.mons) do low=min(low,v.dent[i],lineAt(self.line[n],i-1)) end
    surface[i]=low
  end
  self.surface=surface
end
-- The cloth where it stands, without what it does to it itself.
function Scene:under(v)
  local low=0
  for n,other in ipairs(self.mons) do
    if other~=v then low=min(low,other.dent[v.column+1],lineAt(self.line[n],v.column)) end
  end
  return low
end

-- ------- jumping

function Scene:launch(v,x,y)
  if y<=0 or v.jumping then return end
  local pull=int(int(min(y,112)*one/64)/2.5)
  v.aside=int(limit(int(-x*one/4),-10*one,10*one)*v.flick/12)
  v.velocity,v.launch,v.jumping=-pull,-pull,true
  self.ui:effect(sounds.pull)
end

local function rest(v,height) v.airborne,v.jumping,v.height,v.launch,v.velocity=false,false,height,0,0 end

function Scene:fly(v,under)
  v.height=v.height+v.velocity
  if v.aside~=0 and v.height>0 then v.x=limit(v.shownX+v.aside,left,right) end
  if v.height>under then
    v.velocity=max(v.velocity-128,-v.launch)
  elseif v.velocity<0 then
    v.airborne=false
    v.aside=v.aside>0 and max(0,v.aside-2*one) or min(0,v.aside+2*one)
    v.velocity=min(v.velocity,-128)
    v.launch=v.velocity
  else
    rest(v,under);self:press(v,0)
  end
end

function Scene:sink(v,member,under)
  v.height=v.height+v.velocity
  if v.height<deepest then v.height,v.velocity=deepest,0 end
  if v.height>=under then
    self:press(v,0)
    if v.fresh then v.velocity=int(v.bounce*v.velocity/12) end
    v.velocity=int(min(v.velocity,2200)*9/10)
    if v.velocity==0 then
      if v.fresh then self.ui:effect(sounds.flat) end
      rest(v,under)
    elseif v.velocity>0 then
      if v.velocity<=1408 and not v.fresh then rest(v,under)
      else
        v.airborne,v.launch,v.fresh=true,v.velocity,false
        self.ui:effect(sounds.bounce)
        self:count(member,"jumps")
      end
    end
  elseif v.velocity<0 then v.velocity=min(0,int(v.velocity+819.2))
  else v.velocity=min(-v.launch,int(v.velocity+1024/3)) end
end

function Scene:jump(v,member)
  if not v.jumping then return end
  local under=self:under(v)
  if v.airborne then self:fly(v,under) else self:sink(v,member,under) end
  if not v.airborne or not v.jumping or v.velocity==0 then v.combo=0 end
  if v.jumping and not v.airborne then self:press(v,v.height) end
  if not v.jumping then v.fresh=true end
end

-- Where it can be hit, from both screens' top.
local function circle(v)
  return floor(v.x/one),int((ground*one-v.height*64)/one)+v.mon.lift-v.offset
end

function Scene:hitLamps(v,member)
  local x,y=circle(v)
  for _,lamp in ipairs(self.lamps) do
    if lamp.lit and length(x-lamp.x,y-lamp.y)<=v.radius+lampRadius then
      -- Each further one before it comes down is worth a point more.
      v.combo=min(5,v.combo+1)
      v.score=min(Data.maxTotal,v.score+v.combo)
      lamp.lit,lamp.hit,lamp.points=false,self.clock,v.combo
      self.lampHit=true
      self.ui:effect(sounds.lamp,pitches[v.combo])
      self:count(member,"points")
    end
  end
end

-- Two that meet are both dazed. In the air they swap their speed, otherwise
-- they are pushed apart.
function Scene:collide()
  for i,a in ipairs(self.mons) do
    for j,b in ipairs(self.mons) do
      if i~=j then
        local ax,ay=circle(a)
        local bx,by=circle(b)
        local far=length(bx-ax,by-ay)
        if far>a.radius+b.radius then a.touching[j],b.touching[i]=false,false
        elseif not b.touching[i] then
          a.stun,b.stun=a.stunTicks,b.stunTicks
          local part=far>0 and a.radius/far or 0
          self.effects[self.nextEffect+1]={x=ax+(bx-ax)*part,y=ay+(by-ay)*part,at=self.clock}
          self.nextEffect=(self.nextEffect+1)%3
          self.ui:effect(sounds.bump)
          for _,n in ipairs{i,j} do self:count(n,"tackles");self:count(n,"failures") end
          if a.airborne and b.airborne and a.height>0 and b.height>0 then
            if not a.touching[j] then
              a.touching[j],b.touching[i]=true,true
              a.velocity,b.velocity=max(0,b.velocity),max(0,a.velocity)
              a.aside,b.aside=b.aside,a.aside
            end
          else
            local push=a.x<=b.x and 16*one or -16*one
            a.x,b.x=limit(a.x-push,left,right),limit(b.x+push,left,right)
          end
        end
      end
    end
  end
end

function Scene:light()
  if self.relight>0 then self.relight=self.relight-1;return end
  self.relight=relight
  local out={}
  for _,lamp in ipairs(self.lamps) do if not lamp.lit then out[#out+1]=lamp end end
  for _=1,min(lit,#out) do
    local n=self.ui.random(1,#out)
    out[n].lit=true
    out[n]=out[#out];out[#out]=nil
  end
end

-- ------- the player

-- The nearest one that isn't dazed.
function Scene:at(x,y)
  local best,nearest=radius
  for _,v in ipairs(self.mons) do
    if v.stun==0 then
      local far=length(floor(v.x/one)-x,floor(v.mon:middle(int((96*one-v.height*64)/one)))-y)
      if far<best then best,nearest=far,v end
    end
  end
  return nearest
end

function Scene:control()
  local pen=self.stylus:tick()
  if pen.down then self.penX,self.penY=floor(pen.x),floor(pen.y) end
  if pen.began then
    self.course.instructions=min(9999,self.course.instructions+1)
    local v=self:at(self.penX,self.penY)
    if v then self.selected,self.fromX,self.fromY=v,self.penX,self.penY end
  elseif pen.down then
    if self.selected then
      if self.held<held then self.held=self.held+1
      else
        self:launch(self.selected,self.penX-self.fromX,self.penY-self.fromY)
        self.selected,self.held=nil,0
      end
    end
  else
    if self.selected and self.held<held then
      self:launch(self.selected,self.penX-self.fromX,self.penY-self.fromY)
    end
    self.selected,self.held=nil,0
  end
  -- With the pad the hand has as little time to pull as a stylus has.
  pen.speed=self.selected and 14 or 6
end

-- ------- the computer's teams

-- They hit lamps for the marks on the upper screen; what they score is
-- reckoned at the end.
function Scene:think()
  self.wait=self.wait+1
  for _,other in ipairs(self.others) do other.hit=false end
  if self.wait>=3 then self.thinking,self.wait=true,0 end
  if not self.thinking then return end
  local other,random=self.others[self.turn],self.ui.random
  if other.jump>0 and other.speed+other.jump*2+random(0,100)>=100 then
    other.hit=true
    local pick=random(0,other.jump-1)
    for member,upTo in ipairs(other.upTo) do
      if pick<upTo then Course.count(self.course,other.team,member,"points");break end
    end
  end
  self.turn=self.turn+1
  if self.turn>#self.others then self.turn,self.thinking=1,false end
end

function Scene:scores()
  local random,scores=self.ui.random,{self:score()}
  for _,other in ipairs(self.others) do
    local total=0
    for member,mon in ipairs(self.course.teams[other.team].mons) do
      local s=mon.stats
      if s[Data.jump]>0 then
        total=total+random(0,20)+s[Data.skill]*2+s[Data.jump]*6+80+s[Data.speed]*2
        random(0,20) -- drawn but not used
      end
      local bumps=random(0,20)
      Course.count(self.course,other.team,member,"tackles",bumps)
      Course.count(self.course,other.team,member,"failures",bumps)
    end
    scores[other.team]=total
  end
  return scores
end

-- ------- the event

-- Moves the pictures to where the Pokémon are now.
function Scene:show()
  local stunned
  for _,v in ipairs(self.mons) do
    v.shownX=limit(v.x,left,right)
    v.column=floor(floor(v.shownX/one)/2)
    if v.stun>0 then v.mon:pose("turn");stunned=true
    else v.mon:pose("walk",v.jumping and 0 or 1) end
    v.mon:step()
  end
  if stunned and not self.ui:playing(sounds.stunned) then self.ui:effect(sounds.stunned) end
  for team=1,Data.teams do
    local hit
    if team==1 then hit=self.lampHit else hit=self.others[team-1].hit end
    -- A mark that still jumps isn't started anew.
    if hit and self.clock-self.marks[team]>=6.5 then self.marks[team]=self.clock end
  end
  self.clock=self.clock+1
end

function Scene:play()
  self:control()
  self:think()
  self.lampHit=false
  self.timer=self.timer-1
  if self.timer<=0 then
    self.total=self:score()
    self.phase="finish"
    return
  end
  for i,v in ipairs(self.mons) do self:jump(v,i) end
  for i,v in ipairs(self.mons) do self:hitLamps(v,i) end
  for _,v in ipairs(self.mons) do if v.stun>0 then v.stun=v.stun-1 end end
  self:stretch()
  for _,v in ipairs(self.mons) do if not v.jumping then v.height=self.surface[v.column+1] end end
  self:collide()
  self:light()
  self:show()
  self.hud:left(self.timer)
end

-- A touch shorter than a tick still counts as one.
function Scene:touch(x,y) self.tap={x=x,y=y} end
function Scene:tick()
  local ui,phase=self.ui,self.phase
  ui.held,self.tap=ui.held or self.tap,nil
  if phase=="out" then
    if not next(ui.fades) then self.result,self.done=self:scores(),true end
  elseif phase=="count" then
    self:show()
    if not next(ui.fades) and self.hud:begin() then self.phase="play" end
  elseif phase=="play" then self:play()
  elseif self.hud:finish(function() self.shown=self.total;return self.total end) then
    self.phase="out";ui:dim(-1,6)
  end
end

-- ------- the picture

function Scene:sprites() return self.ui:sprites(art,0,3,2,1) end

function Scene:drawLamps(base)
  local s=self:sprites()
  for i=#self.lamps,1,-1 do
    local lamp=self.lamps[i]
    s:draw(lamp.lit and 7 or 8,0,lamp.x,lamp.y-base)
  end
  for pass=1,2 do
    for _,lamp in ipairs(self.lamps) do
      if lamp.hit and self.clock-lamp.hit<11 then
        s:draw(pass==1 and 10 or lamp.points,self.clock-lamp.hit,lamp.x,lamp.y-base)
      end
    end
  end
end
function Scene:drawMons(base)
  local s=self:sprites()
  for i=3,1,-1 do
    local v=self.mons[i]
    v.mon:draw(floor(v.shownX/one),ground-base,{height=ground-int((ground*one-v.height*64)/one),shadow=false})
  end
  for i=3,1,-1 do
    local v=self.mons[i]
    if v.stun>0 then
      local y=int((ground*one-v.height*64)/one)-(v.mon.mon.file.tall and 24 or 16)
      s:draw(11,self.clock,floor(v.shownX/one),y-base)
    end
  end
  for _,effect in pairs(self.effects) do
    if self.clock-effect.at<9 then s:draw(9,self.clock-effect.at,effect.x,effect.y-base) end
  end
end

-- The cloth is a strip of the cartridge's 3D: four units wide and seen from
-- 101 away with an opening of under two degrees, so nearly flat.
local unit=96*(4096/63)/101
function Scene:trampoline()
  local g=love.graphics
  if not self.mesh then self.mesh=g.newMesh((columns+1)*2,"strip","dynamic") end
  local vertices={{128-2*unit,96,0,0,1,5/31,0},{128-2*unit,96+1.5*unit,0,0,1,5/31,0}}
  local r,gr,b=31,5,0
  for i=1,columns do
    local x=128+(i-64)/32*unit
    vertices[#vertices+1]={x,96-self.surface[i]/one*unit,0,0,r/31,gr/31,b/31}
    vertices[#vertices+1]={x,96+1.5*unit,0,0,r/31,gr/31,b/31}
    r,gr,b=(i-1)%31,(9+i)%31,(19+i)%31
  end
  self.mesh:setVertices(vertices)
  g.setColor(1,1,1);g.draw(self.mesh)
end

function Scene:bottom()
  local g,ui=love.graphics,self.ui
  g.draw(ui:image(art,7,8,4,{opaque=true}))
  self:trampoline()
  self:drawLamps(192)
  g.draw(ui:image(art,5,6,4))
  self:drawMons(192)
  if self.shown then ui:message(309,161,{self.shown},0,160,256,{font=ui.bold,ink=15,shade=14}) end
  self.hud:bottom()
  self.stylus:draw()
end

function Scene:top()
  local g,ui=love.graphics,self.ui
  g.draw(ui:image(art,12,13,9,{opaque=true}))
  self:drawLamps(0)
  -- The three digits of the score lie in the same layer as the board.
  local board,sheet=ui:image(art,10,11,9),ui:image(art,10,14,9)
  if not self.quads then
    self.quads={{g.newQuad(0,0,8,64,256,192),0,0},{g.newQuad(104,0,152,64,256,192),104,0},{g.newQuad(0,64,256,128,256,192),0,64}}
    for d=0,9 do self.quads[d+4]=g.newQuad(d%5*32,floor(d/5)*64,32,64,sheet:getDimensions()) end
  end
  for i=1,3 do local q=self.quads[i];g.draw(board,q[1],q[2],q[3]) end
  local score=self:score()
  for i,digit in ipairs{floor(score/100),floor(score/10)%10,score%10} do g.draw(sheet,self.quads[digit+4],i*32-24,0) end
  local s=self:sprites()
  s:draw(12,0,168,8)
  for team=1,Data.teams do
    s:draw(12+team,self.clock-self.marks[team],team==1 and 22 or 166,team==1 and 72 or 8+16*team)
  end
  local seconds=floor(self.timer/30)
  ui:hud().topDigits:draw(floor(seconds/10)+1,0,192,8)
  ui:hud().topDigits:draw(seconds%10+1,0,208,8)
  for team=1,Data.teams do
    ui:write(self.course.teams[team].name,team==1 and 32 or 176,team==1 and 64 or 16*team,{ink=15,shade=14})
  end
  self:drawMons(0)
  self.hud:top()
end

return Event
