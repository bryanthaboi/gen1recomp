local Archive = require("src.core.game4.audio.Archive")
local Sequence = require("src.core.game4.audio.Sequence")
local Chatot = require("src.core.game4.Chatot")
local Maps = require("src.core.game4.Maps")
local DSAudio = require("src.mods.DSAudio")
local Species = require("src.core.game4.Species")
local Volume = require("src.core.ds.Volume")
local Cart = require("src.import.gen4.Cart")
local Audio = {}
Audio.__index = Audio

local function warn(self, message, err)
  print(Cart.labelFor(self.version) .. " " .. message .. ": " .. tostring(err))
end

-- Named songs from constants/sndseq.h. Maps.lua has the song of each map.
local music = {
  title=1008, trainer=1010, wild=1116, trainerBattle=1117, leader=1118, rival=1119,
}
local effects = {
  confirm=1500, warp=1539, heal=1516, save=1562, hit=1908, step=2156, bump=1536, jump=1546,
  lift=1552, liftStop=1561, stairs=1538, escalator=1556,
}
local effectKeys = {}
for name, id in pairs(effects) do effectKeys[id] = name end
for id, row in pairs(Maps) do
  if type(id) == "number" then music[id] = row.music end
end
local function sequenceId(names, key)
  -- The US archive has a gap after SEQ_BGM_END and ends at SEQ_SE_END.
  if DSAudio.own(key) then return key end
  if type(key) == "number" and key % 1 == 0 then
    if key >= 1000 and key < 1361 or names == effects and key >= 1372 and key < 2378 then return key end
  end
  return names[key]
end
local frames, buffers = 1024, 4
local function volume(value)
  return math.max(0, math.min(7, tonumber(value) or 7)) / 7
end

local function initialize(self, cart, opts)
  local version = cart and cart.version
  self.musicGain = opts.audioMode == "external_only" and 0 or volume(Volume.get(opts, 4, "musicVol", version))
  self.sfxGain = volume(Volume.get(opts, 4, "sfxVol", version))
  if self.source then self.source:setVolume(DSAudio.volume(self, self.musicGain * (self.level or 1) * self.duck)) end
  if self.musicGain == 0 and self.sfxGain == 0 then return end
  if not self.archive then
    self.archive = Archive.new(cart:readSound())
    self.buffer = love.sound.newSoundData(frames, Sequence.rate, 16, 2)
  end
  if self.musicGain > 0 and not self.source then
    self.source = love.audio.newQueueableSource(Sequence.rate, 16, 2, buffers)
    self.source:setVolume(DSAudio.volume(self, self.musicGain))
  end
end

-- A muted boot can skip the archive or music source altogether. Enable
-- missing streams on demand and preserve the position of a playing song.
function Audio:applyOptions(cart, opts, map)
  if love and love.audio and love.sound then
    local ok, err = pcall(initialize, self, cart, opts)
    if not ok then
      self:stop()
      warn(self, "audio unavailable", err)
    elseif map and self.source and not self.song then
      local radio = self.radio
      self:play(radio or map)
      self.radio = radio
    end
  end
end

function Audio.new(cart, opts)
  local self = setmetatable({ version = cart and cart.version,
    effects = {}, places = {}, modes = {}, durations = {}, duck = 1, elapsed = 0, voices = {},
    tails = {}, l = {}, r = {} }, Audio)
  if love and love.audio and love.sound then
    self:applyOptions(cart, opts or require("src.core.SaveData").loadOptions() or {})
  end
  return self
end

-- radio is the song of the station that plays on in the field, see Radio.lua.
-- Whatever else plays or stops the music turns the radio off, also if muted.
local function plain(map) return type(map) == "number" and map < 1000 end

-- theme(map) is a song that the story puts in the place of the map's own.
local function resolve(self, map, override)
  local own = plain(map) and (override or self.theme and self.theme(map)) or plain(map) and DSAudio.song(DSAudio.owner(self), map)
  local id = sequenceId(music, own or map)
  return id and sequenceId(music, DSAudio.select(self, id, map))
