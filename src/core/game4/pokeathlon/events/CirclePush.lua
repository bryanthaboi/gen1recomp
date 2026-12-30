-- Circle Push: twelve Pokémon shove each other about a ring. Whoever stands
-- in a circle when the lights around it have gone out scores, six times over
-- (pokeathlon_circle_push.c).
--
-- A place is the middle of what can be seen of a Pokémon, in 1/4096 pixel.
-- What is on the screen is one frame behind: the event plays, and shows what
-- it had sent out to all players the frame before.
local Binary=require("src.import.gen5.Binary")
local Data=require("src.core.game4.pokeathlon.Data")
local Hud=require("src.core.game4.pokeathlon.Hud")
local Mons=require("src.core.game4.pokeathlon.Mons")
local Stylus=require("src.core.game4.pokeathlon.Stylus")
local UiArt=require("src.core.game4.UiArt")
local Field=require("src.core.game4.pokeathlon.events.CirclePushField")
local Fx=require("src.core.game4.pokeathlon.events.CirclePushMath")
local Screen=require("src.core.game4.pokeathlon.events.CirclePushScreen")
local Course -- loaded late, it loads the events
local floor=math.floor
local Event={number=2,built=true}
local Scene={}
Scene.__index=Scene

local art="a/1/6/7"
local starts={{{40,40},{40,72},{88,40}},{{216,40},{168,40},{216,72}},{{40,168},{88,168},{40,146}},{{216,168},{216,146},{168,168}}}
local reach=80
local rounds=6
local dirs={up=1,down=2,left=3,right=4}
local effects={1,2,3,[5]=4}
local pointSounds={2189,2189,2190,2191}
local sounds={alarm=1751,zero=2255,tired=2192,swap=2207}
-- The jolt of a layout that has just come down, and the hop of a scorer.
local shakes={-3,-2,-1,1,2,3,-3,-2,-1,1,2,3,-3,-2,-1,1,2,3}
local hops={-4,-2,0,2,4}
local shrink,drop={1,.9,.8,.7,.6,.5},{0,2,6,10,14,16}

-- ------- one of the twelve

local Pusher={}
Pusher.__index=Pusher
-- From the middle of what can be seen to the ground below, and back.
function Pusher:ground(x,y) return x,y-self.middle+self.size-self.mon.lift end
function Pusher:centre(x,y) return x,y+self.mon.lift-self.size+self.middle end
function Pusher:circle() return self.x,self.y+(self.size-self.middle-self.offset)*4096 end
function Pusher:stop() self.tx,self.ty=self.x,self.y end
function Pusher:outside(x,y)
  local gx,gy=self:ground(Fx.pixel(x),Fx.pixel(y))
  return gx<16 or gx>=240 or gy<16 or gy>=176
end
function Pusher:meets(other)
  local ax,ay=self:circle()
  local bx,by=other:circle()
  return Fx.mag(ax-bx,ay-by)<=(self.radius+other.radius)*4096
end
function Pusher:rest()
  if self.tired then
    self.tiredFor=self.tiredFor-1
    if self.tiredFor==0 then self.tired,self.stamina=false,self.most end
  else self.stamina=math.min(self.most,self.stamina+2) end
end

