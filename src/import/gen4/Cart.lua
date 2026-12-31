-- HeartGold and SoulSilver. The reader can be backed by the verified cartridge at
-- import or by its individual Nitro archives in the private cache at runtime.
local Nds = require("src.import.gen5.Nds")
local Narc = require("src.import.gen5.Narc")
local AzaleaRoutes = require("src.import.gen4.AzaleaRoutes")
local Tables = require("src.import.gen4.Tables")
local TrainerAI = require("src.import.gen4.TrainerAI")
local GameVersion = require("src.core.GameVersion")
local Species = require("src.core.game4.Species")
local ItemList = require("src.core.game4.ItemList")
local MoveList = require("src.core.game4.MoveList")
local Cart = {}
Cart.__index = Cart
Cart.VERSION_CODES = {heartgold = "IPKE", soulsilver = "IPGE"}

function Cart.defaultVersion()
  local version = GameVersion.get()
  return Cart.VERSION_CODES[version] and version or "heartgold"
end

function Cart.normalizeVersion(version)
  if version == nil then return Cart.defaultVersion() end
  assert(Cart.VERSION_CODES[version], "Unsupported Gen 4 version: " .. tostring(version))
  return version
end

function Cart.labelFor(version)
  return GameVersion.info(Cart.normalizeVersion(version)).label
end

-- Both cartridges carry both encounter tables. The field script version
-- number also identifies the origin of a Pokémon traded between editions.
function Cart.encounterArchive(cart)
  return cart and cart.version == "soulsilver" and "a/1/3/6" or "a/0/3/7"
end

function Cart.gameVersionId(cart)
  return cart and cart.version == "soulsilver" and 8 or 7
end

