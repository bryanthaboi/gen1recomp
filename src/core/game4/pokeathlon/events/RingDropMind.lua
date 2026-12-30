-- How a team of the computer plays Ring Drop (pokeathlon_ring_drop_cpu.c):
-- every few frames it rams or jumps on whoever is near, follows the weakest,
-- waits or walks about, and changes places once it is tired.
local Math=require("src.core.game4.pokeathlon.events.RingDropMath")
local Mon=require("src.core.game4.pokeathlon.events.RingDropMon")
local floor,max=math.floor,math.max
local one=Math.one
local Mind={}
Mind.__index=Mind

-- How likely it rams, by who is nearest: nobody, one close, one in front of
-- it, one close in front of it. And how likely it jumps, by how many are close.
local ram={[0]=0,10,50,80}
local jump={5,10,30}
local spots={{48,64},{208,64},{32,160},{224,160}}

function Mind.new(ring,mon) return setmetatable({ring=ring,mon=mon,wait=0,period=0,chased=ring.mons[1]},Mind) end

local function near(a,b,pixels) return Math.length(b.x-a.x,b.y-a.y)<=pixels*one end
local function pixels(mon) return floor(mon.x/one),floor(mon.y/one) end
local function strength(mon) return floor(mon:now().left/one) end
function Mind:send(x,y) self.mon.tx,self.mon.ty=x*one,y*one end

function Mind:decide()
  local mon,random=self.mon,self.ring.random
  local close,around,best,victim=0,0,0,nil
  for _,other in ipairs(self.ring.mons) do
    if other~=mon then
      local ahead=Mon.direction(Math.normal(other.x-mon.x,other.y-mon.y))==mon.dir
      local kind=0
      if near(mon,other,32) then kind,close=ahead and 3 or 1,close+1
      elseif near(mon,other,48) then kind,around=ahead and 2 or 0,around+1 end
      if kind>best then best,victim=kind,other end
    end
  end
  if random(0,99)<ram[best] then
    mon.target={pixels(victim)}
    self.wait=16
    return
  end
  local chance=(around>0 and 5 or 0)+(close>0 and jump[close] or 0)
  if random(0,99)<chance then
    mon.wantsJump,self.wait=true,20
    return
  end
  local roll=random(0,99)
  if roll<60 then
    local weakest=random(0,99)<60
    if self.chasing then return end
    -- The second is whoever was the weakest before the first was found, often
    -- nobody. While the one it followed last changes places, nobody will do.
    local first,second,least
    for _,other in ipairs(self.ring.mons) do
      if other~=mon and other.state~="fallOut" and other.state~="return"
        and not (self.chased and self.chased.switching) and (not least or strength(other)<least) then
        first,second,least=other,first,strength(other)
      end
    end
    self.chased=weakest and first or not weakest and second or nil
    if self.chased then self.chasing,self.wait=true,0 end
  elseif roll<80 then self.wait=10
  else
    local x=random(0,144)+56
    self:send(x,random(0,79)+72)
    self.wait=10
  end
end

function Mind:tires()
  local m=self.mon:now()
  local roll=self.ring.random(0,99)
  local percent=floor(Math.div(m.left,m.stamina)*100/one)
  return roll<(percent<10 and 100 or percent<20 and 70 or percent<30 and 50 or percent<40 and 30 or percent<50 and 10 or 0)
end

function Mind:tick()
  local mon=self.mon
  if mon.switching then return end
  if self.leaving then
    if mon:canAct() then
      local spot=spots[mon.team]
      local x,y=mon:ground()
      self:send(spot[1],spot[2])
      if Math.length((spot[1]-x)*one,(spot[2]-y)*one)<=64*one then
        mon:startSwitch()
        self.leaving=false
      end
    end
    -- It goes on following once it is back.
    return
  end
  if self.chasing then
    local other=self.chased
    if other.state=="fallOut" or other.switching or mon.pushed then other,self.chasing=mon,false end
    self:send(pixels(other))
  end
  self.wait=self.wait-1
  if self.wait>0 then return end
  self.wait=max(0,self.wait)
  self.period=self.period-1
  if self.period>0 then return end
  self.period=3
  if mon:canAct() then
    self:decide()
    if self:tires() then self.leaving=true end
  end
end

return Mind
