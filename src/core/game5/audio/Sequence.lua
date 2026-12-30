-- Streaming SSEQ player for the opening maps and wild battles. Musical
-- time stays in ticks. Each tick is converted to a fractional number of
-- samples so tempo changes and jumps keep all tracks in sync.
local Sequence = { rate = 32000 }
Sequence.__index = Sequence
local floor, min, max = math.floor, math.min, math.max
local RATE = Sequence.rate

local function track(pos, linearPan)
  return {
    pos = pos, linearPan = linearPan, wait = 0, noteWait = true, stack = {}, program = 0,
    pan = 64, volume = 127, expression = 127, bend = 0, range = 2,
    depth = 0, speed = 16, modulation = 1, modTarget = 0, delay = 0, sweep = 0,
  }
end

function Sequence.new(archive, id, linearPan)
  local code, bank, gain = archive:sequence(id)
  return setmetatable({
    archive = archive, code = code, bank = bank, gain = gain,
    tracks = {track(1, linearPan)}, voices = {}, tempo = 120, remaining = 0, clock = 0,
  }, Sequence)
end

-- Track numbers use the zero-based SSEQ IDs. Remember a mix change even
-- when the score has not executed the track's OPEN_TRACK command yet.
function Sequence:setTrackVolume(id, level)
  self.trackGains = self.trackGains or {}
  self.trackGains[id] = (level / 127) ^ 2
  local t = self.tracks[id + 1]
  if t then t.gain = self.trackGains[id] end
end

local function read(code, t)
  local value = assert(code:byte(t.pos), "truncated sequence")
  t.pos = t.pos + 1
  return value
end

local function variable(code, t)
  local n = 0
  for _ = 1, 4 do
    local v = read(code, t)
    n = n * 128 + v % 128
    if v < 128 then return n end
  end
  error("invalid sequence duration")
end

local function signedWord(code, t)
  local low = read(code, t)
  local value = low + read(code, t) * 256
  return value >= 32768 and value - 65536 or value
end

-- Approximate Nitro envelope rates with per-sample exponential decay.
local function fall(rate)
  local amount = rate < 50 and rate * 2 + 1 or 7680 / max(1, 126 - rate)
  return 10 ^ (-amount * 192 / (1280 * 20 * RATE))
end

local function note(self, t, key, velocity, ticks)
  local inst = self.archive:instrument(self.bank, t.program, key)
  if inst and velocity > 0 then
    local voices = self.voices
    if #voices >= 32 then
      -- Prefer a quiet release tail over a sustained melody note.
      local oldest, quiet = 1, math.huge
      for i, v in ipairs(voices) do
        if self.clock >= v.endTick and v.level * v.strength < quiet then
          oldest, quiet = i, v.level * v.strength
        end
      end
      table.remove(voices, oldest)
    end
    voices[#voices + 1] = {
      track = t, inst = inst, position = 0, age = 0, endTick = self.clock + max(ticks, 1),
      pitch = inst.wave.rate / RATE * 2 ^ ((key - inst.root) / 12),
      strength = self.gain * (velocity / 127) ^ 2,
      attack = 1 / max(16, floor((127 - inst.attack) ^ 1.4 * 18)),
      decay = fall(inst.decay), release = fall(inst.release), level = 0,
      sweep = t.sweep / 64, duration = max(1, ticks * RATE * 60 / (self.tempo * 48)),
    }
  end
  if t.noteWait then t.wait = ticks end
end

