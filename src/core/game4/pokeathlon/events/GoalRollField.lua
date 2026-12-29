-- The game itself in Goal Roll: twelve Pokémon, two balls and four goals
-- (pokeathlon_goal_roll.c, pokeathlon_goal_roll_field.c). Places are in 1/4096
-- pixel; that of a Pokémon is the middle of what can be seen of it.
local Binary=require("src.import.gen5.Binary")
local Data=require("src.core.game4.pokeathlon.Data")
local Mons=require("src.core.game4.pokeathlon.Mons")
local Fx=require("src.core.game4.pokeathlon.events.CirclePushMath")
local Mind=require("src.core.game4.pokeathlon.events.GoalRollMind")
local Walls=require("src.core.game4.pokeathlon.events.GoalRollWalls")
local floor=math.floor
local one,pixel=Fx.one,Fx.pixel
local Field={}
Field.__index=Field

local reach=80
local up,down,left,right=1,2,3,4
local spin={[up]=right,[right]=down,[down]=left,[left]=up}
local radii={small=8,big=12}
Field.time=2700
local second=900

-- What the event keeps beside its code: where everybody starts, where balls
-- appear, the goals and how fast a ball rolls in each frame after a kick.
function Field.tables(cart)
  if cart.goalRoll then return cart.goalRoll end
  local r=Data.reader(cart,"goal field",0x378F4,0x37D45-0x378F4)
  local function at(address) return address-0x378F4 end
  local out={turns={},labels={},goals={},starts={},spawns={},lines={},posts={},speeds={{},{}},hard={},bounce={}}
  for i=0,3 do
    out.turns[i]=r.u16(at(0x37900)+i*2)*math.pi/32768
    out.labels[i]={r.u32(at(0x37AA8)+i*12)/one,r.u32(at(0x37AA8)+i*12+4)/one}
    out.goals[i]={r.u32(at(0x37AD8)+i*12)/one,r.u32(at(0x37AD8)+i*12+4)/one}
    local line=at(0x37B74)+i*16
    out.lines[i]={r.u32(line),r.u32(line+4),r.u32(line+8),r.u32(line+12)}
    for k=0,1 do
      local post=at(0x37BB4)+(i*2+k)*12
      out.posts[i+k*4]={x=r.u32(post),y=r.u32(post+4)}
    end
  end
  for i=0,11 do out.starts[i]={r.u16(at(0x37B08)+i*4),r.u16(at(0x37B08)+i*4+2)} end
  for i=0,14 do out.spawns[i]={r.u16(at(0x37B38)+i*4),r.u16(at(0x37B38)+i*4+2)} end
  -- First the balls that are pushed, then those that are kicked.
  for kind,from in ipairs{0x37CAA,0x37C14} do
    for row=0,4 do
      out.speeds[kind][row]={}
      for step=0,29 do out.speeds[kind][row][step]=r.u8(at(from)+row*30+step) end
    end
  end
  for i=0,4 do out.hard[i]=r.u8(at(0x37D40)+i) end
  out.flash={r.u8(0),r.u8(1),r.u8(2),r.u8(3)}
  r=Data.reader(cart,"goal bounce",0x38380,8)
  for i=0,7 do out.bounce[i]=r.u8(i) end
  cart.goalRoll=out
  return out
end

-- ------- one of the twelve

local Runner={}
Runner.__index=Runner
-- From the middle of what can be seen to the ground below, and back.
function Runner:ground(x,y) return x,y-self.middle+self.size-self.mon.lift end
function Runner:centre(x,y) return x,y+self.mon.lift-self.size+self.middle end
function Runner:circle() return self.x,self.y+(self.size-self.middle-self.offset)*one end
function Runner:stop() self.tx,self.ty=self.x,self.y end
function Runner:rest()
  self.pause=self.pause+1
  if self.pause>=10 then self.pause,self.power=0,math.min(self.most,self.power+2) end
end
-- Away from a ball: a little after a kick, far and spinning when hit.
function Runner:throw(motion,frames,nx,ny)
  self.motion,self.frames,self.mx,self.my=motion,frames,-nx,-ny
  if motion=="hit" then self.wait=30 end
end
function Runner:thrown()
  if self.motion=="hit" and self.wait>0 then self.wait=self.wait-1 end
  if self.frames==0 and self.wait<=0 then self.motion=nil;return end
  self.x,self.y=self.x+self.frames*self.mx,self.y+self.frames*self.my
  self:stop()
  if self.frames>0 then self.frames=self.frames-1 end
  if self.mode~="out" and self.motion=="hit" then self.dir=spin[self.dir] end
