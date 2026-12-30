-- Rubbing the Summary's portrait, overlay 131 0x021d6614 to 0x021d7810.
-- Sideways it hops from side to side, up and down it leaps, in circles it
-- floats, and a touch that ends without any of them turns it around.
local Rub={}
Rub.__index=Rub
local floor,sin,pi=math.floor,math.sin,math.pi
local right,down,left,up=1,2,3,4
-- 0x021dc168 to 0x021dc240
local front={camera=41,wide=1,tall=2.2}
local away={{camera=57,wide=1.2,tall=2.2},{camera=60,wide=1.4,tall=2.3},{camera=66,wide=1.8,tall=2.5}}

local function track(x,y) return {count=0,dir=0,age=0,x=x,y=y} end

local function reset(t,x,y) t.count,t.dir,t.age,t.x,t.y=0,0,0,x,y end

local function mark(t,x,y,dir) t.count,t.dir,t.age,t.x,t.y=t.count+1,dir,0,x,y end

-- heavy is the species' no-jump bit, friendship widens the hops.
function Rub.new(friendship,heavy)
  return setmetatable({fond=floor(friendship/64),heavy=heavy,time=0,left=0,
    lift=0,shift=0,look=front,step=0,phase=0,rise=0,idle=0,laps={0,0,0,0,0},lap=0,at=1,way=0,
    side=track(0,0),tall=track(0,0),round=track(0,0)},Rub)
end

local function clear(s,x,y)
  reset(s.side,x,y)
  reset(s.tall,x,y)
  reset(s.round,x,y)
end

-- 0x021d75a4
local function follow(s,x,y)
  local t=s.side
  local dx,dy=x-t.x,y-t.y
  if dx>16 and (t.dir==0 or t.dir==left) then mark(t,x,y,right)
  elseif dx<-16 and (t.dir==0 or t.dir==right) then mark(t,x,y,left) end
  if dy>16 or dy<-16 or t.age>20 then reset(t,x,y) end
  t.age=t.age+1
  t=s.tall
  dx,dy=x-t.x,y-t.y
  if dy>16 and (t.dir==0 or t.dir==up) then mark(t,x,y,down)
  elseif dy<-16 and (t.dir==0 or t.dir==down) then mark(t,x,y,up) end
  if dx>16 or dx<-16 or t.age>20 then reset(t,x,y) end
  t.age=t.age+1
  t=s.round
  dx,dy=x-t.x,y-t.y
  local dir=dx>16 and right or dx<-16 and left or dy>16 and down or dy<-16 and up or 0
  local lap=false
  if dir~=0 and dir~=t.dir then
    local way=dir==t.dir+1 and 1 or t.dir==up and dir==right and 1
      or dir==t.dir-1 and 2 or t.dir==right and dir==up and 2
    if way and (s.way==0 or s.way==way) then
      s.way=way
      mark(t,x,y,dir)
      lap=dir==up
    elseif not way and t.dir==0 then t.dir=dir
    else
      s.way=0
      reset(t,x,y)
    end
  end
  if t.age>20 then
    s.way=0
    reset(t,x,y)
  end
  if lap then
    s.laps[s.at],s.lap,s.at=s.lap,0,s.at%5+1
  end
  s.lap=s.lap+1
  t.age=t.age+1
end

-- 0x021d7460. The touch starts right of x 160 and may wander to 120.
local function touch(s,x,y,new)
  local inside=x and y<152 and (x>=160 or x>=120 and not new)
  if s.mode==nil or s.mode=="back" then
    if not inside then
      if s.on and (s.mode=="back" or not s.act and not s.rubbed) then
        s.mode,s.k=s.mode=="back" and "return" or "away",0
      end
      s.on=false
      if not s.mode then clear(s,x or 0,y or 0) end
    elseif new then
      s.on,s.rubbed=true,false
      if not s.mode then
        clear(s,x,y)
        s.laps,s.lap,s.at,s.way={0,0,0,0,0},0,1,0
      end
    elseif s.on and not s.mode then follow(s,x,y) end
  end
end

local function start(s,act)
  s.act,s.rubbed,s.ending=act,true,false
  s.step,s.phase,s.rise,s.idle=0,0,0,0
end

-- 0x021d708c
local function hop(s)
  local reach=16+s.fond
  s.lift=s.heavy and 0 or 16*sin(pi*s.step/15)+s.fond
  local far=floor(s.step*reach/15)
  if s.phase%2==1 then far=reach-far end
  s.shift=s.phase<2 and far or -far
  s.step=s.step+1
  if s.step<=15 then return end
  s.step,s.phase=0,(s.phase+1)%4
  return s.phase==0
end

-- 0x021d7248
local function leap(s)
  s.lift=s.heavy and 0 or 32*sin(pi*s.step/20)+s.fond
  s.step=(s.step+1)%21
  return s.step==0
end

-- 0x021d72e8. The faster the circles, the higher it floats.
local function float(s)
  if s.heavy then return true end
  local goal,sway=0,0
  if not s.ending then
    local sum=0
    for _,lap in ipairs(s.laps) do sum=sum+lap end
    goal=floor((20-math.max(10,math.min(20,floor(sum/5))))*0x1800/10)+0x800
    sway=4*sin(2*pi*s.step*546/65536)
    s.step=(s.step+1)%121
  end
  if s.rise<goal then s.rise=s.rise+1
  elseif s.rise>goal then s.rise=s.ending and math.max(0,s.rise-32) or s.rise-1 end
  s.lift,s.still=sway+s.rise/16,true
  return s.rise==0 and goal==0
end

local moves={hop=hop,leap=leap,float=float}
local tracks={hop="side",leap="tall",float="round"}

-- 0x021d6f54
local function act(s)
  if not s.act then
    if s.side.count>10 then start(s,"hop") end
    if s.tall.count>10 then start(s,"leap") end
    if s.round.count>20 then start(s,"float") end
    return
  end
  local done=moves[s.act](s)
  if s.ending then
    if done then s.act,s.ending,s.still=nil,false,false end
  elseif s[tracks[s.act]].count<10 then
    s.idle=s.idle+1
    s.ending=s.idle>24
  else s.idle=0 end
end

-- 0x021d6614
local function turn(s)
  s.k=s.k+1
  if s.mode=="away" then
    s.look=away[s.k]
    if s.k==3 then s.mode,s.back="back",true end
    return
  end
  if s.k>5 then s.back=false end
  if s.k<10 then
    local shape=s.back and away[3] or front
    s.look={camera=66-2.5*s.k,wide=shape.wide,tall=shape.tall}
    s.lift=s.heavy and 0 or 32*sin(pi*s.k/10)
  else s.look,s.lift,s.mode=front,0,nil end
end

function Rub.update(s,dt,x,y)
  s.left=math.min(s.left+dt*60,6)
  while s.left>=1-1e-6 do
    s.left=s.left-1
    if s.mode=="away" or s.mode=="return" then turn(s)
    else
      touch(s,x,y,x and not s.held)
      if not s.mode or s.mode=="back" then act(s) end
    end
    s.held=x~=nil
    if not s.still then s.time=s.time+1/60 end
  end
end

return Rub
