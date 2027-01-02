local Species = require("src.core.game5.Species")
local Archive = require("src.core.game5.audio.Archive")
local Sequence = require("src.core.game5.audio.Sequence")
local Maps = require("src.core.game4.Maps")
local DSAudio = require("src.mods.DSAudio")
local Players = require("src.core.game5.audio.Players")
local Audio = {}
Audio.__index = Audio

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
local heartgold = {
  name="HeartGold", lastSong=1360, firstJingle=1183, lastJingle=1215,
  firstEffect=1372, lastEffect=2377,
}
Audio.profile = heartgold
local function musicalReward(self, id)
  return id >= self.profile.firstJingle and id <= self.profile.lastJingle
end
local function sequenceId(self, names, key)
  local profile = self.profile
  if DSAudio.own(key) then return key end
  if type(key) == "number" and key % 1 == 0 then
    if key >= 1000 and key <= profile.lastSong then return key end
    if names == effects and (musicalReward(self,key)
        or key >= profile.firstEffect and key <= profile.lastEffect) then return key end
  end
  if profile == heartgold then return names[key] end
end
local frames, buffers = 1024, 4
local longest = 12 -- seconds of an effect without an end
local fadeLength = math.floor(Sequence.rate * 0.18)
local function volume(value)
  return math.max(0, math.min(7, tonumber(value) or 7)) / 7
end

local function initialize(self, cart, opts)
  local hg = self.profile == heartgold
  self.musicGain = opts.audioMode == "external_only" and 0 or volume(hg and opts.heartgoldMusicVol or opts.musicVol)
  self.sfxGain = volume(hg and opts.heartgoldSfxVol or opts.sfxVol)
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
      print(self.profile.name .. " audio unavailable: " .. tostring(err))
    elseif map and self.source and not self.song then
      self:play(map)
    end
  end
end

function Audio.new(cart, opts)
  local self = setmetatable({ maxSpecies = cart and cart.maxSpecies, profile = cart and cart.soundProfile,
    linearPan = cart and cart.linearPan,
    effects = {}, modes = {}, durations = {}, duck = 1, elapsed = 0, voices = {}, channels = {},
    tails = {}, l = {}, r = {}, oldL = {}, oldR = {} }, Audio)
  if love and love.audio and love.sound then
    self:applyOptions(cart, opts or require("src.core.SaveData").loadOptions() or {})
  end
  return self
end

function Audio:play(map, immediate)
  local id = sequenceId(self, music, type(map) == "number" and map < 1000 and self.override or map)
  id = id and sequenceId(self, music, DSAudio.select(self, id, map))
  if not self.source or not id then return end
  if self.id == id and self.song and self.level == 1 and not self.ramp then return end
  -- BTLV_GAUGE_UpdateLowHpBgm pushes the battle score during the red-HP
  -- warning. A recovery restores it, while a win or exit discards it.
  local song
  if self.suspended and self.suspended.id == id and not immediate then
    song = self.suspended.song
  else
    local ok, nextSong = pcall(DSAudio.sequence, self, "music", id, Sequence.new, self.linearPan)
    if not ok then
      print(self.profile.name .. " song unavailable: " .. tostring(nextSong))
      return
    end
    song = nextSong
  end
  -- A battle ending or a field fade must leave no queued music to
  -- resurface when the next cue starts or a reward jingle finishes.
  if immediate or (self.level and self.level < 1) then self:stopMusic() end
  self.suspended = id == self.profile.lowHpSong and self.song and {id=self.id, song=self.song} or nil
  local before = self.song and self.id or nil
  self.previous, self.song, self.id = self.level == 1 and self.song or nil, song, id
  DSAudio.started(self, id, before, map)
  if id == self.profile.roadSong then
    self.roadLevel, self.roadTicks = 0, 0
    song:setTrackVolume(8, 0)
    song:setTrackVolume(9, 0)
  end
  if self.layers and id == self.layers.record.song then self.layers:apply(song) end
  self.ramp, self.level = nil, 1
  self.source:setVolume(DSAudio.volume(self, self.musicGain * self.duck))
  self.fade = self.previous and 0 or fadeLength
  self:update(0)
end

-- Aletheia ISS_SYS_UpdateRoad runs every second frame. The two road
-- tracks follow player movement while the rest of the score plays on.
function Audio:roadMovement(dt, moving)
  if not self.song or not self.id or self.id ~= self.profile.roadSong then return end
  self.roadTicks = self.roadTicks + dt * 30
  local ticks = math.floor(self.roadTicks)
  self.roadTicks = self.roadTicks - ticks
  local level = math.max(0, math.min(127, self.roadLevel + ticks * (moving and 8 or -8)))
  if self.roadLevel == level then return end
  self.roadLevel = level
  self.song:setTrackVolume(8, level)
  self.song:setTrackVolume(9, level)
