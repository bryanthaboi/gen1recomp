package.path = "./?.lua;./?/init.lua;" .. package.path

local builds, uploads, groups, gainWrites = 0, 0, 0, 0
local sources, startFailure = {}, nil
love = {
  sound = { newSoundData = function(n, _, _, channels)
    builds = builds + 1
    local sd = { n = n, channels = channels, sample = { 0, 0, 0, 0 } }
    function sd:setSample(i, ch, value)
      if value == nil then ch, value = 1, ch end
      if i < 2 then self.sample[i * channels + ch] = value end
    end
    return sd
  end },
  audio = {
    newSource = function(sd)
      uploads = uploads + 1
      if startFailure == "upload" and uploads % 2 == 0 then error("upload failed") end
      if startFailure == "empty" and uploads % 2 == 0 then return nil end
      local src = { sd = sd, playing = false, starts = 0, pos = 0 }
      function src:setVolume(v)
        if self.failGain then error("gain update failed") end
        self.volume = v
        gainWrites = gainWrites + 1
      end
      function src:getVolume() return self.volume end
      function src:isPlaying() return self.playing end
      function src:play() self.playing = true; self.starts = self.starts + 1; return true end
      function src:stop() self.playing = false; self.pos = 0 end
      function src:tell() return self.pos end
      function src:seek(pos) self.pos = pos end
      function src:setLooping(value) self.looping = value end
      function src:getDuration() return self.sd.n / 44100 end
      sources[#sources + 1] = src
      return src
    end,
    play = function(left, right)
      groups = groups + 1
      left:play()
      if startFailure == "throw" then error("group start failed") end
      if startFailure == "false" then return false end
      return right:play()
    end,
  },
}

local Audio = require("src.core.game3.audio")
local songs = {}
Audio._pack = { index = { songs = songs } }
Audio._ready = true
Audio._sfxVolume = 0.8
local function cue(id, player, left, right, loop)
  songs[id] = { player = player }
  Audio._seRawPut(id, loop or false, left, right)
end

local id, n = 139, 189666
local L, R = {}, {}
for i = 1, n do L[i], R[i] = 0.75, -0.25 end
L[2], R[2] = 4, -4
cue(id, 1, L, R)
local opts = { livePan = true, pan = -64, volume = 0.5 }
assert(Audio.playSe(id, opts))
local left, right = sources[1], sources[2]
local initialBuilds, initialUploads = builds, uploads
local initialGains = right and left.volume == 1 and right.volume == 0
local connected = true
for _, direction in ipairs({ 1, -1 }) do
  for step = 1, 64 do
    local pan = direction == 1 and math.min(63, -64 + step * 2) or math.max(-64, 63 - step * 2)
    left.pos = left.pos + 735
    if right then right.pos = left.pos end
    Audio.setSePan(pan)
    local gl, gr = Audio._seGains(pan)
    connected = connected and right and left.playing and right.playing
      and left.volume == gl and right.volume == gr and Audio._seByPlayer[1] == left
      and left.pos == (direction == 1 and step or 64 + step) * 735
  end
end
print(string.format("sweep PCM builds=%d uploads=%d", builds - initialBuilds, uploads - initialUploads))
assert(builds == initialBuilds and uploads == initialUploads, "live_sweep_zero_builds_or_uploads")
assert(initialBuilds == 2 and initialUploads == 2 and groups == 1 and initialGains, "paired_group_start")
assert(connected and left.starts == 1 and right.starts == 1, "continuous_forward_and_reverse_pan")
assert(left.sd.channels == 2 and right.sd.channels == 2 and left.sd.n == n and right.sd.n == n,
  "both_channels_keep_duration")
assert(math.abs(left.sd.sample[1] - 0.3) < 1e-9 and left.sd.sample[2] == 0
  and right.sd.sample[1] == 0 and math.abs(right.sd.sample[2] + 0.1) < 1e-9
  and left.sd.sample[3] == 1 and right.sd.sample[4] == -1, "isolated_channels_keep_cue_gain_and_clip")
local writes = gainWrites
Audio.setSePan(-100)
assert(gainWrites == writes, "unchanged_pan_skips_gain_writes")
assert(#Audio._seSources == 1 and Audio.isSePlaying(id)
  and Audio.seDurationFrames(id) == math.ceil(n / 44100 * 60), "one_logical_voice")

local shortL, shortR = { 0.5 }, { 0.25 }
cue(5, 2, shortL, shortR)
assert(Audio.playSe(5, { livePan = true }))
local otherLeft, otherRight = sources[3], sources[4]
Audio.setSePan(63)
assert(left.volume == 1 / 64 and right.volume == 1 and otherLeft.volume == 1 / 64
  and otherRight.volume == 1 and otherLeft.sd.sample[1] == 0.4, "pan_updates_both_players")
Audio.stopSe(5)
assert(not otherLeft.playing and not otherRight.playing and Audio.isSePlaying(id), "stop_id_stops_both_sides")
opts.pan = 63
assert(Audio.playSe(id, opts))
assert(uploads == 4 and groups == 3 and Audio._seByPlayer[1] == left
  and left.starts == 2 and right.starts == 2 and left.pos == 0 and right.pos == 0
  and left.volume == 1 / 64 and right.volume == 1, "replay_reuses_both_buffers_across_initial_pans")

cue(6, 1, shortL, shortR)
assert(Audio.playSe(6))
assert(not left.playing and not right.playing and not Audio._seMeta[right] and uploads == 5,
  "replacement_stops_both_sides")
Audio.stopAll()

Audio._mono = true
assert(Audio.playSe(6, { livePan = true }))
local mono = sources[#sources]
Audio.setSePan(30)
assert(Audio._seByPlayer[1] == mono and mono.sd.channels == 1 and uploads == 6, "mono_uses_one_buffer")
Audio._mono = false
cue(6, 1, shortL, shortR, true)
assert(Audio.playSe(6, { livePan = true }))
assert(sources[#sources].looping and uploads == 7 and groups == 3, "loop_uses_existing_path")
Audio.stopAll()

cue(5, 2, shortL, { -0.5 })
assert(Audio.playSe(5, { livePan = true }))
assert(uploads == 9 and sources[#sources].sd.sample[2] == -0.4, "rebaked_cue_invalidates_both_buffers")
Audio.stopAll()

for _, failure in ipairs({ "upload", "empty", "false", "throw" }) do
  Audio._seSourceClear()
  uploads = 0
  startFailure = failure
  assert(not Audio.playSe(id, opts), "pair_failure_propagates_" .. failure)
  assert(#Audio._seSources == 0 and next(Audio._seMeta) == nil and next(Audio._seByPlayer) == nil,
    "pair_failure_clears_trackers_" .. failure)
  for _, src in ipairs(sources) do assert(not src.playing, "pair_failure_stops_sources_" .. failure) end
end
startFailure = nil
assert(Audio.playSe(id, opts) and Audio.isSePlaying(id), "pair_retries_after_failure")
local playing = Audio._seByPlayer[1]
local partner = Audio._seMeta[playing].right
partner.failGain = true
Audio.setSePan(0)
assert(not playing.playing and not partner.playing and not next(Audio._seMeta), "gain_failure_stops_pair")
partner.failGain = nil
assert(Audio.playSe(id, opts), "pair_retries_after_gain_failure")
for i = 1, 8 do
  cue(50 + i, i + 2, shortL, shortR)
  assert(Audio.playSe(50 + i))
end
assert(#Audio._seSources == 8 and not Audio.isSePlaying(id) and not Audio._seByPlayer[1],
  "cap_evicts_logical_pair")
for _, src in ipairs(sources) do
  if src.sd.n == n then assert(not src.playing and not Audio._seMeta[src], "cap_stops_both_sides") end
end
for i = 1, 33 do
  cue(200 + i, 2, shortL, shortR)
  assert(Audio.playSe(200 + i, { livePan = true }))
end
assert(Audio._seSrcCount == Audio.SE_SOURCE_CACHE_MAX, "paired_buffers_share_bounded_cache")
Audio.endSession()
assert(next(Audio._seMeta) == nil and #Audio._seSources == 0 and Audio._seSrcCount == 0,
  "session_reset_clears_pairs_and_cache")
for _, src in ipairs(sources) do assert(not src.playing, "session_reset_stops_both_sides") end
print("PASS live_sweep_zero_builds_or_uploads, paired playback, bounded cache and cleanup")
