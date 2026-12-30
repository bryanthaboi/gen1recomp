-- Local implementation of the catching activity on the second console.
-- One tick is one DS frame. The minigame is independent of the renderer,
-- files and save exchange. It can only return members of the original six.
local Slingshot={}
Slingshot.__index=Slingshot
local floor,abs,min,max=math.floor,math.abs,math.min,math.max
local function clamp(n,a,b) return max(a,min(b,n)) end
local function distance2(a,b) return (a.x-b.x)^2+(a.y-b.y)^2 end
local function silent() end

-- Single LCD coordinates. Keep the physics in the two original LCDs.
-- The bow starts just below the meadow and has room for a full pull.
local single={fieldX=32,fieldScale=3/4,bowY=152,bowScale=3/8}
Slingshot.single=single

function single.ball(b)
  -- Project both ends before interpolating. Changing scale mid-flight
  -- as the ball crosses the LCD boundary would make it jump sideways.
  local t=b.t/b.duration
  local x=128+(b.ox-128)*single.bowScale
  local y=single.bowY+(b.oy-192-70)*single.bowScale
  local tx=single.fieldX+b.tx*single.fieldScale
  local ty=b.ty*single.fieldScale
  return x+(tx-x)*t,y+(ty-y)*t-4*t*(1-t)*21*single.fieldScale
end

local function place(n)
  local row=floor((n-1)/4)
  return {x=42+((n-1)%4)*56+8*(row%2)-3,y=82+row*44,bush=n%3~=2}
end

