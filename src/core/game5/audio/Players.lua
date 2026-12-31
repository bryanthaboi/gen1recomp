-- The sound players of the move scripts, overlay 94 0x021fcf94. Each holds
-- one sound, and its pitch, volume and side can change while it plays.
local Players={}
Players.__index=Players
local floor,min,max=math.floor,math.min,math.max

function Players.new(audio) return setmetatable({audio=audio,voices={},now=0},Players) end

local function pitchOf(v,t)
  local p=v.pitch
  -- SND_GetLfoValue: 192 steps a second, 512 of them to a wave at speed 1.
  if v.depth>0 then p=p+63*v.depth/127*math.sin(2*math.pi*0.375*v.speed*t/60) end
  return 2^(p/768)
end

local function apply(self,v,t)
  local source=v.source
  source:setPitch(max(0.01,v.rate*pitchOf(v,t)))
  source:setVolume(self.audio.sfxGain*0.85*(max(0,min(127,v.volume))/127)^2)
  if v.flat then
    local x=max(-1,min(1,v.pan/127))
    source:setPosition(x,0,-math.sqrt(1-x*x))
  end
end

local function release(v)
  v.source:stop()
  v.source:release()
end

local function begin(self,player,source,v)
  local old=self.voices[player]
  if old then release(old) self.voices[player]=nil end
  if not source then return end
  v.source,v.start=source:clone(),self.now
  if v.flat then v.source:setRelative(true) end
  self.voices[player]=v
  apply(self,v,0)
  v.source:play()
end

function Players:sound(c)
  local source=self.audio:clip(c.id,c.panned)
  begin(self,c.player,source,{flat=c.panned,pan=c.pan or 0,pitch=c.pitch or 0,volume=c.volume or 127,
    depth=(c.depth or 0)%256,speed=(c.speed or 0)%256,rate=1})
end

function Players:cry(species,c)
  local source=self.audio:cryClip(species,c.reverse)
  begin(self,"cry",source,{pitch=0,volume=c.volume,depth=0,speed=0,rate=c.speed,length=c.length>0 and c.length or nil})
end

function Players:slide(c)
  local v=self.voices[c.player]
  if not v then return end
  v.slides=v.slides or {}
  v.slides[c.what]={from=c.from,to=c.to,steps=max(1,c.steps),wait=c.wait,start=self.now}
end

function Players:advance(ticks)
  self.now=self.now+ticks
  local tick=self.now
  for player,v in pairs(self.voices) do
    if v.length and tick-v.start>=v.length or not v.source:isPlaying() then
      release(v)
      self.voices[player]=nil
    elseif v.slides or v.depth>0 then
      for what,s in pairs(v.slides or {}) do
        local n=min(s.steps,floor((tick-s.start)/(s.wait+1))+1)
        v[what]=s.from+(s.to-s.from)*n/s.steps
        if n==s.steps then v.slides[what]=nil end
      end
      apply(self,v,tick-v.start)
    end
  end
end

function Players:stop()
  for player,v in pairs(self.voices) do release(v) self.voices[player]=nil end
end

return Players
