-- Team Rocket's battles (encounter_effect_rocket.c). Six Rs fly into the
-- middle for a Grunt. An Executive steps in front of a large one.
local Font=require("src.core.game4.Font")
local Kit=require("src.core.game4.battle.IntroKit")
local line,ease,wait=Kit.line,Kit.ease,Kit.wait
local floor=math.floor
local step=coroutine.yield
local letter={3,156,158,157}
local turn=0xFFFF

-- From x and y at a speed each, the wait before it, and how it turns. All end
-- at 128, 100 after eight updates.
local flights={
  {260,-30,0,20,4,2*turn},{-16,30,160,-20,3,turn},{0,30,-16,20,4,-3*turn},
  {140,-10,160,-20,2,-2*turn},{260,-30,80,1,3,-3*turn},{0,30,160,-20,3,turn},
}
local function grunt(self)
  step()
  self:flash(-1,-1,2)
  self:flashed()
  local flying={}
  self.letters={}
  local size=ease(2,41/4096,-0x666/4096,8)
  local function fly()
    for i,r in ipairs(flying) do
      self.letters[i]=r.f<8 and {r.x(r.f),r.y(r.f),size(r.f),r.turn(r.f)} or nil
      r.f=r.f+1
    end
  end
  for i,way in ipairs(flights) do
    for _=1,way[5] do fly();step() end
    flying[i]={f=0,x=ease(way[1],128,way[2],8),y=ease(way[3],100,way[4],8),turn=line(0,way[6],8)}
    fly()
    step()
  end
  repeat
    local over=flying[6].f>8
    fly()
    step()
  until over
  local n=self:shut(34,12)
  step()
  wait(n)
  self:finish()
end

-- The portraits, four files each.
local executives={[40]=222,[41]=226,[42]=230,[43]=234,[44]=238}

local function executive(self)
  self:flash(1,-1,1)
  step()
  -- Stripes race over the field, 24 pixels an update.
  self.scroll=0
  for _=1,12 do self.scroll=self.scroll+24;step() end
  local open=ease(0,96,4,4)
  for f=0,3 do
    self.scroll,self.open=self.scroll+24,floor(open(f))
    step()
  end
  self.scroll,self.open=nil,96
  step()
  wait(13)
  -- The emblem fades in while the portrait closes in on the middle.
  local x=320
  for f=1,5 do
    self.blend=4*math.min(4,f)
    x=x+(128-x)*2/3
    if floor(x)<=130 then x=128 end
    self.x=floor(x)
    self.named=f>1
    if f<5 then step() end
  end
  self.blend,self.alone=nil,true
  for k=1,8 do self.lit=16-2*k;step() end
  self.lit=nil
  step()
  wait(15)
  self.bare=true
  step()
  local out=ease(128,-96,2,8)
  for f=0,8 do
    self.x=floor(out(f-1))
    self.named=self.x>-8
    if f==8 then self.below=16 end
    -- The fade to white begins with the last of these.
    if f==8 then self.bright=4 end
    step()
  end
  for k=2,5 do self.bright=math.min(16,4*k);step() end
  step()
  self:finish(true)
end

local function paint(self,g)
  if self.alone then
    g.setColor(5/31,5/31,5/31)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1)
  else self:field(g) end
  for i=6,1,-1 do
    local r=self.letters and self.letters[i]
    if r then self:sprite(letter,0,r[1],r[2],r[3],r[4]) end
  end
  if not self.first then return end
  if self.scroll then
    local image=self:screen({215,216,217})
    self.quad=self.quad or g.newQuad(0,0,256,192,image:getDimensions())
    self.quad:setViewport(self.scroll%256,0,256,192)
    g.setColor(1,1,1,12/16)
    g.draw(image,self.quad,0,0)
    g.setColor(1,1,1)
  end
  if self.open and not self.bare then
    g.setColor(0,0,0)
    g.rectangle("fill",0,96-self.open,255,2*self.open)
    g.setColor(1,1,1)
    self.gap=self.gap or g.newQuad(0,0,255,192,256,192)
    self.gap:setViewport(0,96-self.open,255,2*self.open)
    g.draw(self:screen({215,216,218}),self.gap,0,96-self.open)
  end
  if self.x then
    local image=self:screen({215,216,221})
    local function emblem() g.draw(image,0,0) end
    local function portrait() self:sprite({self.first,self.first+1,self.first+2,self.first+3},0,self.x,128) end
    -- The portrait can only mix with what is behind the emblem. In front of
    -- that it is all there from the start.
    if self.blend then
      self:together(self.blend/16,function() emblem();portrait() end)
      self:together(1,portrait,image)
    else emblem();portrait() end
  end
  if self.named then
    self.font=self.font or Font.new(self.game.cart,0)
    self.font:draw(self.name,self.x+8,160,{color={1,1,1},shadow={74/255,82/255,82/255}})
  end
  if self.lit then
    g.setColor(1,1,1,self.lit/16)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1)
  end
end

local Intro={effects={[39]=true,[40]=true,[41]=true,[42]=true,[43]=true,[44]=true}}
function Intro.new(game,effect,name)
  local first=executives[effect]
  local self=Kit.new(game,first and executive or grunt,paint,
    {first and {first,first+1,first+2,first+3} or letter})
  self.first,self.name=first,name
  return self
end
return Intro
