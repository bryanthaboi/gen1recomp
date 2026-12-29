-- Streaming SSEQ player. It follows the sound driver of the DS: a control
-- step runs about 192 times a second, reads the score, and gives every voice
-- its volume, pitch and place for the samples up to the next step.
local floor, min, max = math.floor, math.min, math.max
local STEP = 64 * 2728 / 1024
local Sequence = { rate = floor(33513982 / 1024) }
Sequence.control = Sequence.rate / STEP
Sequence.__index = Sequence
local SILENT = -32768

-- Volumes from 0 to 127 become tenths of a decibel (SNDi_DecibelTable).
local decibel = {[0] = SILENT}
for i = 1, 127 do decibel[i] = max(-722, floor(400 * math.log10(i / 127) + 0.5)) end
-- lib/NitroSDK/src/snd/SND_util.c:175
local loudness = {[0] = SILENT}
for i = 1, 127 do loudness[i] = floor(200 * math.log10(i / 127) + 0.5) end
Sequence.loudness = loudness
-- SVC_GetVolumeTable
local registers = {}
for v = -723, 0 do
  local divider = v < -240 and 16 or v < -120 and 4 or v < -60 and 2 or 1
  local top = (v == -1 or v == -61 or v == -121) and 126 or 127
  registers[v] = {min(top, floor(128 * divider * 10 ^ (v / 200) + 0.5)), divider}
end
registers[-723][1] = 0
-- SVC_GetPitchTable
local pitches = {}
for i = 0, 767 do pitches[i] = floor(65536 * 2 ^ (i / 768) + 0.5) end
local function timerFor(wave, pitch)
  local down = -pitch
  local octave = floor(down / 768)
  local timer = floor(pitches[down - octave * 768] * wave.timer * 2 ^ (octave - 16))
  timer = max(16, min(65535, timer))
  return wave.square and timer - timer % 4 or timer
end
local sine = {}
for i = 0, 127 do sine[i] = floor(127 * math.sin(i * math.pi / 64) + 0.5) end
local attacks = {[0]=0,1,5,14,26,38,51,63,73,84,92,100,109,116,123,127,132,137,143}
-- Channels in the order in which a free one is taken, and what each kind of
-- instrument can play on: samples, square waves, noise.
local order = {4,5,6,7,2,0,3,1,8,9,10,11,14,12,15,13}
local ranges = {{0,15},{8,13},{14,15}}

local function track(pos)
  return {
    pos = pos, wait = 0, noteWait = true, stack = {}, program = 0, priority = 64,
    pan = 64, volume = 127, expression = 127, bend = 0, range = 2, transpose = 0,
    depth = 0, speed = 16, modulation = 1, modTarget = 0, delay = 0, sweep = 0,
    lastKey = 60, glideTime = 0, compare = true,
  }
end

function Sequence.new(archive, id)
  local code, bank, volume, priority, channels = archive:sequence(id)
  return setmetatable({
    archive = archive, code = code, bank = bank, level = loudness[volume], volume = 127,
    priority = priority or 64, allowed = channels or 65535,
    tracks = {track(1)}, voices = {}, variables = {}, tempo = 120, counter = 240, remaining = 0, clock = 0,
  }, Sequence)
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

local function signed(v, half)
  v = v % (2 * half)
  return v >= half and v - 2 * half or v
end

local function word(code, t)
  local low = read(code, t)
  return low + read(code, t) * 256
end

-- Keep sound randomness independent of gameplay rolls.
local function random(self, range)
  self.seed = ((self.seed or 0) * 1664525 + 1013904223) % 4294967296
  return floor(floor(self.seed / 65536) * range / 65536)
end

-- An argument has a usual form (reader), but an instruction before it can ask
-- for a random number between two others, or for one of the score's variables.
local function argument(self, t, from, reader)
  local code = self.code
  if from == 0xa0 then
    local low, high = signed(word(code, t), 32768), signed(word(code, t), 32768)
    return low + random(self, high - low + 1)
  elseif from == 0xa1 then
    return self.variables[read(code, t)] or -1
  end
  return reader(code, t)
end

local function fallRate(rate)
  if rate == 127 then return 65535 elseif rate == 126 then return 15360 end
  return rate < 50 and rate * 2 + 1 or floor(7680 / (126 - rate))
end

local function setEnvelope(v, attack, decay, sustain, release)
  if attack then v.attack = attack < 109 and 255 - attack or attacks[127 - attack] end
  if decay then v.decay = fallRate(decay) end
  if sustain then v.sustain = decibel[min(127, sustain)] * 128 end
  if release then v.release = fallRate(release) end
end

