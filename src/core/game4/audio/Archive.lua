-- SDAT INFO -> file table -> SSEQ/SBNK/SWAR. Only the individual waves
-- reached by active notes are decoded. No separate audio assets are needed.
local Binary = require("src.import.gen5.Binary")
local Archive = {}
Archive.__index = Archive
local floor, min, max = math.floor, math.min, math.max

-- IMA ADPCM step sizes and adaptive index increments.
local steps = {
  [0]=7,8,9,10,11,12,13,14,16,17,19,21,23,25,28,31,34,37,41,45,50,55,60,66,73,
  80,88,97,107,118,130,143,157,173,190,209,230,253,279,307,337,371,408,449,494,
  544,598,658,724,796,876,963,1060,1166,1282,1411,1552,1707,1878,2066,2272,2499,
  2749,3024,3327,3660,4026,4428,4871,5358,5894,6484,7132,7845,8630,9493,10442,
  11487,12635,13899,15289,16818,18500,20350,22385,24623,27086,29794,32767,
}
local increments = { [0]=-1,-1,-1,-1,2,4,6,8 }

function Archive.samples(src, timer)
  local wave = { timer = timer, size = #src, lead = 3 }
  for i = 0, #src - 1 do
    local v = src:byte(i + 1)
    wave[i] = (v >= 128 and v - 256 or v) / 128
  end
  return wave
end

local function decode(r, offset)
  local start = r.u16(offset + 6)
  if r.u8(offset) == 0 then
    local src = r.sub(offset + 12, (start + r.u32(offset + 8)) * 4)
    return Archive.samples(src, r.u16(offset + 4))
  end
  assert(r.u8(offset) == 2, "expected ADPCM instrument")
  local bytes = (start + r.u32(offset + 8)) * 4
  assert(bytes > 4 and bytes <= 256 * 1024, "bad instrument length")
  local src = r.sub(offset + 16, bytes - 4)
  local sample, index = r.s16(offset + 12), r.u8(offset + 14)
  assert(index <= 88, "invalid ADPCM index")
  local wave = { timer = r.u16(offset + 4), size = #src * 2, lead = 11 }
  if r.u8(offset + 1) == 1 then
    wave.loop = (start - 1) * 8 -- loop position includes the predictor word
    assert(wave.loop >= 0 and wave.loop < wave.size, "invalid sample loop")
  end
  for i = 0, wave.size - 1 do
    local v = src:byte(floor(i / 2) + 1)
    local nibble = i % 2 == 0 and v % 16 or floor(v / 16)
    local code, step = nibble % 8, steps[index]
    local delta = floor(step / 8)
    if code >= 4 then delta = delta + step end
    if code % 4 >= 2 then delta = delta + floor(step / 2) end
    if code % 2 == 1 then delta = delta + floor(step / 4) end
    sample = max(-32767, min(32767, sample + (nibble >= 8 and -delta or delta)))
    index = max(0, min(88, index + increments[code]))
    wave[i] = sample / 32768
  end
  return wave
end

local function pulse(duty)
  local wave = { size = 8, loop = 0, timer = 8006, square = true, lead = 1 }
  for i = 0, 7 do wave[i] = i < 7 - duty % 8 and -32767 / 32768 or duty % 8 < 7 and 32767 / 32768 or -32767 / 32768 end
  return wave
end

local function noise()
  local bxor = require("bit").bxor
  local wave = {size = 32767, loop = 0, timer = 8006, lead = 1}
  local state = 0x7fff
  for i = 0, wave.size - 1 do
    local low = state % 2
    state = floor(state / 2)
    if low == 1 then state = bxor(state, 0x6000) end
    wave[i] = (low == 1 and -32767 or 32767) / 32768
  end
  return wave
end

function Archive.new(data)
  local r = Binary.reader(data)
  local info, fat = r.u32(24), r.u32(32)
  assert(r.sub(0, 4) == "SDAT" and r.sub(info, 4) == "INFO" and r.sub(fat, 4) == "FAT ",
    "invalid Johto sound archive")
  return setmetatable({ r = r, info = info, fat = fat, banks = {}, waves = {}, instruments = {} }, Archive)
end

local function lookup(self, category, index, magic)
  local r = self.r
  local entries = self.info + r.u32(self.info + 8 + category * 4)
  assert(index < r.u32(entries), "sound index outside table")
  local record = self.info + r.u32(entries + 4 + index * 4)
  local file = r.u16(record)
  assert(record > self.info and file < r.u32(self.fat + 8), "missing sound file")
  local location = self.fat + 12 + file * 16
  local data, size = r.u32(location), r.u32(location + 4)
  r.bounds(data, size)
  assert(r.sub(data, 4) == magic, "unexpected sound file type")
  return data, record, size
end

function Archive:sequence(id)
  local data, rec, size = lookup(self, 0, id, "SSEQ")
  local start = self.r.u32(data + 24)
  -- The player of a sequence says on which of the 16 channels it may play.
  local r = self.r
  local players = self.info + r.u32(self.info + 8 + 4 * 4)
  local player = r.u32(players + 4 + r.u8(rec + 9) * 4)
  local channels = player > 0 and r.u16(self.info + player + 2) or 0
  return r.sub(data + start, size - start), r.u16(rec + 4), r.u8(rec + 6), r.u8(rec + 7),
    channels > 0 and channels or 65535
end

-- HeartGold plays a shared one-note sequence with the species as the
-- bank number. The corresponding SWAR holds one signed 8-bit PCM sample.
function Archive:cry(species)
  local r = self.r
  local _, bank = lookup(self, 2, species, "SBNK")
  local base, _, size = lookup(self, 3, r.u16(bank + 4), "SWAR")
  local pos = base + r.u32(base + 60)
  local bytes = (r.u16(pos + 6) + r.u32(pos + 8)) * 4
  assert(r.u32(base + 56) == 1 and r.u8(pos) == 0 and bytes > 0
    and pos + 12 + bytes <= base + size, "invalid species sample")
  return r.sub(pos + 12, bytes), r.u16(pos + 2)
end

function Archive:instrument(bank, program, key)
  local r = self.r
  if not self.banks[bank] then
    local base, rec = lookup(self, 2, bank, "SBNK")
    self.banks[bank] = { base = base, rec = rec }
  end
  local b = self.banks[bank]
  if program >= r.u32(b.base + 56) then return nil end
  local entry = r.u32(b.base + 60 + program * 4)
  local kind, p = entry % 256, b.base + floor(entry / 256)
  -- SNDDrumSet maps a contiguous note range. SNDKeySplit lists up to
  -- eight upper note bounds. Both contain 12-byte SNDInstData entries.
  if kind == 16 or kind == 17 then
    if kind == 16 then
      local low, high = r.u8(p), r.u8(p + 1)
      if key < low or key > high then return nil end
      p = p + 2 + (key - low) * 12
    else
      local slot = 0
      while slot < 8 and key > r.u8(p + slot) do slot = slot + 1 end
      if slot == 8 then return nil end
      p = p + 8 + slot * 12
    end
    kind, p = r.u8(p), p + 2
  end
  if self.instruments[p] then return self.instruments[p] end
  local number, root = r.u16(p), r.u8(p + 4)
  local wave
  if kind == 1 then
    local slot = r.u16(p + 2)
    assert(slot < 4, "invalid waveform bank")
    local base = lookup(self, 3, r.u16(b.rec + 4 + 2 * slot), "SWAR")
    assert(number < r.u32(base + 56), "missing waveform")
    local offset = base + r.u32(base + 60 + 4 * number)
    self.waves[offset] = self.waves[offset] or decode(r, offset)
    wave = self.waves[offset]
  elseif kind == 2 then
    wave = pulse(number)
  elseif kind == 3 then
    self.noise = self.noise or noise()
    wave = self.noise
  else
    return nil
  end
  local instrument = {
    kind = kind, wave = wave, root = root, attack = r.u8(p + 5), decay = r.u8(p + 6),
    sustain = r.u8(p + 7) / 127, release = r.u8(p + 8), pan = r.u8(p + 9) - 64,
  }
  self.instruments[p] = instrument
  return instrument
end

return Archive
