local DSHost = require("src.mods.DSHost")
local Runtime = require("src.mods.Runtime")
local DSAudio = {}

local function owner(audio)
  local game = DSHost.game()
  return game and game.audio == audio and game or nil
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

function DSAudio.select(audio, id, map)
  local game = owner(audio)
  if not (game and Runtime.wantsHook("music.select")) then return id end
  local kind, travel = battle(game), game.player and game.player.travel
  local song = Runtime.call("music.select", function(chosen) return chosen end, id, {
    reason = reason(game, map), mapId = game.player and game.player.map, mapSong = audio.id,
    onBike = travel == "bike", surfing = travel == "surf", kind = kind, battleKind = kind })
  return song
end

function DSAudio.started(audio, song, previous, map)
  local game = owner(audio)
  if not (game and Runtime.wants("music.started")) then return end
  Runtime.emit("music.started", { song = song, previous = previous, chip = false, reason = reason(game, map) })
end

function DSAudio.stopped(audio, song)
  if song and owner(audio) and Runtime.wants("music.stopped") then
    Runtime.emit("music.stopped", { song = song })
  end
end

function DSAudio.volume(audio, volume)
  local game = owner(audio)
  if not (game and Runtime.wantsHook("music.volume")) then return volume end
  local p = game.player or {}
  local value = tonumber((Runtime.call("music.volume", function(v) return v end, volume, {
    song = audio.id, mapSong = audio.id, mapId = p.map, x = p.x, y = p.z or p.y,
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
    Runtime.emit("sound.played", { kind = kind, name = name, species = species })
  end
end

return DSAudio
