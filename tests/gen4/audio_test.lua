local T = require("tests.harness")
local Archive = require("src.core.game4.audio.Archive")
local Sequence = require("src.core.game4.audio.Sequence")
local Audio = require("src.core.game4.Audio")

-- A synthetic two-note exercise tests timing without requiring a dump.
local fixture = {}
function fixture.sequence(_, id)
  if id == 9 then return string.char(0x94, 0, 0, 0), 0, 127 end
  if id == 2 then return string.char(60, 127, 0, 0xff), 0, 120 end
  return string.char(0xe1, 120, 0, 60, 110, 24, 0x80, 24, 72, 110, 24, 0xff), 0, 127
end
function fixture.instrument()
  return {
    wave = { [0]=0, 0.5, 0, -0.5, 0, size=4, loop=0, timer=16384 },
    root = 60, pan = 0, attack = 127, decay = 100, sustain = 1, release = 127,
  }
end
local seq = Sequence.new(fixture, 1)
local l, r = {}, {}
for i = 1, Sequence.rate do l[i], r[i] = 0, 0 end
T.eq(seq:render(l, r, Sequence.rate), false, "finite sequence releases its last note")
local function crossings(start)
  local n = 0
  for i = start, start + 6143 do if l[i] > 0 and l[i + 1] <= 0 then n = n + 1 end end
  return n
end
T.eq(crossings(1), 48, "first note pitch")
T.eq(crossings(16369), 96, "pitch doubles at the octave")
T.eq(l[14500], 0, "rest between notes")
T.raises(function() Sequence.new(fixture, 9):render(l, r, 1) end, "budget", "zero-time loops are bounded")
T.raises(function() Archive.new(string.rep("\0", 128)) end, "invalid", "invalid SDAT rejected")

-- This device leaves playback active until stopped, even when the game
-- has already advanced past the end of a clip.
local originalLove = love
do
  local function buffer(count, rate, bits, channels)
    assert(bits == 16 and (channels == 1 and rate > 0 or channels == 2 and rate == Sequence.rate))
    return {
      peak = 0, rate = rate, count = count,
      setSample = function(self, i, channel, value)
        assert(i >= 0 and i < count and (channel == 1 or channel == 2))
        assert(value >= -1 and value <= 1)
        self.peak = math.max(self.peak, math.abs(value))
        if value ~= 0 then
          self.first, self.last = self.first or {}, self.last or {}
          self.first[channel], self.last[channel] = self.first[channel] or i, i
        end
        if channel == 1 then self.left = value
        elseif self.left ~= value then self.stereo = true end
      end,
      release = function(self) self.released = true end,
    }
  end
  local function newSource(soundData)
    return {
      peak = soundData and soundData.peak or 0, data = soundData,
      clone = function(self)
        local copy = newSource(soundData)
        copy.volume, copy.pitch = self.volume, self.pitch
        return copy
      end,
      getFreeBufferCount = function() return 4 end,
      queue = function(self, block)
        assert(not block.released)
        self.peak = math.max(self.peak, block.peak)
        block.peak = 0
      end,
      setVolume = function(self, gain) self.volume = gain end,
      setPitch = function(self, pitch) self.pitch = pitch end,
      isPlaying = function(self) return self.active end,
      play = function(self) self.active = true end,
      stop = function(self) self.active = false end,
      pause = function(self) self.active = false end,
      release = function(self) self.released = true end,
    }
  end
  love = {
    sound = {newSoundData = buffer},
    audio = {newSource = newSource, newQueueableSource = function() return newSource() end},
  }
  function fixture.cry() return string.rep("\x40", 8000), 8000 end
  local cryLength = 8000 * math.floor(16756991 / 8000) / 512
  local Animation = require("src.core.game4.battle.Animation")
  for _, speed in ipairs(require("src.core.GameSpeed").LEVELS) do
    local audio = Audio.new(nil, {musicVol=0, sfxVol=0})
    audio.archive, audio.sfxGain = fixture, 1
    audio.source, audio.buffer = newSource(), buffer(1024, Sequence.rate, 16, 2)
    audio.song = Sequence.new(fixture, 1)
    -- Request four buffers total, independently of how many game ticks
    -- run between successive requests.
    local requests = 0
    audio.source.getFreeBufferCount = function()
      requests = requests + 1
      return requests <= 4 and 1 or 0
    end
    local battle = {audio=audio, anim={frame=0, length=100, sounds={
      {at=2, id=1790}, {at=3, kind="cry", mon={species=155}},
    }}}
    for tick = 1, math.max(72, 4*speed) do
      audio:advance(1/60)
      Animation.advance(battle, 1/60)
      assert((audio.effects[1790] ~= nil) == (tick >= 4), "effect on wrong battle frame")
      assert((audio.lastCry ~= nil) == (tick >= 6), "cry on wrong battle frame")
      if tick % speed == 0 then audio:update(1/60, true) end
    end
    local hit, cry = audio.effects[1790], audio.lastCry
    T.check(hit.active and cry.active and hit.pitch==1 and cry.pitch==1 and cry.data.count>=cryLength and cry.data.count<cryLength+2*Sequence.rate/30,
      "original samples still playing at "..speed.."x")
    T.check(not audio:effectPlaying(1790) and not audio:cryPlaying(), "both waits released at "..speed.."x")
    T.eq(audio.song.clock, math.ceil(4*1024*96/Sequence.rate), "four music buffers at "..speed.."x")
    audio:stop()
  end