function Slingshot.new(rows,random,cue)
  assert(#rows==6)
  random=random or math.random
  local self=setmetatable({cue=cue or silent,random=random,tick=0,left=7200,
    creatures={},sites={},effects={},balls={},caught={},score=0,streak=0,shots=0,
    aim={x=128,y=95},cooldown=0},Slingshot)
  local slots={}
  for i=1,12 do self.sites[i]=place(i) slots[i]=i end
  for i,row in ipairs(rows) do
    local site=table.remove(slots,random(#slots))
    local p=self.sites[site]
    p.occupied=true
    self.creatures[i]={row=row,site=site,x=p.x,y=p.y,base=p.y,wait=10+16*i}
  end
  return self
end

function Slingshot:active()
  return not self.finished and self.tick>=144 and self.left>0
end

function Slingshot:pull(x,y,compact)
  if not self:active() or self.cooldown>0 or self.grip then return false end
  local sx,sy=1,1
  if compact then
    if abs(x-128)>20 or abs(y-single.bowY)>12 then return false end
    -- A finger landing below the ball can still reach the far edge.
    sx,sy=single.bowScale,min(single.bowScale,(191-y)/83)
  elseif abs(x-128)>31 or abs(y-70)>31 then return false end
  self.grip={x=128,y=70,ox=x,oy=y,sx=sx,sy=sy}
  self.cue(1350)
  return true
end

function Slingshot:drag(x,y)
  local g=self.grip
  if not g then return end
  g.x=clamp(128+(x-g.ox)/g.sx,69,187)
  g.y=clamp(70+(y-g.oy)/g.sy,70,153)
  self.aim.x=clamp(128+(128-g.x)*2,9,247)
  self.aim.y=clamp(201-(g.y-70)*2.25,15,186)
end

function Slingshot:release()
  local g=self.grip
  self.grip=nil
  if not (g and g.y>=77 and self:active()) then return false end
  self.shots=self.shots+1
  local aim=self.aim
  local flight=14+floor((184-aim.y)/16)
  self.balls[#self.balls+1]={ox=g.x,oy=g.y+192,x=g.x,y=g.y+192,
    tx=aim.x,ty=aim.y,t=0,duration=flight,gold=self.streak>=3}
  self.cooldown=9
  self.cue(1351)
  return true
end

local function effect(self,id,x,y,life)
  self.effects[#self.effects+1]={id=id,x=x,y=y,t=0,life=life or 20}
end

local function land(self,m)
  local p=self.sites[m.site]
  m.x,m.y,m.base,m.jump=p.x,p.y,p.y,nil
  m.wait=self.random(55,155)
  p.shake=16
end

local function move(self,m)
  if m.sleep then
    m.sleep=m.sleep-1
    if m.sleep==0 then m.sleep=nil m.wait=1 end
  elseif m.jump then
    local jump=m.jump
    jump.t=jump.t+1
    local t=jump.t/jump.length
    local dst=self.sites[m.site]
    m.x=jump.x+(dst.x-jump.x)*t
    m.base=jump.y+(dst.y-jump.y)*t
    m.y=m.base-4*jump.height*t*(1-t)
    if jump.t>=jump.length then land(self,m) end
  else
    m.wait=m.wait-1
    if m.wait==20 then self.sites[m.site].shake=20 end
    if m.wait<=0 then
      local available={}
      for i,p in ipairs(self.sites) do
        if not p.occupied and abs(m.x-p.x)<135 then available[#available+1]=i end
      end
      if #available==0 then m.wait=8 return end
      self.sites[m.site].occupied=false
      m.site=available[self.random(#available)]
      local dst=self.sites[m.site]
      dst.occupied=true
      m.jump={x=m.x,y=m.y,t=0,length=self.random(47,76),height=self.random(28,48)}
      m.flip=dst.x<m.x
    end
  end
end

local function strike(self,b)
  if self.cloud and distance2(b,self.cloud)<25*25 then
    effect(self,28,b.x,b.y,36)
    self.cloud=nil
    self.cue(1358)
    for _,m in ipairs(self.creatures) do
      if not m.caught then
        -- Sleep Powder exposes even a Pokémon hidden in a bush.
        if m.jump then land(self,m) end
        m.sleep=440
        m.y=m.base-16
      end
    end
    return
  end
  local candidate,nearest=nil,(b.gold and 20 or 16)^2
  for _,m in ipairs(self.creatures) do
    if not m.caught and (m.jump or m.sleep) then
      local d=distance2(m,b)
      if d<=nearest then candidate,nearest=m,d end
    end
  end
  if candidate then
    local m=candidate
    self.sites[m.site].occupied=false
    m.caught=self.tick
    table.insert(self.caught,m.row)
    self.streak=self.streak+1
    self.score=self.score+100+10*min(self.streak-1,5)
    effect(self,27,m.x,m.y,24)
    effect(self,30,m.x,m.y-6,32)
    self.cue(1359)
    return
  end
  self.streak=0
  for _,m in ipairs(self.creatures) do
    if not m.caught and not m.jump and not m.sleep and distance2(b,m)<22*22 then
      m.wait=1
      self.sites[m.site].shake=14
      effect(self,24,b.x,b.y,14)
      self.cue(1354)
      return
    end
  end
  effect(self,b.y<57 and 18 or 25,b.x,b.y,20)
  self.cue(b.y<57 and 1353 or 1352)
end

function Slingshot:step()
  self.tick=self.tick+1
  if self.tick==1 then self.cue(1360) end
  if self.tick==110 then self.cue(1361) end
  for i=#self.effects,1,-1 do
    local e=self.effects[i]
    e.t=e.t+1
    if e.t>=e.life then table.remove(self.effects,i) end
  end
  if not self:active() then return end
  self.left=self.left-1
  self.cooldown=max(0,self.cooldown-1)
  for _,p in ipairs(self.sites) do
    if p.shake then p.shake=p.shake>1 and p.shake-1 or nil end
  end
  for _,m in ipairs(self.creatures) do if not m.caught then move(self,m) end end
  if self.left==1800 then self.cloud={x=262,y=49} end
  if self.cloud then
    self.cloud.x=self.cloud.x-0.42
    self.cloud.y=48+math.sin(self.tick/55)*7
    if self.cloud.x< -16 then self.cloud=nil end
  end
  for i=#self.balls,1,-1 do
    local b=self.balls[i]
    b.t=b.t+1
    local t=b.t/b.duration
    b.x=b.ox+(b.tx-b.ox)*t
    b.y=b.oy+(b.ty-b.oy)*t-4*t*(1-t)*21
    if b.t>=b.duration then
      table.remove(self.balls,i)
      strike(self,b)
    end
  end
  if #self.caught==6 or self.left==0 then
    self.finished=self.tick
    self.grip,self.balls=nil,{}
    if #self.caught==6 then self.score=self.score+floor(self.left/60) end
    self.cue(1362)
  end
end

return Slingshot
