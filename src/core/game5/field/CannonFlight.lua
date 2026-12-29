-- IRBO overlay 41 selects a local joint/material pair and a world-space
-- trajectory. Only the model is rotated, never the trajectory.
local Binary = require("src.import.gen5.Binary")
local Flight = {}
local turns = {[0]=0,0,1,3,1,2,3,0,1,2} -- +0xfa0
local compass = {up=0, right=1, down=2, left=3}
local clips = {[0]=1,5,3,7}
local counts = {80,80,83,95,80,80,80,80,80,88,92,120,80,102}
-- +0x9f4 counts back from the final sample. Shot 20 branches to an
-- impact at sample 70 instead, followed by its own rebound (+0x79e).
local beforeEnd = {12,11,14,24,10,13,13,12,11,10,15,nil,12,16}

-- Motion queries can run before a cartridge is attached. Check the actual
-- track length against this same schedule before accepting a live launch.
function Flight.configure(shot)
  local bca = clips[(compass[shot.dir] + turns[shot.cannon]) % 4]
  local side = bca >= 5
  -- +0x9cc, +0x9dc and +0x9d4 are clip frames. At the first gate both
  -- animations pause for the camera transition (+0xadc, 20 ticks).
  local count = counts[shot.curve+1]
  local hold, fire, release = side and 30 or 15, side and 45 or 30, side and 84 or 69
  shot.clip = {bca=bca, bma=bca+1, turns=turns[shot.cannon], count=count,
    hold=hold, fire=fire, release=release, pause=20, last=side and 143 or 113}
  shot.loadTicks = fire + shot.clip.pause
  shot.flightTicks = shot.id == 20 and 70 or count - 1 - beforeEnd[shot.curve+1]
  shot.landTicks = count - shot.flightTicks
  shot.duration = (shot.loadTicks + count) / 30
end

-- Little-endian IEEE single, in field units relative to the barrel base.
local function coordinate(r, pos)
  local bits = r.u32(pos)
  local exp = math.floor(bits / 8388608) % 256
  if exp == 0 then return 0 end
  assert(exp < 255)
  local value = (1 + bits % 8388608 / 8388608) * 2^(exp-127)
  assert(value <= 32*16)
  return bits >= 2147483648 and -value or value
end

local function decode(field)
  local archive = field.cart:archive("a/1/2/1")
  assert(archive.count == 23)
  local curves = {turns=turns}
  for _,shot in ipairs(require("src.core.game5.field.Cannons").launches) do
    local r = Binary.reader(archive.member(shot.id))
    local count = r.u32(0)
    assert(count == shot.clip.count and r.u32(4) == 0x10000 and r.size == 8 + count*12)
    local curve = {shot=shot}
    for key,value in pairs(shot.clip) do curve[key] = value end
    for i=0,count-1 do
      local pos = 8 + i*12
      curve[i] = {shot.cx + coordinate(r,pos)/16, shot.cy + coordinate(r,pos+8)/16,
        shot.ch*16 + coordinate(r,pos+4)}
    end
    local first, last = curve[0], curve[count-1]
    assert(first[1] == shot.cx and first[2] == shot.cy and first[3] == shot.ch*16)
    -- Shot 21 ends four units above its destination. The separate tile
    -- placement at +0x552..570 snaps down after the last sample.
    assert(last[1] == shot.landX and last[2] == shot.landY)
    assert(last[3] == shot.landH*16 + (shot.id == 21 and 4 or 0))
    curves[shot.id] = curve
  end
  return curves
end

function Flight.load(field)
  if field.cannonCurves then return field.cannonCurves end
  local ok, curves = pcall(decode, field)
  if not ok then return nil, "Missing or damaged cannon data. Please re-import Black." end
  field.cannonCurves = curves
  return curves
end

-- The event clock advances one sample per tick (+0x638, +0x7d6).
-- Only interpolate between adjacent samples for fractional display times.
function Flight.frame(field, state, time)
  local curves, reason = Flight.load(field)
  if not curves then return nil, reason end
  local curve = curves[state.id]
  local shot = curve.shot
  local tick = math.max(0, (time - state.started)*30)
  local whole = math.floor(tick + 1e-6)
  local frame = math.min(curve.last, math.max(math.min(whole, curve.hold), whole - curve.pause))
  local index = whole - shot.loadTicks
  if index < 0 then return shot.entryX, shot.entryY, shot.ch*16, 0, frame end
  if index >= curve.count then return shot.landX, shot.landY, shot.landH*16, 0, frame end
  local a, b = curve[index], curve[math.min(index+1,curve.count-1)]
  local t = math.max(0, tick - whole)
  -- The camera follows the sampled height. No extra parabolic lift.
  return a[1]+(b[1]-a[1])*t, a[2]+(b[2]-a[2])*t, a[3]+(b[3]-a[3])*t, 0, frame
end

return Flight