end

local function steady(self)
  return self.level == 1 and not self.ramp or self.ramp and self.ramp.goal == 1
end

-- src/sound_system.c:432
local function resume(self, held, map)
  local before = self.song and self.id or nil
  self.source:stop()
  self.song, self.id, self.field, self.ramp, self.level, self.leaving = held.song, held.id, true, nil, 1, nil
  DSAudio.started(self, held.id, before, map)
  self:fadeMusic(127, 40, true)
  self:update(0)
end

function Audio:play(map, immediate)
  self.radio = nil
  local id = resolve(self, map, self.override)
  if not id then return end
  -- Without sound the song still counts: the radio draws wild Pokémon.
  if not self.source then self.id = id; return end
  if not immediate then
    if self.queue and self.queue.id == id then return end
    if self.leaving and self.ramp then
      self.queue = {map=map, id=id}
      return
    end
    if not self.queue and self.id == id and self.song and steady(self) then return end
  end
  local held = self.held
  if plain(map) then
    self.held = nil
    if held and held.id == id and self.id ~= id then
      self.queue = nil
      return resume(self, held, map)
    end
  end
  local ok, song = pcall(DSAudio.sequence, self, "music", self.gameBoy and self.gameBoy[id] or id, Sequence.new)
  if not ok then
    warn(self, "song unavailable", song)
    return
  end
  -- A battle ending or a field fade must leave no queued music to
  -- resurface when the next cue starts or a reward jingle finishes.
  if immediate or (self.level and self.level < 1) then self:stopMusic() end
  local before = self.song and self.id or nil
  self.source:stop()
  self.song, self.id, self.field, self.queue, self.leaving = song, id, plain(map), nil, nil
  DSAudio.started(self, id, before, map)
  self.ramp, self.level = nil, 1
  self.source:setVolume(DSAudio.volume(self, self.musicGain * self.duck))
  self:update(0)
end

-- src/field_bgm.c:133
function Audio:change(map, ticks, fadeIn)
  local id = resolve(self, map, self.override)
  if not id or not self.source or not self.song then return self:play(map) end
  self.radio = nil
  if (self.queue and self.queue.id or self.id) == id then return end
  if not self.queue and not self.ramp then self:fadeMusic(0, ticks or 60) end
  self.queue = {map=map, id=id, fadeIn=fadeIn}
end

-- src/field_bgm.c:200
function Audio:leave(map)
  if self.leaving or not self.source or not self.song then return end
  local id = resolve(self, map)
  if not id or (self.queue and self.queue.id or self.id) == id then return end
  if not self.ramp then self:fadeMusic(0, 40) end
  self.queue, self.leaving = nil, true
end

function Audio:fading() return self.leaving and self.ramp ~= nil end

-- src/sound_system.c:1001
function Audio:fight(id)
  if self.field and self.song and self.level == 1 and not self.ramp and not self.queue then
    self.held = {song=self.song, id=self.id}
  elseif self.field then self.held = nil end
  self:play(id)
end

-- GB Sounds. songs has the Game Boy version of a song by its number, or is
-- nil. self.id stays the number of the song it stands for. The song that
-- plays starts again if there are two of it (SoundSys_ToggleGBSounds).
function Audio:setGameBoy(songs)
  local id, radio, field = self.id, self.radio, self.field
  local pair = songs or self.gameBoy
  self.gameBoy = songs
  if id and self.song and pair and pair[id] then
    self.id = nil
    self:play(id, true)
    self.radio, self.field = radio, field
  end
end

function Audio:stopMusic()
  DSAudio.stopped(self, self.song and self.id)
  self.titleLevel = nil
  self.radio = nil
  if self.source then self.source:stop() end
  self.song, self.id, self.ramp, self.level, self.queue, self.leaving, self.field = nil, nil, nil, nil, nil, nil, nil
end