end
function Runner:step()
  local dx,dy=self.tx-self.x,self.ty-self.y
  local distance=Fx.mag(dx,dy)
  if distance<=0 then return self:rest() end
  local nx,ny=Fx.normal(dx,dy)
  self.dx,self.dy=nx,ny
  local step=self.mode=="dash" and self.dash or self.mode=="tired" and 2*one or self.walk
  if distance<=step then self.x,self.y=self.tx,self.ty
  else
    dx,dy=Fx.scaled(step,nx,ny)
    self.x,self.y=self.x+dx,self.y+dy
  end
  nx,ny=Fx.normal(nx,ny)
  if math.abs(nx)>=math.abs(ny) then self.dir=nx>0 and right or left else self.dir=ny>0 and down or up end
end

-- ------- a ball

local function reset(ball)
  ball.vx,ball.vy,ball.dx,ball.dy=0,0,0,0
  ball.kind,ball.state,ball.timer,ball.by=nil,"waiting",0,nil
  ball.step,ball.steps,ball.rolls,ball.speed,ball.row,ball.wait,ball.strength,ball.level=0,0,nil,0,0,0,0,0
  ball.touching={}
end
local function aim(ball,x,y)
  ball.dx,ball.dy=Fx.normal(x,y)
  ball.vx,ball.vy=ball.speed*ball.dx,ball.speed*ball.dy
end

-- count(team,member,name) notes something for the bonus points.
function Field.new(ui,course,count)
  local cart=ui.cart
  local t=Field.tables(cart)
  local self=setmetatable({t=t,random=ui.random,count=count,timer=Field.time,scores={0,0,0,0},runners={},balls={},
    slot=1,misses=0,held=0,grip={}},Field)
  local bumps=Binary.reader(cart:member("a/1/7/0",11))
  local sheet=Binary.reader(cart:member("a/1/7/0",8))
  local function row(n,star) return sheet.u32((n*5+star)*4) end
  for team=1,Data.teams do
    for member,mon in ipairs(course.teams[team].mons) do
      local body,wide,stats=Mons.new(ui,mon,team),mon.file.wide,mon.stats
      local size,slot=body.half*2,(team-1)*3+member-1
      -- Speed is also how well it hits and how far the ball goes, power how
      -- long the ball stays dangerous.
      local p=setmetatable({slot=slot,team=team,member=member,mon=body,size=size,tall=mon.file.height,
        middle=body.top+floor((size-body.top)/2),offset=bumps.u32((wide-1)*8),radius=bumps.u32((wide-1)*8+4),
        cone=floor(4096*math.cos(floor(floor(row(0,stats[Data.speed])*65536/360)/16)*math.pi/2048)+.5),
        most=row(2,stats[Data.skill]),walk=floor(row(3,stats[Data.stamina])*4096/10),
        dash=floor(row(4,stats[Data.stamina])*4096/10),kick=row(5,stats[Data.power]),
        row=stats[Data.speed],level=stats[Data.power],
        mode="walk",dir=down,dx=0,dy=0,frames=0,wait=0,stun=0,pause=0},Runner)
      p.power=p.most
      local x,y=p:centre(t.starts[slot][1],t.starts[slot][2])
      p.x,p.y=x*one,y*one
      p:stop()
      self.runners[slot]=p
    end
  end
  for i=1,2 do
    local ball={x=128*one,y=104*one,spawn=7}
    reset(ball)
    ball.state="rolling"
    self.balls[i]=ball
  end
  self.balls[1].kind="small"
  self.mind=Mind.new(cart,ui.random,self.runners,self.balls,function(team,member) count(team,member,"dashes") end)
  return self
end

-- What everybody gets to see of this frame. The points come one team at a time.
function Field:packet()
  local out={mons={},balls={},team=self.slot,points=self.scores[self.slot],big=self.balls[1].kind=="big",
    second=self.balls[2].kind~=nil,over=self.over}
  self.slot=self.slot%4+1
  for i=0,11 do
    local p=self.runners[i]
    out.mons[i]={x=pixel(p.x)%256,y=pixel(p.y)%256,dir=p.dir,mode=p.mode}
  end
  for i,ball in ipairs(self.balls) do
    local v={x=pixel(ball.x)%256,y=pixel(ball.y)%256,state=ball.state}
    if ball.state=="waiting" then v.y,v.air=v.y+self.t.bounce[ball.wait],true
    elseif ball.state=="scored" and ball.by then v.air,v.goal,v.scorer=true,Walls.quarter(pixel(ball.x),pixel(ball.y))+1,ball.by.team end
    out.balls[i]=v
  end
  return out
end

-- ------- the player's three

function Field:nearest(x,y)
  local found,least=nil,reach*one
  for i=0,2 do
    local p=self.runners[i]
    local d=Fx.mag((pixel(p.x)-x)*one,(pixel(p.y)-y)*one)
    if d<least then found,least=p,d end
  end
  return found
