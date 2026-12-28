-- What the one Pokémon a team has in the ring does: walking, dashing,
-- jumping, sliding, falling out and changing places with the next
-- (pokeathlon_ring_drop_mon.c, pokeathlon_ring_drop_field.c).
--
-- x and y are the middle of what can be seen of it, in 1/4096 of a pixel.
local Math=require("src.core.game4.pokeathlon.events.RingDropMath")
local floor,min,max,abs=math.floor,math.min,math.max,math.abs
local one=Math.one
local Mon={}
Mon.__index=Mon

Mon.start={{72,96},{184,96},{64,136},{192,136}}
-- Where it has to stand to change places, and how near.
Mon.spots={{48,48,64},{208,48,64},{32,144,64},{224,144,64}}
Mon.maxScore=200
local edge={{32,160},{48,64},{208,64},{224,160}}
local rise={[0]={0,0,0,0,0,0,0,0,0,0},{8,14,18,20,21,22,22,23,23,24},{10,18,24,28,29,30,30,31,31,32},
  {10,19,27,33,37,38,38,39,39,40},{10,19,27,34,40,44,45,46,47,48}}
local tiredBelow=30*one

-- members: {mon=Mons, power, damage, stamina, speed, press, jump} for three.
function Mon.new(ring,team,members)
  local self=setmetatable({ring=ring,team=team,members=members,member=1,state="stand",score=0,status=3,height=0,fallSpeed=0,
    stagger=0,dash=0,jump=0,fall=0,rest=0,stop=0,back=0,mark=0,dashX=0,dashY=0},Mon)
  for _,m in ipairs(members) do m.left=m.stamina end
  self:place()
  return self
end

function Mon:now() return self.members[self.member] end
function Mon:count(name) self.ring:count(self.team,self.member,name) end
function Mon:add(points) self.score=min(Mon.maxScore,max(0,self.score+points)) end

-- To the place its team begins at.
function Mon:place()
  local at=Mon.start[self.team]
  self.x,self.y=at[1]*one,floor(self:now().mon:middle(at[2]))*one
  self.tx,self.ty,self.vx,self.vy,self.dir=self.x,self.y,0,0,2
  self.pushed,self.wantsJump,self.target=false,false,nil
end
function Mon:next()
  self.member=self.member%3+1
end
-- Where its feet are, in pixels.
function Mon:ground()
  local m=self:now().mon
  return floor(self.x/one),floor(self.y/one)-floor(m:middle(0))
end

function Mon:set(state)
  self.back=state=="return" and 60 or 0
  if state=="dashEnd" then self.dash=16 end
  self.state=state
end

-- 1 up, 2 down, 3 left, 4 right.
function Mon.direction(x,y)
  if abs(y)<=abs(x) then return x>=0 and 4 or 3 end
  return y>0 and 2 or 1
end

function Mon:canAct() return not self.pushed and not self.exhausted and not self.switching and self.state=="stand" end
function Mon:canSwitch()
  local spot=Mon.spots[self.team]
  return self:canAct() and Math.length(spot[1]*one-self.x,spot[2]*one-self.y)<=spot[3]*one
end
function Mon:startSwitch()
  self.switching,self.change=true,"out"
  self.tx,self.ty=self.x,self.y
  self:count("switches")
end

function Mon:outside()
  if self.x<=0 or self.y<=0 then return true end
  local x,y=self:ground()
  if y<64 or y>160 then return true end
  local function line(a,b)
    return Math.div(Math.mul((b[2]-a[2])*one,(x-a[1])*one),(b[1]-a[1])*one)+a[2]*one
  end
  return y*one<line(edge[1],edge[2]) or y*one<line(edge[3],edge[4])
end

-- ------- a tick

local function slower(v,by)
  if abs(v)<by then return 0 end
  return v>0 and v-by or v<0 and v+by or 0
end

