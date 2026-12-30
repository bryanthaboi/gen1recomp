-- Relay Run: a minute and a half round a track of 1024 pixels. One of each
-- team runs, flicked forward, until it is tired and another takes over
-- (pokeathlon_relay_run*.c).
--
-- Places and speeds have 4096 to a pixel, as in Pennant Capture. The player's
-- runner always stands 80 pixels from the left of the touch screen.
local Binary=require("src.import.gen5.Binary")
local Data=require("src.core.game4.pokeathlon.Data")
local Fixed=require("src.core.game4.pokeathlon.events.PennantCaptureFixed")
local Hud=require("src.core.game4.pokeathlon.Hud")
local Mons=require("src.core.game4.pokeathlon.Mons")
local Pictures=require("src.core.game4.pokeathlon.events.PennantCapturePictures")
local Stylus=require("src.core.game4.pokeathlon.Stylus")
local UiArt=require("src.core.game4.UiArt")
local Course -- loaded late, it loads the events
local floor,trunc,single,pixel=math.floor,Fixed.trunc,Fixed.single,Fixed.pixel
local Event={number=6,built=true}
local Scene={}
Scene.__index=Scene

local art="a/1/7/8"
local one=Fixed.one
local length,lap,mostLaps,runnerX=2700,1024,60,80
local patch=3
local sizes={48,32,64}
local fine,tired,exhausted=0,1,2
local standing,slow,fast,most=0,1,2,3
local button={width=64,height=32}
-- How good the four squares in front of it are for a computer runner.
local squares={2,4,6,6}
local sounds={lap=2191,spin=2192,button=2203,refused=2204,bump=2211,fast=2215,leave=2228,arrive=2229,land=2230}

-- What the results say about it: whole laps and tenths.
function Event.words(ui,score) return ui:text(309,297,{floor(score/lap),floor(score%lap*10/lap)}) end

function Event.new(ui,course)
  Course=Course or require("src.core.game4.pokeathlon.Course")
  local cart=ui.cart
  local self=setmetatable({ui=ui,course=course,phase="count",clock=0,left=length,teams={},finger={},bumps={},
    cpu={timer=10,turn=0},sign=0,counter={laps=0,timer=0},presses=0},Scene)
  local rows=Binary.reader(cart:member("a/1/7/0",2))
  local function row(n,star) return rows.u32((n*5+star)*4) end
  for t=1,Data.teams do
    local team={index=t,member=1,laps=0,stun=0,recovery=0,grade=standing,hold=0,mons={},members={},distance={0,0,0},
      place=Fixed.vec(0,(t*27+40)*one),speed=Fixed.vec(),swap=0,shown=0,shownSwap=0,step=0,timer=0,shownGrade=standing,
      soundGrade=standing,shownState=fine}
    for i,mon in ipairs(course.teams[t].mons) do
      local s=mon.stats
      local sprite=Mons.new(ui,mon,t)
      sprite.offset,sprite.radius=Fixed.circle(cart,12,mon.file.wide)
      sprite:pose("walk",3)
      team.mons[i]=sprite
      team.members[i]={state=fine,push=single(row(0,s[Data.power])/10),most=row(1,s[Data.skill]),energy=row(1,s[Data.skill]),
        accel=single(row(2,s[Data.speed])/10),weight=single(row(3,s[Data.stamina])/10),rest=row(4,s[Data.skill]),
        top=row(5,s[Data.stamina]),tired=row(6,s[Data.stamina]),patch=row(7,s[Data.stamina])}
    end
    self.teams[t]=team
  end
  self.obstacles={}
  local layout=Binary.reader(cart:member("a/2/2/7",ui.random(0,9)))
  for i=0,math.min(30,layout.size/4)-1 do
    local v=layout.u32(i*4)
    local kind=v%256
    if kind==0 then break end
    self.obstacles[i+1]={kind=kind,x=floor(v/65536),y=floor(v/256)%256+32,size=sizes[kind]}
  end
  self.pictures=Pictures.new(ui,course.teams[1].mons)
  self.stylus=Stylus.new(ui,{x=runnerX,y=64,speed=6})
  self.hud=Hud.new(ui,{event=6,start={{runnerX,Fixed.toCentre(self.teams[1].mons[1],67)}}})
  ui:reveal(6)
  return self
