-- Virtual DS input. Do not enumerate, open or record from host devices.
-- The game receives silence unless the player holds M or supplies a clip.
local ffi=require("ffi")
local bit=require("bit")
local C=require("src.core.game5.native.Client").bind()
local Binary=require("src.import.gen5.Binary")
local Mic={}
local rate=16000
local samplesPerFrame=rate*560190/33513982

local function clip(file)
  local n=file:getSize()
  assert(n>=44 and n<=1024*1024)
  local data=file:read(n)
  assert(#data==n and data:sub(1,4)=="RIFF" and data:sub(9,12)=="WAVE")
  local r=Binary.reader(data)
  local limit,p=r.u32(4)+8,12
  assert(limit<=n)
  local channels,hz,start,size
  while p+8<=limit do
    local id,len=r.sub(p,4),r.u32(p+4)
    p=p+8
    assert(p+len<=limit)
    if id=="fmt " then
      assert(len>=16 and r.u16(p)==1 and r.u16(p+14)==16)
      channels,hz=r.u16(p+2),r.u32(p+4)
      assert((channels==1 or channels==2) and r.u16(p+12)==channels*2)
      assert(hz>=8000 and hz<=48000)
    elseif id=="data" then
      start,size=p,len
    end
    p=p+len+len%2
  end
  local stride=channels*2
  assert(size>0 and size%stride==0)
  local length=math.min(rate*5,math.floor(size/stride*rate/hz))
  assert(length>0)
  local pcm=ffi.new("int16_t[?]",length)
  for i=0,length-1 do
    local first=math.floor(i*hz/rate)
    local last=math.max(first,math.floor((i+1)*hz/rate)-1)
    local sum=0
    for j=first,last do
      local at=start+j*stride
      sum=sum+r.s16(at)
      if channels==2 then sum=sum+r.s16(at+2) end
    end
    pcm[i]=sum/((last-first+1)*channels)
  end
  return {pcm=pcm,length=length,at=0}
end

function Mic.drop(game,file)
  if game.peer or game.loading or game.menu.recomp or not game.native or
     (game.native.frame.root~=168 and not game:quickSaveAllowed()) then
    return game:notice("Use Mic Test or stand in the field alone.")
  end
  local ok,data=pcall(clip,file)
  if not ok then return game:notice("Use a short 16-bit PCM WAV.") end
  game.micClip=data
  game:notice("WAV ready for the next mic input.")
end

function Mic.active(game)
  return game.native and bit.band(game.native.frame.flags,C.BLACK_MIC_ACTIVE)~=0
end

function Mic.clear(game,keepClip)
  game.micHeld=nil
  if not keepClip then game.micClip=nil end
  local req=game.native and game.native.input
  if req and req.mic_count>0 then
    req.mic_count=0
    ffi.fill(req.mic,ffi.sizeof(req.mic))
  end
end

function Mic.frame(game)
  local req=game.native.input
  if not Mic.active(game) then
    -- Chatter starts sampling a few frames after A. A key held through
    -- the prompt must still be down when the first samples are requested.
    if req.mic_count>0 then Mic.clear(game) end
    return
  end
  local source=game.micClip
  if source then
    local n=math.min(268,source.length-math.floor(source.at))
    ffi.copy(req.mic,source.pcm+math.floor(source.at),n*2)
    req.mic_count=n
    source.at=source.at+samplesPerFrame
    if source.at>=source.length then game.micClip=nil end
  elseif game.micHeld then
    -- A puff of air. Keep this independent of both gameplay RNGs.
    local seed=game.micHeld
    for i=0,267 do
      seed=(seed*16807)%2147483647
      req.mic[i]=(seed%50001)-25000
    end
    req.mic_count,game.micHeld=268,seed
  elseif req.mic_count>0 then
    Mic.clear(game)
  end
end

return Mic