end

function Audio:stopMusic()
  self.held = nil
  DSAudio.stopped(self, self.song and self.id)
  self.titleLevel = nil
  if self.source then self.source:stop() end
  self.suspended = nil
  self.song, self.previous, self.id, self.ramp, self.level = nil, nil, nil, nil, nil
end

-- Field scripts pass a target in the sound driver's 0..127 range and a
-- duration in 30 Hz updates. Only change the gain of the music player.
function Audio:fadeMusic(target, ticks, fromZero)
  if not self.source or not self.song then return false end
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

-- Pauses the music player at its position while everything else goes on.
function Audio:hold(on)
  self.held = on and self.song ~= nil or nil
  if self.held and self.source then self.source:pause() end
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

local function footstep(id)
  return id == 2154 or id >= 2156 and id <= 2166 and id ~= 2159
end

local function effectSequence(self, id)
  local seq = DSAudio.sequence(self, "sfx", id, Sequence.new, self.linearPan)
  -- PlaySEWithFieldBank uses outdoor instruments for flowing water and
  -- Sprout Tower's own bank for its pillar, even when music is muted.
  if id == 2132 then seq.bank = select(2, self.archive:sequence(music[60]))
  elseif id == 2135 then seq.bank = select(2, self.archive:sequence(music[110])) end
  return seq
end

-- Render one-shots on first use without incurring the music queue's
-- latency. Looping field ambience has its own streaming player below.
local function makeEffect(self, id, flat)
  local seq = effectSequence(self, id)
  local left, right, count, peak = {}, {}, 0, 0
  repeat
    local active = chunk(seq, self.l, self.r)
    for i = 1, frames do
      local l, r = self.l[i], self.r[i]
      if self.mono then l, r = (l + r) / 2, (l + r) / 2 end
      left[count + i], right[count + i] = l, r
      peak = math.max(peak, math.abs(l), math.abs(r))
    end
    count = count + frames
  until not active or count >= longest * Sequence.rate or (seq.looped and count >= 2 * Sequence.rate)
  if peak == 0 then return false end
  local data = love.sound.newSoundData(count, Sequence.rate, 16, flat and 1 or 2)
  -- Reduce hot cues as a whole before PCM conversion. Sample-by-sample
  -- clamping alone flattens peaks when multiple instruments coincide.
  local scale = math.min(musicalReward(self,id) and 0.5 or 1, 0.96 / peak)
  for i = 1, count do
    if flat then data:setSample(i - 1, 1, (left[i] + right[i]) / 2 * scale)
    else
      data:setSample(i - 1, 1, left[i] * scale)
      data:setSample(i - 1, 2, right[i] * scale)
    end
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
  if not ok then print(self.profile.name .. " sound unavailable: "..tostring(source)) end
  self.effects[key]=ok and source or false
  self.durations[key]=duration
  return self.effects[key]
end

local function cachedEffect(self, key, id)
  local source=self.effects[key]
  local mono=not not self.mono
  if source and self.modes[key]~=mono then
    self.voices[source]=nil
    source:stop()
    source:release()
    source=nil
  end
  if source==nil then
    source=loadClip(self,key,makeEffect,id)
    self.modes[key]=mono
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
  id = sequenceId(self, effects, id)
  if not self.archive or self.paused or not id then return end
  local gain = musicalReward(self,id) and self.musicGain or self.sfxGain * 0.85
  if gain==0 then return end
  local key = "fanfare"..id
  if self.jingle then
    self.jingle:stop()
    self.jingle,self.wait,self.jingleLeft=nil,nil,nil
  end
  local source=cachedEffect(self,key,id)
  if not source then return end
  source:setVolume(gain)
  if source:play()==false then return end
  DSAudio.played(self, "sfx", id)
  if self.source then self.source:pause() end
  self.jingle,self.wait=source,self.durations[key]+15/30
  self.jingleLeft=self.wait
end

function Audio:fanfarePlaying()
  return self.wait ~= nil
end

function Audio:stopEffect(name)
  local key = self.profile == heartgold and effectKeys[name] or name
  releaseTails(self, key)
  local source = self.effects[key]
  if source then
    source:stop()
    self.voices[source] = nil
  end
end

-- WaitSE/WaitCry follow the game clock during fast-forward. A voice that
-- finishes or is interrupted earlier on the audio device also ends the wait.
function Audio:effectPlaying(name)
  local key = self.profile == heartgold and effectKeys[name] or name
  local source = self.effects[key]
  return self.voices[source] and source:isPlaying() or false