-- Pushed it slides until it stops, else it walks to where it was sent. Tired
-- it walks at half the speed.
function Mon:move()
  local dx,dy=self.tx-self.x,self.ty-self.y
  local far=Math.length(dx,dy)
  if self.pushed then
    if self.stagger<=0 then
      -- One pressed from above slides longer than one that was rammed.
      local hard=self.pushedBy=="dash" or self.pushedBy=="rise"
      local nx,ny=Math.scale(hard and one or 0xB33,Math.normal(self.vx,self.vy))
      self.vx,self.vy=slower(self.vx,abs(nx)),slower(self.vy,abs(ny))
    end
    self.x,self.y=self.x+self.vx,self.y+self.vy
    self.tx,self.ty=self.x,self.y
    if self.vx~=0 or self.vy~=0 then return end
    self.ring:forget(self.team)
    self.attacker,self.pushed=nil,false
  end
  if self.exhausted or self.stagger>0 or far==0 then return end
  local nx,ny=Math.normal(dx,dy)
  self.dir=Mon.direction(nx,ny)
  local speed=self:now().speed
  if self:now().left<tiredBelow then speed=Math.mul(speed,one/2) end
  if far>speed then dx,dy=Math.scale(speed,nx,ny) end
  self.x,self.y=self.x+dx,self.y+dy
  self.dashX,self.dashY=nx,ny
end

-- Whoever pushed it out gets ten points. Out by itself costs it ten.
function Mon:fallOut()
  self.fall,self.stagger=60,0
  local by=self.attacker
  if by then by:add(10);by:count("points");self.attacker=nil
  else self:add(-10);self:count("selfImpedes") end
  self:count("falls");self:count("failures")
  self:set("fallOut")
end

function Mon:startJump()
  self.wantsJump,self.jump=false,5
  if self:now().jump>0 then self:count("jumps") end
  self:set("jumpStart")
end
function Mon:startDash()
  local target=self.target
  self.target=nil
  self.dashX,self.dashY=Math.normal(target[1]*one-self.x,target[2]*one-self.y)
  local fx,fy=Math.scale(4*one,self.dashX,self.dashY)
  self.vx,self.vy=fx+self.dashX,fy+self.dashY
  if self.vx~=0 or self.vy~=0 then
    self.dir,self.dash=Mon.direction(self.dashX,self.dashY),4
    self:set("dashStart")
  end
end
function Mon:act()
  if self.wantsJump then self:startJump();return true
  elseif self.target then self:startDash();return true end
end

-- The less strength it has left, the longer it reels.
function Mon:reel()
  local m=self:now()
  self.stagger=floor(max(0,10*(one-Math.div(m.left,m.stamina))-3)/one)
  self:set("stagger")
end

local steps={}
steps["return"]=function(self)
  if self:outside() then self:fallOut()
  elseif not self:act() then
    self.back=self.back-1
    if self.back<=0 then self:set("stand") end
  end
end
function steps.fallOut(self)
  self.fall=self.fall-1
  if self.fall<=0 then
    local m=self:now()
    m.left=m.stamina
    self:next();self:place();self:set("return")
  end
end
function steps.stagger(self)
  if self:outside() then return self:fallOut() end
  self.stagger=self.stagger-1
  if self.stagger<=0 then self:set("stand") end
end
function steps.stand(self)
  if self:outside() then self:fallOut() elseif not self.pushed then self:act() end
end
function steps.jumpStart(self)
  self.jump=self.jump-1
  if self.jump<=0 then self.jump=0;self:set("rise") end
end
function steps.rise(self)
  self.height=rise[self:now().jump][self.jump+1]*one
  self.jump=self.jump+1
  if self.jump>=10 then self:set("top") end
end
function steps.top(self)
  self.jump=self.jump-1
  if self.jump<=0 then self.jump=0;self:set("fall") end
end
function steps.fall(self)
  if self.height==0 then
    self:set("landing")
    self.jump,self.tx,self.ty=10,self.x,self.y
    if self:outside() then self:fallOut() end
  else self.height=max(0,self.height-(self:now().jump>0 and 8*one or 0)) end
end
function steps.landing(self)
  self.jump=self.jump-1
  if self.jump<=0 then self:set("stand") end
end
function steps.dashStart(self)
  self.dash=self.dash-1
  if self.dash<=0 then self.dash=6;self:set("dash") end
end
function steps.dash(self)
  self.dash=self.dash-1
  if self.dash<=0 then
    self.tx,self.ty,self.vx,self.vy=self.x,self.y,0,0
    self:set("dashEnd")
  end