-- The track's settings reach its voices until they are released.
local function follow(self, t, finish)
  local volume = decibel[min(127, t.volume)] + decibel[min(127, t.expression)] + decibel[min(127, self.volume)]
  local pitch = floor(t.bend * t.range / 2) + (self.tune or 0)
  for _, v in ipairs(self.voices) do
    if v.track == t and v.stage ~= "release" then
      v.volume, v.bend, v.pan = volume, pitch, t.pan
      v.depth, v.speed, v.modulation, v.modTarget, v.delay = t.depth, t.speed, t.modulation, t.modTarget, t.delay
      if finish and v.length == 0 then v.stage, v.priority = "release", 1 end
    end
  end
end

local function release(self, t)
  follow(self, t)
  for _, v in ipairs(self.voices) do
    if v.track == t then v.stage, v.priority, v.track = "release", 1, nil end
  end
end

-- A note takes the least important channel it may use, the quietest among
-- equals, and gets none if they all play something more important.
local function allocate(self, inst, priority)
  local best, quiet
  local range = ranges[inst.kind or 1]
  for _, channel in ipairs(order) do
    if channel >= range[1] and channel <= range[2] and floor(self.allowed / 2 ^ channel) % 2 == 1 then
      local v = self.voices["c" .. channel]
      local rank, level = v and v.priority or 0, v and floor(v.loud or 2032) or 0
      if not best or rank < best.rank or rank == best.rank and level < quiet then
        best, quiet = {channel = channel, rank = rank, voice = v}, level
      end
    end
  end
  if best and priority >= best.rank then return best.channel, best.voice end
end

local function drop(self, v)
  for i, other in ipairs(self.voices) do
    if other == v then table.remove(self.voices, i); break end
  end
  self.voices["c" .. v.channel] = nil
end