-- Field scripts pass a target in the sound driver's 0..127 range and a
-- duration in 30 Hz updates. Only change the gain of the music player.
function Audio:fadeMusic(target, ticks, fromZero)
  if not self.source or not self.song then return false end
  if self.queue or self.leaving then
    if ticks <= 0 then return true end
    self.queue, self.leaving = nil, nil
  end
  local goal = math.max(0, math.min(127, target)) / 127
  if ticks <= 0 then
    self.ramp, self.level = nil, goal
    self.source:setVolume(DSAudio.volume(self, self.musicGain * goal * self.duck))
  else
    if fromZero then
      self.level = 0
      self.source:setVolume(0)
    end
    self.ramp = {from=self.level, goal=goal, elapsed=0, duration=ticks/30}
  end
  return true
end

-- TitleScreen_Main keeps the model and the separate cry playing while
-- fading only the theme. Clear queued music before opening the main menu.
function Audio:titleFade(fraction)
  if self.id~=music.title or not self.source then return end
  self.titleLevel = 1-fraction
  self.source:setVolume(DSAudio.volume(self, self.musicGain*(1-fraction)))
  if fraction>=1 then self:stopMusic() end
end

local function sample(x)
  return math.max(-1, math.min(1, x))
end

-- The audio device requests a fixed number of frames. Render the score
-- at its own tempo even when several game updates fit in a display frame.
local function chunk(song, l, r)
  for i = 1, frames do l[i], r[i] = 0, 0 end
  return song:render(l, r, frames)
end

local function musicalReward(id)
  return id >= 1183 and id <= 1215
end

local function footstep(id)
  return id == 2154 or id >= 2156 and id <= 2166 and id ~= 2159
end

-- level is the sound driver's, from 0 to 127. It takes the place of the volume
-- that the archive gives this one.
local function effectSequence(self, id, level)
  local seq = DSAudio.sequence(self, "sfx", id, Sequence.new)
  if level then seq.level = Sequence.loudness[level] end
  -- PlaySEWithFieldBank uses outdoor instruments for flowing water and
  -- Sprout Tower's own bank for its pillar, even when music is muted.
  if id == 2132 then seq.bank = select(2, self.archive:sequence(music[60]))
  elseif id == 2135 then seq.bank = select(2, self.archive:sequence(music[110]))
  -- The generators play with the bank of the hideout's music.
  elseif id == 2141 then seq.bank = select(2, self.archive:sequence(1079))
  -- So does the engine of the Power Plant, with the music of its hall.
  elseif id == 2136 then seq.bank = select(2, self.archive:sequence(1044))
  -- So does the magma, with the music of a Gym.
  elseif id == 2145 then seq.bank = select(2, self.archive:sequence(1065))
  -- The wind on the Bell Tower has the bank of the quiet song up there.
  elseif id == 2153 then seq.bank = select(2, self.archive:sequence(1001)) end
  return seq
end

-- Render one-shots on first use without incurring the music queue's
-- latency. Looping field ambience has its own streaming player below.
local function makeEffect(self, id, level, moves)
  local seq = effectSequence(self, id, level)
  if moves then
    seq.moves, seq.steps = {}, 0
    for i, move in ipairs(moves) do seq.moves[i] = move end
  end
  local left, right, count, peak = {}, {}, 0, 0
  local scale = seq.scale or 1
  repeat
    local active = chunk(seq, self.l, self.r)
    for i = 1, frames do
      local l, r = self.l[i] * scale, self.r[i] * scale
      if self.mono then l, r = (l + r) / 2, (l + r) / 2 end
      left[count + i], right[count + i] = l, r
      peak = math.max(peak, math.abs(l), math.abs(r))
    end
    count = count + frames
  until not active or count >= 12 * Sequence.rate or (seq.looped and count >= 2 * Sequence.rate)
  if peak == 0 then return false end
  local data = love.sound.newSoundData(count, Sequence.rate, 16, 2)
  for i = 1, count do
    data:setSample(i - 1, 1, sample(left[i]))
    data:setSample(i - 1, 2, sample(right[i]))
  end
  return data, count / Sequence.rate
end