end

-- A score without a loop leaves only its queued buffers behind.
function Audio:musicPlaying()
  if self.song then return true end
  return self.source ~= nil and self.source:isPlaying()
end

function Audio:effect(name, pitch, gain)
  local id = sequenceId(self, effects, name)
  if not self.archive or self.paused or self.sfxGain == 0 or not id then return false end
  if self.profile == heartgold and id == effects.liftStop then self:stopEffect("lift") end
  local key = self.profile == heartgold and effectKeys[id] or id
  local source = cachedEffect(self, key, id)
  if not source then return false end
  -- The low HP alert polls for another beep until HP recovers.
  if self.profile == heartgold and id == 1796 and source:isPlaying() then return true end
  -- An endless note lasts until the next effect on its player.
  if self.profile ~= heartgold and not DSAudio.own(id) then
    local player = self.archive:player(id)
    if self.channels[player] then self:stopEffect(self.channels[player]) end
    self.channels[player] = self.durations[key] >= longest and key or nil
  end
  source = retrigger(self, source, key)
  local level = self.sfxGain * (footstep(id) and 0.38 or 0.85)
  source:setVolume(gain and level * math.max(0, math.min(1, gain)) or level)
  DSAudio.played(self, "sfx", id)
  return playVoice(self,source,key,pitch or 1)
end

-- PlayCryEx patterns used by battle moves, fainting and the follower.
-- Track pitch uses 64 units per semitone. Pattern 9 instead reverses
-- the sample and uses a fixed WaveOut sample rate and speed.
local cryPitch = {[5]=-224, [7]=-128, [8]=60, [10]=-44, [11]=-96, [12]=-96}
local cryLimit = {[1]=20, [7]=11, [8]=60, [9]=13, [10]=100, [12]=20}