function Event.new(ui,course)
  Course=Course or require("src.core.game4.pokeathlon.Course")
  local cart=ui.cart
  local self=setmetatable({ui=ui,course=course,phase="count",pushers={},contacts={},
    scores={0,0,0,0},timer=0,beat=0,round=0,packetTeam=1,layout=0,nextLayout=0,
    grip={},input={},host={},banner=-128,blend=12,shake=0,hop=0},Scene)
  local bumps=Binary.reader(cart:member("a/1/7/0",11))
  local sheet=Binary.reader(cart:member("a/1/7/0",1))
  local function row(n,star) return sheet.u32((n*5+star)*4) end
  self.layouts=Field.layouts(cart)
  local own={}
  for team=1,Data.teams do
    for member,mon in ipairs(course.teams[team].mons) do
      local body,wide=Mons.new(ui,mon,team),mon.file.wide
      local size=body.half*2
      local p=setmetatable({slot=(team-1)*3+member-1,team=team,member=member,mon=body,size=size,
        middle=body.top+floor((size-body.top)/2),offset=bumps.u32((wide-1)*8),radius=bumps.u32((wide-1)*8+4),
        push=row(0,mon.stats[Data.power]),most=row(1,mon.stats[Data.skill]),run=row(2,mon.stats[Data.stamina]),
        jumps=mon.stats[Data.jump]>0,tall=mon.file.height,state="in",dir=dirs.down,boost=0,boostFor=0,tired=false,tiredFor=0,
        points=0,cell=-1,fall=0,age=0},Pusher)
      p.stamina=p.most
      local at=starts[team][member]
      local x,y=p:centre(at[1],at[2])
      p.x,p.y=x*4096,y*4096
      p:stop()
      p.mon:pose("walk",p.dir-1)
      if team==1 then own[member]={x,y} end
      self.pushers[p.slot],self.contacts[p.slot]=p,{}
    end
  end
  self.mind=Field.Mind.new(ui.random,self.layouts,self.pushers)
  self.stylus=Stylus.new(ui,{x=64,y=72,speed=5})
  self.shown=self:packet()
  self.screen=Screen.new(ui,course)
  self.hud=Hud.new(ui,{event=2,start=own})
  ui:reveal(6)
  return self
end

function Scene:count(p,name) Course.count(self.course,p.team,p.member,name) end

-- What everybody gets to see of this frame. The points come one team at a time.
function Scene:packet()
  local out={mons={},timer=self.timer,layout=self.nextLayout,scorer=self.scorer,effect=self.effect,over=self.round>=rounds,
    zero=self.zero,scoring=self.scoring,team=self.packetTeam,points=self.scores[self.packetTeam],round=self.round+1}
  for i=0,11 do
    local p=self.pushers[i]
    local function clip(v) return math.max(0,math.min(255,Fx.pixel(v))) end
    out.mons[i]={x=clip(p.x),y=clip(p.y),dir=p.dir,state=p.state,tired=p.tired}
  end
  self.packetTeam=self.packetTeam%4+1
  self.zero,self.scorer,self.effect=nil,nil,nil
  return out
end

-- ------- a round