local function play(self, t, key, velocity, ticks)
  local v
  if t.tie then
    for _, other in ipairs(self.voices) do if other.track == t then v = other end end
  end
  if v then
    v.key, v.velocity = key, decibel[min(127, velocity)]
  else
    local inst = self.archive:instrument(self.bank, t.program, key)
    if not inst then return end
    local channel, old = allocate(self, inst, self.priority + t.priority)
    if not channel then return end
    if old then drop(self, old) end
    local endless = t.tie or ticks <= 0 or inst.release == 255
    v = {
      track = t, inst = inst, channel = channel, priority = self.priority + t.priority,
      position = -(inst.wave.lead or 0), age = 0, phase = 0, waited = 0, stage = "attack", attenuation = -92544,
      key = key, velocity = decibel[min(127, velocity)], length = endless and -1 or ticks,
    }
    setEnvelope(v, inst.attack, inst.decay, floor(inst.sustain * 127 + 0.5), inst.release == 255 and 0 or inst.release)
    self.voices[#self.voices + 1] = v
    self.voices["c" .. channel] = v
  end
  setEnvelope(v, t.attack, t.decay, t.sustain, t.release)
  v.sweep = t.sweep + (t.glide and (t.lastKey - key) * 64 or 0)
  -- Without a time of its own a slide takes the whole note.
  v.slideByTick = t.glideTime == 0
  v.slide = v.slideByTick and (ticks > 0 and ticks or -1)
    or floor(t.glideTime * t.glideTime * math.abs(v.sweep) / 2048)
  v.slid = 0
end

local compare = {
  [0xb8] = function(a, b) return a == b end, [0xb9] = function(a, b) return a >= b end,
  [0xba] = function(a, b) return a > b end, [0xbb] = function(a, b) return a <= b end,
  [0xbc] = function(a, b) return a < b end, [0xbd] = function(a, b) return a ~= b end,
}
local compute = {
  [0xb0] = function(_, b) return b end, [0xb1] = function(a, b) return a + b end,
  [0xb2] = function(a, b) return a - b end, [0xb3] = function(a, b) return a * b end,
  [0xb4] = function(a, b)
    if b == 0 then return a end
    local q = a / b
    return q < 0 and math.ceil(q) or floor(q)
  end,
  [0xb5] = function(a, b) return floor(a * 2 ^ b) end,
  [0xb6] = function(_, b, self) return b < 0 and -random(self, 1 - b) or random(self, b + 1) end,
}

local controls = {
  [0xc0] = function(_, t, v) t.pan = v end,
  [0xc1] = function(_, t, v) t.volume = v end,
  [0xc2] = function(self, _, v) self.volume = v end,
  [0xc3] = function(_, t, v) t.transpose = signed(v, 128) end,
  [0xc4] = function(_, t, v) t.bend = signed(v, 128) end,
  [0xc5] = function(_, t, v) t.range = v end,
  [0xc6] = function(_, t, v) t.priority = v end,
  [0xc7] = function(_, t, v) t.noteWait = v ~= 0 end,
  [0xc8] = function(self, t, v) t.tie = v ~= 0; release(self, t) end,
  [0xc9] = function(_, t, v) t.lastKey, t.glide = v + t.transpose, true end,
  [0xca] = function(_, t, v) t.depth = v end,
  [0xcb] = function(_, t, v) t.speed = v end,
  [0xcc] = function(_, t, v) t.modTarget = v end,
  [0xcd] = function(_, t, v) t.modulation = v end,
  [0xce] = function(_, t, v) t.glide = v ~= 0 end,
  [0xcf] = function(_, t, v) t.glideTime = v end,
  [0xd0] = function(_, t, v) t.attack = v ~= 255 and v or nil end,
  [0xd1] = function(_, t, v) t.decay = v ~= 255 and v or nil end,
  [0xd2] = function(_, t, v) t.sustain = v ~= 255 and v or nil end,
  [0xd3] = function(_, t, v) t.release = v ~= 255 and v or nil end,
  [0xd4] = function(_, t, v) if #t.stack < 3 then t.stack[#t.stack + 1] = {t.pos, v} end end,
  [0xd5] = function(_, t, v) t.expression = v end,
  [0xd7] = function(self, t, v) t.muted = v ~= 0; if v >= 2 then release(self, t) end end,
}

local function busy(self, t)
  for _, v in ipairs(self.voices) do if v.track == t then return true end end
end

local function address(code, t)
  local low = word(code, t)
  return 1 + low + 65536 * read(code, t)
end

-- One tick of a track.
local function commands(self, t)
  local code = self.code
  for _, v in ipairs(self.voices) do
    if v.track == t then
      if v.length > 0 then v.length = v.length - 1 end
      if v.slideByTick and v.slid < v.slide then v.slid = v.slid + 1 end
    end
  end
  if t.finish then
    if busy(self, t) then return end
    t.finish = nil
  end
  if t.wait > 0 then t.wait = t.wait - 1 end
  -- Bound the work of a bad zero-time loop in a corrupt cache.
  for _ = 1, 1024 do
    if t.wait > 0 or t.finish then return end
    local op, run, from = read(code, t), true, nil
    if op == 0xa2 then op, run = read(code, t), t.compare end
    if op == 0xa0 or op == 0xa1 then op, from = read(code, t), op end
    if op < 128 then
      local velocity = read(code, t)
      local ticks = argument(self, t, from, variable)
      if run then
        local key = min(127, max(0, op + t.transpose))
        if not t.muted then play(self, t, key, velocity, ticks) end
        t.lastKey = key
        if t.noteWait then t.wait, t.finish = ticks, ticks == 0 end
      end
    elseif op < 0x90 then
      local v = argument(self, t, from, variable)
      if run and op == 0x80 then t.wait = v
      elseif run and op == 0x81 then t.program = v % 65536 end
    elseif op >= 0x93 and op <= 0x95 then
      local id = op == 0x93 and read(code, t)
      local target = address(code, t)
      if not run then -- the condition before it does not hold
      elseif id then
        assert(id < 16, "invalid music track")
        local other = self.tracks[id + 1] or track(target)
        if other ~= t then
          release(self, other)
          self.tracks[id + 1], other.pos = other, target
        end
      elseif op == 0x94 then
        if target < t.pos then self.looped = true end
        t.pos = target
      elseif #t.stack < 3 then
        t.stack[#t.stack + 1] = {t.pos, 0}
        t.pos = target
      end
    elseif op >= 0xb0 and op <= 0xbd then
      local id = read(code, t)
      local value, old = signed(argument(self, t, from, word), 32768), self.variables[id] or -1
      if run and compute[op] then self.variables[id] = signed(compute[op](old, value, self), 32768)
      elseif run and compare[op] then t.compare = compare[op](old, value) end
    elseif op >= 0xc0 and op <= 0xdf then
      local v = argument(self, t, from, read) % 256
      if run and controls[op] then controls[op](self, t, v) end
    elseif op >= 0xe0 and op <= 0xe3 then
      local v = signed(argument(self, t, from, word), 32768)
      if run and op == 0xe0 then t.delay = v
      elseif run and op == 0xe1 then
        assert(v > 0 and v <= 1024, "invalid music tempo")
        self.tempo = v
      elseif run and op == 0xe3 then t.sweep = v end
    elseif op == 0xfc then
      -- Back to the start of a passage: a number of times, or for ever.
      local top = run and t.stack[#t.stack]
      if top and top[2] == 1 then t.stack[#t.stack] = nil
      elseif top then
        if top[2] == 0 then self.looped = true else top[2] = top[2] - 1 end
        t.pos = top[1]
      end
    elseif op == 0xfd then
      if run and #t.stack > 0 then t.pos = table.remove(t.stack)[1] end
    elseif op == 0xfe then t.pos = t.pos + 2 -- the tracks the score will use
    elseif op == 0xff then
      if run then t.done = true; return release(self, t) end
    else error(("unsupported sequence instruction %02x"):format(op)) end
  end
  error("music command budget exceeded")
end

local function envelope(v)
  if v.stage == "attack" then
    v.attenuation = -floor(-v.attenuation * v.attack / 256)
    if v.attenuation == 0 then v.stage = "decay" end
  elseif v.stage == "decay" then
    v.attenuation = v.attenuation - v.decay
    if v.attenuation <= v.sustain then v.attenuation, v.stage = v.sustain, "sustain" end
  elseif v.stage == "release" then v.attenuation = v.attenuation - v.release end
  return floor(v.attenuation / 128)
end

-- Volume, pitch and place of a voice until the next control step. False ends it.
local function shape(self, v)
  local volume = v.velocity + envelope(v) + v.volume
  local pitch, pan = (v.key - v.inst.root) * 64 + v.bend, v.pan + v.inst.pan
  if v.sweep ~= 0 and v.slid < v.slide then
    local left = v.sweep * (v.slide - v.slid) / v.slide
    pitch = pitch + (left < 0 and math.ceil(left) or floor(left))
    if not v.slideByTick then v.slid = v.slid + 1 end
  end
  local wave = v.waited >= v.delay and v.depth * v.modulation * sine[floor(v.phase / 256)] or 0
  if v.waited < v.delay then v.waited = v.waited + 1
  else v.phase = (v.phase + v.speed * 64) % 32768 end
  if v.modTarget == 0 then pitch = pitch + floor(wave / 256)
  elseif v.modTarget == 1 then volume = volume + floor(wave * 60 / 16384)
  elseif v.modTarget == 2 then pan = pan + floor(wave / 256) end
  volume = min(0, volume + self.level)
  if v.stage == "release" and volume <= -723 then return false end
  local register, divider = unpack(registers[max(-723, volume)])
  v.loud = floor(register * 16 / divider)
  v.level = (register == 127 and 128 or register) / 128 / divider
  pan = min(127, max(0, pan + (self.side or 0)))
  if pan == 127 then pan = 128 end
  v.left, v.right = v.level * (128 - pan) / 128, v.level * pan / 128
  v.increment = 512 / timerFor(v.inst.wave, pitch)
  v.age = v.age + 1
  return true
end

-- Returns false when the score has ended and its last notes have died away.
local function step(self)
  local moves = self.moves
  if moves then
    while moves[1] and self.steps >= moves[1].at * Sequence.control / 30 do self.side = table.remove(moves, 1).side end
    self.steps = self.steps + 1
  end
  while self.counter >= 240 do
    self.counter = self.counter - 240
    if not self.done then
      local active = false
      self.clock = self.clock + 1
      for i = 1, 16 do
        local t = self.tracks[i]
        if t and not t.done then
          commands(self, t)
          active = active or not t.done
        end
      end
      self.done = not active
    end
  end
  self.counter = self.counter + self.tempo
  for i = 1, 16 do
    if self.tracks[i] then follow(self, self.tracks[i], true) end
  end
  for i = #self.voices, 1, -1 do
    if self.voices[i].over or not shape(self, self.voices[i]) then drop(self, self.voices[i]) end
  end
  return not self.done or #self.voices > 0
end

local function mix(v, left, right, first, last)
  local wave, pos, increment, l, r = v.inst.wave, v.position, v.increment, v.left, v.right
  for i = first, last do
    if pos >= wave.size then
      if not wave.loop then v.over = true; return end
      pos = wave.loop + (pos - wave.size) % (wave.size - wave.loop)
    end
    local value = wave[floor(pos)] or 0
    left[i], right[i] = left[i] + value * l, right[i] + value * r
    pos = pos + increment
  end
  v.position = pos
end

function Sequence:render(left, right, count, speed)
  speed = speed or 1
  assert(speed >= 1 and speed <= 200, "invalid music speed")
  local first = 1
  while first <= count do
    -- Keep the balance in 1x samples, even across a speed change. A single
    -- output sample can span several control steps.
    while self.remaining < 1 do
      if not step(self) then return false end
      self.remaining = self.remaining + STEP
    end
    local n = min(count - first + 1, math.ceil(floor(self.remaining) / speed))
    for i = #self.voices, 1, -1 do
      if not self.voices[i].over then mix(self.voices[i], left, right, first, first + n - 1) end
    end
    first, self.remaining = first + n, self.remaining - n * speed
  end
  return true
end

return Sequence