-- A cached voice always uses the original samples. Neither a speed
-- hotkey nor changing screens should replace or seek a playing source.
local function makeSource(self,make,...)
  local data,duration=make(self,...)
  if not data then return false end
  local source=love.audio.newSource(data,"static")
  data:release()
  return source,duration
end

local function loadClip(self,key,make,...)
  local ok,source,duration=pcall(makeSource,self,make,...)
  if not ok then warn(self, "sound unavailable", source) end
  self.effects[key]=ok and source or false
  self.durations[key]=duration
  return self.effects[key]
end

-- Sound_ApplyFootstepVariation has eight volumes for footsteps but never moves
-- on from the first.
local function cachedEffect(self, key, id, gain, level, moves)
  level=level or footstep(id) and 42 or nil
  local source=self.effects[key]
  local mono=not not self.mono
  if source and self.modes[key]~=mono then
    self.voices[source]=nil
    source:stop()
    source:release()
    source=nil
  end
  if source==nil then
    source=loadClip(self,key,makeEffect,id,level,moves)
    self.modes[key]=mono
  end
  if source then
    source:setVolume(gain or self.sfxGain)
  end
  return source
end

-- A script can request the same clip again while the device is still
-- finishing it. Static source clones share the underlying sample data.
local function releaseTails(self, key, all)
  for i = #self.tails, 1, -1 do
    local tail = self.tails[i]
    if all or tail.key == key or not tail.source:isPlaying() then
      tail.source:stop()
      tail.source:release()
      table.remove(self.tails, i)
    end
  end
end