function Scene:score()
  local found={{},{},{},{}}
  for i=0,11 do
    local p=self.pushers[i]
    if p.state=="in" then
      local x,y=p:ground(Fx.pixel(p.x),Fx.pixel(p.y))
      local circle,n=Field.circle(self.layouts,self.layout,x,y)
      if circle then
        p.points=p.points+circle.points
        table.insert(found[n],{p=p,points=circle.points})
      end
    end
  end
  self.scorers,self.next={},1
  for _,list in ipairs(found) do for _,v in ipairs(list) do self.scorers[#self.scorers+1]=v end end
end

function Scene:respawn()
  for i=0,11 do
    local p=self.pushers[i]
    if p.state=="out" then
      local at=starts[p.team][p.member]
      local x,y=p:centre(at[1],at[2])
      p.state,p.x,p.y,p.dir="back",x*4096,y*4096,dirs.down
      p:stop()
    end
  end
end

function Scene:clock()
  if self.waiting then
    if self.host.ready then self.timer,self.scoring,self.waiting=0,nil,nil end
  elseif self.pause then
    self.pause=self.pause-1
    if self.pause==0 then self.pause,self.waiting=nil,true
    elseif self.pause==60 then self.change,self.round=true,self.round+1 end
  elseif self.scoring then
    self.timer=44
    if self.scoreIn>0 then self.scoreIn=self.scoreIn-1
    else
      local v=self.scorers[self.next]
      if not v then
        self:respawn()
        self.pause=90
      else
        self.scorer,self.effect=v.p.slot,effects[v.points]
        self.scores[v.p.team]=self.scores[v.p.team]+v.points
        self.next,self.scoreIn=self.next+1,6
        self:count(v.p,"points")
      end
    end
  else
    self.beat=self.beat+1
    if self.beat>=(self.round<1 and 8 or self.round<3 and 6 or 4) then
      self.beat,self.timer=0,self.timer+1
      if self.timer>=43 then
        self.zero,self.scoring,self.scoreNow,self.scoreIn=true,true,true,20
        self.hand=nil
        for i=0,11 do
          local p=self.pushers[i]
          p:stop()
          p.stamina,p.tired,p.tiredFor,p.boost,p.boostFor=p.most,false,0,0,0
        end
      end
    end
  end
end

-- The nearest of the own three; the one nearest to the hand gets a jolt.
function Scene:nearest(x,y)
  local found,least=nil,reach*4096
  for i=0,2 do
    local p=self.pushers[i]
    local d=Fx.mag((Fx.pixel(p.x)-x)*4096,(Fx.pixel(p.y)-y)*4096)
    if d<least then found,least=p,d end
  end
  return found
end
local function jolt(p) p.boost,p.boostFor=2,3 end

function Scene:control()
  local input,touch=self.host,self.grip
  if input.x then
    touch.new=not touch.new and not touch.held
    touch.held=true
  else touch.new,touch.held=false,false end
  if touch.new then
    local mons=self.pushers
    if mons[0].state~="out" or mons[1].state~="out" or mons[2].state~="out" then
      local p=self:nearest(input.x,input.y)
      if p then self.hand=p;jolt(p) end
    end
  elseif touch.held then
    local p=self.hand
    if p then
      p.tx,p.ty=input.x*4096,input.y*4096
      p.reckless=p:outside(p.tx,p.ty)
    end
  else self.hand=nil end
  local p=self.mind:tick(self.nextLayout)
  if p then jolt(p) end
end

-- ------- moving and pushing

-- Whether nobody it touches stands in the way.
function Scene:free(p,dx,dy)
  for i=0,11 do
    local other=self.contacts[p.slot][i]
    if other and Fx.dot(dx,dy,other.x-p.x,other.y-p.y)>0 then return false end
  end
  return true
end

function Scene:step(p)
  p.pushing,p.vx,p.vy=false,0,0
  local dx,dy=p.tx-p.x,p.ty-p.y
  local distance=Fx.mag(dx,dy)
  if distance==0 then return p:rest() end
  local nx,ny=Fx.normal(dx,dy)
  local step=4096*(p.tired and .5 or Fx.single(p.run/10))
  local x,y=p.tx,p.ty
  if distance>step then
    dx,dy=Fx.scaled(floor(step),nx,ny)
    x,y=p.x+dx,p.y+dy
  end
  local fx,fy=Fx.normal(nx,ny)
  if math.abs(fx)>=math.abs(fy) then p.dir=fx>0 and dirs.right or dirs.left
  else p.dir=fy>0 and dirs.down or dirs.up end
  if p.state~="in" then p.stamina,p.x,p.y=0,x,y
  elseif self:free(p,dx,dy) then
    p:rest()
    p.x,p.y=x,y
  elseif not p.tired then
    p.pushing=true
    p.vx,p.vy=Fx.scaled(floor(4096*Fx.single(Fx.single(p.push/10)+p.boost)),nx,ny)
    if p.stamina>0 then p.stamina=p.stamina-1 end
  end
end

-- A push goes on through everybody who is touched, whole if it hits nearly
-- head on, else only the part of it that points at the next one.
function Scene:spread(from)
  local moved,open={},{}
  local function visit(p,vx,vy)
    local all=moved[p.slot] or {0,0}
    moved[p.slot]=all
    all[1],all[2]=all[1]+vx,all[2]+vy
    local ahead={}
    for i=0,11 do
      local other=self.contacts[p.slot][i]
      if other then
        local dx,dy=other.x-p.x,other.y-p.y
        if Fx.dot(vx,vy,dx,dy)>0 then ahead[#ahead+1]={other,dx,dy} end
      end
    end
    open[p.slot]=true
    for _,v in ipairs(ahead) do
      if not open[v[1].slot] then
        -- All that has reached this one goes on, also what came another way.
        local ax,ay=Fx.normal(all[1],all[2])
        local bx,by=Fx.normal(v[2],v[3])
        local cos=Fx.dot(ax,ay,bx,by)
        if cos>=2896 then visit(v[1],all[1],all[2])
        else visit(v[1],Fx.scaled(Fx.mul(cos,Fx.mag(all[1],all[2])),bx,by)) end
      end
    end
    open[p.slot]=nil
  end
  visit(from,from.vx,from.vy)
  return moved
end

function Scene:push()
  local before,pushers,all={},{},{}
  for i=0,11 do
    local p=self.pushers[i]
    if p.pushing and p.state=="in" then pushers[#pushers+1]=p end
    before[i]={p.tx-p.x,p.ty-p.y}
  end
  if #pushers==0 then return end
  for n,p in ipairs(pushers) do all[n]=self:spread(p) end
  for n,own in ipairs(pushers) do
    for i=0,11 do
      local p,by=self.pushers[i],all[n][i]
      if by then
        p.x,p.y=p.x+by[1],p.y+by[2]
        if Fx.mag(by[1],by[2])~=0 and not p.pushing then p:stop() end
      end
    end
    if own.stamina==0 then
      if self.hand==own then self.hand=nil end
      own.tired,own.tiredFor,own.pushing=true,60,false
      own:stop()
    end
  end
  for i=0,11 do
    local p,was=self.pushers[i],before[i]
    if Fx.dot(was[1],was[2],p.tx-p.x,p.ty-p.y)<0 then p:stop() end
  end
end

function Scene:move()
  for i=0,11 do
    local p=self.pushers[i]
    if p.boost>0 then
      p.boostFor=p.boostFor-1
      if p.boostFor<=0 then p.boost=0 end
    end
    if p.state~="out" and p:outside(p.x,p.y) then
      p.state,p.tired,p.tiredFor="out",false,0
      self:count(p,"falls");self:count(p,"failures")
      if p.reckless then self:count(p,"selfImpedes") end
      p.reckless=false
    end
  end
  -- Whoever comes back is in the way of nobody until there is room.
  for i=0,11 do
    local p=self.pushers[i]
    if p.state=="back" then
      local clear=true
      for j=0,11 do
        local other=self.pushers[j]
        if other~=p and other.state~="out" and p:meets(other) then clear=false;break end
      end
      if clear then p.state="in" end
    end
  end
  for i=0,11 do if self.pushers[i].state~="out" then self:step(self.pushers[i]) end end
  self:push()
end

function Scene:touching()
  for i=0,11 do
    for j=i+1,11 do
      local a,b=self.pushers[i],self.pushers[j]
      local meet=a.state=="in" and b.state=="in" and a:meets(b)
      self.contacts[i][j],self.contacts[j][i]=meet and b or nil,meet and a or nil
    end
  end
end

function Scene:play()
  self:clock()
  self.host={x=self.input.x,y=self.input.y,ready=self.input.ready}
  if not self.scoring then self:control() end
  self:move()
  self:touching()
  if self.scoreNow then self.scoreNow=nil;self:score() end
  self.sent=self:packet()
end

-- ------- what the players get to see

function Scene:alarm(now)
  if now.timer==0 then self.alarmed=nil
  elseif now.timer<43 and not self.alarmed then
    local from=now.round<=1 and 32 or now.round<=3 and 28 or 21
    if now.timer>=from then self.ui:effect(sounds.alarm);self.alarmed=true end
  end
  if now.zero then self.ui:effect(sounds.zero) end
end

function Scene:show(now)
  local ui=self.ui
  if not now.scoring then self.input.ready=nil end
  if now.layout~=self.layout then
    self.layout=now.layout
    for i=0,11 do self.pushers[i].paled=nil end
    self.changing={state="slide",fade=0,slide=0,shake=0}
  end
  self:alarm(now)
  self.screen:setRound(now.round)
  local out={}
  for i=0,11 do
    local p,at=self.pushers[i],now.mons[i]
    if at.state=="out" then
      out[i]=true
      if p.falling==nil then p.falling,p.fall=true,0
      elseif p.fall<13 then p.fall=p.fall+1 end
    else
      p.falling,p.fall=nil,0
      if at.tired and p.team==1 and not ui:playing(sounds.tired) then ui:effect(sounds.tired) end
      if at.state=="back" and not p.paled then p.paled,p.pale=true,true
      elseif at.state=="in" and p.paled then p.paled,p.pale=nil,nil end
      p.mon:pose("walk",at.dir-1)
      if not now.scoring then p.mon:step() end
      if now.scorer==i then
        p.effect,p.effectAt=now.effect+2,ui.tick
        ui:effect(pointSounds[now.effect])
        self.screen:event(p.team,now.effect)
        if not self.hopper then self.hopper,self.hopAt=i,0 end
      end
      if p.team==1 then
        local x,y=p:ground(at.x,at.y)
        p.safe=at.state=="in" and Field.circle(self.layouts,self.layout,x,y) and true or false
      end
    end
    -- What is moved now is seen until the next frame.
    p.lift=0
    if not out[i] then
      if p.team==1 and p.jumps then p.lift=p.lift+self.shake end
      if now.scoring and self.hopper==i and p.jumps then p.lift=p.lift+self.hop end
    end
  end
  if self.bounced and not now.scoring then self:settle() end
  if now.scoring then self.bounced=true end
  self.screen:setScore(now.team,now.points)
  self.screen:tick(now.scoring,out)
end

-- A new round has begun: whatever still moved is where it belongs.
function Scene:settle()
  if self.changing then self.input.ready=true end
  self.changing,self.hopper,self.bounced=nil,nil,nil
  self.banner,self.blend,self.shake,self.hop=-128,12,0,0
end

function Scene:update(now)
  if now.over then
    self.phase,self.still="finish",true
    self.points=self.screen.score
    return
  end
  if self.change then
    self.nextLayout=Field.next(self.ui.random,self.nextLayout,self.round)
    self.change=nil
  end
  if self.pen.began then self.course.instructions=math.min(9999,self.course.instructions+1) end
  self:show(now)
end

-- The circles fade into the new ones while the banner comes down; when it has
-- gone the ring shakes, and the round begins.
function Scene:relayout()
  local c=self.changing
  if c.fade then
    c.fade=c.fade+1
    if c.fade<=5 then self.blend=12-floor(c.fade*12/5)
    elseif c.fade==7 then
      self.circles=self.layout
      self.ui:effect(sounds.swap)
    elseif c.fade>7 and c.fade<=12 then self.blend=floor((c.fade-7)*12/5)
    elseif c.fade>12 then c.fade=nil end
  end
  if c.state=="slide" then
    c.slide=c.slide+1
    if c.slide<=5 then self.banner=floor(c.slide*128/5)-128
    elseif c.slide>25 then self.banner=floor((c.slide-25)*128/5) end
    if c.slide==30 then c.state="jolt" end
  elseif c.state=="jolt" then
    -- One frame in which nothing moves yet.
    c.state="shake"
  elseif c.shake then
    c.shake=c.shake+1
    self.shake=self.shake+shakes[c.shake]
    if c.shake==18 then c.shake,self.shake=nil,0 end
  else
    self.changing=nil
    self.input.ready=true
  end
end
function Scene:effects()
  if self.hopper then
    self.hopAt=self.hopAt+1
    self.hop=self.hop+hops[self.hopAt]
    if self.hopAt==5 then self.hopper,self.hop=nil,0 end
  end
  if self.changing then self:relayout() end
end

-- A touch that is over before the next frame still counts for one.
function Scene:touch(x,y) self.tap={x=x,y=y} end
function Scene:tick()
  if next(self.ui.fades) then return end
  local phase=self.phase
  self.ui.held,self.tap=self.ui.held or self.tap,nil
  self.pen=self.stylus:tick()
  if phase=="count" then
    if self.hud:begin() then self.phase="play" end
    for i=0,11 do self.pushers[i].mon:step() end
  elseif phase=="play" then
    local now=self.sent or self.shown
    self:play()
    self.shown=now
    self:update(now)
    self.input.x,self.input.y=nil,nil
    if self.pen.down then self.input.x,self.input.y=floor(self.pen.x),floor(self.pen.y) end
  elseif phase=="finish" then
    if self.hud:finish(function() self.told=true;return self.points end) then
      self.phase="out"
      self.ui:dim(-1,6)
    end
  elseif phase=="out" then
    self.result={0,0,0,0}
    for i=0,11 do
      local p=self.pushers[i]
      self.result[p.team]=self.result[p.team]+p.points
    end
    self.done=true
    return
  end
  if not self.still then self.age=self.ui.tick end
  self:effects()
end

-- ------- the picture

-- The lights around the ring, in the order they go out.
local function light(n)
  if n<=6 then return (n-1)*2+18,2
  elseif n<=15 then return 28,(n-7)*2+4
  elseif n<=28 then return 26-(n-16)*2,20
  elseif n<=37 then return 2,18-(n-29)*2 end
  return (n-38)*2+4,2
end
function Scene:lights()
  local g,ui=love.graphics,self.ui
  local image,quads=ui:image(art,5,7,4),ui.shared.circleLights
  if not quads then
    quads={}
    for n=1,42 do local x,y=light(n);quads[n]=g.newQuad(x*8,y*8,16,16,image:getDimensions()) end
    quads.off={UiArt.tiles(ui.cart,art,5,4,4,1,{first=0x122}),UiArt.tiles(ui.cart,art,5,4,4,1,{first=0x142})}
    ui.shared.circleLights=quads
  end
  for n=math.min(42,self.shown.timer)+1,42 do
    local x,y=light(n)
    g.draw(image,quads[n],x*8,y*8)
  end
  if self.shown.timer>=43 then for i=0,1 do g.draw(quads.off[i+1],112,16+i*8) end end
end

local gray=[[vec4 effect(vec4 color,Image tex,vec2 at,vec2 screen){
  vec4 c=Texel(tex,at);
  float v=floor(dot(floor(c.rgb*31.+.5),vec3(76.,151.,29.))/256.)/31.;
  return vec4(vec3(v),c.a)*color;
}]]
function Scene:body(p,x,y,gone)
  local g,ui=love.graphics,self.ui
  local options={shadow=false}
  local pivot=1
  if gone then
    pivot=shrink[floor(math.max(0,p.fall-1)/2)+1]
    options.scale=pivot
  end
  if p.pale then
    ui.shared.pale=ui.shared.pale or g.newShader(gray)
    g.setShader(ui.shared.pale)
  end
  -- It shrinks around the middle of what can be seen of it.
  p.mon:draw(x+p.mon.half*(1-pivot),y+p.middle*(1-pivot),options)
  if p.pale then g.setShader() end
end

function Scene:bottom()
  local g,ui,now=love.graphics,self.ui,self.shown
  g.draw(ui:image(art,5,6,4,{opaque=true}))
  local marks=ui:sprites(art,0,3,2,1)
  for _,c in ipairs(self.layouts[self.circles or 0]) do
    marks:draw(c.kind-1,0,c.x,c.y,{alpha=self.blend/16})
  end
  self:lights()
  local order={}
  for i=0,11 do
    local p,at=self.pushers[i],now.mons[i]
    local x,y=p:ground(at.x,at.y)
    local gone=at.state=="out"
    if not gone or p.fall<13 then
      local v={p=p,x=x,y=y,at=at,gone=gone,depth=y}
      if gone and y>=176 then v.y=y+drop[floor(math.max(0,p.fall-1)/2)+1] end
      order[#order+1]=v
    end
  end
  table.sort(order,function(a,b)
    if a.depth~=b.depth then return a.depth<b.depth end
    return a.p.slot>b.p.slot
  end)
  local shared=ui:hud()
  for _,v in ipairs(order) do
    if not v.gone and not v.p.mon.buried then shared.shadow:draw(v.p.mon.art.large and 1 or 0,0,v.x,v.y) end
  end
  for _,v in ipairs(order) do shared.ring:draw(v.p.team-1,self.age or 0,v.x,v.y+(v.p.lift or 0)) end
  for _,v in ipairs(order) do self:body(v.p,v.x,v.y+(v.p.lift or 0),v.gone) end
  for _,v in ipairs(order) do
    if v.at.tired and not v.gone then
      ui:sprites(art,25,28,27,26):draw(0,self.age or 0,v.at.x,v.at.y-(v.p.tall==3 and 16 or 8))
    end
  end
  for _,v in ipairs(order) do
    if v.p.team==1 then
      shared.mark:draw(v.p.safe and 1 or 0,self.age or 0,v.x,v.y+(v.p.lift or 0)+v.p.mon.lift-v.p.mon.half)
    end
  end
  for i=0,11 do
    local p,at=self.pushers[i],now.mons[i]
    if p.effect then ui:sprites(art,25,28,27,26):draw(p.effect,(self.age or 0)-p.effectAt,at.x,at.y) end
  end
  if self.banner>-128 and self.banner<128 then g.draw(ui:image(art,9,10,8),0,self.banner) end
  if self.told then ui:message(309,158,{self.points},0,160,256,{font=ui.bold,ink=15,shade=14}) end
  self.hud:bottom()
  self.stylus:draw()
end
function Scene:top()
  self.screen:draw()
  self.hud:top()
end

function Event.words(ui,score) return ui:text(309,293,{score}) end

return Event