end
function steps.dashEnd(self)
  self.dash=self.dash-1
  if self.dash<=0 then
    self.tx,self.ty,self.vx,self.vy=self.x,self.y,0,0
    self:set("stand")
    if self:outside() then self:fallOut() end
  end
end

local still={dashStart=true,dashEnd=true,jumpStart=true,top=true,fall=true,landing=true}
local jumping={rise=true,top=true,fall=true}
function Mon:tick()
  -- Both stand still for a moment after a blow.
  if self.stop>0 then
    self.stop=self.stop-1
    if self.stop>0 then return end
  end
  if self.state=="dash" then
    local sx,sy=Math.scale(0xB33,self.dashX,self.dashY)
    self.vx,self.vy=self.vx+sx,self.vy+sy
    self.x,self.y=self.x+self.vx,self.y+self.vy
  elseif not still[self.state] then self:move() end
  steps[self.state](self)
  -- Knocked out of a jump it comes down faster and faster.
  if not jumping[self.state] then
    if self.height<=0 then self.fallSpeed=0
    else
      self.height=max(0,self.height-self.fallSpeed)
      self.fallSpeed=self.fallSpeed+2*one
    end
  end
end

-- ------- pushing

function Mon:canCollide()
  return self.state~="top" and not self.switching and self.state~="return" and self.state~="fallOut"
end
function Mon:touches(other)
  if abs(self.height-other.height)>5*one then return false end
  local a,b=self:now(),other:now()
  -- The middle of the body and the middle of the circle are apart.
  local function low(v,m) return v.y-floor(m.mon:middle(0))*one+(m.mon.lift-m.offset)*one end
  local radius=a.radius+b.radius+(self.state=="dash" and 8 or 0)+(other.state=="dash" and 8 or 0)
  return Math.length(self.x-other.x,low(self,a)-low(other,b))<=radius*one
end

local function limit(v) return max(-12*one,min(12*one,v)) end
-- by pushes this one along dx,dy. A dash or a fall from above is a blow: it
-- hurts, and scores. Anything else is only a bump.
function Mon:push(by,dx,dy)
  if self.state=="fall" then return false end
  local state=by.state
  local blow=state=="dash" or state=="fall"
  local power,damage=3*one,0
  if state=="dash" then
    power,damage=3*by:now().power,2*by:now().damage
    by:add(1)
  elseif blow then
    power,damage=by:now().press,by:now().press
    by:add(2)
  end
  if blow then by:count("points");by:count("tackles") end
  local px,py=Math.scale(power,dx,dy)
  self.vx,self.vy=limit(self.vx+px),limit(self.vy+py)
  if not blow then by.dir=Mon.direction(dx,dy) end
  if blow then
    self.stop,by.stop=4,4
    self:now().left=max(0,self:now().left-damage)
  end
  if not self.attacker or blow then
    self.attacker=by
    -- Who pushed the one that pushed it is behind this.
    if by.attacker and by.attacker~=self then self.attacker=by.attacker end
  end
  self.pushed,self.pushedBy=true,state
  if blow then
    if self.hit~="press" then self.hit=state=="dash" and "dash" or "press" end
    self.hitBy,self.mark=by.team,4
  else self.bumped=true end
  return true
end

local broken={dashStart=true,dash=true,dashEnd=true,jumpStart=true,landing=true}
local open={stand=true,stagger=true,rise=true}
function Mon:react()
  if not self.pushed then return end
  local state=self.state
  local blow=self.pushedBy=="dash" or self.pushedBy=="fall"
  if blow and (broken[state] or open[state]) then self:reel()
  elseif state=="dash" then self:set("dashEnd");self.dash=1
  elseif broken[state] then self:set("stand") end
end

-- ------- strength

function Mon:recover()
  for i,m in ipairs(self.members) do
    if i~=self.member then m.left=min(m.stamina,m.left+819)
    elseif self.exhausted then
      self.rest=self.rest-1
      if self.rest<=0 then
        m.left,self.exhausted=20*one,false
        self.tx,self.ty=self.x,self.y
      end
    elseif m.left<=0 then
      self.rest,self.exhausted,self.wantsJump,self.target=60,true,false,nil
      self:count("failures")
    end
  end
end

return Mon