end
-- A Pokémon follows the stylus; a short touch sends it off at a dash.
function Field:control(x,y)
  local grip=self.grip
  if x then
    grip.new=not grip.new and not grip.held
    grip.held=true
  else grip.new,grip.held=false,false end
  local p=self.hand
  if grip.new then
    p=self:nearest(x,y)
    if p and p.mode~="out" and p.mode~="dash" and not p.motion then self.hand,self.held=p,0 end
  elseif not p then return
  elseif grip.held then
    self.held=math.min(20,self.held+1)
    p.tx,p.ty=x*one,y*one
  else
    if p.mode~="tired" and p.mode~="out" then
      if self.held>8 then p.mode="walk"
      elseif p.tx~=p.x or p.ty~=p.y then
        p.mode="dash"
        self.count(p.team,p.member,"dashes")
      end
    end
    self.held,self.hand=0,nil
  end
end

-- ------- moving

function Field:move()
  local before={}
  for i=0,11 do
    local p=self.runners[i]
    before[i]={p.x,p.y}
    p.dx,p.dy=0,0
    if p.motion then p:thrown() end
    if p.mode=="out" then
      p.stun=p.stun-1
      if p.stun==0 then p.mode,p.power="walk",p.most end
    elseif not p.motion then p:step() end
  end
  for i=0,11 do
    local p,was=self.runners[i],before[i]
    if p.x~=was[1] or p.y~=was[2] then
      local side,x,y=Walls.keep(p.x,p.y,was[1],was[2],p.radius,true)
      if side then
        p.x,p.y=x,y
        p:stop()
      end
    end
    if p.x==p.tx and p.y==p.ty and p.mode~="tired" and p.mode~="out" then p.mode="walk" end
  end
end

