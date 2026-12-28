package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq
love = love or require("tests.love_stub")

local function noops(over)
  return setmetatable(over or {}, { __index = function(_, k)
    if type(k) == "string" and k:match("^%l") then return function() return {} end end
  end })
end
local flags = { hold = false }
package.preload["src.core.game3.ghosts"] = function() return noops() end
package.preload["src.core.game3.objects"] = function() return noops() end
package.preload["src.core.game3.scripting.space"] = function()
  return { bundle = {}, store = {}, ensureBundle = function() end, attachEventsToMaps = function() end,
    activate = function() end, runEnterScripts = function() end }
end
package.preload["src.core.game3.field"] = function()
  return { lock = function() end, unlock = function() end, clearMetatiles = function() end, metatileOverrides = {} }
end
package.preload["src.core.game3.runtime"] = function()
  return { isActive = function() return false end, getSession = function() return nil end, _mod = {} }
end
package.preload["src.core.game3.player"] = function()
  return { cellX = 0, cellY = 0, px = 0, py = 0, facing = "down", biking = false,
    reset = function() end, syncSavePosition = function() end }
end
package.preload["src.core.game3.encounters"] = function() return { resetRateModifiers = function() end } end
package.preload["src.core.game3.field_effects"] = function() return {} end
package.preload["src.core.game3.vs_seeker"] = function() return { mapReset = function() end } end
package.preload["src.core.game3.field_view"] = function() return { setDefaultFlashLevel = function() end } end

local Flags = require("src.core.game3.scripting.flags")
local realGetFlag = Flags.getFlag
Flags.getFlag = function(store, session, id)
  if id == "FLAG_DONT_TRANSITION_MUSIC" then return flags.hold end
  return realGetFlag(store, session, id)
end

require("src.core.GameVersion").set("firered")
local Audio = require("src.core.game3.audio")
local Songs = require("src.core.game3.song_ids").forVersion("firered")
local Bgm = require("src.core.game3.m4a_player")
local A, B, C = Songs.MUS_PALLET, Songs.MUS_VIRIDIAN_FOREST, Songs.MUS_SURF

local function channel()
  local ch = { items = {} }
  function ch:push(v) self.items[#self.items + 1] = v end
  function ch:pop() return table.remove(self.items, 1) end
  function ch:clear() self.items = {} end
  return ch
end
local function source()
  local src = { playing = true, volume = 1 }
  function src:stop() self.playing = false end
  function src:play() self.playing = true end
  function src:isPlaying() return self.playing end
  function src:setVolume(v) self.volume = v end
  function src:getFreeBufferCount() return Bgm.BUFFER_COUNT end
  function src:queue() return true end
  return src
end
local function playing(song)
  Audio._ready, Audio._worker = true, true
  Audio._pack = { index = { songs = {} } }
  Audio._cmdCh, Audio._outCh = channel(), channel()
  Audio._bgmSource, Audio._fanfareSource = source(), source()
  Audio._currentSong, Audio._bgmGen = { id = song }, song
  Audio._bgmEpoch, Audio._bgmQueuedAt, Audio._bgmBaseAt = 3, {}, 0
  Audio._bgmPaused, Audio._fadeOut, Audio._fadeIn = false, nil, nil
  Audio._fanfareActive, Audio._fanfareFrames = false, 0
  Audio._suspended, Audio._mapSong = false, song
end

local Map = require("src.core.game3.map")
local Player = require("src.core.game3.player")
local function def(id, music)
  return { id = id, music = music, mapType = 3, bikingAllowed = 1, width = 1, height = 1 }
end
local game = { save = {}, data = { maps = {
  FR_X = def("FR_X", A), FR_Y = def("FR_Y", B), FR_Z = def("FR_Z", A),
} } }
local function cross(to)
  Map.current, Map._announced = "FR_X", "FR_X"
  Map.load({}, game, to, { seamless = true })
end
local function framesUntil(song)
  for n = 0, 400 do
    if Audio._currentSong and Audio._currentSong.id == song then return n end
    Audio.update(1 / 60)
  end
end

playing(A)
cross("FR_Y")
eq(Audio._currentSong.id, A, "the old town's song still plays as the border is crossed")
eq(Audio._fadeOut and Audio._fadeOut.nextSong, B, "the next town's song is queued behind the fade")
check(math.abs(framesUntil(B) - 128) <= 1, "on foot the fade lasts 128 frames")
eq(Audio._fadeIn, nil, "on foot the next song starts at full volume")

playing(A)
Player.biking = true
cross("FR_Y")
check(math.abs(framesUntil(B) - 64) <= 1, "on a bike the fade lasts 64 frames")
check(Audio._fadeIn ~= nil, "on a bike the next song fades in")
Player.biking = false

playing(A)
cross("FR_Z")
eq(Audio._fadeOut, nil, "a town with the same song does not fade")
playing(C)
cross("FR_Y")
eq(Audio._fadeOut, nil, "surf music carries across the border")
flags.hold = true
playing(A)
cross("FR_Y")
eq(Audio._fadeOut, nil, "FLAG_DONT_TRANSITION_MUSIC keeps the song")
flags.hold = false

playing(A)
Audio.fadeOutAndPlay(B, 8)
for _ = 1, 100 do Audio.update(1 / 60) end
local before = Audio._bgmSource.volume
local left = Audio.fadeOutMapMusic(2)
Audio.update(1 / 60)
check(Audio._bgmSource.volume <= before, "a door during a border fade does not bring the volume back up")
check(math.abs(left - 28) <= 1, "the warp waits for what is left of the fade")
eq(Audio._fadeOut.nextSong, nil, "the border's queued song is dropped by the warp")

T.finish("game3 map music fades (#3221)")
