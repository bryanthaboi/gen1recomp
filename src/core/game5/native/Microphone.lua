-- Virtual DS input. Do not enumerate, open or record from host devices.
-- The game receives silence unless the player holds M or supplies a clip.
local ffi=require("ffi")
local bit=require("bit")
local C=require("src.core.game5.native.Client").bind()
local Samples=require("src.core.game5.offline.Microphone")
local Mic={}
local function allocate(n) return ffi.new("int16_t[?]",n) end

function Mic.drop(game,file)
  if game.peer or game.loading or game.menu.recomp or not game.native or
     (game.native.frame.root~=168 and not game:quickSaveAllowed()) then
    return game:notice("Use Mic Test or stand in the field alone.")
  end
  local ok,data=pcall(Samples.clip,file,allocate)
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
    source.at=source.at+Samples.samplesPerFrame
    if source.at>=source.length then game.micClip=nil end
  elseif game.micHeld then
    -- A puff of air. Keep this independent of both gameplay RNGs.
    req.mic_count,game.micHeld=268,Samples.puff(req.mic,game.micHeld)
  elseif req.mic_count>0 then
    Mic.clear(game)
  end
end

return Mic
