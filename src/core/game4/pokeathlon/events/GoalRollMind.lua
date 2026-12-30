-- How the three computer teams play Goal Roll. Every third frame the next of
-- a team's three gets its turn: one guards the own goal, one hunts the balls
-- and one does either (pokeathlon_goal_roll_cpu.c). Its slips are kept.
local Data=require("src.core.game4.pokeathlon.Data")
local Fx=require("src.core.game4.pokeathlon.events.CirclePushMath")
local pixel=Fx.pixel
local Mind={}
Mind.__index=Mind

local function quarter(cx,cy,x,y) return (x>=cx and 1 or 0)+(y>=cy and 2 or 0) end
local function where(v) return quarter(128,96,pixel(v.x),pixel(v.y)) end
-- The side of the ball on which v stands.
local function side(ball,v) return quarter(pixel(ball.x),pixel(ball.y),pixel(v.x),pixel(v.y)) end
-- Whether it stands where a push sends the ball away from its own goal or
-- into the one across.
local function behind(ball,v,at,own) return side(ball,v)==(own~=at and 3-at or own) end
local function distance(a,b) return Fx.mag(a.x-b.x,a.y-b.y) end
local function free(ball) return ball.kind and ball.state=="rolling" end

-- runners are all twelve, from 0; count(team,member) notes a dash.
function Mind.new(cart,random,runners,balls,count)
  local self=setmetatable({random=random,runners=runners,balls=balls,count=count,timer=3,current=0,role=0,orders={},posts={}},Mind)
  -- Three places before each of three goals. The hunter counts from the wrong
  -- one, so the fourth is whatever comes behind the table.
  local r=Data.reader(cart,"goal guards",0x37D78,48)
  for goal=0,3 do
    self.posts[goal]={}
    for i=0,2 do self.posts[goal][i]={x=r.u16(goal*12+i*4),y=r.u16(goal*12+i*4+2)} end
  end
  for team=2,Data.teams do
    local m,first,second={},{},{}
    for i=0,2 do
      m[i]=runners[(team-1)*3+i]
      first[i],second[i]=(m[i].row+m[i].most)%256,m[i].row+m[i].level
    end
    local pick=0
    for i=1,2 do if first[i-1]<first[i] then pick=i end end
    local a,b=(pick==0) and 1 or 0,(pick==2) and 1 or 2
    if second[a]<second[b] then a,b=b,a end
    self.orders[team]={[0]={who=m[pick],wait=0},{who=m[a],wait=0},{who=m[b],wait=0}}
  end
  return self
end

local function to(v,x,y) v.tx,v.ty=x*4096,y*4096 end
local function toBall(v,ball) v.tx,v.ty=ball.x,ball.y end
function Mind:touches(v,ball) return distance(v,ball)<(v.radius+(ball.kind=="big" and 12 or 8))*4096 end
function Mind:chance() return self.random(0,99) end

-- ------- the hunter

local rank={none=0,at=1,far=2,near=3,behind=4}
function Mind:hunt(v,ball,what,at)
  local chance=self:chance()
  if what=="far" or what=="near" then
    local far=what=="far"
    if chance<(far and 60 or 20) then return 0 end
    toBall(v,ball)
    if chance>=(far and 80 or 90) then v.mode="dash" end
    return far and 10 or 3
  elseif what=="behind" then
    toBall(v,ball)
    v.mode="dash"
  elseif what=="at" then
    local post=self.posts[3-at][0]
    to(v,post.x,post.y)
  end
  return 0
end
function Mind:hunter(team,v)
  local at,found=where(v),{}
  for i,ball in ipairs(self.balls) do
    found[i]="none"
    if free(ball) then
      if self:touches(v,ball) then found[i]="at"
      elseif where(ball)~=at then found[i]="far"
      else found[i]=behind(ball,v,at,team-1) and "behind" or "near" end
    end
  end
  local n=rank[found[1]]>=rank[found[2]] and 1 or 2
  local wait=self:hunt(v,self.balls[n],found[n],at)
  if v.mode=="dash" then self.count(team,2) end
  return wait
end

-- ------- the guard

function Mind:guard(team,v,ball,what)
  if what=="chase" then
    toBall(v,ball)
    if self:chance()<80 then v.mode="dash" end
    return 10
  elseif what=="none" then return 0 end
  local posts,x,y=self.posts[team-2],pixel(v.x),pixel(v.y)
  for i=0,2 do if math.abs(x-posts[i].x)<=8 and math.abs(y-posts[i].y)<=8 then return 0 end end
  local post=self.random(0,1)==0 and posts[0] or self.random(0,1)==0 and posts[1] or posts[2]
  x=post.x+8-self.random(0,16)
  y=post.y+8-self.random(0,16)
  to(v,x,y)
  return 6
end
-- The ball farther away is the one that counts.
function Mind:farther(v) return distance(v,self.balls[1])>=distance(v,self.balls[2]) and 1 or 2 end
function Mind:keeper(team,v)
  local at,own,found=where(v),team-1,{}
  for i,ball in ipairs(self.balls) do
    found[i]="none"
    if free(ball) then
      found[i]=where(ball)==own and at==own and side(ball,v)~=3-own and "chase" or "back"
    end
  end
  local n
  if (found[1]=="chase")==(found[2]=="chase") then n=self:farther(v) else n=found[1]=="chase" and 1 or 2 end
  local wait=self:guard(team,v,self.balls[n],found[n])
  if v.mode=="dash" then self.count(team,1) end
  return wait
end

-- ------- the third one

-- Off to a quarter with fewer Pokémon than the one before it.
function Mind:spread(v,own)
  local counts={[0]=0,0,0,0}
  for i=0,11 do
    local q=where(self.runners[i])
    counts[q]=counts[q]+1
  end
  local chosen=0
  for i=1,3 do if counts[i-1]>counts[i] and i~=own then chosen=i end end
  local x=self.random(0,63)
  local y=self.random(0,31)
  to(v,128+(chosen%2==0 and -x or x),96+(chosen<2 and -y or y))
  return 10
end
function Mind:third(team,v)
  local at,own,found=where(v),team-1,{}
  for _,ball in ipairs(self.balls) do
    if free(ball) and where(ball)==at and not self:touches(v,ball) and behind(ball,v,at,own) then
      -- These dashes are not counted.
      return self:hunt(v,ball,"behind",at)
    end
  end
  if self.orders[team][0].who.power>=50 then return self:spread(v,own) end
  for i,ball in ipairs(self.balls) do
    if not free(ball) then found[i]="spread"
    else found[i]=where(ball)==own and behind(ball,v,at,own) and "chase" or "back" end
  end
  local n=self:farther(v)
  local wait
  if found[n]=="spread" then wait=self:spread(v,own) else wait=self:guard(team,v,self.balls[n],found[n]) end
  if v.mode=="dash" then self.count(team,3) end
  return wait
end

local roles={[0]="keeper","hunter","third"}
function Mind:tick()
  self.timer=self.timer+1
  if self.timer>=3 then self.running,self.timer=true,0 end
  if not self.running then return end
  local team=self.current+2
  local slot=self.orders[team][self.role]
  if slot.wait>0 then slot.wait=slot.wait-1
  elseif slot.who.mode=="walk" and not slot.who.motion then
    slot.wait=self[roles[self.role]](self,team,slot.who)
  end
  self.current=self.current+1
  if self.current==3 then self.current,self.role,self.running=0,(self.role+1)%3,false end
end

return Mind
