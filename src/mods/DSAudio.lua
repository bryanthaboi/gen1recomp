local DSHost = require("src.mods.DSHost")
local Runtime = require("src.mods.Runtime")
local DSSong = require("src.mods.DSSong")
local DSAudio = {}

local function owner(audio)
  local game = DSHost.game()
  return game and game.audio == audio and game or nil
end

DSAudio.owner = owner

local first = 100000

function DSAudio.number(game, kind, key)
  if type(key) ~= "string" then return key end
  local list = game and game.data and game.data[kind]
  if not (list and list[key]) then return tonumber(key) end
  if tonumber(key) then return tonumber(key) end
  local cues = game.modCues or { names = {}, numbers = {} }
  game.modCues = cues
  if not cues.numbers[key] then
    cues.names[#cues.names + 1] = key
    cues.numbers[key] = first + #cues.names
  end
  return cues.numbers[key]
end

function DSAudio.own(id) return type(id) == "number" and id > first end

local function named(game, id)
  return DSAudio.own(id) and game.modCues and game.modCues.names[id - first] or id
end

function DSAudio.sequence(audio, kind, id, build, ...)
  local game = owner(audio)
  local list = game and game.data[kind]
  local record = list and list[tostring(named(game, id))]
  if record then
    local copy = { file = record.file, loopFile = record.loopFile, once = kind == "sfx" }
    local ok, song = pcall(DSSong.new, copy, require("src.core.game4.audio.Sequence").rate)
    if ok then
      song.scale = kind == "music" and 0.5 or 0.85
      return song
    end
    require("src.core.Logger").error("mod sound %s could not be opened: %s", tostring(record.file), tostring(song))
    if DSAudio.own(id) then error(song, 0) end
  end
  return build(audio.archive, id, ...)
end

function DSAudio.cry(audio, species)
  local game = owner(audio)
  local list = game and game.data.cries
  local id = list and require("src.mods.DSRecords").id(species, "species", game.mods.generation, game.data)
  local record = id and list[id]
  if record and record.file then
    local ok, bytes, rate = pcall(DSSong.cry, record.file)
    if ok then return bytes, rate end
    require("src.core.Logger").error("mod cry %s could not be opened: %s", record.file, tostring(bytes))
  elseif record and record.base then
    species = require("src.mods.DSRecords").number(record.base, "species", game.mods.generation, game.data) or species
  end
  return audio.archive:cry(require("src.core.game" .. (game and game.mods.generation or 4) .. ".Species").base(species))
end

local function battle(game)
  local b = game.battle
  if type(b) == "table" and (game.mode == nil or game.mode == "battle") and (b.foe or b.trainer) then
    return b.trainer and "trainer" or "wild"
  end
end

local function reason(game, map)
  if battle(game) then return "battle" end
  return type(map) == "number" and map < 1000 and "map" or "direct"
end

function DSAudio.song(game, map)
  local songs = game and game.cart and game.cart.words and game.cart.words.mapSongs
  return songs and DSAudio.number(game, "music", songs[map])
end

function DSAudio.select(audio, id, map)
  local game = owner(audio)
  if not (game and Runtime.wantsHook("music.select")) then return id end
  local kind, travel = battle(game), game.player and game.player.travel
  local song = Runtime.call("music.select", function(chosen) return chosen end, named(game, id), {
    reason = reason(game, map), mapId = game.player and game.player.map, mapSong = named(game, audio.id),
    onBike = travel == "bike", surfing = travel == "surf", kind = kind, battleKind = kind })
  return DSAudio.number(game, "music", song)
end

function DSAudio.started(audio, song, previous, map)
  local game = owner(audio)
  if not (game and Runtime.wants("music.started")) then return end
  Runtime.emit("music.started", { song = named(game, song), previous = named(game, previous), chip = false, reason = reason(game, map) })
end

function DSAudio.stopped(audio, song)
  local game = song and owner(audio)
  if game and Runtime.wants("music.stopped") then
    Runtime.emit("music.stopped", { song = named(game, song) })
  end
end

function DSAudio.volume(audio, volume)
  local game = owner(audio)
  if not (game and Runtime.wantsHook("music.volume")) then return volume end
  local p = game.player or {}
  local value = tonumber((Runtime.call("music.volume", function(v) return v end, volume, {
    song = named(game, audio.id), mapSong = named(game, audio.id), mapId = p.map, x = p.x, y = p.z or p.y,
    onBike = p.travel == "bike", surfing = p.travel == "surf", fading = audio.ramp ~= nil,
    optionScale = audio.musicGain })))
  return value and math.max(0, value) or volume
end

function DSAudio.wrapped(audio) return owner(audio) and Runtime.wantsHook("music.volume") end

function DSAudio.played(audio, kind, name, species)
  local game = owner(audio)
  if game and Runtime.wants("sound.played") then
    if species then
      name = require("src.mods.DSRecords").id(species, "species", game.mods.generation, game.data)
    end
    Runtime.emit("sound.played", { kind = kind, name = named(game, name), species = species })
  end
end

return DSAudio
