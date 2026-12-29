-- How long sounds and cries play, in ticks. Move scripts wait for them. It is
-- worked out from the cartridge, so a battle keeps the same pace when the
-- sound is off.
local Archive=require("src.core.game4.audio.Archive")
local Sequence=require("src.core.game4.audio.Sequence")
local Sounds={}
local archives=setmetatable({},{__mode="k"})
local LONGEST=360

local function archive(cart)
  local held=archives[cart]
  if held==nil then
    local ok,sound=pcall(function() return Archive.new(cart:readSound()) end)
    held=ok and {sound=sound,lengths={},cries={}} or false
    archives[cart]=held
  end
  return held
end

-- A sequence has ended when its last track has. What still rings doesn't
-- count. Without instruments nothing is mixed and only the score is read.
local silent={}
silent.__index=silent
function silent:sequence(id) return self.sound:sequence(id) end
function silent.instrument() end
local function sequence(sound,id)
  local score=Sequence.new(setmetatable({sound=sound},silent),id)
  local ticks=0
  while ticks<LONGEST and score:render(nil,nil,math.floor((ticks+1)*Sequence.rate/30)-math.floor(ticks*Sequence.rate/30)) do ticks=ticks+1 end
  return ticks
end

function Sounds.length(cart,id)
  local held=archive(cart)
  if not held then return 0 end
  if not held.lengths[id] then
    local ok,ticks=pcall(sequence,held.sound,id)
    held.lengths[id]=ok and ticks or 0
  end
  return held.lengths[id]
end

-- PlayCryEx: patterns that stop early, and those at another pitch.
local limit={[1]=20,[7]=11,[8]=60,[9]=13,[10]=100,[12]=20}
local pitch={[5]=-224,[7]=-128,[8]=60,[10]=-44,[11]=-96,[12]=-96}
function Sounds.cry(cart,species,pattern)
  local held=archive(cart)
  if not held then return 0 end
  if not held.cries[species] then
    local ok,bytes,rate=pcall(held.sound.cry,held.sound,species)
    held.cries[species]=ok and #bytes/rate*30 or 0
  end
  local ticks=held.cries[species]/2^((pitch[pattern] or 0)/768)
  return math.ceil(math.min(ticks,limit[pattern] or ticks))
end
return Sounds
