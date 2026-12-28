-- The rules of Snow Throw: twelve Pokémon around a square field of 64 by 64,
-- a snowball for each, and what the computer does with its nine
-- (pokeathlon_snow_throw.c, the last part of pokeathlon_snow_throw_display.c).
--
-- Places count 1/4096 of a unit. Members are 0 to 11, three to a team, the
-- player's first.
local Binary=require("src.import.gen5.Binary")
local Data=require("src.core.game4.pokeathlon.Data")
local Math=require("src.core.game4.pokeathlon.events.RingDropMath")
local floor,min,max=math.floor,math.min,math.max
local one,single,int=Math.one,Math.single,Math.int
local Field={}
Field.__index=Field

Field.ticks=1800
Field.homes={[0]={25,61},{33,61},{41,61},{61,41},{61,33},{61,25},{41,5},{33,5},{25,5},{5,25},{5,33},{5,41}}
local full,tired=120,100
-- How much bigger snowballs hurt more.
local weights={[0]=1,20,50,100}

function Field.new(ui,course)
  local self=setmetatable({random=ui.random,course=course,timer=Field.ticks,mons={},balls={},wait=40,turn=0,member=0},Field)
  local rows=Binary.reader(ui.cart:member("a/1/7/0",3))
  local function row(n,star) return rows.s32((n*5+star)*4) end
  for i=0,11 do
    local s=course.teams[floor(i/3)+1].mons[i%3+1].stats
    self.mons[i]={weight=single(row(0,s[Data.speed])/10),power=single(row(1,s[Data.power])/10),
      spread=row(2,s[Data.speed]),harm=row(3,s[Data.skill]),hits=0,energy=full,stun=0,condition="fine"}
    self.balls[i]={x=0,z=0,vx=0,vz=0,size=0,taps=0}
  end
  return self
end

local function home(i) return Field.homes[i][1]*one,Field.homes[i][2]*one end
function Field:score(team)
  local sum=0
  for i=team*3-3,team*3-1 do sum=min(999,sum+self.mons[i].hits) end
  return sum
end
function Field:count(i,name)
  require("src.core.game4.pokeathlon.Course").count(self.course,floor(i/3)+1,i%3+1,name)
end

-- ------- the field and the screens
-- Seen from behind the player's team. The touch screen begins 288 pixels
-- below the top of the upper one.

function Field.at(x,y)
  local z=single(22.53846153846154+y*5/52)
  return int(single((x*.19375+y/8-25.5)/(.39402173913043476+y/512))*one),int(z*one)
end
function Field.seen(x,z)
  local y=single(4/(1+(z-57)^2)+(11+z^3/7600-(24-z)^3/4400-1))*8
  local across=single(10+.34782608695652173*x-.6451612903225806*(y/8-10)*(64-x)/64)*8
  return int(across),int(y)
end
-- Which of the player's is at a point of the touch screen, and the point.
function Field.find(x,y)
  local fx,fz=Field.at(x,y+288)
  for i=0,2 do
    local hx,hz=home(i)
    if Math.length(hx-fx,hz-fz)<=4*one then return i,fx,fz end
  end
  return nil,fx,fz
end

-- ------- throwing

local function grow(ball)
  ball.taps=ball.taps+1
  ball.size=max(0,ball.taps-1)
end

-- As the cartridge's table has it: 4096 steps to a turn.
local function wave(angle) return floor(math.sin(floor(angle%65536/16)*math.pi/2048)*one+.5) end
function Field:stray(degrees,x,z)
  -- By nothing, it goes just where it should.
  local angle=182*(degrees-(degrees>0 and self.random(0,degrees*2-1) or self.random(0,0)))
  local s,c=wave(angle),wave(angle+16384)
  return floor((x*c+z*s)/one),floor((z*c-x*s)/one)
end

-- A touch on one that isn't stunned: it takes up snow.
function Field:hold(i)
  local ball=self.balls[i]
  if self.mons[i].stun~=0 or ball.state=="flies" or ball.state=="splash" then return false end
  if not ball.state then
    ball.x,ball.z=home(i)
    ball.state,ball.taps,ball.size="held",0,0
  end
  return true
end
function Field:tap(i) if self.balls[i].taps<4 then grow(self.balls[i]) end end
-- dx,dz is how far the stylus went over the field. Only a longer drag or a
-- light arm makes it faster, and a tired one throws badly. How long it was
-- held should slow it down too, but with teams of the computer in the event
-- the cartridge starts that count anew in every frame.
function Field:throw(i,dx,dz)
  local mon,ball=self.mons[i],self.balls[i]
  local factor=single(mon.energy<=60 and .5 or mon.energy<=70 and .6 or mon.energy<=80 and .7 or mon.energy<=90 and .8 or 1)
  local speed=max(1,min(2,floor(Math.length(dx,dz)/one)))
  local strength=max(1,min(3,single(factor*(speed*(2-mon.weight)))))
  local x,z=Math.normal(dx,dz)
  x,z=Math.scale(int(single(one*strength)),x,z)
  ball.vx,ball.vz=self:stray(mon.spread,x,z)
  ball.state="flies"
