-- The battles of the Gym Leaders and the rival (encounter_effect_leaders.c):
-- a band with their colors runs across the screen, the VS sign lands on it,
-- and they slide in as a shadow until a flash shows who it is.
local Font=require("src.core.game4.Font")
local Kit=require("src.core.game4.battle.IntroKit")
local line,ease,wait=Kit.line,Kit.ease,Kit.wait
local floor,max=math.floor,math.max
local step=coroutine.yield
local versus={59,60,61,62}

-- The first of four files of the portrait, and of three of the band. Kanto's
-- Leaders have the same bands as Johto's.
local leaders={}
for i=0,15 do leaders[12+i]={63+4*i,20+3*(i%8)} end
leaders[28]={127,44}

-- ScaleSprites: three copies of the sign shrink onto the last one.
local function land(self)
  local timer,count,ages=0,0,{0,0,0,0}
  self.sign={}
  local done
  repeat
    done=count==4
    if not done then
      timer=timer-1
      if timer<=0 then timer,count=3,count+1 end
    end
    for i=1,count do
      local f=ages[i]
      self.sign[i]=i==4 and 1 or f<6 and 2-f/6 or nil
      if f<6 then done=false end
      ages[i]=math.min(6,f+1)
    end
    step()
  until done
end

local function play(self)
  step()
  self:flash(1,1,1)
  self:flashed()
  self.band=self.at
  step()
  -- The band comes in from the right behind a zigzag edge.
  local edge=line(255,0,6)
  for f=0,8 do
    local x=edge(f)
    self.zigzag=f<=6 and function(y)
      local z=y%8*2
      return max(0,x-(floor(y/8)%2==0 and z or 16-z))
    end or nil
    step()
  end
  wait(10)
  land(self)
  local slide=ease(272,214,-64,4)
  self.x=272
  step()
  for f=0,4 do self.x=slide(f);step() end
  step()
  wait(10)
  local up,down=line(0,16,3),line(16,0,3)
  for f=0,3 do
    self.bright=up(f)
    self.known=f==3
    step()
  end
  step()
  for f=0,3 do self.bright=down(f);step() end
  wait(27)
  for k=1,17 do
    self.bright=k<15 and floor(k*floor(2048/15)/128) or 16
    step()
  end
  self:finish(true)
end

local function paint(self,g)
  self:field(g)
  if self.known then
    g.setColor(0,0,0,14/16)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1)
  end
  if self.band and self.at-1>self.band then
    local first=self.who[2]
    local image=self:screen({first+1,first,first+2})
    local scroll=(self.at-1-self.band)*30%256
    self.quad=self.quad or g.newQuad(0,0,256,192,image:getDimensions())
    if self.zigzag then
      for y=0,191 do
        local x=self.zigzag(y)
        self.quad:setViewport(scroll+x,y,255-x,1)
        g.draw(image,self.quad,x,y)
      end
    else
      self.quad:setViewport(scroll,0,256,192)
      g.draw(image,self.quad,0,0)
    end
  end
  if self.x then
    local first=self.who[1]
    local shade=self.known and 1 or 2/16
    g.setColor(shade,shade,shade)
    self:sprite({first,first+1,first+2,first+3},0,self.x,66)
    g.setColor(1,1,1)
  end
  if self.known then
    self.font=self.font or Font.new(self.game.cart,0)
    self.font:draw(self.name,122,80,{color={1,1,1},shadow={74/255,82/255,82/255}})
  end
  for i=4,1,-1 do
    local scale=self.sign and self.sign[i]
    if scale then self:sprite(versus,i==4 and 0 or 1,72,74,scale) end
  end
end

local Intro={effects=leaders}
function Intro.new(game,effect,name)
  local first=leaders[effect][1]
  local self=Kit.new(game,play,paint,{{first,first+1,first+2,first+3},versus})
  self.who,self.name=leaders[effect],name
  return self
end
return Intro