end

function Scene:count(team,name,n,member) Course.count(self.course,team.index,member or team.member,name,n) end

local function runner(team) return team.members[team.member] end

-- ------- the track

-- Where something on the track is on the touch screen, one lap on or back if
-- that is nearer. from and x are whole pixels.
local function onScreen(from,x)
  local d=from-x
  if d>=768 then return runnerX+lap-d elseif d<=-768 then return runnerX-(lap+d) end
  return runnerX-d
end
local function near(x) return x>=-32 and x<=288 end

function Scene:walls(team,from)
  local at=pixel(from.x)
  team.onPatch=false
  local radius=team.mons[team.member].radius
  local hit
  for _,v in ipairs(self.obstacles) do
    if near(onScreen(at,v.x)) then
      if v.kind==patch then
        if math.abs(from.x-v.x*one)<32*one and math.abs(from.y-v.y*one)<32*one then team.onPatch=true end
      elseif not hit then
        local kind,side,place=Fixed.block(from,team.place,radius,v,v.size/2)
        if kind then
          hit=kind..side
          -- Once it leans on a side it is not set back there again.
          if kind=="inside" or hit~=team.wall then team.place=place end
          team.speed=Fixed.bounce(team.speed,kind,side,-1)
        end
      end
    end
  end
  team.wall=hit
end

local function middle(team)
  return pixel(team.place.x),Fixed.toCentre(team.mons[team.member],pixel(team.place.y))
end

-- A tired one that is bumped can't go on for a while.
function Scene:exhaust(team,member)
  local v=team.members[member]
  if v.state~=tired then return end
  v.energy,v.state,team.recovery=0,exhausted,v.rest
  self:count(team,"failures")
end

-- Who runs into another stops and passes its speed on.
function Scene:bump()
  local hit
  for i,a in ipairs(self.teams) do
    if not a.swapping and a.stun==0 then
      local mon=a.mons[a.member]
      local px,py=middle(a)
      for j,b in ipairs(self.teams) do
        if i~=j and not b.swapping then
          local other=b.mons[b.member]
          local ax,bx,by=px,middle(b)
          if a.place.x>768*one and b.place.x<256*one then bx=bx+lap
          elseif b.place.x>768*one and a.place.x<256*one then ax=ax+lap end
          local from={x=ax*one,y=Fixed.toCircle(mon,py)*one}
          local way=Fixed.sub({x=bx*one,y=Fixed.toCircle(other,by)*one},from)
          if Fixed.mag(way)<(mon.radius+other.radius)*one and Fixed.dot(way,a.speed)>0 then
            b.speed=Fixed.limit(Fixed.scale(trunc(single(4096*runner(a).push)),a.speed),11*one)
            -- The cartridge looks at the number of the one that bumps, so it
            -- may tire out somebody who is waiting.
            self:exhaust(b,a.member)
            a.speed=Fixed.vec()
            self:exhaust(a,a.member)
            if not hit then
              hit=Fixed.scale(mon.radius*one,Fixed.unit(way),from)
              if hit.x>=lap*one then hit.x=hit.x-lap*one end
            end
            b.stun,a.stun=6,18
            self:count(b,"tackles");self:count(a,"tackles")
            break
          end
        end
      end
    end
  end
  return hit
end

-- Running costs what standing or waiting brings back.
function Scene:rest(team)
  for i,v in ipairs(team.members) do
    if i~=team.member then v.energy=math.min(v.most,v.energy+.5)
    elseif v.state~=exhausted then
      v.energy=math.min(team.spent and 40 or v.most,v.energy+(team.grade==standing and .5 or -.5))
    else
      team.recovery=team.recovery-1
      if team.recovery==0 then v.state,v.energy=tired,40 end
    end
    if v.energy<=0 then
      v.energy=0
      if v.state~=exhausted then
        v.state,team.spent,team.recovery=exhausted,true,v.rest
        self:count(team,"failures")
      end
    else v.state=v.energy<=40 and tired or fine end
  end
end