local function makeCry(self, species, pattern, pitch)
  local bytes, rate = DSAudio.cry(self, species)
  if pattern == 9 then rate = 13379 end
  local ticks = cryLimit[pattern]
  local samplesPerTick = rate * pitch / 30
  local count = ticks and math.min(#bytes, math.floor(ticks * samplesPerTick)) or #bytes
  local data = love.sound.newSoundData(count, rate, 16, 1)
  for i = 1, count do
    local v = bytes:byte(pattern == 9 and #bytes - i + 1 or i)
    local gain = 1
    if ticks and pattern ~= 9 then
      gain = math.min(1, (ticks - i / samplesPerTick) / 10)
    end
    data:setSample(i - 1, 1, (v >= 128 and v - 256 or v) * gain / 128)
  end
  return data, count / rate
end

function Audio:clip(id, flat)
  if not self.archive or self.paused or self.sfxGain == 0 then return end
  if not flat then return cachedEffect(self, id, id) or nil end
  local key = "flat" .. id
  if self.effects[key] == nil then loadClip(self, key, makeEffect, id, true) end
  return self.effects[key] or nil, self.durations[key]
end
function Audio:cryClip(species, reverse)
  if not self.archive or self.paused or self.sfxGain == 0 then return end
  local key = "call" .. species .. (reverse and ":9" or "")
  if self.effects[key] == nil then loadClip(self, key, makeCry, species, reverse and 9 or nil, math.huge) end
  return self.effects[key] or nil, self.durations[key]
end
function Audio:hasClip(id, flat) return self.effects[flat and "flat" .. id or id] ~= nil end
function Audio:callLength(species)
  local _, length = self:cryClip(species)
  return length or 0
end
function Audio:clipLength(id)
  if not self:clip(id, true) then return 0 end
  return self.durations["flat" .. id] or 0
end
function Audio:script()
  self.players = self.players or Players.new(self)
  return self.players
end

-- How long the cry of a fainting Pokémon lasts, in seconds.
function Audio:faintCry(species)
  if not self.archive then return end
  local bytes,rate=DSAudio.cry(self,species)
  return bytes and #bytes/rate/2^(cryPitch[5]/768)
end

function Audio:cryPlaying()
  return self.voices[self.lastCry] and self.lastCry:isPlaying() or false
end

function Audio:cry(species, pattern)
  if not self.archive or self.paused or self.sfxGain == 0 or type(species) ~= "number"
      or species < 1 or species > (self.maxSpecies or 493) and not Species.added(species) or species % 1 ~= 0 then return false end
  if pattern == true or pattern == "faint" then pattern = 5
  elseif pattern == "weak" then pattern = 11 end
  local pitch = pattern == 9 and 26624 / 32768 or 2 ^ ((cryPitch[pattern] or 0) / 768)
  local key = "cry" .. species
  if cryLimit[pattern] then key = key .. ":" .. pattern end
  local source=self.effects[key]
  if source==nil then source=loadClip(self,key,makeCry,species,pattern,pitch) end
  if not source then return false end
  if self.lastCry and self.voices[self.lastCry] then
    self.lastCry:stop()
    self.voices[self.lastCry]=nil
  end
  source = retrigger(self, source, key)
  source:setVolume(self.sfxGain * 0.85)
  self.lastCry = source
  DSAudio.played(self, "cry", nil, species)
  return playVoice(self,source,key,pitch)
end

local function pump(self, stream)
  stream = stream or self
  local source = stream.source
  local scale = stream == self and 0.5 or 0.85
  for _ = 1, source:getFreeBufferCount() do
    local l, r = self.l, self.r
    local active = chunk(stream.song, l, r)
    if stream.previous then
      chunk(self.previous, self.oldL, self.oldR)
      for i = 1, frames do
        local blend = math.min(1, (self.fade + i) / fadeLength)
        l[i] = l[i] * blend + self.oldL[i] * (1 - blend)
        r[i] = r[i] * blend + self.oldR[i] * (1 - blend)
      end
      self.fade = self.fade + frames
      if self.fade >= fadeLength then self.previous = nil end
    end
    -- Headroom for dense chords and simultaneous effects.
    for i = 1, frames do
      if self.mono then l[i], r[i] = (l[i]+r[i])/2, (l[i]+r[i])/2 end
      self.buffer:setSample(i - 1, 1, sample(l[i] * scale))
      self.buffer:setSample(i - 1, 2, sample(r[i] * scale))
    end
    source:queue(self.buffer)
    -- Looping SSEQ tracks jump internally. A finite score (notably the
    -- title) should drain its final buffers and wait for the next cue.
    if not active then stream.song,stream.previous=nil,nil; break end
  end
  if not source:isPlaying() then source:play() end
end

local function releaseAmbient(self)
  local env = self.environment
  if env then
    env.source:stop()
    env.source:release()
    self.environment = nil
  end
end

local function newAmbient(self, id)
  local seq = effectSequence(self, id)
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

-- Overlay 21 0x021a25bc loops these for the weather in Black.
local weatherLoops = {[0x690]=true, [0x691]=true, [0x6e3]=true, [0x6e4]=true, [0x720]=true}

-- FieldSystem_ProcessSoundplateAtCoords runs a looping SE separately
-- from the map song. Changing distance adjusts gain without restarting it.
function Audio:ambient(id, volumeLevel, musicLevel)
  if not self.archive or self.sfxGain == 0 then return end
  if id and (type(id) ~= "number" or id % 1 ~= 0
    or (id < 2132 or id > 2135) and not (self.profile ~= heartgold and weatherLoops[id])) then return end
  local env = self.environment
  if id and (not env or env.id ~= id) then
    local ok, nextEnv = pcall(newAmbient, self, id)
    if not ok then
      self:ambient(nil)
      print("HeartGold ambience unavailable: " .. tostring(nextEnv))
      return
    end
    releaseAmbient(self)
    env, self.environment = nextEnv, nextEnv
  end
  local target = id and math.max(0, math.min(127, volumeLevel or 127)) / 127 or 0
  local duck = id and math.max(0, math.min(128, musicLevel or 128)) / 128 or 1
  if env and (env.ramp and env.ramp.goal or env.level) ~= target then
    env.ramp = ramp(env.level, target, id and 5 or 10)
  end
  if (self.duckRamp and self.duckRamp.goal or self.duck) ~= duck then
    self.duckRamp = ramp(self.duck, duck, 15)
  end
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
      print("HeartGold ambience unavailable: " .. tostring(err))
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
  if not self.song or self.held then return end
  if DSAudio.wrapped(self) then self.source:setVolume(DSAudio.volume(self, self.musicGain * (self.titleLevel or self.level or 1) * self.duck)) end
  local ok, err = pcall(pump, self)
  if not ok then
    self:stopMusic()
    print(self.profile.name .. " playback interrupted: " .. tostring(err))
  end
end

function Audio:pause(paused)
  if self.paused==paused then return end
  self.paused = paused
  if paused then
    releaseTails(self, nil, true)
    if self.players then self.players:stop() end
    if self.source then self.source:pause() end
    if self.environment then self.environment.source:pause() end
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
  if self.players then self.players:stop() end
  releaseTails(self, nil, true)
  releaseAmbient(self)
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
  self.durations, self.modes = {}, {}
  self.voices = {}
  self.duck, self.duckRamp = 1, nil
  self.jingle, self.wait, self.jingleLeft, self.resumeJingle, self.archive = nil, nil, nil, nil, nil
end

return Audio