end

-- ------- the computer's teams

-- Whoever has hit most, is stunned or is tired is the best to hit, with a lot
-- of luck in it.
function Field:pick(team)
  local best,among
  for i=0,11 do
    local mon=self.mons[i]
    local score=floor(mon.hits/20)+self.random(0,20)+(mon.condition=="stunned" and 1 or 0)+floor((full-mon.energy)/20)
    if floor(i/3)~=team then
      if not best or score>best then best,among=score,{i} elseif score==best then among[#among+1]=i end
    end
  end
  return among[self.random(0,#among-1)+1]
end

function Field:think(i)
  local mon,ball=self.mons[i],self.balls[i]
  if ball.state=="flies" or ball.state=="splash" or mon.condition=="stunned" then return end
  -- The more tired it is, the likelier it makes the snowball bigger first.
  if mon.energy+self.random(0,50)<=full and ball.taps<4 then
    if ball.state then grow(ball)
    else
      ball.taps,ball.state=1,"held"
      ball.x,ball.z=home(i)
    end
    return
  end
  local x,z=home(i)
  local tx,tz=home(self:pick(floor(i/3)))
  local dx,dz=Math.normal(tx-x,tz-z)
  dx,dz=self:stray(3,dx,dz)
  dx,dz=self:stray(mon.spread,dx,dz)
  local speed=max(1,min(2,single((Field.ticks-self.timer)/40+mon.energy/50+self.random(0,50))))
  ball.vx,ball.vz=Math.scale(int(single(one*speed)),dx,dz)
  ball.state,ball.x,ball.z="flies",x,z
end

-- Every 40 ticks one of each team thinks, a team a tick; then it is the next one's turn.
function Field:decide()
  self.wait=self.wait+1
  if self.wait>=40 then self.thinking,self.wait=true,0 end
  if not self.thinking then return end
  self:think((self.turn+1)*3+self.member)
  self.turn=self.turn+1
  if self.turn==3 then self.turn,self.member,self.thinking=0,(self.member+1)%3,false end
end

-- ------- a tick

function Field:move(ball)
  if ball.state=="flies" then ball.x,ball.z=ball.x+ball.vx,ball.z+ball.vz
  elseif ball.state=="splash" then
    ball.time=(ball.time or 0)+1
    if ball.time>=8 then ball.time,ball.state=0,nil end
  end
  if ball.x<one or ball.x>64*one or ball.z<one or ball.z>64*one then ball.state,ball.vx,ball.vz=nil,0,0 end
end

local function burst(ball) ball.state,ball.size,ball.taps="splash",0,0 end

-- Two that meet burst, also one that is still being made.
function Field:meet()
  local out={}
  for i=0,11 do
    local a=self.balls[i]
    for j=i+1,11 do
      local b=self.balls[j]
      if (a.state=="flies" or a.state=="held") and (b.state=="flies" or b.state=="held")
        and Math.length(a.x-b.x,a.z-b.z)<4*one then out[i],out[j]=true,true end
    end
  end
  for i=0,11 do if out[i] then burst(self.balls[i]) end end
end

function Field:strike(i,j)
  local ball,by,mon=self.balls[i],self.mons[i],self.mons[j]
  self:count(i,"points")
  by.hits=min(999,by.hits+1)
  ball.hit,mon.wasHit=true,true
  local speed=floor(Math.length(ball.vx,ball.vz)/one)
  local harm=int(single(single(speed*weights[ball.size]*by.power)*mon.harm))
  burst(ball)
  mon.energy=max(0,mon.energy-harm-30)
  local lost=full-mon.energy
  if mon.stun~=0 then
    -- It is kept in a byte, so a long one can come round to a short one.
    mon.stun=(mon.stun+lost)%256
    self:count(j,"failures")
  elseif lost>40 then
    mon.stun=lost
    self:count(j,"failures")
  end
end

function Field:tick()
  self.timer=max(0,self.timer-1)
  self:decide()
  for i=0,11 do
    local mon=self.mons[i]
    mon.stun=max(0,mon.stun-1)
    mon.energy=min(full,mon.energy+1)
    mon.condition=mon.stun~=0 and "stunned" or mon.energy<=tired and "tired" or "fine"
    mon.wasHit=false
  end
  for i=0,11 do self.balls[i].hit=false;self:move(self.balls[i]) end
  self:meet()
  for j=0,11 do
    local x,z=home(j)
    for i=0,11 do
      local ball=self.balls[i]
      if ball.state=="flies" and floor(i/3)~=floor(j/3) and Math.length(x-ball.x,z-ball.z)<3*one then self:strike(i,j) end
    end
  end
end

return Field