function Scene:run(team)
  local from=team.place
  team.place={x=from.x+team.speed.x,y=math.max(32*one,math.min(168*one,from.y+team.speed.y))}
  team.distance[team.member]=team.distance[team.member]+team.speed.x
  self:walls(team,from)
  local hit=self:bump()
  if hit and not self.hit then self.hit={x=pixel(hit.x),y=pixel(hit.y)} end
  local x=team.place.x
  if x>=lap*one then
    team.place.x=x-lap*one
    if not team.behind and team.laps<mostLaps then team.laps=team.laps+1 end
    team.behind=false
  elseif x<0 then
    team.place.x=x+lap*one
    if team.laps>0 then team.laps=team.laps-1 else team.behind=true end
  end
  if not team.swapping and team.onPatch then team.speed=Fixed.limit(team.speed,runner(team).patch*one) end
  team.speed=Fixed.slow(team.speed,1638+(self.heldTooLong and 0x3000 or 0))
  local speed,top=Fixed.mag(team.speed),runner(team).top
  team.grade=speed>=(top-1)*one and most or speed>=(top-3)*one and fast or speed==0 and standing or slow
  if not team.swapping then self:rest(team) end
end

-- ------- flicks and changes

function Scene:relieve(team)
  team.swapping,team.swap=true,1
  self:count(team,"switches")
end

local function forget(team) team.hold,team.from,team.to=0,Fixed.vec(),Fixed.vec() end

local function add(speed,push)
  return {x=speed.x+push.x,y=Fixed.mul(speed.y,push.y)>=0 and speed.y+push.y or push.y}
end

function Scene:flick(team)
  local v=runner(team)
  local top=team.onPatch and v.patch or v.energy<=40 and v.tired or v.top
  local push=Fixed.sub(team.to or Fixed.vec(),team.from or Fixed.vec())
  if push.x<0 then
    -- Pulled back: somebody else's turn.
    if push.x<-16*one then self:relieve(team) end
    push=Fixed.vec()
  end
  push=Fixed.scale(trunc(4096*(single(v.accel*v.weight)/8)),push)
  team.speed=Fixed.limit(add(team.speed,push),top*one)
  if Fixed.mag(team.speed)>=(v.top-3)*one then self:count(team,"dashes") end
end

local function onButton(touch) return touch.x and touch.x<button.width and touch.y<button.height end

-- The sign in the corner: 1 for tired, 3 while nobody can take over, one more
-- as long as it is pressed.
function Scene:label(team,touch,began)
  local state=runner(team).state
  local sign=(team.swapping or team.stun>0 or state==exhausted) and 3 or state==tired and 1 or 0
  if not onButton(touch) then self.sign=sign
  elseif began then self.sign=sign==3 and 4 or 2
  elseif not team.held then self.sign=sign end
end

-- touch is the stylus of the tick before, as the cartridge sends it round.
function Scene:control(team,touch)
  local began=touch.down and not team.held
  team.held=touch.down or false
  if team.index==1 then self:label(team,touch,began) end
  if team.swapping then
    -- The track waits for the picture of each half of the change.
    if team.swap==1 and team.shown==1 then team.member,team.swap=team.member%3+1,2
    elseif team.swap==2 and team.shown==2 then team.swap,team.swapping,team.spent=0,false,false end
    team.dragging=false;forget(team);return
  end
  if runner(team).state==exhausted or team.stun>0 then team.dragging=false;forget(team);return end
  local released=false
  if began then
    if onButton(touch) then self:relieve(team)
    else
      local _,y=middle(team)
      if Fixed.mag({x=(touch.x-runnerX)*one,y=(touch.y-y)*one})<80*one then
        team.dragging,team.from,team.to=true,{x=touch.x*one,y=touch.y*one},{x=touch.x*one,y=touch.y*one}
      end
    end
  elseif team.held then
    if team.hold<255 then team.hold=team.hold+1 else self.heldTooLong=true end
    if not team.dragging then return end
    team.to={x=touch.x*one,y=touch.y*one}
  else
    if team.dragging then
      if team.hold<=30 then team.aimed=true end
      team.dragging,self.heldTooLong=false,false
    end
    released=true
  end
  if team.aimed then self:flick(team);team.aimed=false end
  if released then forget(team) end
end

-- ------- the computer's three

