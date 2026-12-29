-- The dots that fly to what is chosen and circle it (orbit_cursor.c), and the
-- six bars that sway over both screens (vs_recorder_ui.c).
local Cursor = {}
Cursor.__index = Cursor
local floor=math.floor
local count=12

-- The cartridge takes whole degrees from 0 to 65535.
local function sin(a) return math.sin(math.rad(a%65536%360)) end
local function cos(a) return math.cos(math.rad(a%65536%360)) end
-- Some angles were meant as parts of 65536 and still go through that, which
-- makes a wobble out of a turn.
function Cursor.wobble(a)
  local part=a*65535/360
  return sin(part<0 and math.ceil(part) or floor(part))
end
local wobble=Cursor.wobble

function Cursor.new()
  local self=setmetatable({x=128,y=96,radius=15,anim=0,circling=0,dots={}},Cursor)
  for i=1,count do self.dots[i]={x=128,y=96} end
  return self
end

function Cursor:place(x,y)
  self.x,self.y,self.lead,self.circling=x,y,nil,0
  for _,dot in ipairs(self.dots) do dot.x,dot.y=x,y end
end
function Cursor:aim(x,y)
  self.x,self.y,self.lead,self.circling=x,y,nil,0
  for _,dot in ipairs(self.dots) do dot.near=nil end
end
function Cursor:show(x,y) self:place(x,y) self:aim(x,y) self.on,self.seen=true,true end
function Cursor:hide() self.seen=false end

function Cursor:update()
  if self.touched then
    self.touched=self.touched+1
    if self.touched>=7 then
      self.touched,self.anim,self.radius,self.on,self.seen=nil,0,15,false,false
    else self.radius=self.touched*2+6 end
  end
  if not self.on then return end
  local done=0
  for i,dot in ipairs(self.dots) do
    local dx,dy=self.x-dot.x,self.y-dot.y
    local far,speed=math.sqrt(dx*dx+dy*dy),(8-.5*(i-1-done))/2
    if not dot.near and far>=16 and far>=speed then
      dot.x,dot.y=dot.x+dx*speed/far,dot.y+dy*speed/far
    else
      if not dot.near then
        if self.lead then dot.angle=self.lead.angle-720/count*self.circling
        else
          self.lead=dot
          dot.angle=floor(math.atan2(floor(dy),floor(dx))%(2*math.pi)*65536/(2*math.pi))
        end
        dot.angle,dot.near=math.fmod(dot.angle,720),true
        self.circling=self.circling+1
      else
        dot.angle=math.fmod(dot.angle+4,720)
        dot.x,dot.y=self.x+sin(dot.angle)*self.radius,self.y+cos(dot.angle)*self.radius
      end
      done=done+1
    end
  end
end

-- Rings spread from where the stylus came down.
function Cursor:touch(x,y)
  self.touched,self.anim,self.radius=0,1,8
  self:show(x,y)
end

function Cursor:draw(art)
  if not self.seen then return end
  local set=art:sprite("cursor")
  for _,dot in ipairs(self.dots) do set.draw(self.anim,0,floor(dot.x),floor(dot.y),0) end
end

-- ------- the bars

local Bars = {}
Bars.__index = Bars
Cursor.Bars=Bars
local starts,sizes,offsets={82,178,118,42,150,210},{1.4,1.8,2,1.6,1.4,1.6},{-1,-3,2,-1,-3,2}
-- Where in its swing each begins (sVsRecorderDecorAngles).
local swings={90,135,270}

function Bars.new()
  local self=setmetatable({tick=0},Bars)
  for i=1,6 do
    local left=i<4
    self[i]={x=starts[i],scale=sizes[i],angle=0,state=0,count=0,phase=(i-1)%3,way=left and -1 or 1,
      time=offsets[i]*2+10,to=left and offsets[i]+8 or 255-offsets[i]-8}
  end
  return self
end

local function sway(bar)
  if bar.state==0 then
    if bar.count==3 then bar.state,bar.count=1,0 else bar.count=bar.count+1 end
  elseif bar.state==1 then
    if bar.count==4 then bar.state,bar.count=2,0
    else
      bar.x=bar.x-wobble(bar.angle)*bar.way
      bar.angle=(bar.angle+32)%360
      bar.count=bar.count+1
    end
  elseif bar.state==2 then
    if bar.count==0 then
      bar.x=floor(bar.x)
      local step=(bar.to-bar.x)/bar.time
      bar.step=step<0 and math.ceil(step) or floor(step)
      bar.count=1
    elseif bar.count==bar.time+1 then
      bar.x,bar.angle,bar.state,bar.count,bar.from=bar.to,swings[bar.phase+1],3,0,bar.to
    else bar.x,bar.count=bar.x+bar.step,bar.count+1 end
  else
    bar.x=bar.from-wobble(bar.angle)*3*bar.way
    bar.angle=math.fmod(bar.angle+(bar.phase%2==1 and -4 or 4),360)
  end
  if bar.state>=2 and bar.scale>.1 then bar.scale=bar.scale-.1 end
end

function Bars:update()
  self.tick=(self.tick+1)%2
  if self.tick==1 then return end
  for _,bar in ipairs(self) do sway(bar) end
end
function Bars:settled() return self[1].state>=3 end

function Bars:draw(g,art)
  local set=art:sprite("decor")
  for _,bar in ipairs(self) do
    g.push()
    g.translate(floor(bar.x),96)
    g.scale(bar.scale,1)
    set.draw(0,0,0,0,0)
    g.pop()
  end
end

return Cursor
