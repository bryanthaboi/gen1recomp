-- How the battles of ordinary trainers begin (encounter_effect_trainer.c and
-- encounter_effect_frontier_link.c). After two flashes Poké Balls cross the
-- upper screen while the camera closes in, and the field goes black. There are
-- six for the place and the time of day, one for the Battle Frontier and one
-- for any double battle.
local Kit=require("src.core.game4.battle.IntroKit")
local line,ease,wait=Kit.line,Kit.ease,Kit.wait
local floor,max=math.floor,math.max
local step=coroutine.yield
local full=0xFFFF

-- Colors, tiles, cells, animation: a whole Ball, and one twice the size that
-- comes apart (its second and third animation).
local ball,big={0,4,6,5},{0,7,9,8}
local plays={}

local function open(self,upper,lower)
  step()
  self:flash(upper,lower,2)
  self:flashed()
end

-- The waves of effects 8 and 9: how far each line moves, and every other pair
-- of lines the other way.
local function waves(self)
  local pos=self.swayFrom and (self.at-self.swayFrom-2)*8 or -1
  if pos<0 then return end
  return function(y)
    local x=floor(12*math.sin((pos+y)%192*682*math.pi/32768))
    return floor(y/2)%2==0 and x or -x
  end
end

-- 6: two Balls roll past each other, and the halves of the screen shrink into
-- opposite corners.
plays[6]=function(self)
  open(self,1,-1)
  local x,turn=line(-192,192,8),line(0,2*full,8)
  local function balls(f) self.balls={{ball,0,128-x(f),64,turn(f)},{ball,0,128+x(f),128,-turn(f)}} end
  balls(0)
  step()
  for f=0,8 do balls(f);step() end
  local w,h,near=ease(0,255,1,8),ease(0,96,1,8),ease(0,-500,-10,8)
  step()
  for f=0,10 do
    self.closer=near(f)
    local a,b=floor(w(f)),floor(h(f))
    self.mask=function(y)
      if f<=8 and y<96-b then return 0,255-a end
      -- The lower window comes on two lines late.
      if f<=8 and y>=96+max(2,b) then return a,255 end
      return 0,0
    end
    step()
  end
  self:finish()
end

-- 7: a large Ball spins up and is pulled apart, and so is the field.
plays[7]=function(self)
  open(self,-1,-1)
  local size,turn=ease(41/4096,1,2/4096,10),line(0,full,10)
  self.balls={{big,0,128,96,0,size(0)}}
  step()
  for f=0,10 do
    self.balls={{big,0,128,96,turn(f)-0x100,size(f)},{big,0,128,96,turn(f),size(f)}}
    step()
  end
  local away,near=ease(0,255,10,6),ease(0,-500,-10,6)
  self.balls={{big,2,128,96},{big,1,128,96}}
  step()
  for f=0,8 do
    self.balls={{big,2,128+away(f),96},{big,1,128-away(f),96}}
    self.closer=near(f)
    local x=floor(away(f))
    self.shift=function(y) return y<=96 and x or -math.ceil(away(f)) end
    self.mask=function(y)
      if f>6 then return 0,0 end
      if y<=96 or x==0 then return 0,255-x end
      return x+1,256
    end
    step()
  end
  self:finish()
end

-- 8: under waves, three Balls rise and each one wipes a third of the screen.
plays[8]=function(self)
  step()
  self:flash(1,-1,2)
  self.swayFrom=15
  self:flashed()
  local y,turn,trail=line(231,-32,6),line(0,full,6),line(312,0,6)
  local rising={}
  self.balls,self.trails={},{}
  local function rise()
    for i,b in ipairs(rising) do
      if b.f<=6 then
        self.balls[i]={ball,0,b.x,y(b.f),b.sign*turn(b.f)}
        self.trails[i]={b.x-43,max(0,trail(b.f)-32)}
        b.f=b.f+1
      end
    end
  end
  for i,x in ipairs {43,215,129} do
    for _=1,({6,4,2})[i] do rise();step() end
    rising[i]={x=x,sign=i==2 and -1 or 1,f=0}
    rise()
    step()
  end
  local near=ease(0,-500,-10,16)
  local f=0
  repeat
    local over=rising[3].f>6
    self.closer=near(f)
    f=f+1
    rise()
    step()
  until over
  self:finish()
end