-- Rates sixteen squares ahead, four lanes of four, and runs for one of the
-- best. If none is good enough the next one takes over.
function Scene:think(team)
  local v=runner(team)
  if team.swapping or v.state==exhausted or team.stun>0 then return end
  local random,own=self.ui.random,team.index
  local at={}
  for i,other in ipairs(self.teams) do
    local x,y=middle(other)
    y=Fixed.toCircle(other.mons[other.member],y)
    at[i]={x=x,y=y,lane=trunc((y-32)/40)}
  end
  -- Close to the line it looks at a piece further back. The cartridge moves
  -- the obstacles another way than the runners.
  local back=at[own].x>=lap-160
  if back then for _,p in ipairs(at) do p.x=(p.x-160)%lap end end
  local me=at[own]
  local cells={}
  for i=0,15 do
    local x=me.x+i%4*40+random(0,39)
    cells[i]={x=x,y=floor(i/4)*40+32+random(0,39),score=squares[i%4+1]}
  end
  local lanes={0,0,0,0}
  for lane=0,3 do
    for j,p in ipairs(at) do
      local d=p.x-me.x
      if j~=own and d<=160 then
        if d>=0 and d<160 then
          if lane==p.lane then lanes[lane+1]=lanes[lane+1]-(lane==me.lane and 4 or 2) end
          local cell=cells[lane*4+floor(d/40)]
          cell.score=cell.score-3
        elseif d>=-80 and lane==p.lane and lane==me.lane then lanes[lane+1]=lanes[lane+1]+2 end
      end
    end
    for j,o in ipairs(self.obstacles) do
      local x,y=o.x-o.size/2,o.y-o.size/2
      if back then x=(x+80)%lap end
      local d,top=x-me.x,32+40*lane
      if d>0 and d<=160 and top<y+o.size and y<top+40 then
        -- Counted by the number of the obstacle instead of the lane. From the
        -- fifth on it lands beside the list; the seventh moves the place of
        -- the player's runner.
        local worse=o.kind==patch and 1 or 6
        if j<=4 then lanes[j]=lanes[j]-worse elseif j==7 then at[1].x=at[1].x-worse end
      end
    end
  end
  local spent=v.energy<=20
  local wanted=(spent and 8 or 0)-(team.members[team.member%3+1].state==tired and 5 or 0)
  local best,list=-1000,nil
  for i=0,15 do
    local cell=cells[i]
    cell.score=cell.score+lanes[floor(i/4)+1]
    if i%4>=2 then cell.score=cell.score+(self.left<length and 3 or 0)-(spent and 2 or 0) end
    if cell.score>best then best,list=cell.score,{} end
    if cell.score==best then list[#list+1]=cell end
  end
  local aim=list[random(0,#list-1)+1]
  if best>=wanted then
    team.from={x=me.x*one,y=Fixed.toCentre(team.mons[team.member],me.y)*one}
    team.to={x=aim.x*one,y=aim.y*one}
    team.aimed=true
  else self:relieve(team) end
end

-- All three every ten ticks, one in each.
function Scene:computers()
  local cpu=self.cpu
  cpu.timer=cpu.timer+1
  if cpu.timer>=10 then cpu.timer,cpu.thinking=0,true end
  if not cpu.thinking then return end
  self:think(self.teams[cpu.turn+2])
  cpu.turn=(cpu.turn+1)%3
  if cpu.turn==0 then cpu.thinking=false end
end

function Scene:play()
  self.left=self.left-1
  self.hit=nil
  for i,team in ipairs(self.teams) do self:control(team,i==1 and self.finger or {}) end
  self:computers()
  local stunned={}
  for i,team in ipairs(self.teams) do if team.stun>0 then team.stun,stunned[i]=team.stun-1,true end end
  for i,team in ipairs(self.teams) do if not stunned[i] then self:run(team) end end
end

-- ------- what is shown of it

function Scene:sound(id,x) if x>=0 and x<256 then self.ui:effect(id) end end

-- A runner on the touch screen, one that just crossed the line next to one
-- that is about to.
function Scene:screenX(team)
  local x,at=pixel(self.teams[1].place.x),pixel(team.place.x)
  if x>724 and at<300 then at=at+lap elseif x<100 and at>924 then at=at-lap end
  return at-x+runnerX
end

-- Somebody leaves in a ball of light, straight up, and the next one falls down.
function Scene:change(team,x,y)
  local changed=team.shownSwap~=team.swap
  if changed then team.shownSwap,team.step=team.swap,0 end
  if team.swap==1 then
    if team.step==0 then
      team.lightY,team.dustAt,team.light,team.hidden=y,self.clock,true,true
      team.dustX,team.dustY=x,y
      self:sound(sounds.leave,x)
      team.timer,team.step=0,1
    elseif team.step==1 then
      team.lightY,team.lightX,team.timer=team.lightY-20,x,team.timer+1
      if team.timer>=20 then team.step=2 end
    elseif team.step==2 then
      if team.index==1 and self.pictures:slide(team.member) or team.index>1 and self.pictures:wait(team.index) then
        team.shown,team.step=1,3
      end
    end
  elseif team.swap==2 then
    if team.step==0 then
      team.lightY=y-400
      self:sound(sounds.arrive,x)
      team.timer,team.step=0,1
    elseif team.step==1 then
      team.lightY,team.timer=team.lightY+20,team.timer+1
      if team.timer>=20 then team.step=2 end
    else
      if team.step==2 then team.shown,team.step=2,3 end
      team.lightY=y
    end
  elseif changed then
    team.light,team.hidden,team.shown,team.dustAt=false,false,0,self.clock
    self:sound(sounds.land,x)
  end
  team.lightX=x
  if team.swap~=2 or team.step>=2 then team.dustX,team.dustY=x,y end
end

function Scene:look(team)
  local ui,x=self.ui,self:screenX(team)
  local mon=team.mons[team.member]
  self:change(team,x,Fixed.toCentre(mon,pixel(team.place.y)))
  local state,grade=runner(team).state,team.grade
  if team.swapping then team.mark,team.warn,team.rush=nil,nil,nil
  else
    local pose="walk"
    if grade>=fast then
      if grade~=team.shownGrade then team.rush,team.rushAt=grade==fast and 4 or 5,self.clock end
      pose="dash"
      if not team.soundPlayed and team.soundGrade<=slow then
        self:sound(sounds.fast,x)
        team.soundPlayed,team.soundGrade=true,grade
      end
    else team.rush,team.soundPlayed,team.soundGrade=nil,false,grade end
    -- The map only shows a mark when the state changes, so not for somebody
    -- who takes over tired.
    if state==fine then team.warn,team.mark=nil,nil
    elseif state~=team.shownState then team.mark,team.markAt=state==tired and 8 or 9,self.clock end
    if state==tired then
      if team.warn~=6 then team.warn,team.warnAt=6,self.clock end
    elseif state==exhausted then
      if state~=team.shownState then team.warn,team.warnAt=7,self.clock end
      pose="spin"
      if not ui:playing(sounds.spin) then self:sound(sounds.spin,x) end
    end
    if pose=="spin" then mon:pose(pose) else mon:pose(pose,3) end
  end
  team.shownState,team.shownGrade=state,grade
  mon:step()
end

function Scene:show()
  self.clock=self.clock+1
  local own=self.teams[1]
  if self.hit then
    local d=pixel(own.place.x)-self.hit.x
    local x=d>=768 and runnerX+lap-d or runnerX-d
    self.bumps.next=(self.bumps.next or 0)%4+1
    self.bumps[self.bumps.next]={x=x,y=self.hit.y,at=self.clock}
    self:sound(sounds.bump,x)
  end
  for _,team in ipairs(self.teams) do self:look(team) end
  local counter=self.counter
  if own.laps>counter.laps then
    counter.laps,counter.timer=own.laps,60
    self.ui:effect(sounds.lap)
  elseif counter.timer>0 then counter.timer=counter.timer-1 end
  local pressed=self.sign==2 or self.sign==4
  if pressed and not self.signPlayed then self.ui:effect(self.sign==2 and sounds.button or sounds.refused) end
  self.signPlayed=pressed
end

function Scene:finish()
  self.phase,self.counter.timer="finish",0
  for _,team in ipairs(self.teams) do
    for i,distance in ipairs(team.distance) do self:count(team,"points",trunc(trunc(distance/lap)/one)%256,i) end
  end
end

function Scene:total(team) return team.laps*lap+pixel(team.place.x) end

function Scene:tick()
  local phase=self.phase
  if next(self.ui.fades) then return end
  local pen=self.stylus:tick()
  if phase=="count" then
    self.clock=self.clock+1
    for _,team in ipairs(self.teams) do team.mons[1]:step() end
    if self.hud:begin() then self.phase="race" end
    self.presses=0
  elseif phase=="race" then
    self:play()
    if self.left==0 then self:finish();return end
    local count=pen.began and 1 or 0
    self.finger={down=pen.down,x=floor(pen.x),y=floor(pen.y)}
    -- B stands for the button in the corner.
    if self.presses>0 and not pen.down then
      self.finger={down=true,x=32,y=16}
      if not self.pressing then count=1 end
      self.pressing=true
      self.presses=self.presses-1
    else self.pressing=false end
    self.course.instructions=math.min(9999,self.course.instructions+count)
    -- With the pad every flick starts at the runner again.
    if pen.ended and pen.pad then
      local _,y=middle(self.teams[1])
      pen.x,pen.y=runnerX,y
    end
    self:show()
    self.hud:left(self.left)
  elseif phase=="finish" then
    if self.hud:finish(function() self.shown=self:total(self.teams[1]);return self.shown end) then
      self.phase="out";self.ui:dim(-1,6)
    end
  elseif phase=="out" then
    self.result,self.done={},true
    for i,team in ipairs(self.teams) do self.result[i]=self:total(team) end
  end
end

function Scene:key(name) if name=="x" or name=="select" then self.presses=4 end end

-- ------- the picture

-- The track, with or without the starting line on it: it comes round twice in
-- a lap of the picture.
local function ground(ui,line)
  local map=UiArt.member(ui.cart,art,2)
  local sections=Binary.sections(map,"RCSN")
  local start,r=sections.NRCS.dataOffset+12,Binary.reader(map)
  local tile=line and 32 or 1
  for row=3,23 do
    for col=10,11 do
      local at=start+(row*32+col)*2
      local v=tile+floor(r.u16(at)/4096)*4096
      map=map:sub(1,at)..string.char(v%256,floor(v/256))..map:sub(at+3)
    end
  end
  return UiArt.screen(ui.cart,art,1,map,0,{width=512,blocks=true})
end

local function roll(image,x,width)
  x=x%width
  love.graphics.draw(image,-x,0)
  if width-x<256 then love.graphics.draw(image,width-x,0) end
end

function Scene:bottom()
  local g,ui=love.graphics,self.ui
  local own=self.teams[1]
  local x=pixel(own.place.x)
  g.setColor(ui:palette(art,0)[0]);g.rectangle("fill",0,0,256,192);g.setColor(1,1,1)
  local shared=ui.shared
  shared.relayGround=shared.relayGround or {}
  local line=not (x>272 and x<768)
  shared.relayGround[line]=shared.relayGround[line] or ground(ui,line)
  roll(shared.relayGround[line],x,512)
  roll(ui:image(art,1,3,0),floor(x/2),256)
  local sprites,common=ui:sprites(art,14,17,16,15),ui:hud()
  local list={}
  local function put(depth,draw) list[#list+1]={depth=depth,order=#list,draw=draw} end
  for _,v in ipairs(self.obstacles) do
    local at=onScreen(x,v.x)
    if near(at) then
      put(v.kind==patch and 600 or 30*(floor(math.max(0,160-v.y)/8)+1)+3,function() sprites:draw(v.kind-1,self.clock,at,v.y) end)
    end
  end
  for i=1,4 do
    local v=self.bumps[i]
    if v then put(0,function() sprites:draw(9,self.clock-v.at,v.x,v.y) end) end
  end
  for i,team in ipairs(self.teams) do
    local at,y=self:screenX(team),pixel(team.place.y)
    local mon=team.mons[team.member]
    local depth=30*floor(math.max(0,168-y)/8)+(i==1 and 4 or 7)
    if not team.hidden and near(at) then
      if not mon.buried then put(depth+26,function() common.shadow:draw(mon.art.large and 1 or 0,0,at,y) end) end
      put(depth+14,function() common.ring:draw(i-1,self.clock,at,y) end)
      put(depth+2,function() mon:draw(at,y,{shadow=false}) end)
    end
    if team.dustAt then put(depth,function() sprites:draw(8,self.clock-team.dustAt,team.dustX,team.dustY) end) end
    if team.light then put(depth+2,function() sprites:draw(3,self.clock,team.lightX,team.lightY) end) end
    if team.rush then put(depth+1,function() sprites:draw(team.rush,self.clock-team.rushAt,at,y-24) end) end
    if team.warn then
      local above=({20,32,40})[mon.mon.file.size] or 20
      put(depth+1,function() sprites:draw(team.warn,self.clock-team.warnAt,at,y-above) end)
    end
  end
  table.sort(list,function(a,b) if a.depth~=b.depth then return a.depth>b.depth end;return a.order>b.order end)
  for _,v in ipairs(list) do v.draw() end
  roll(ui:image(art,1,4,0,{width=512,blocks=true}),x*2,512)
  sprites:draw(({[0]=11,15,12,13,14})[self.sign],self.clock,32,16)
  if self.counter.timer>0 then
    local laps=self.counter.laps
    sprites:draw(10,0,laps>9 and 96 or 112,96)
    if laps>9 then
      common.lap:draw(floor(laps/10)+1,0,144,96);common.lap:draw(laps%10+1,0,176,96)
    else common.lap:draw(laps+1,0,160,96) end
  end
  if self.shown then
    local tenths=floor(self.shown%lap*10/lap)
    ui:message(309,162,{("%02d"):format(floor(self.shown/lap)),tenths},0,160,256,{font=ui.bold,ink=15,shade=14})
  end
  self.hud:bottom()
  if self.phase=="race" then self.stylus:draw() end
end

-- Around the map, from its lowest point.
local function round(x)
  local turn=(65536-x%lap*64)%65536
  local angle=floor(turn/16)*2*math.pi/4096
  return 160-80*math.sin(angle),96+80*math.cos(angle)
end

function Scene:top()
  local g,ui=love.graphics,self.ui
  local sprites,own=ui:sprites(art,10,13,12,11),self.teams[1]
  g.draw(ui:image(art,6,7,5,{opaque=true}))
  g.draw(ui:image(art,6,8,5))
  if not ui.shared.relayDigits then
    local image=ui:image(art,6,9,5,{width=160,height=128,key="digits"})
    local set={image=image}
    for i=0,9 do set[i]=g.newQuad(i%5*32,floor(i/5)*64,32,64,160,128) end
    ui.shared.relayDigits=set
  end
  local digits=ui.shared.relayDigits
  g.draw(digits.image,digits[floor(own.laps/10)%10],112,64)
  g.draw(digits.image,digits[own.laps%10],144,64)
  g.draw(digits.image,digits[own.behind and 0 or floor(pixel(own.place.x)/102.4)],192,64)
  self.pictures:draw(function(member,x,y)
    if own.members[member].state==tired then sprites:draw(8,self.clock,x,y) end
  end)
  sprites:draw(11,0,128,56)
  for i=4,1,-1 do
    local x,y=round(pixel(self.teams[i].place.x))
    sprites:draw(3+i,self.clock,x,y)
  end
  for i=4,1,-1 do
    local team=self.teams[i]
    local x,y=round(pixel(team.place.x))
    if team.swapping then sprites:draw(10,self.clock,x,y)
    else
      ui:icon(self.course.teams[i].mons[team.member],floor(x)-16,floor(y)-16)
      if team.mark then sprites:draw(team.mark,self.clock-team.markAt,x,y) end
    end
  end
  local seconds,tenths=floor(self.left/30),floor(floor(self.left%30*100/30)/10)
  local timer=ui:hud().topTimer
  local at={144,152,168,184,192,208}
  for i,seq in ipairs({floor(seconds/60)+1,12,floor(seconds%60/10)+1,seconds%60%10+1,11,tenths+1}) do
    timer:draw(seq,0,at[i],56)
  end
  self.pictures:caption()
  ui:write(ui:text(309,305),192,128,{ink=15,shade=14})
  self.hud:top()
end

return Event