-- A ball that was in a goal comes back somewhere else. The first may come
-- back large, the more likely the later it is and the longer it hasn't.
function Field:back(ball)
  reset(ball)
  local free={}
  for i=0,14 do if self.balls[1].spawn~=i and self.balls[2].spawn~=i then free[#free+1]=i end end
  ball.spawn=free[self.random(1,#free)]
  local at=self.t.spawns[ball.spawn]
  ball.x,ball.y,ball.kind=at[1]*one,at[2]*one,"small"
  if ball~=self.balls[1] then return end
  local left=self.timer
  local chance=(left>=1200 and 0 or left>=600 and 5 or left>=300 and 10 or 25)+self.misses
  if self.random(0,99)<chance then ball.kind,self.misses="big",0
  else self.misses=math.min(100,self.misses+1) end
end

function Field:roll(ball)
  if ball.speed==0 then
    ball.state,ball.strength,ball.level,ball.rolls="rolling",0,0,nil
    return
  end
  local px,py=ball.x,ball.y
  ball.x,ball.y=px+ball.vx,py+ball.vy
  if ball.speed>=self.t.hard[ball.level] then ball.state=ball.rolls==2 and "kicked" or "rolling"
  else ball.state,ball.strength="rolling",0 end
  ball.speed=self.t.speeds[ball.rolls][ball.row][ball.step]
  aim(ball,ball.dx,ball.dy)
  ball.step=ball.step+1
  if ball.step>=ball.steps then
    ball.vx,ball.vy,ball.dx,ball.dy,ball.rolls,ball.speed=0,0,0,0,nil,0
  elseif ball.speed==0 then ball.dx,ball.dy,ball.step,ball.steps,ball.rolls=0,0,0,0,nil end
  local side,x,y=Walls.keep(ball.x,ball.y,px,py,8)
  ball.bounced=side and true or false
  if not side then return end
  ball.x,ball.y=x,y
  if side=="top" or side=="bottom" then ball.dy,ball.vy=-ball.dy,-ball.vy
  else ball.dx,ball.vx=-ball.dx,-ball.vx end
end

-- One ball off another: a slow one takes over how a fast one rolls, any
-- other starts anew. apart is where it goes if both are in the same place.
local function bump(ball,other,apart)
  if ball.speed<=3 and other.speed>3 then
    ball.state,ball.step,ball.steps,ball.rolls,ball.speed,ball.row=other.state,other.step,other.steps,other.rolls,other.speed,other.row
  else ball.state,ball.step,ball.steps,ball.rolls,ball.speed,ball.row="rolling",0,30,1,3,0 end
  local dx,dy=ball.x-other.x,ball.y-other.y
  if dx==0 and dy==0 then dy=apart end
  aim(ball,dx,dy)
  ball.by=other.by or ball.by
end

function Field:balling()
  local a,b=self.balls[1],self.balls[2]
  if not b.kind and self.timer<=second then b.state,b.kind="waiting","small" end
  for _,ball in ipairs(self.balls) do
    if not ball.kind then -- not here yet
    elseif ball.state=="waiting" then
      ball.wait=ball.wait+1
      if ball.wait>=8 then ball.wait,ball.state=0,"rolling" end
    elseif ball.state=="scored" then
      ball.timer=ball.timer-1
      if ball.timer==0 then self:back(ball) end
    else self:roll(ball) end
  end
  local function moving(ball) return ball.kind and (ball.state=="rolling" or ball.state=="kicked") end
  if moving(a) and moving(b) and Fx.mag(a.x-b.x,a.y-b.y)<=(radii[a.kind]+8)*one then
    local was={x=a.x,y=a.y,state=a.state,by=a.by,step=a.step,steps=a.steps,rolls=a.rolls,speed=a.speed,row=a.row}
    bump(a,b,-one)
    bump(b,was,one)
  end
end

-- ------- hits

-- nx,ny points from the Pokémon to the ball.
function Field:hit(ball,p,nx,ny)
  if ball.state=="kicked" then
    p.power=math.max(0,p.power-ball.strength)
    if p.power==0 then
      p.mode,p.stun="out",90
      self.count(p.team,p.member,"failures")
    end
    p:throw("hit",7,nx,ny)
    return
  end
  if Fx.mag(p.dx,p.dy)~=0 then
    ball.row,ball.step,ball.steps=p.row,1,30
    local ax,ay=Fx.normal(p.dx,p.dy)
    local bx,by=Fx.normal(nx,ny)
    if p.mode=="dash" and Fx.dot(ax,ay,bx,by)>=p.cone then
      ball.state,ball.rolls,ball.strength,ball.level="kicked",2,p.kick,p.level
      p:throw("kick",3,nx,ny)
      p.mode="walk"
      self.count(p.team,p.member,"tackles")
    else ball.rolls=1 end
    ball.speed=self.t.speeds[ball.rolls][ball.row][0]
  end
  aim(ball,nx,ny)
  ball.by=p
end

function Field:collide()
  for _,ball in ipairs(self.balls) do
    if ball.kind and (ball.state=="rolling" or ball.state=="kicked") then
      local radius=radii[ball.kind]
      for i=0,11 do
        local p=self.runners[i]
        local x,y=p:circle()
        if Fx.mag(x-ball.x,y-ball.y)>(p.radius+radius)*one then ball.touching[i]=false
        elseif not (ball.touching[i] and ball.bounced or p.motion=="hit" or ball.state=="kicked" and ball.by==p) then
          self:hit(ball,p,Fx.normal(ball.x-x,ball.y-y))
          ball.touching[i]=true
        end
      end
      for i=0,7 do
        local post=self.t.posts[i]
        if Fx.mag(post.x-ball.x,post.y-ball.y)<=(8+radius)*one then
          local nx,ny=Fx.normal(post.x-ball.x,post.y-ball.y)
          local dot=Fx.dot(ball.vx,ball.vy,nx,ny)
          if dot>0 then
            local dx,dy=Fx.scaled(-dot*2,nx,ny)
            ball.vx,ball.vy=ball.vx+dx,ball.vy+dy
            ball.dx,ball.dy=Fx.normal(ball.vx,ball.vy)
          end
          break
        end
      end
    end
  end
end

-- A ball behind the line of a goal counts for whoever touched it last, and
-- costs the owner of the goal a point.
function Field:goals()
  for _,ball in ipairs(self.balls) do
    if ball.kind and (ball.state=="rolling" or ball.state=="kicked") then
      local x,y=pixel(ball.x),pixel(ball.y)
      local goal=Walls.quarter(x,y)
      local line=self.t.lines[goal]
      if Walls.left(line[1],line[2],line[3],line[4],x,y) then
        ball.state,ball.timer="scored",10
        local p,scores,owner=ball.by,self.scores,goal+1
        if p and p.team==owner then
          scores[owner]=math.max(0,scores[owner]-1)
          self.count(p.team,p.member,"selfImpedes")
          self.count(p.team,p.member,"failures")
        elseif p then
          local points=ball.kind=="big" and 2 or 1
          if scores[p.team]+points<=99 then scores[p.team]=scores[p.team]+points end
          scores[owner]=math.max(0,scores[owner]-1)
          self.count(p.team,p.member,"points")
        end
      end
    end
  end
end

-- One frame, with the place of the stylus if it is down. Gives what is seen.
function Field:tick(x,y)
  if self.timer>0 then self.timer=self.timer-1 end
  if not self.over then
    self:control(x,y)
    self.mind:tick()
    self:move()
    self:balling()
    self:collide()
    self:goals()
    for i=0,11 do
      local p=self.runners[i]
      if p.mode~="out" then
        if p.power<30 then p.mode="tired" elseif p.mode~="dash" then p.mode="walk" end
      end
    end
    self.over=self.timer<=0
  end
  return self:packet()
end

return Field