end

local Johto = require("tests.gen4.support.johto")
local cart = Johto.open()
if cart then
  local musicKey, sfxKey = cart.version .. "MusicVol", cart.version .. "SfxVol"
  local originalSave = package.loaded["src.core.SaveData"]
  local options = {musicVol = 4, sfxVol = 3}
  local other = cart.version == "soulsilver" and "heartgold" or "soulsilver"
  options[other .. "MusicVol"], options[other .. "SfxVol"] = 0, 0
  package.loaded["src.core.SaveData"] = { loadOptions = function() return options end }
  local audio = Audio.new(cart)
  T.eq(audio.source.volume, 4 / 7, "music gain respects player options")
  audio:play("title")
  audio:cry(cart.version == "soulsilver" and 249 or 250)
  audio:titleFade(0.5)
  T.eq(audio.source.volume,2/7,"title theme fades independently of the cry")
  audio:titleFade(1)
  T.check(not audio.song and not audio.source.active and audio.lastCry.active,"title stop keeps the mascot's cry")
  audio:play("title")
  T.eq(audio.source.volume,4/7,"restored title uses the configured gain")
  local titleScore=audio.song
  for _=1,610 do audio:update(0.128) end
  T.check(not audio.song and titleScore.clock>1,"finite title drains without a second intro")
  audio:titleFade(1)
  T.check(not audio.source.active and not audio.id,"idle title clears the music channel")
  for _, map in ipairs({"title", 60, 61, 33, 67, 68, 69, 34, 73, 149, 110, 135,
      "wild", "trainerBattle", "leader", "rival", 1018}) do
    audio:play(map)
    audio:update(0.13)
    audio.source.peak = 0
    for _ = 1, 20 do audio:update(0.13) end
    T.check(audio.song and audio.source.peak > 0.001, "music mix for " .. map)
  end
  T.eq(audio.id, 1018, "scripts can address music directly")
  audio:play(2401)
  T.eq(audio.id, 1018, "out-of-range sequence rejected")
  for _, name in ipairs({"confirm", "warp", "heal", "save", "hit", "step", "bump", "jump",
      "stairs", "escalator", "lift", "liftStop"}) do
    audio:effect(name)
    local effect = audio.effects[name]
    T.check(effect and effect.active and effect.peak > 0.001, name .. " effect")
  end
  T.eq(audio.effects.lift.active, false, "lift motor stops at the landing")
  audio:effect(1552)
  T.eq(audio.effects.lift.active, true, "numeric effect reuses cached sample")
  T.check(audio:effectPlaying(1552) and audio:effectPlaying("lift"), "numeric effect reports activity")
  audio:stopEffect(1552)
  T.check(not audio:effectPlaying("lift"), "numeric stop uses the same source")
  T.check(audio:effect(2157, 1.25) and audio.effects[2157].pitch == 1.25, "pitched running step")
  audio:effect(2157)
  T.eq(audio.effects[2157].pitch, 1, "pitch reset on replay")
  T.eq(audio.effects[2157].volume, 3 / 7, "effects share one gain")
  local step = Sequence.new(audio.archive, 2157)
  step.level = Sequence.loudness[42]
  local l, r, loudest = {}, {}, 0
  for _ = 1, 10 do
    for i = 1, 1024 do l[i], r[i] = 0, 0 end
    step:render(l, r, 1024)
    for i = 1, 1024 do l[i], r[i] = math.min(1, l[i]), math.min(1, r[i]) loudest = math.max(loudest, math.abs(l[i]), math.abs(r[i])) end
  end
  T.check(math.abs(audio.effects[2157].peak - loudest) < 0.001, "a running step has the level of the first variation: "
    ..audio.effects[2157].peak.." "..loudest)
  audio:effect(2167)
  T.eq(audio.effects[2167].volume, 3 / 7, "grass rustle level")
  audio:effect(2261, nil, 64)
  audio:effect(2261)
  local half, full = audio.effects["2261@64"], audio.effects[2261]
  -- Its own volume in the archive is 125, and a level takes its place.
  T.check(math.abs(half.peak / full.peak - 64 / 125) < 0.02 and half.volume == full.volume,
    "one effect at half volume: " .. half.peak / full.peak)
  T.check(not audio:effect(2378) and not audio:effect(2401), "reject SE end marker and invalid IDs")
  for _,id in ipairs({1417, 1618, 1788, 1789, 1790, 1791, 1792, 1795, 1798, 1800, 1801,
      1802, 1803, 1804, 1807, 1914, 1937, 1941, 1955, 2127, 2328, 2377}) do
    T.check(audio:effect(id) and audio.effects[id].peak > 0,
      "audible ROM effect " .. id)
  end
  T.check(audio.durations[1803] > 2.5, "the experience sound is longer than two seconds")
  audio:effect(1799)
  local stereo = audio.effects[1799]
  T.check(stereo.data.stereo, "battle impact has distinct left and right channels")
  audio.mono = true
  audio:effect(1799)
  T.check(stereo.released and not audio.effects[1799].data.stereo, "mono remixes cached effects")
  audio.mono = false
  audio:effect(1799)
  T.check(audio.effects[1799].data.stereo, "restoring stereo rebuilds the original mix")
  audio:cry(155)
  local cry = audio.lastCry
  T.check(audio:cryPlaying() and cry.pitch == 1 and cry.peak > 0.01, "species PCM cry")
  audio:cry(158)
  local usual, tick = audio.lastCry, Sequence.rate / 30
  audio:cry(158, true)
  T.check(not cry.active and not usual.active, "fainting cry")
  local function longer(tune)
    return math.abs(audio.lastCry.data.count - usual.data.count * 2 ^ (tune / 768)) <= 2 * tick
  end
  T.check(longer(224) and not longer(96), "a cry that is lower is longer")
  audio:cry(158, "weak")
  T.check(longer(96) and not longer(224), "low HP cry")
  audio:cry(158, 9)
  T.check(audio.lastCry.peak > 0 and audio.lastCry.data.count == math.floor(13 * tick), "a reversed move cry has 13 ticks")
  audio:cry(158, 1)
  T.eq(audio.lastCry.data.count, math.floor(20 * tick), "move cry time limit")
  audio:cry(158, 10)
  T.check(longer(44), "deeper move cry")
  audio:cry(158, nil, 127, 117)
  local ends = audio.lastCry.data.last
  T.check(ends[2] and not ends[1], "the cry of a foe comes from the right")
  audio:cry(158, nil, 127, -117)
  ends = audio.lastCry.data.last
  T.check(ends[1] and not ends[2], "the cry of one's own comes from the left")
  audio:cry(158, 9, 127, 117)
  T.check(audio.lastCry.data.stereo and audio.lastCry.data.last[1], "a reversed cry keeps a little of the other side")
  audio.mono = true
  audio:cry(158, nil, 127, 117)
  T.check(not audio.lastCry.data.stereo, "mono has both sides")
  audio.mono = nil
  audio:effect(1798, nil, nil, {{at=0, side=-117}, {at=6, side=117}})
  local swept = audio.effects["1798<0:-117<6:117"].data
  T.check(math.abs(swept.last[1] - 6 * tick) < 180 and math.abs(swept.first[2] - 6 * tick) < 180, "a sound crosses over")
  T.check(audio:effectPlaying(1798), "a script waits for a sound from the side")
  audio:stopEffect(1798)
  T.check(not audio:effectPlaying(1798), "and stops it")
  audio:cry(158, 2, 127)
  T.check(audio.lastCry.peak > usual.peak and not audio.lastCry.data.stereo, "a move cry with two voices")
  audio:cry(155)
  T.eq(audio.lastCry, cry, "species cry reused")
  T.check(not audio:cry(0) and not audio:cry(495) and not audio:cry(1.5), "reject invalid species")
  local audible = 0
  for species = 1, 493 do
    if audio:cry(species) and audio.lastCry.peak > 0 then audible = audible + 1 end
  end
  T.eq(audible, 493, "all species have a playable PCM cry")
  audio:pause(true)
  T.eq(audio.source.active, false, "pause stops playback")
  T.check(not audio:cryPlaying() and not audio:effect(1500), "pause stops cries and blocks new effects")
  audio:pause(false)
  T.eq(audio.source.active, true, "resume starts playback")
  local field=audio.song
  local clock=field.clock
  audio:fanfare(1189)
  T.check(audio:fanfarePlaying() and audio.jingle.peak>0.001 and not audio.source.active,
    "badge fanfare suspends map music")
  audio:update(2.1)
  T.check(audio:fanfarePlaying() and audio.jingle.active and audio.wait>3,
    "badge fanfare is longer than a short effect")
  audio:pause(true)
  audio:update(5)
  T.check(audio:fanfarePlaying() and not audio.jingle.active,"pause freezes the jingle")
  audio:pause(false)
  T.check(audio.jingle.active and field.clock==clock,"music position preserved under fanfare")
  audio:update(audio.wait)
  T.check(not audio:fanfarePlaying() and audio.source.active and audio.song==field and field.clock>clock,
    "previous music resumes")
  for _,id in ipairs({2132,2133,2134,2135,2136,2141,2143,2144,2145,2150,2153}) do
    audio:ambient(id, 127, 32)
    audio:update(5/30)
    local env = audio.environment
    T.check(env.source.active and env.source.peak>0 and env.source.volume==3/7, "map ambience "..id)
    audio:update(10/30)
    T.eq(audio.source.volume,1/7,"map music lowered after 15 frames")
    audio:ambient(id,64,96)
    audio:update(5/30)
    T.check(audio.environment==env and env.source.volume==(3/7)*(64/127), "distance keeps loop position")
    audio:pause(true)
    T.check(not env.source.active, "pause suspends map ambience")
    audio:pause(false)
    T.check(env.source.active, "resume continues map ambience")
    if id == 2133 then
      for _=1,120 do audio:update(0.128) end
      T.check(env.song.looped and env.source.active, "seashore follows the full 14-second loop")
    end
    audio:ambient(nil)
    audio:update(10/30)
    T.check(env.source.released and not audio.environment, "leaving the area fades out ambience")
    audio:update(5/30)
    T.eq(audio.source.volume,4/7,"restore map volume after leaving the area")
  end
  -- The falls in Lugia's film start at zero and reach 30 in ten ticks.
  audio:ambient(2152,30)
  audio:update(5/30)
  local waterfall=audio.environment
  T.eq(waterfall.level,15/127,"halfway into the waterfall")
  audio:update(5/30)
  T.eq(waterfall.level,30/127,"the waterfall reaches its full level")
  for _=1,60 do audio:update(0.128) end
  T.check(waterfall.song.looped and waterfall.source.active and waterfall.source.peak>0,
    "waterfall loops through the end of the film")
  audio:stopEffect(2152)
  T.check(waterfall.source.released and not audio.environment,"the waterfall ends with the film")
  -- The winch in Cianwood Gym.
  audio:ambient(2143,108,32)
  audio:update(15/30)
  local falls=audio.environment
  audio:ambient(false)
  T.check(falls.source.released and not audio.environment,"a script stops the falls at once")
  audio:ambient(2153,96,32)
  audio:update(5/30)
  local wind=audio.environment
  audio:stopEffect(2312)
  T.check(audio.environment==wind,"another sound stops")
  audio:stopEffect(2153)
  T.check(wind.source.released and not audio.environment,"or the wind by its number")
  audio:update(15/30)
  T.eq(audio.source.volume,1/7,"and the music stays quiet")
  audio:ambient(nil)
  audio:update(15/30)
  T.eq(audio.source.volume,4/7,"until the player leaves")
  T.check(audio:fadeMusic(0,30),"start a field fade")
  audio:update(0.5)
  T.eq(audio.source.volume,2/7,"halfway through a one-second fade")
  audio:update(0.5)
  T.eq(audio.source.volume,0,"fade reaches silence")
  audio:play(60)
  T.eq(audio.source.volume,4/7,"reset after fade restores volume")
  audio:fadeMusic(127,6,true)
  T.eq(audio.source.volume,0,"scripted fade-in starts silent")
  audio:update(0.1)
  T.eq(audio.source.volume,2/7,"fade-in halfway after three ticks")
  audio:update(0.1)
  T.eq(audio.source.volume,4/7,"fade-in reaches the configured volume")
  audio:stopMusic()
  T.check(not audio.source.active and not audio.song and not audio:fadeMusic(0,30),"stop clears the player")
  do
    local tick = 1 / 30
    local function pass(ticks) for _ = 1, ticks do audio:update(tick) end end
    local here, there = 60, 67
    audio:play(here)
    local home, away = audio.id, nil
    audio:change(here, 60)
    T.check(not audio.queue and not audio.ramp, "the same song goes on into another place")
    audio:change(there, 60)
    away = audio.queue.id
    pass(30)
    T.check(audio.id == home and math.abs(audio.level - 0.5) < 0.01, "a song fades out for 60 ticks at the edge of a map")
    audio:play(there)
    T.check(audio.id == home and audio.ramp, "a script that ends does not cut the fade short")
    pass(29)
    T.eq(audio.id, home, "nothing new plays before the fade is over")
    pass(2)
    T.check(audio.id == away and audio.level == 1 and not audio.ramp, "then the next song begins at its full volume")
    audio:change(here, 60)
    audio:change(there, 60)
    pass(61)
    T.check(audio.id == away and audio.level == 1, "going back brings the old song back from its start")
    audio:change(here, 60, true)
    pass(61)
    T.check(audio.id == home and audio.level < 0.1, "someone who rides hears the next one fade in")
    pass(31)
    T.eq(audio.level, 1, "for 30 ticks")
    audio:leave(here)
    T.check(not audio:fading(), "a warp to a place with the same song changes nothing")
    audio:leave(there)
    pass(10)
    audio:play(there)
    T.check(audio.id == home and audio:fading(), "a warp fades the song out")
    pass(31)
    T.check(audio.id == away and audio.level == 1, "for 40 ticks from its start")
    pass(20)
    local song = audio.song
    local clock = song.clock
    audio:fight(1108)
    pass(10)
    audio:fight("trainerBattle")
    pass(10)
    audio:play(1129, true)
    T.check(audio.id == 1129 and song.clock == clock, "the song of the field waits during a battle")
    audio:play(there)
    T.check(audio.song == song and audio.level == 0 and audio.ramp, "and goes on from there")
    pass(20)
    audio:play(there)
    T.check(audio.song == song and math.abs(audio.level - 0.5) < 0.01, "with a fade of 40 ticks")
    audio:fight("wild")
    audio:play(there)
    T.check(audio.song ~= song and audio.level == 1, "a song that was fading starts again")
    audio:fight("wild")
    audio:play(here)
    T.check(audio.id == home and audio.level == 1 and not audio.held, "so does one of another place")
    audio:stopMusic()
  end
  -- The device double leaves isPlaying true indefinitely. Accelerated
  -- movement scripts must still finish after the pitch-adjusted duration.
  audio:effect(1538, 2)
  local stairs = audio.effects.stairs
  local seconds = stairs.data.count / stairs.data.rate / 2
  audio:update(seconds - 0.001)
  T.check(audio:effectPlaying(1538), "script waits for the full pitched stairs cue")
  audio:update(0.002)
  T.check(stairs.active and not audio:effectPlaying("stairs"), "fast-forward ends WaitSE on game time")
  audio:effect("stairs", 0.5)
  local firstStairs = stairs
  stairs = audio.effects.stairs
  T.check(firstStairs.active and firstStairs.pitch == 2 and stairs.active and stairs.pitch == 0.5,
    "repeated effect starts on time without changing the first playback")
  firstStairs:stop()
  audio:update(seconds)
  T.check(firstStairs.released, "finished copy released on the next audio update")
  T.check(audio:effectPlaying(1538), "slow replay replaces the previous deadline")
  stairs:stop()
  T.check(not audio:effectPlaying(1538), "device can finish an effect before game time")
  audio:cry(155, true)
  cry = audio.lastCry
  seconds = cry.data.count / cry.data.rate
  audio:update(seconds - 0.001)
  T.check(audio:cryPlaying(), "script waits for the slowed faint cry")
  audio:update(0.002)
  T.check(cry.active and not audio:cryPlaying(), "fast-forward ends WaitCry on game time")
  audio:cry(155, true)
  T.check(cry.active and cry~=audio.lastCry and audio.lastCry.active,"same species can cry again")
  cry=audio.lastCry
  cry:stop()
  T.check(not audio:cryPlaying(), "device can finish a cry before game time")

  audio:play(60)
  audio:ambient(2133,127,128)
  -- Four logic steps share one device update at 4x. The device double
  -- keeps voices playing until explicitly stopped, exposing early cuts.
  audio:effect("stairs",0.75)
  T.eq(audio.effects.stairs,stairs,"original effect reused")
  T.eq(stairs.pitch,0.75,"authored pitch at fast-forward")
  local cue=audio.durations.stairs/0.75
  audio:advance(cue-0.001)
  audio:update((cue-0.001)/4,true)
  T.check(audio:effectPlaying(1538),"wait respects the original scripted pitch")
  audio:advance(0.002)
  T.check(stairs.active and not audio:effectPlaying("stairs"),"release script without clipping sound")
  audio:stopEffect(1538)
  T.check(not stairs.active,"an explicit stop still silences the cue")
  audio:cry(155,"faint")
  T.eq(audio.lastCry,cry,"cry reuses original sample")
  T.eq(cry.pitch,1,"faint cry retains original pitch")
  audio:advance(audio.durations["cry155:5"]+0.001)
  T.check(cry.active and not audio:cryPlaying(),"cry can outlast the animation")
  audio:fanfare(1189)
  local reward,duration=audio.jingle,audio.wait
  T.eq(reward.data.count,math.floor(audio.durations.fanfare1189*Sequence.rate+0.5),"full jingle")
  audio:advance(duration)
  audio:update(duration/4,true)
  T.check(not audio:fanfarePlaying() and reward.active and not audio.source.active,
    "fanfare script released while the full jingle plays")
  audio:pause(true)
  audio:update(2)
  T.check(not reward.active and not audio.source.active,"paused jingle keeps the theme quiet")
  audio:pause(false)
  T.check(reward.active and audio.jingle==reward,"same jingle resumes without a seek")
  audio:update(duration*0.75-0.01,true)
  T.check(reward.active and not audio.source.active,"theme waits for the full length at 1x")
  audio:update(0.02,true)
  T.check(not reward.active and audio.source.active,"map resumes at end of real-time playback")
  T.check(not audio.source.pitch and not audio.environment.source.pitch,"unaltered music and ambience")
  audio:effect("stairs")
  T.eq(audio.effects.stairs.pitch,1,"normal playback after fast-forward")
  local source, effect = audio.source, audio.effects.confirm
  audio:stop()
  audio:stop()
  T.check(source.released and effect.released, "stop releases all sources")
  options.musicVol,options.sfxVol,options[musicKey]=0,0,4
  audio=Audio.new(cart)
  audio:play(60)
  audio:effect("confirm")
  T.check(audio.source.active and audio.source.volume==4/7 and not audio.effects.confirm,
    Johto.label .. " music works independently of shared mute")
  audio:play(1129,true)
  T.check(audio.id==1129 and audio.level==1 and not audio.ramp,"victory starts without a tail from the previous theme")
  for _,id in ipairs({1183,1184,1185,1186,1187,1188,1189,1190,1200,1206}) do
    audio:fanfare(id)
    T.check(audio:fanfarePlaying() and audio.jingle.active and audio.jingle.volume==4/7,
      "musical reward uses the music setting "..id)
    T.check(audio.jingle.peak>0.01 and audio.wait<12,
      "full jingle "..id)
    audio:update(audio.wait)
  end
  audio:stop()
  options.musicVol,options.sfxVol,options[musicKey]=7,3,0
  audio=Audio.new(cart)
  audio:play(60)
  audio:fanfare(1189)
  T.check(not audio.source and not audio:fanfarePlaying(),"muted music adds no fanfare delay")
  audio:stop()
  options.sfxVol,options[sfxKey]=0,5
  audio=Audio.new(cart)
  T.check(audio:effect(1500) and audio.effects.confirm.volume==5/7, "independent DS effects volume")
  audio:cry(152)
  T.eq(audio.lastCry.volume,5/7,"cry uses DS effects volume")
  audio:ambient(2132,127,64)
  audio:update(0.25)
  T.check(audio.environment.source.peak > 0 and not audio.source, "field sounds with music muted")
  audio:stop()
  options.sfxVol,options[sfxKey]=7,0
  options[musicKey]=4
  audio=Audio.new(cart)
  audio:ambient(2132,127,64)
  T.check(not audio:effect(1500) and not audio:cry(152) and not audio.environment,
    "DS mute suppresses effects and cries without lowering music")
  audio:stop()
  options[sfxKey]=nil
  options[musicKey]=4
  options.audioMode = "external_only"
  audio = Audio.new(cart)
  audio:play(60)
  audio:effect("confirm")
  T.check(not audio.source and audio.effects.confirm.active, "external music keeps game effects")
  options.audioMode="both"
  options[sfxKey]=2
  audio.radio=1102
  audio:applyOptions(cart,options,60)
  T.check(audio.id==1102 and audio.radio==1102,"the radio goes on when the sound comes back")
  audio:play(60)
  T.check(audio.id~=1102 and not audio.radio,"other music turns the radio off")
  audio:stopMusic()
  audio:applyOptions(cart,options,60)
  local song=audio.song
  T.check(song and audio.source.active and audio.source.volume==4/7,"turn music on after muted boot")
  audio:effect("confirm")
  T.eq(audio.effects.confirm.volume,2/7,"cached sound follows the live settings")
  audio:cry(155)
  options[musicKey],options[sfxKey]=3,1
  audio:applyOptions(cart,options,60)
  T.check(audio.song==song and audio.source.volume==3/7,"live mix preserves song position")
  audio:cry(155)
  T.eq(audio.lastCry.volume,1/7,"cached cry follows the live settings")
  T.check(audio:cryPlaying() and audio:effectPlaying(1500),"script waits begin")
  audio:advance(3)
  T.check(not audio:cryPlaying() and not audio:effectPlaying(1500),"fast-forward releases script waits")
  T.check(audio.lastCry.active and audio.lastCry.pitch==1,"script timing leaves playback alone")
  audio:stop()
  package.loaded["src.core.SaveData"] = originalSave
end
love = originalLove
T.finish("game4_audio")