-- Not a cartridge path: small loose files and tables of the program, packed
-- as one archive.
Cart.tables = "tables"
-- Only game data is imported. Neither DS executable, overlays, nor the
-- original ROM are needed by the Lua game. Tables that the cartridge keeps
-- beside its code are copied out at import (see Tables.lua, AzaleaRoutes.lua).
Cart.paths = {
  "a/0/0/2", "a/0/0/3", "a/0/0/4", "a/0/0/5", "a/0/1/1", -- battle
  "a/0/2/7", "a/0/4/6", -- messages and title
  "a/0/3/2", "a/0/3/3", "a/0/3/7", -- zone events, learnsets, encounters
  "a/0/4/0", "a/0/4/1", "a/0/4/2", "a/0/4/4", -- buildings, matrix, areas, textures
  "a/0/6/5", "a/0/7/0", "a/0/8/1", "a/1/4/8", -- land, props, actors, rooms
  "a/1/0/6", "a/1/0/7", "a/1/0/8", -- field prop animations, outdoor and indoor model lists
  "a/1/3/9", "a/1/4/0", -- indexed field frames and terrain texture transforms
  "a/0/1/4", "a/0/1/6", "a/0/3/8", "a/1/6/3", -- menu, fonts, frames, area banners
  "a/0/1/5", "a/0/2/1", -- field Bag, party
  "a/0/8/2", "a/1/2/0", "a/1/5/2", "a/0/7/2", "a/0/4/9", -- starter, intro, prompts, options
  "a/0/0/7", "a/0/0/8", "a/0/7/7", "a/0/7/1", "a/0/2/0", -- battle UI
  "a/0/1/2", "a/0/3/1", "a/0/3/9", -- field scripts, name entry, status icons
  "a/0/1/9", "a/0/0/6", -- Pokémon storage, trainer backs
  "a/0/5/5", "a/0/5/6", "a/0/5/8", "a/0/5/7", "a/1/3/1", -- trainers
  "a/0/3/4", "a/0/1/7", "a/0/1/8", "a/0/6/0", -- evolutions, items, marts
  "a/0/6/8", "a/1/3/8", "a/1/4/3", "a/1/4/4", "a/1/4/6", -- Pokédex and Pokégear
  "a/1/1/2", "a/2/1/8", -- NPC trades and Apricorn Box
  "a/2/2/0", "a/2/2/1", "a/2/2/2", "a/2/3/1", -- follower events
  "a/2/3/6", "a/1/0/3", -- number entry and actor emotions
  "a/0/1/0", "a/0/2/9", "a/0/9/6", "a/0/6/1", -- move and effect scripts, particle banks
  "a/1/8/0", "a/0/9/0", "a/1/1/4", -- entry poses, motion scripts and shadows
  "a/0/9/5", -- ball release and capture effects
  "a/2/6/2", -- opening movie artwork and animations
  "a/1/6/5", -- selection box frames
  "a/1/1/5", "a/1/1/6", "a/2/3/7", -- Egg hatching: scene, shell particles, buttons
  "a/2/2/9", "a/2/5/2", -- Egg moves, Headbutt trees and Pokémon
  "a/1/3/4", "a/0/9/3", -- field move effects and the banner before them
  "a/1/4/7", "a/2/5/3", -- Pokégear radio tuner, per-map Rock Smash item tables
  -- Everything else in the archives, so that no later feature needs a new
  -- import. The names are what the game's code opens them for.
  "a/1/8/5", "a/0/8/7", -- Poké Balls, seal capsules, capsule editor
  "a/0/0/0", "a/0/0/1", "a/0/3/0", "a/0/0/9", "a/0/2/2", "a/0/2/3", "a/0/2/4",
  "a/0/2/5", "a/1/1/7", "a/1/6/4", -- battle messages, move sequences and particles
  "a/1/0/9", "a/0/5/9", "a/1/0/4", "a/1/1/8", -- Gym Leader and linked battle entries
  "a/1/3/6", -- SoulSilver encounters
  "a/0/4/3", "a/0/6/3", "a/0/9/2", "a/1/4/1", "a/1/7/5", -- area props, weather, followers, sprites
  "a/1/7/4", "a/1/5/0", -- tower, Rocket and wing scenes, title cards of dungeons
  "a/2/4/3", "a/2/4/4", "a/2/4/5", "a/2/6/3", -- Ho-Oh, Lugia and Arceus films, credits
  "a/2/3/3", "a/2/3/8", "a/2/4/6", "a/2/5/5", -- Magnet Train, ship, Fuchsia walls, Viridian floor
  "a/1/0/1", "a/0/9/7", "a/1/2/6", -- Hall of Fame, its viewer, certificates
  "pbr/pokegra.narc", "pbr/otherpoke.narc", -- Diamond and Pearl pictures, which dress-up shows
  "a/2/6/4", "a/1/7/2", "a/2/3/9", -- Voltorb Flip, Alph puzzles, Unown Report
  "a/2/5/4", "a/1/7/1", "a/2/6/1", -- photos, album, viewfinder
  "a/2/3/0", "a/1/6/6", "a/2/2/3", -- Safari encounters, area editor, objects
  "a/1/7/3", "a/1/2/5", -- Bug Contest swap, catching show
  "a/0/6/6", "a/2/1/6", "a/0/7/9", "a/2/5/0", "a/1/1/0", "a/0/2/6", -- Berries, mail, relearner, dress-up
  "a/0/6/9", "a/2/0/8", "a/0/7/4", "a/2/1/4", "a/0/7/5", "a/1/3/3", -- footprints, Pokédex lists
  "a/0/3/5", "a/0/3/6", "a/1/5/1", "a/1/9/0", "a/0/9/1", -- letters, icons, box list, code entry
  "a/0/7/6", "a/2/1/2", "a/0/7/8", -- easy chat, its password list, chat drawing
  "a/1/4/5", "a/2/4/2", "a/2/5/1", "a/2/6/0", -- Pokégear settings, juice, dowsing, rankings
  "a/2/0/2", "a/2/0/3", "a/2/0/4", "a/1/2/8", "a/1/2/9", -- Frontier trainers and Pokémon
  "a/1/8/2", "a/1/8/3", "a/1/8/4", "a/1/8/8", "a/2/0/5", -- Frontier scripts, rooms, cards
  "a/1/9/1", "a/1/7/9", "a/1/8/6", "a/0/8/4", -- recorder, record screens
  "a/1/6/9", "a/1/4/9", "a/1/5/3", "a/1/5/4", "a/1/6/0", "a/1/6/1", "a/1/6/2",
  "a/1/7/0", "a/1/7/7", "a/2/1/9", "a/2/4/1", "a/2/5/8", -- Pokéathlon: stats, course, results, medals
  "a/1/5/6", "a/1/6/7", "a/1/6/8", "a/1/7/8", "a/2/1/7", "a/2/2/4", "a/2/2/5",
  "a/2/2/6", "a/2/2/7", "a/2/3/2", "a/2/3/4", "a/2/3/5", "a/2/4/0", -- Pokéathlon: ten events
  "a/0/5/2", "a/1/1/3", "a/0/8/9", "a/2/4/7", "a/2/4/8", "a/2/4/9", "a/2/5/6",
  "a/2/5/7", -- main menu, trading, Pokéwalker
  "a/0/7/3", "a/0/8/5", "a/0/8/8", "a/0/9/8", "a/1/0/0", "a/1/1/9", "a/1/2/3",
  "a/1/7/6", "a/1/8/7", "a/1/8/9", "a/1/9/2", "a/1/9/3", "a/1/9/4", "a/1/9/5",
  "a/1/9/6", "a/1/9/7", "a/1/9/8", "a/1/9/9", "a/2/0/0", "a/2/0/1", "a/2/0/6",
  "a/2/0/7", "a/2/1/0", "a/2/1/1", "a/2/1/3", "a/2/1/5", "a/2/5/9", -- wireless and online rooms
  "a/0/1/3", "a/0/2/8", "a/0/4/5", "a/0/4/7", "a/0/4/8", "a/0/5/0", "a/0/5/1",
  "a/0/5/3", "a/0/5/4", "a/0/6/2", "a/0/6/4", "a/0/6/7", "a/0/8/0", "a/0/8/3",
  "a/0/8/6", "a/0/9/4", "a/0/9/9", "a/1/0/2", "a/1/0/5", "a/1/1/1", "a/1/2/1",
  "a/1/2/2", "a/1/2/4", "a/1/2/7", "a/1/3/0", "a/1/3/2", "a/1/3/5", "a/1/3/7",
  "a/1/4/2", "a/1/5/5", "a/1/5/7", "a/1/5/8", "a/1/5/9", "a/1/8/1", "a/2/0/9",
  "a/2/2/8", -- no known use
  Cart.tables,
}

