local Sequence = require("src.core.game4.audio.Sequence")
local S = require("tests.harness").suite("HeartGold sequence modulation")

-- A steady waveform exposes changes in gain and stereo position directly.
local fixture = {}
function fixture.sequence(_, target)
  local selection = target == nil and "" or string.char(0xcc, target)
  local depth = target == 2 and 15 or 20
  return selection .. string.char(0xca, depth, 0xcb, 16, 0xe0, 4, 0, 60, 127, 96, 0xff), 0, 64
end
function fixture.instrument()
  return {
    wave = {[0]=1, 1, 1, 1, 1, size=4, loop=0, timer=4096},
    root = 60, pan = 0, attack = 127, decay = 100, sustain = 1, release = 127,
  }
end

local function render(target, chunk)
  local seq = Sequence.new(fixture, target)
  local left, right, l, r = {}, {}, {}, {}
  for start = 1, 5000, chunk do
    local count = math.min(chunk, 5001 - start)
    for i = 1, count do l[i], r[i] = 0, 0 end
    assert(seq:render(l, r, count))
    for i = 1, count do left[start + i - 1], right[start + i - 1] = l[i], r[i] end
  end
  return left, right, seq.voices[1].position
end

local function near(a, b, label) S.check(math.abs(a - b) < 1e-10, label) end
-- The first sample of a control step, counted from the first one.
local function frame(step) return math.ceil(step * Sequence.rate / Sequence.control) + 1 end
local function level(l, r) return l + r end
local function pan(l, r) return 128 * r / (l + r) end
local function test(target, atPeak, atTrough)
  local l, r, position = render(target, 5000)
  local baseline, peak, trough = frame(3), frame(12), frame(28)
  near(level(l[baseline], r[baseline]), 0.5, "LFO delay preserves gain")
  near(pan(l[baseline], r[baseline]), 64, "LFO delay preserves pan")
  for _, point in ipairs({{peak, atPeak}, {trough, atTrough}}) do
    local i, value = point[1], point[2]
    near(level(l[i], r[i]), target == 1 and value or 0.5, "only volume LFO changes gain")
    near(pan(l[i], r[i]), target == 2 and value or 64, "only pan LFO changes stereo position")
  end
  near(position, 5000 / 8 % 4, "amplitude modulation leaves sample pitch unchanged")
  local lc, rc = render(target, 137)
  S.same({lc, rc}, {l, r}, "modulation independent of buffer boundaries")
end
-- A volume of 64 is 60 tenths of a decibel down, and its register is 64. The
-- LFO makes that 51 and 70, where the register counts halves.
test(1, 71 / 128, 114 / 256)
test(2, 71, 56)
local _, _, pitch = render(0, 5000)
local _, _, default = render(nil, 5000)
S.eq(default, pitch, "pitch is the default modulation target")
S.check(math.abs(pitch - 5000 / 8 % 4) > 0.01, "pitch LFO still bends the note")

local function block(seq,count,speed)
  local l,r={},{}
  for i=1,count do l[i],r[i]=0,0 end
  seq:render(l,r,count,speed)
  return l,r
end

-- A 256 Hz tone, half a beat of silence, then the octave above.
-- Count whole cycles in equal amounts of device time at each game speed.
local tones={}
function tones.sequence()
  return string.char(60,127,24,0x80,24,72,127,24,0xff),0,127
end
function tones.instrument()
  local v=fixture.instrument()
  v.wave={[0]=0,1,0,-1,0,size=4,loop=0,timer=16384}
  return v
end
local function cycles(wave,offset)
  local n=0
  for i=offset+1,offset+1536 do if wave[i]>0 and wave[i+1]<=0 then n=n+1 end end
  return n
end
for _,speed in ipairs({1,2,3,4}) do
  local start=math.ceil(16368/speed)
  local l=block(Sequence.new(tones,0),start+1537,speed)
  S.eq(cycles(l,0),12,"original pitch at "..speed.."x")
  S.eq(l[start-1],0,"rest follows the faster beat at "..speed.."x")
  S.eq(cycles(l,start),24,"second note starts on the faster beat at "..speed.."x")
end

-- Change speeds partway through a tick. The envelope and LFO should
-- visit exactly the same samples of game time as a continuous 1x render.
for _,target in ipairs({1,2}) do
  local seq=Sequence.new(fixture,target)
  local baseL,baseR=block(Sequence.new(fixture,target),5000)
  local elapsed=0
  for _,speed in ipairs({2,3,4,1}) do
    local l,r=block(seq,457,speed)
    for i=1,#l do
      assert(l[i]==baseL[elapsed+1] and r[i]==baseR[elapsed+1],"modulation or attack drift")
      elapsed=elapsed+speed
    end
    local steps=math.ceil((elapsed-speed+1)/(Sequence.rate/Sequence.control))
    S.eq(seq.voices[1].age,steps,"modulation phase survives speed changes")
    S.eq(seq.clock,1+math.floor((steps-1)/2),"partial tick retained")
  end
end

local envelope={}
function envelope.sequence()
  return string.char(0xe1,120,0,60,127,25,0xff),0,127
end
function envelope.instrument()
  local v=fixture.instrument()
  v.sustain,v.decay,v.release=0.5,75,97
  return v
end
local reference=block(Sequence.new(envelope,0),10000)
local compressed=block(Sequence.new(envelope,0),2500,4)
for _,i in ipairs({4,6,320,1999,2001,2010,2300,2499}) do
  near(compressed[i],reference[(i-1)*4+1],"accelerate attack, decay and release at sample "..i)
end

-- At the highest legal tempo a sample can span several complete ticks.
local rapid={}
function rapid.sequence()
  return string.char(0xe1,0,4,0x80,1,0x94,3,0,0),0,127
end
local fast=Sequence.new(rapid,0)
local elapsed=0
for _,speed in ipairs(require("src.core.GameSpeed").LEVELS) do
  block(fast,128,speed)
  elapsed=elapsed+128*speed
  local steps=math.ceil((elapsed-speed+1)/(Sequence.rate/Sequence.control))
  S.eq(fast.clock,1+math.floor((steps-1)*1024/240),"tick count at "..speed.."x")
end

local path = os.getenv("HEARTGOLD_ROM")
if path and path ~= "" then
  local f = assert(io.open(path, "rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local archive = require("src.core.game4.audio.Archive").new(cart:readSound())
  local function firstModulation(id)
    local seq, l, r = Sequence.new(archive, id), {}, {}
    for _ = 1, 625 do -- first 20 seconds
      for i = 1, 1024 do l[i], r[i] = 0, 0 end
      assert(seq:render(l, r, 1024))
      for _, voice in ipairs(seq.voices) do
        local t = voice.track
        if t and t.modTarget ~= 0 and t.depth > 0 and voice.age > t.delay then
          return {t.modTarget, t.depth, t.delay}
        end
      end
    end
  end
  S.same(firstModulation(1063), {1, 20, 40}, "Pokémon Center tremolo")
  S.same(firstModulation(1020), {2, 15, 40}, "Violet City stereo movement")
end
S.finish()