local function commands(self, t)
  local code = self.code
  if t.wait > 0 then t.wait = t.wait - 1 end
  -- Bound the work of a bad zero-time loop in a corrupt cache.
  for _ = 1, 256 do
    if t.wait > 0 or t.done then return end
    local op = read(code, t)
    local random
    if op == 0xa0 then
      -- The hand effect varies pan, transposition and volume. Keep sound
      -- randomness independent of gameplay rolls.
      op = read(code, t)
      assert(op >= 0xc0 and op <= 0xd5, "invalid random sound control")
      local low, high = signedWord(code, t), signedWord(code, t)
      self.seed = ((self.seed or 0) * 1664525 + 1013904223) % 4294967296
      random = (low + floor(floor(self.seed / 65536) * (high - low + 1) / 65536)) % 256
    end
    if op < 128 then
      local velocity = read(code, t)
      note(self, t, min(127, max(0, op + (t.transpose or 0))), velocity, variable(code, t))
    elseif op == 0x80 then t.wait = variable(code, t)
    elseif op == 0x81 then t.program = variable(code, t)
    elseif op >= 0x93 and op <= 0x95 then
      local id = op == 0x93 and read(code, t)
      local a, b, c = code:byte(t.pos, t.pos + 2)
      t.pos = t.pos + 3
      local address = 1 + a + 256 * b + 65536 * c
      if id then
        assert(id > 0 and id < 16, "invalid music track")
        self.tracks[id + 1] = track(address, t.linearPan)
        if self.trackGains then self.tracks[id + 1].gain = self.trackGains[id] end
      else
        if op == 0x95 then
          assert(#t.stack < 8, "too many nested music calls")
          t.stack[#t.stack + 1] = t.pos
        elseif address < t.pos then
          self.looped = true
        end
        t.pos = address
      end
    elseif op == 0xb0 then
      t.pos = t.pos + 3 -- variable writes in the wild theme, never read
    elseif op >= 0xc0 and op <= 0xd5 then
      local v = random or read(code, t)
      if op == 0xc0 then t.pan = v
      elseif op == 0xc1 then t.volume = v
      elseif op == 0xc3 then t.transpose = v >= 128 and v - 256 or v
      elseif op == 0xc4 then t.bend = v >= 128 and v - 256 or v
      elseif op == 0xc5 then t.range = v
      elseif op == 0xc7 then t.noteWait = v ~= 0
      elseif op == 0xca then t.depth = v
      elseif op == 0xcb then t.speed = v
      elseif op == 0xcc then t.modTarget = v
      elseif op == 0xcd then t.modulation = v
      elseif op == 0xd5 then t.expression = v end
    elseif op == 0xe0 or op == 0xe1 or op == 0xe3 or op == 0xfe then
      local low = read(code, t)
      local v = low + 256 * read(code, t)
      if op == 0xe0 then t.delay = v
      elseif op == 0xe1 then
        assert(v > 0 and v <= 1024, "invalid music tempo")
        self.tempo = v
      elseif op == 0xe3 then t.sweep = v >= 32768 and v - 65536 or v end
    elseif op == 0xfd then t.pos = assert(table.remove(t.stack), "invalid music return")
    elseif op == 0xff then t.done = true
    else error(("unsupported sequence instruction %02x"):format(op)) end
  end
  error("music command budget exceeded")
end

local function stereo(t, gain, pan)
  pan = min(127, max(0, pan)) / 127
  if t.linearPan then
    -- Black uses linear channel gains. Keep centered notes near the
    -- existing mixer level with a little headroom for the title chords.
    gain = gain * 1.4
    return gain * (1 - pan), gain * pan
  end
  return gain * math.sqrt(1 - pan), gain * math.sqrt(pan)
end

-- Nitro's volume and pan LFOs share a 128-step cycle. The driver applies
-- signed offsets in tenths of a decibel or in hardware pan positions.
local function modulate(t, gain, pan, tick)
  local phase = floor(max(0, tick - t.delay) * t.speed / 4) % 128
  local sine = floor(127 * math.sin(phase * math.pi / 64) + 0.5)
  local amount = sine * t.depth * t.modulation
  if t.modTarget == 1 then
    local db = floor(amount * 60 / 16384)
    gain = min(1, gain * 10 ^ (db / 200))
  else
    pan = pan + floor(amount / 256)
  end
  return stereo(t, gain, pan)
end

local function mix(v, clock, left, right, first, last, speed)
  local t, inst = v.track, v.inst
  local wave = inst.wave
  local level, pos = v.level, v.position
  local gain = v.strength * (t.gain or 1) * (t.volume * t.expression / (127 * 127)) ^ 2
  local pan = t.pan + inst.pan
  local l, r = stereo(t, gain, pan)
  local nextMod = t.depth > 0 and (t.modTarget == 1 or t.modTarget == 2) and first
  local age = v.age * 192 / RATE
  local pitch = t.bend * t.range / 128 + v.sweep * max(0, 1 - v.age / v.duration)
  if t.modTarget == 0 and t.depth > 0 and age > t.delay then
    pitch = pitch + math.sin((age - t.delay) * t.speed * math.pi / 256) * t.depth * t.modulation / 64
  end
  -- The oscillator still advances one output sample at a time. Only
  -- the note's age, envelope and modulation follow the game clock.
  local increment = v.pitch * 2 ^ (pitch / 12)
  local released = clock >= v.endTick
  local attack = released and 0 or v.attack
  local sustain = released and 0 or inst.sustain ^ 2
  local decay = released and v.release or v.decay
  local attenuation = speed == 1 and decay or decay ^ speed
  for i = first, last do
    if i == nextMod then
      -- Keep the 192 Hz control clock independent of audio buffer sizes.
      local tick = floor((v.age + (i - first) * speed) * 192 / RATE)
      l, r = modulate(t, gain, pan, tick)
      nextMod = first + math.ceil(((tick + 1) * RATE / 192 - v.age) / speed)
    end
    if pos >= wave.size then
      if not wave.loop then return false end
      pos = wave.loop + (pos - wave.size) % (wave.size - wave.loop)
    end
    local index = floor(pos)
    local value = (wave[index] + (wave[index + 1] - wave[index]) * (pos - index)) * level
    left[i], right[i] = left[i] + value * l, right[i] + value * r
    pos = pos + increment
    if attack > 0 then
      level = level + attack * speed
      if level >= 1 then
        -- At high speeds the decay can start within this sample.
        local extra = floor((level - 1) / attack)
        level, attack = extra > 0 and max(sustain, decay ^ extra) or 1, 0
      end
    else
      level = max(sustain, level * attenuation)
    end
  end
  v.position, v.level, v.attack = pos, level, attack
  v.age = v.age + (last - first + 1) * speed
  return not released or level > 0.0005
end

function Sequence:render(left, right, count, speed)
  speed = speed or 1
  assert(speed >= 1 and speed <= 200, "invalid music speed")
  local first = 1
  while first <= count do
    -- Keep the fractional tick balance in 1x samples, even across a
    -- speed change. A single output sample can span several short ticks.
    while self.remaining < 1 do
      local active = false
      self.clock = self.clock + 1
      for i = 1, 16 do
        local t = self.tracks[i]
        if t and not t.done then
          commands(self, t)
          active = true
        end
      end
      if not active and #self.voices == 0 then return false end
      self.remaining = self.remaining + RATE * 60 / (self.tempo * 48)
    end
    local n = min(count - first + 1, math.ceil(floor(self.remaining) / speed))
    for i = #self.voices, 1, -1 do
      if not mix(self.voices[i], self.clock, left, right, first, first + n - 1, speed) then
        table.remove(self.voices, i)
      end
    end
    first, self.remaining = first + n, self.remaining - n * speed
  end
  return true
end

return Sequence