local function retrigger(self, source, key)
  if not source:isPlaying() then return source end
  -- Keep explicit interruptions and bound the simultaneous voices when
  -- the fastest settings advance many actions in one display frame.
  if not self.voices[source] and #self.tails < 12 then
    local nextSource = source:clone()
    self.effects[key] = nextSource
    self.tails[#self.tails+1] = {source=source, key=key}
    return nextSource
  end
  source:stop()
  return source
end

local function playVoice(self, source, key, pitch)
  source:setPitch(pitch)
  if source:play() == false then
    self.voices[source] = nil
    return false
  end
  -- elapsed already advances at game speed. Only the authored pitch
  -- affects the number of game ticks spent waiting for this sound.
  self.voices[source] = self.elapsed+self.durations[key]/pitch
  return true
end

-- PlayFanfare in sound_playback.c pauses the field player, including its
-- playback position, until the jingle and the 15-frame wait have finished.
-- The same script command also plays the menu-unlock sparkle (an SE).
function Audio:fanfare(id)
  id = sequenceId(effects, id)
  if not self.archive or self.paused or not id then return end
  local gain = musicalReward(id) and self.musicGain or self.sfxGain
  if gain==0 then return end
  local key = "fanfare"..id
  if self.jingle then
    self.jingle:stop()
    self.jingle,self.wait,self.jingleLeft=nil,nil,nil
  end
  local source=cachedEffect(self,key,id,gain)
  if not source or source:play()==false then return end
  DSAudio.played(self, "sfx", id)
  if self.source then self.source:pause() end
  self.jingle,self.wait=source,self.durations[key]+15/30
  self.jingleLeft=self.wait
end

function Audio:fanfarePlaying()
  return self.wait ~= nil
end

local function releaseAmbient(self, slot)
  slot = slot or "environment"
  local env = self[slot]
  if env then
    env.source:stop()
    env.source:release()
    self[slot] = nil
  end
end

-- The title reuses the audio device, but starts without the old map's
-- ambience, volume changes or GB Sounds song substitutions.
function Audio:restart()
  self:stopMusic()
  releaseAmbient(self)
  releaseAmbient(self, "rain")
  self.theme,self.override,self.gameBoy,self.held=nil,nil,nil,nil
  self.duck,self.duckRamp=1,nil
end

function Audio:stopEffect(name)
  -- A script can also stop what the ground plays.
  if self.environment and self.environment.id == name then return releaseAmbient(self) end
  local base = effectKeys[name] or name
  for key in pairs(self.places[base] or {[base]=true}) do
    releaseTails(self, key)
    local source = self.effects[key]
    if source then
      source:stop()
      self.voices[source] = nil
    end
  end
end

-- WaitSE/WaitCry follow the game clock during fast-forward. A voice that
-- finishes or is interrupted earlier on the audio device also ends the wait.
function Audio:effectPlaying(name)
  local base = effectKeys[name] or name
  for key in pairs(self.places[base] or {[base]=true}) do
    local source = self.effects[key]
    if self.voices[source] and source:isPlaying() then return true end
  end
  return false
end

-- moves is where it plays, from -128 to 127, and from which tick on.
-- src/sound_playback.c:299
function Audio:effect(name, pitch, level, moves)
  local id = sequenceId(effects, name)
  if not self.archive or self.paused or self.sfxGain == 0 or not id then return false end
  if id == effects.liftStop then self:stopEffect("lift") end
  local key = effectKeys[id] or id
  local base = key
  if level then key = key .. "@" .. level end
  if moves then
    for _, move in ipairs(moves) do key = key .. "<" .. move.at .. ":" .. move.side end
    self.places[base] = self.places[base] or {[base]=true}
    self.places[base][key] = true
  end
  local source = cachedEffect(self, key, id, nil, level, moves)
  if not source then return false end
  -- The low HP alert polls for another beep until HP recovers.
  if id == 1796 and source:isPlaying() then return true end
  source = retrigger(self, source, key)
  DSAudio.played(self, "sfx", id)
  return playVoice(self,source,key,pitch or 1)
end

-- src/sound_playback.c:425
local cries = {
  [1]={stop=20}, [2]={tune=64, chorus=20}, [3]={stop=30, tune=192, chorus=16}, [5]={tune=-224},
  [6]={tune=44, chorus=-64}, [7]={stop=11, tune=-128}, [8]={stop=60, tune=60}, [10]={stop=100, tune=-44},
  [11]={tune=-96}, [12]={stop=20, tune=-96}, [13]={chorus=20},
}
-- src/sound_playback.c:456, src/sound_system.c:846
local backwards = {[4]={stop=15, speed=34304}, [9]={stop=13, speed=26624}}
local TICK = Sequence.rate / 30

-- lib/NitroSystem/src/snd_waveout.c:39
local function waveOut(wave, rate, speed, level)
  local increment = 512 / math.floor(16756991 * 32768 / rate / speed)
  local out, count = {}, math.floor(wave.size / increment)
  local gain = (level == 127 and 128 or level) / 128 / 2
  for i = 1, count do out[i] = wave[math.floor((i - 1) * increment)] * gain end
  return out, count
end

-- src/sound_playback.c:387
local function pcm(self, left, right, count, side)
  if side then
    local pan = math.floor(math.abs(side) / 2) * (side < 0 and -1 or 1) + 64
    if pan == 127 then pan = 128 end
    local l, r = {}, {}
    for i = 1, count do l[i], r[i] = left[i] * (128 - pan) / 64, right[i] * pan / 64 end
    left, right = l, r
  end
  if self.mono then
    for i = 1, count do
      local both = (left[i] + right[i]) / 2
      left[i], right[i] = both, both
    end
  end
  local data = love.sound.newSoundData(math.max(1, count), Sequence.rate, 16, 2)
  for i = 1, count do
    data:setSample(i - 1, 1, sample(left[i]))
    data:setSample(i - 1, 2, sample(right[i]))
  end
  return data, count / Sequence.rate
end

local function makeCry(self, species, pattern, level, side)
  local bytes, rate = DSAudio.cry(self, species)
  local timer = math.floor(16756991 / rate)
  local back = backwards[pattern]
  if back then
    local out, count = waveOut(Archive.samples(bytes:reverse(), timer), 13379, back.speed, level or 120)
    count = math.min(count, math.floor(back.stop * TICK))
    if pattern == 4 then
      local second = math.max(1, (level or 120) - 30) / (level or 120)
      for i = 1, count do out[i] = out[i] * (1 + second) end
    end
    return pcm(self, out, out, count, side or 0)
  end
  local how = cries[pattern] or {}
  local archive = self.archive
  local source = {}
  function source.sequence() return archive:sequence(2) end
  function source.instrument(_, _, program, key)
    local inst = archive:instrument(Species.base(species), program, key)
    return setmetatable({wave = self.cryWave}, {__index = inst})
  end
  self.cryWave = Archive.samples(bytes, timer)
  local voices = {Sequence.new(source, 2)}
  voices[1].tune, voices[1].side = how.tune, pattern ~= 13 and side or nil
  local base = level or 120
  voices[1].level = Sequence.loudness[pattern == 13 and 127 or base]
  if how.chorus then
    voices[2] = Sequence.new(source, 2)
    voices[2].side = side
    voices[2].tune, voices[2].level = how.chorus, Sequence.loudness[pattern == 13 and base or math.max(1, base - 30)]
  end
  local levels = {voices[1].level, voices[2] and voices[2].level}
  local left, right, count, tick = {}, {}, 0, 0
  local active = true
  while active and tick < (how.stop or 360) do
    -- src/sound_playback.c:558
    local still = how.stop and math.min(10, how.stop - tick) or 10
    local first, last = count + 1, math.floor((tick + 1) * TICK)
    local l, r = {}, {}
    for i = 1, last - count do l[i], r[i] = 0, 0 end
    active = false
    for i, voice in ipairs(voices) do
      voice.level = levels[i] + Sequence.loudness[math.floor(127 * still / 10)]
      active = voice:render(l, r, last - count) or active
    end
    for i = first, last do left[i], right[i] = l[i - first + 1], r[i - first + 1] end
    count, tick = last, tick + 1
  end
  self.cryWave = nil
  return pcm(self, left, right, count)
end

-- What a Chatot was taught (Chatot_PlayCry). The sound chip holds each sample
-- until the next one, and every time it is up to a quarter faster.
local function makeSaying(self, text, speed, level, side)
  local samples = Chatot.decode(text)
  local wave = {size = #samples}
  for i, v in ipairs(samples) do wave[i - 1] = v / 128 end
  local out, count = waveOut(wave, 2000, speed, level or 127)
  return pcm(self, out, out, count, side or 0)
end

function Audio:cryPlaying()
  return self.voices[self.lastCry] and self.lastCry:isPlaying() or false
end

-- level is as for effects. Without one a cry has the 120 of its sequence.
function Audio:cry(species, pattern, level, side)
  if not self.archive or self.paused or self.sfxGain == 0 or type(species) ~= "number"
      or not (Species.known(species) or species == 494) then return false end
  if pattern == true or pattern == "faint" then pattern = 5
  elseif pattern == "weak" then pattern = 11 end
  -- Chatot has nothing but its ordinary cry for these. "plain" asks for that
  -- cry even if there is a recording (Chatot_SetForceDefaultCry).
  local own = species == 441 and pattern ~= "plain"
  if pattern == "plain" or species == 441 and Chatot.speaks(pattern) then
    own = own and Chatot.speaks(pattern)
    pattern = nil
  else own = false end
  local text = own and self.saying and self.saying()
  if not Chatot.valid(text) then text = nil end
  local key = "cry" .. species
  if cries[pattern] or backwards[pattern] then key = key .. ":" .. pattern end
  if level then key = key .. "@" .. level end
  if side then key = key .. "<" .. side end
  if self.mono then key = key .. "m" end
  local source=self.effects[key]
  if text then
    key = "chatot"
    source = self.effects[key]
    releaseTails(self, key)
    if source then
      source:stop()
      self.voices[source] = nil
      source:release()
    end
    source = loadClip(self, key, makeSaying, text, 32768 + love.math.random(0, 8191), level, side)
  end
  if source==nil then source=loadClip(self,key,makeCry,species,pattern,level,side) end
  if not source then return false end
  if self.lastCry and self.voices[self.lastCry] then
    self.lastCry:stop()
    self.voices[self.lastCry]=nil
  end
  source = retrigger(self, source, key)
  source:setVolume(self.sfxGain)
  self.lastCry = source
  DSAudio.played(self, "cry", nil, species)
  return playVoice(self,source,key,1)
end

local function pump(self, stream)
  stream = stream or self
  local source = stream.source
  for _ = 1, source:getFreeBufferCount() do
    local l, r = self.l, self.r
    local active = chunk(stream.song, l, r)
    local scale = stream.song.scale or 1
    for i = 1, frames do
      if self.mono then l[i], r[i] = (l[i]+r[i])/2, (l[i]+r[i])/2 end
      self.buffer:setSample(i - 1, 1, sample(l[i] * scale))
      self.buffer:setSample(i - 1, 2, sample(r[i] * scale))
    end
    source:queue(self.buffer)
    -- Looping SSEQ tracks jump internally. A finite score (notably the
    -- title) should drain its final buffers and wait for the next cue.
    if not active then stream.song=nil; break end
  end
  if not source:isPlaying() then source:play() end
end

local function newAmbient(self, id)
  -- The Lugia film sets the waterfall's volume directly. Apply it once,
  -- through the stream gain instead of the archive's initial level.
  local seq = effectSequence(self, id, id == 2152 and 127 or nil)
  local source = love.audio.newQueueableSource(Sequence.rate, 16, 2, buffers)
  source:setVolume(0)
  return {id=id, song=seq, level=0, source=source}
end

local function ramp(from, goal, ticks)
  return {from=from, goal=goal, elapsed=0, duration=ticks/30}
end

local function advance(f, dt)
  f.elapsed = f.elapsed + dt
  local t = f.elapsed / f.duration
  if t >= 1 then return f.goal, nil end
  return f.from + (f.goal - f.from) * t, f
end

-- FieldSystem_ProcessSoundplateAtCoords runs a looping SE separately
-- from the map song. Changing distance adjusts gain without restarting it.
-- A script stops it at once with false, and the music stays as quiet as it is.
local ambience = {[2132]=true,[2133]=true,[2134]=true,[2135]=true,[2136]=true,[2143]=true,[2144]=true,
  [2141]=true,[2145]=true,[2150]=true,[2152]=true,[2153]=true}
function Audio:ambient(id, volumeLevel, musicLevel)
  if not self.archive or self.sfxGain == 0 then return end
  if id and not ambience[id] then return end
  if id == false then return releaseAmbient(self) end
  local env = self.environment
  if id and (not env or env.id ~= id) then
    local ok, nextEnv = pcall(newAmbient, self, id)
    if not ok then
      self:ambient(nil)
      warn(self, "ambience unavailable", nextEnv)
      return
    end
    releaseAmbient(self)
    env, self.environment = nextEnv, nextEnv
  end
  local target = id and math.max(0, math.min(127, volumeLevel or 127)) / 127 or 0
  local duck = id and math.max(0, math.min(128, musicLevel or 128)) / 128 or 1
  if env and (env.ramp and env.ramp.goal or env.level) ~= target then
    -- OV106 0x21E6364 raises the falls by three units per tick to 30.
    env.ramp = ramp(env.level, target, id and id ~= 2152 and 5 or 10)
  end
  if (self.duckRamp and self.duckRamp.goal or self.duck) ~= duck then
    self.duckRamp = ramp(self.duck, duck, 15)
  end
end

-- The sound of the weather goes on beside that of the ground until it is
-- stopped with nil. src/field/weather_manager.c:2425
function Audio:loop(id)
  if self.rain and self.rain.id == id then return end
  releaseAmbient(self, "rain")
  if not id or not self.archive or self.sfxGain == 0 then return end
  local ok, rain = pcall(newAmbient, self, id)
  if not ok then return warn(self, "weather unavailable", rain) end
  rain.level, self.rain = 1, rain
  rain.source:setVolume(self.sfxGain)
end

-- Script waits and fades use game time. Filling the hardware queues only
-- happens once per real frame, regardless of the fast-forward multiplier.
function Audio:advance(dt)
  self.elapsed = self.elapsed + dt
  -- Expire the script's wait without cutting off the actual sample.
  for source,deadline in pairs(self.voices) do
    if self.elapsed>=deadline then self.voices[source]=nil end
  end
  if self.duckRamp then
    self.duck, self.duckRamp = advance(self.duckRamp, dt)
    if self.song then self.source:setVolume(DSAudio.volume(self, self.musicGain * self.level * self.duck)) end
  end
  local env = self.environment
  if env then
    if env.ramp then env.level, env.ramp = advance(env.ramp, dt) end
    env.source:setVolume(self.sfxGain * env.level)
    if not env.ramp and env.level == 0 then
      releaseAmbient(self)
    end
  end
  if self.wait then
    self.wait=self.wait-dt
    if self.wait>0 then return end
    self.wait=nil
  end
  if not self.song then return end
  if self.ramp then
    self.level, self.ramp = advance(self.ramp, dt)
    self.source:setVolume(DSAudio.volume(self, self.musicGain * self.level * self.duck))
  end
  local queue = self.queue
  if queue and not self.ramp then
    self:play(queue.map, true)
    if queue.fadeIn then self:fadeMusic(127, 30, true) end
  end
end

function Audio:update(dt, stepped)
  if self.paused then return end
  releaseTails(self)
  if not stepped then self:advance(dt) end
  if self.environment then
    local ok, err = pcall(pump, self, self.environment)
    if not ok then
      releaseAmbient(self)
      self:ambient(nil)
      warn(self, "ambience unavailable", err)
    end
  end
  if self.rain then
    self.rain.source:setVolume(self.sfxGain)
    local ok, err = pcall(pump, self, self.rain)
    if not ok then
      releaseAmbient(self, "rain")
      warn(self, "weather unavailable", err)
    end
  end
  -- Reward music and the silence before the map theme resumes are
  -- measured once per device update. A fast script can finish earlier.
  if self.jingle then
    self.jingleLeft=self.jingleLeft-dt
    if self.jingleLeft>1e-8 then return end
    self.jingle:stop()
    self.jingle,self.wait,self.jingleLeft=nil,nil,nil
  end
  if not self.song then return end
  if DSAudio.wrapped(self) then self.source:setVolume(DSAudio.volume(self, self.musicGain * (self.titleLevel or self.level or 1) * self.duck)) end
  local ok, err = pcall(pump, self)
  if not ok then
    self:stopMusic()
    warn(self, "playback interrupted", err)
  end
end

function Audio:pause(paused)
  if self.paused==paused then return end
  self.paused = paused
  if paused then
    releaseTails(self, nil, true)
    if self.source then self.source:pause() end
    if self.environment then self.environment.source:pause() end
    if self.rain then self.rain.source:pause() end
    for _, effect in pairs(self.effects) do
      if effect and effect~=self.jingle then effect:stop() end
    end
    self.voices = {}
    if self.jingle and self.jingle:isPlaying() then
      self.jingle:pause()
      self.resumeJingle=true
    end
  else
    if self.resumeJingle and self.jingle then self.jingle:play() end
    self.resumeJingle=nil
    self:update(0)
  end
end

function Audio:stop()
  self:stopMusic()
  self.held = nil
  releaseTails(self, nil, true)
  releaseAmbient(self)
  releaseAmbient(self, "rain")
  if self.source then
    self.source:release()
  end
  if self.buffer then self.buffer:release() end
  for _, effect in pairs(self.effects) do
    if effect then
      effect:stop()
      effect:release()
    end
  end
  self.source, self.buffer, self.effects, self.lastCry = nil, nil, {}, nil
  self.durations, self.modes, self.places = {}, {}, {}
  self.voices = {}
  self.duck, self.duckRamp = 1, nil
  self.jingle, self.wait, self.jingleLeft, self.resumeJingle, self.archive = nil, nil, nil, nil, nil
end

return Audio
