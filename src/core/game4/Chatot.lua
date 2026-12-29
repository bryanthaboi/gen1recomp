-- What Chatot was taught to say (sound_chatot.c, sav_chatot.c): one second
-- through the microphone, 2000 samples of four bits. A save keeps it as text,
-- two samples to a byte and the first one in its lower half.
local Chatot={}
local floor,max,min=math.floor,math.max,math.min
local CHATOT,rate,length=441,2000,2000

-- samples are from -1 to 1. They are rounded towards zero, twice.
function Chatot.encode(samples)
  local out={}
  local function bits(i)
    local v=max(-128,min(127,(samples[i] or 0)*128))
    return (v<0 and math.ceil(math.ceil(v)/16) or floor(floor(v)/16))+8
  end
  for i=1,length,2 do out[#out+1]=("%02x"):format(bits(i)+16*bits(i+1)) end
  return table.concat(out)
end

function Chatot.valid(text)
  return type(text)=="string" and #text==length and not text:find("[^0-9a-f]")
end

-- The samples as the sound chip gets them, -128 to 112.
function Chatot.decode(text)
  local out={}
  for i=1,length,2 do
    local byte=tonumber(text:sub(i,i+1),16)
    out[i],out[i+1]=(byte%16-8)*16,(floor(byte/16)-8)*16
  end
  return out
end

-- Chatot_GetVoiceParam looks at one byte of the recording for how loud it is:
-- the chance of Chatter to confuse, less one, in a hundred.
function Chatot.chance(text)
  if not Chatot.valid(text) then return 0 end
  local byte=tonumber(text:sub(31,32),16)
  if byte>=128 then byte=byte-256 end
  return byte<-30 and 10 or byte>=30 and 30 or 0
end

-- In a battle only the player's own one, and not as a copy, says it.
function Chatot.own(battle,mon)
  if mon.species~=CHATOT or mon.volatile and mon.volatile.original then return false end
  if not battle.position then return mon==battle.ally end
  local side,place=battle:position(mon)
  return side==1 and not (battle.partner and place==2)
end

-- PlayCryEx patterns with which it says it. Without a recording they are all
-- its ordinary cry. The others change that cry.
local spoken={[0]=true,[1]=true,[2]=true,[5]=true,[11]=true,[12]=true}
function Chatot.speaks(pattern) return pattern==nil or spoken[pattern]==true end

-- ------- the microphone

local Recorder={}
Recorder.__index=Recorder
local rates={8000,16000,48000,44100,11025}

-- macOS and iOS end an app that asks for the microphone without a reason in
-- its Info.plist, as LÖVE's own app has none.
local function allowed()
  local system=love.system and love.system.getOS and love.system.getOS()
  if system~="OS X" and system~="iOS" then return true end
  local path=love.filesystem.getExecutablePath and love.filesystem.getExecutablePath()
  local folder=path and path:match("^(.*)/[^/]*$")
  local file=folder and io.open(folder..(system=="iOS" and "/Info.plist" or "/../Info.plist"),"rb")
  if not file then return false end
  local text=file:read("*a")
  file:close()
  return text:find("NSMicrophoneUsageDescription",1,true)~=nil
end

local function open()
  if not (love and love.audio and love.audio.getRecordingDevices) or not allowed() then return end
  local ok,devices=pcall(love.audio.getRecordingDevices)
  for _,device in ipairs(ok and devices or {}) do
    for _,try in ipairs(rates) do
      local called,started=pcall(device.start,device,2*try,try,16,1)
      if called and started then return device,try end
    end
  end
end

-- Asking for the microphone is what makes the system ask the player, so this
-- happens only once somebody wants to record. nil if there is none.
function Chatot.recorder()
  local device,try=open()
  if not device then return end
  return setmetatable({device=device,rate=try,samples={}},Recorder)
end

function Recorder:take(data)
  if not data then return end
  local list=self.samples
  for i=0,data:getSampleCount()-1 do
    local v=data:getSample(i)
    -- A system that hasn't been told yes yet gives nothing but zeros.
    if self.heard or v~=0 then self.heard,list[#list+1]=true,v end
  end
  if data.release then data:release() end
end

function Recorder:poll()
  local ok,data=pcall(self.device.getData,self.device)
  if ok then self:take(data) end
  return self.heard
end

-- The first second. Like the original, this takes every so manieth sample.
function Recorder:finish()
  local ok,data=pcall(self.device.stop,self.device)
  if ok then self:take(data) end
  if not self.heard then return end
  local out={}
  for i=0,length-1 do out[i+1]=self.samples[floor(i*self.rate/rate)+1] or 0 end
  return Chatot.encode(out)
end

return Chatot