-- 9: under waves, a Ball appears while it turns, and shrinks into the middle
-- where black grows.
plays[9]=function(self)
  step()
  self:flash(-1,-1,2)
  self.swayFrom=13
  self:flashed()
  local blend,turn=line(0,16,8),line(0,full,8)
  self.alpha=0
  self.balls={{big,0,128,96},{big,0,128,96}}
  step()
  for f=0,8 do
    self.alpha=f<8 and blend(f)/16 or nil
    -- The one behind is an update late.
    self.balls={{big,0,128,96,f<8 and turn(max(0,f-1)) or 0},{big,0,128,96,f<8 and turn(f) or 0}}
    step()
  end
  local size,near=ease(1,41/4096,410/4096,8),ease(0,-500,-10,8)
  self:shut(24,8)
  self.balls={{big,0,128,96,0,1}}
  step()
  for f=0,8 do
    self.balls={{big,0,128,96,0,size(f)}}
    self.closer=near(f)
    step()
  end
  self:finish()
end

-- 10: three Balls fall, and then the field fills up with black blocks.
local columns={0,2,5,7,1,6,3,4}
plays[10]=function(self)
  open(self,1,-1)
  local y,turn=line(-32,224,5),line(0,full,5)
  local falling={}
  self.balls={}
  local function fall()
    for i,b in ipairs(falling) do
      if b.f<=5 then
        self.balls[i]={ball,0,b.x,y(b.f),b.sign*turn(b.f)}
        b.f=b.f+1
      end
    end
  end
  for i,x in ipairs {128,208,48} do
    for _=2,({1,1,3})[i] do fall();step() end
    falling[i]={x=x,sign=i==2 and -1 or 1,f=0}
    fall()
    step()
  end
  while falling[3].f<=5 do fall();step() end
  self.balls={}
  step()
  step()
  local near=ease(0,-1000,10,64)
  self.blocks={}
  -- A block shows up above the screen and is in its place an update later.
  for f=0,48 do
    self.blocks.count=f
    self.closer=near(f)
    step()
  end
  self:finish()
end

-- 11: a Ball falls towards the player and hides the screen for a moment, and
-- a circle closes on the lower edge.
plays[11]=function(self)
  open(self,-1,-1)
  local y,size,turn=ease(0,256,2,12),ease(410/4096,2,0,12),line(0,full,12)
  step()
  for f=0,12 do
    self.balls=f<12 and {{ball,0,128,y(f)-32,turn(f),size(f)}} or nil
    step()
  end
  local near=ease(0,-1000,10,8)
  local n=self:shut(18,8)
  step()
  for f=0,n-1 do self.closer=near(f);step() end
  self:finish()
end

-- 37: a Ball appears and shrinks while a circle closes on it.
plays[37]=function(self)
  open(self,1,-1)
  local blend=line(0,16,12)
  self.alpha,self.balls=0,{{big,0,128,96}}
  step()
  for f=0,12 do self.alpha=f<12 and blend(f)/16 or nil;step() end
  local size=ease(1,0x19A/4096,1/4096,6)
  self:shut(16,6)
  step()
  for f=0,6 do self.balls={{big,0,128,96,0,size(f)}};step() end
  self:finish()
end

-- 38: four Balls leave the middle in all directions.
plays[38]=function(self)
  open(self,1,-1)
  local up,out=ease(0,128,.1,4),ease(0,160,.1,4)
  local function balls(f)
    self.balls={{ball,0,128+out(f),96},{ball,0,128-out(f),96},{ball,0,128,96+up(f)},{ball,0,128,96-up(f)}}
  end
  balls(0)
  step()
  for f=0,4 do balls(f);step() end
  local n=self:shut(34,8)
  step()
  wait(n)
  self:finish()
end

local function paint(self,g)
  self:field(g,self.shift or waves(self))
  g.setColor(0,0,0)
  -- Black stays where the Ball has been.
  for _,t in pairs(self.trails or {}) do
    if t[2]<192 then g.rectangle("fill",t[1],t[2],86,192-t[2]) end
  end
  for i=0,(self.blocks and self.blocks.count or 0)-1 do
    g.rectangle("fill",columns[i%8+1]*32,160-32*floor(i/8),32,32)
  end
  g.setColor(1,1,1)
  local function balls()
    for _,b in pairs(self.balls or {}) do self:sprite(b[1],b[2],b[3],b[4],b[6],b[5]) end
  end
  if self.alpha then self:together(self.alpha,balls) else balls() end
end

local large={[7]=true,[9]=true,[37]=true}
local Intro={effects=plays}
function Intro.new(game,effect)
  return Kit.new(game,plays[effect],paint,{large[effect] and big or ball})
end
return Intro