-- Check both encounter tables and the small archives added since cache v3.
Cart.checked = {"a/0/3/7", "a/1/3/6", "a/1/0/8", "a/1/1/5", "a/1/1/6", "a/2/3/7",
  "a/2/2/9", "a/2/5/2", "a/1/3/4", "a/0/9/3", "a/1/4/7", "a/2/5/3", Cart.tables}

local files = {}
Cart.files = {}
local function include(path, name)
  files[path] = "data/generated/nds/" .. name
  Cart.files[#Cart.files + 1] = files[path]
end
for _, path in ipairs(Cart.paths) do
  include(path, path:gsub("%.narc$", ""):gsub("/", "") .. ".narc")
end

-- The area light tables are plain text files outside the NARCs.
Cart.lights = {"data/area00light.txt", "data/area01light.txt",
  "data/dun20_01light.txt", "data/dun20_02light.txt"}
for _, path in ipairs(Cart.lights) do
  include(path, path:match("[^/]+$"))
end

Cart.sound = "data/sound/gs_sound_data.sdat"
include(Cart.sound, "sound.sdat")
Cart.phoneBook = "tel/pmtel_book.dat"
include(Cart.phoneBook, "pmtel_book.dat")
-- Moves each species can learn from a tutor, eight bytes per species.
Cart.tutors = "fielddata/wazaoshie/waza_oshie.bin"
include(Cart.tutors, "waza_oshie.bin")
-- The species that hatches from each species' Egg, two bytes per species.
Cart.babies = "poketool/personal/pms.narc"
include(Cart.babies, "pms.bin")
-- Not a cartridge path: the table is read out of an overlay.
Cart.azalea = "azalea-routes"
include(Cart.azalea, "azalea-routes.bin")

-- Where the cache keeps a cartridge file.
function Cart.fileFor(path) return files[path] end

function Cart:readPhoneBook()
  return self.read(Cart.phoneBook)
end

function Cart:readSound()
  return self.read(Cart.sound)
end

-- A species' tutor moves as a set of bit numbers. Bit order follows the
-- cartridge's tutor list. The table starts at species 1.
function Cart:tutorBit(species, bit)
  local data = self.read(Cart.tutors)
  local byte = data:byte((species-1)*8+math.floor(bit/8)+1)
  return byte ~= nil and math.floor(byte/2^(bit%8))%2 == 1
end

function Cart:baby(species)
  if Species.added(species) then
    species = require("src.core.ds.FirstStage")(self, "a/0/3/4", species, Species.list(self), Species.LAST)
    if Species.added(species) then return species end
  end
  local low, high = self.read(Cart.babies):byte(species*2+1, species*2+2)
  return low+high*256
end

-- The moves a species can only get from a parent. The list is a row of move
-- ids after each species' own number plus 20000.
function Cart:eggMoves(species)
  if not self.eggs then
    local data, row = self:member("a/2/2/9", 0), nil
    self.eggs = {}
    for at = 1, #data-1, 2 do
      local low, high = data:byte(at, at+1)
      local value = low+high*256
      if value > 20000 then
        row = {}
        self.eggs[value-20000] = row
      elseif row then
        row[#row+1] = value
      end
    end
  end
  return self.eggs[species] or {}
end

-- Azalea Gym's stations and rides. Shared, so callers must not change it.
function Cart:azaleaRoutes()
  if not self.routes then
    local ok, routes = pcall(function() return AzaleaRoutes.decode(self.read(Cart.azalea)) end)
    if not ok then error("Missing " .. Cart.labelFor(self.version) .. " data. Please re-import.", 0) end
    self.routes = routes
  end
  return self.routes
end

-- A loose file of Tables.files, by its cartridge path.
function Cart:loose(path)
  return self:member(Cart.tables, assert(Tables.file(path), "Not an imported file"))
end

-- Bytes of a program table. The overlay is a number or "arm9", and the offset
-- counts from its start.
function Cart:tableAt(overlay, offset, size)
  local member, from = Tables.locate(overlay, offset, size, self.version)
  return self:member(Cart.tables, member):sub(from+1, from+size)
end

-- A table of Tables.names.
function Cart:table(name)
  local row = assert(Tables.names[name], "Unknown table")
  return self:tableAt(row[1], row[2], row[3])
end

-- The script trainers choose their moves with (see TrainerAI.lua). Shared, so
-- callers must not change it.
function Cart:trainerAI()
  self.ai = self.ai or TrainerAI.parse(self:table("ai.script"))
  return self.ai
end

function Cart.cached(version)
  local fs = require("src.import.CacheFs")
  -- Keep this cart on its own files across a change of active game.
  version = Cart.normalizeVersion(version)
  local prefix = GameVersion.cachePrefix(version)
  local message = "Missing " .. Cart.labelFor(version) .. " data. Please re-import."
  return Cart.new(function(path)
    return assert(fs.readAt(prefix .. assert(files[path])), message)
  end, version)
end

function Cart.new(read, version)
  version = Cart.normalizeVersion(version)
  return setmetatable({
    read = read, version = version, label = Cart.labelFor(version), gameCode = Cart.VERSION_CODES[version], archives = {},
  }, Cart)
end

function Cart.open(data, version)
  version = Cart.normalizeVersion(version)
  local file = Nds.open(data, Cart.VERSION_CODES[version]).file
  return Cart.new(function(path)
    if path == Cart.azalea then return AzaleaRoutes.extract(data) end
    if path == Cart.tables then return Tables.extract(data, file, version) end
    return file(path)
  end, version)
end

function Cart:archive(path)
  if not self.archives[path] then
    self.archives[path] = Narc.open(assert(self.read(path)))
  end
  return self.archives[path]
end

function Cart:member(path, index)
  local edited = self.edits and self.edits[path]
  return edited and edited[index] or self:archive(path).member(ItemList.member(path, MoveList.member(path, Species.member(path, index))))
end

return Cart
