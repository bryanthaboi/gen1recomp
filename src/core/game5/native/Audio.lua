-- The core renders exactly the samples the DS driver clocks per vblank.
-- LÖVE copies each submitted SoundData, so the two observed block lengths
-- can reuse their buffers. Prebuffer for scheduling jitter at 60 Hz.
local ffi = require("ffi")
local Volume = require("src.core.ds.Volume")
local Audio={}
Audio.__index=Audio
local capacity,lead=8,3

function Audio.new(game)
  local self=setmetatable({game=game,buffers={},queued=0},Audio)
  if love.audio and love.sound then
    local ok,source=pcall(love.audio.newQueueableSource,32768,16,2,capacity)
    if ok then self.source=source
    else print("Black sound unavailable: "..tostring(source)) end
  end
  self:apply()
  return self
end

function Audio:apply()
  local opts=self.game.host
  local input=self.game.native and self.game.native.input
  if input then
    input.music=opts.audioMode=="external_only" and 0 or Volume.get(opts,5,"musicVol")
    input.effects=Volume.get(opts,5,"sfxVol")
  end
  if self.ui then
    self.ui:applyOptions(self.game.cart,{musicVol=0,sfxVol=Volume.get(opts,5,"sfxVol")})
  end
end

function Audio:queue(pcm,n)
  local source=self.source
  if n==0 or not source or self.paused then return end
  local free=source:getFreeBufferCount()
  if free==0 then return end
  local data=self.buffers[n]
  if not data then
    data=love.sound.newSoundData(n,32768,16,2)
    self.buffers[n]=data
  end
  ffi.copy(data:getPointer(),pcm,n*4)
  if source:queue(data) then
    self.queued=self.queued+1
    if not source:isPlaying() and capacity-free+1>=lead then source:play() end
  end
end

-- During the port settings overlay, the game is paused. Play just its
-- menu key clicks from the same imported sound archive.
function Audio:effect(id)
  if not love.audio or not love.sound then return end
  if not self.ui then
    local opts=self.game.host
    self.ui=require("src.core.game5.Audio").new(self.game.cart,
      {musicVol=0,sfxVol=Volume.get(opts,5,"sfxVol")})
  end
  self.ui:effect(id)
end

function Audio:pause(on)
  self.paused=on
  if self.source then
    if on then self.source:pause()
    elseif capacity-self.source:getFreeBufferCount()>=lead and not self.source:isPlaying() then
      self.source:play()
    end
  end
  if self.ui then self.ui:pause(on and self.game.paused or false) end
end

function Audio:flush()
  if self.source then self.source:stop() end
end

function Audio:stop()
  if self.ui then self.ui:stop() self.ui=nil end
  if self.source then self.source:stop() self.source:release() self.source=nil end
  for _,buf in pairs(self.buffers) do buf:release() end
  self.buffers={}
end
return Audio
