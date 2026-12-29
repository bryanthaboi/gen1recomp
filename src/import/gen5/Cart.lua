-- English Black. Cart.paths drives extraction and cache readiness. See PROVENANCE.md.
local Nds = require("src.import.gen5.Nds")
local Narc = require("src.import.gen5.Narc")
local Binary = require("src.import.gen5.Binary")
local Cart = {}
Cart.__index = Cart
Cart.maxSpecies = 649
-- Inclusive ranges in wb_sound_data.sdat, excluding the END markers.
Cart.soundProfile = {
  name="Black", lastSong=1177, firstJingle=1300, lastJingle=1330,
  firstEffect=1350, lastEffect=2074, roadSong=1037, lowHpSong=1146,
}
Cart.linearPan = true
Cart.sound = "wb_sound_data.sdat"
Cart.menuTables = "menu_tables"
Cart.paths = {
  "a/0/0/2", "a/0/0/3", "a/0/2/3", -- interface, field messages, fonts
  "a/0/2/6", "a/1/3/4", "a/2/2/5", "a/2/2/6", "a/1/6/0", "a/1/6/4", "a/1/7/0", -- opening and introduction
  "a/0/3/5", "a/0/3/1", "a/0/2/7", -- Continue, trainer icons, options
  "a/0/8/8", "a/1/5/9", "a/0/9/2", "a/0/9/9", -- Bag, Pokédex, trainers, battle Bag
  "a/0/0/6", "a/0/5/7", -- ball particles and scripted field movements
  "a/1/5/1", "a/1/6/1", -- seasonal titles and Nuvema flyover captions
  "a/1/1/5", "a/1/9/6", -- field item presentations and save panel
  "a/1/8/0", -- trainer portraits for the rival VS cut-in
  "a/2/0/5", "a/1/1/8", "a/1/1/9", -- starter selection, keyboard
  "a/0/0/5", "a/0/5/0", "a/0/7/1", "a/0/8/3", "a/0/3/0", -- windows, clock, field menu, pre-C-Gear
  "a/0/0/7", "a/0/2/5", "a/0/7/6", "a/0/4/0", -- party icons, item art, battle menus
  "a/0/0/4", "a/0/1/1", "a/0/7/2", -- Pokémon, battle stages, trainers
  "a/0/7/3", "a/0/7/5", -- throwing poses and animated field effects
  "a/0/9/5", -- capture ball cells, frames and palette
  "a/0/6/1", -- time-of-day lighting tables
  "a/1/2/9", -- encounter screen capture models and skeletal animation
  "a/0/1/6", "a/0/1/7", "a/0/1/8", "a/0/2/1", -- species, growth, learnsets, moves
  "a/0/1/9", "a/0/2/4", -- evolutions and item records
  "a/0/9/3", "a/1/2/6", -- trainer teams, wild encounters
  "a/0/9/0", "a/0/9/1", -- trainer quote pairs and offsets
  "a/0/0/8", "a/0/1/4", "a/0/4/9", "a/1/2/5", -- maps, textures, actors, zone events
  "a/0/0/9", "a/0/1/2", "a/0/4/8", -- map matrices, zone headers, actor model table
  "a/1/7/6", "a/1/7/7", "a/2/2/9", "a/2/3/0", -- buildings
  Cart.menuTables, -- machine moves and menu graphics indices from the program
  Cart.sound,
}
-- Keep the existing Lua cache playable. Only the Battle Subway needs
-- the two extra archives, which are populated on the next ROM import.
Cart.optional = {"a/2/1/4", "a/2/1/5"}
local files = {}
Cart.files = {}
for _, paths in ipairs({Cart.paths, Cart.optional}) do
  for i, path in ipairs(paths) do
    local name = path == Cart.sound and path or path:gsub("/", "") .. ".narc"
    files[path] = "data/generated/nds/" .. name
    if paths==Cart.paths then Cart.files[i] = files[path] end
  end
end
function Cart.fileFor(path) return files[path] end

-- NARC and SDAT both declare their total byte length at offset 8.
-- Check this even when a completion marker survived a short write.
Cart.headerBytes = 16
function Cart.validHeader(path, header, size)
  if type(header) ~= "string" or #header < Cart.headerBytes then return false end
  local r = Binary.reader(header)
  local sound = path == Cart.sound
  return r.sub(0, 4) == (sound and "SDAT" or "NARC")
    and r.u32(8) == size and size >= (sound and 64 or 52)
    and r.u16(12) == (sound and 64 or 16) and r.u16(14) >= 3
end

function Cart.new(read)
  return setmetatable({read=read, archives={}}, Cart)
end

function Cart.open(data)
  local file = Nds.open(data, "IRBO").file
  local tables
  return Cart.new(function(path)
    if path ~= Cart.menuTables then return file(path) end
    if not tables then tables = require("src.import.gen5.MenuTables").extract(data) end
    return tables
  end)
end

function Cart.cached()
  local fs = require("src.import.CacheFs")
  return Cart.new(function(path)
    local file = assert(files[path], "Unknown Black archive: " .. tostring(path))
    local bytes = fs.readActive(file)
    assert(Cart.validHeader(path, bytes, bytes and #bytes),
      "Missing or damaged Black data (" .. file .. "). Please re-import.")
    return bytes
  end)
end

function Cart:archive(path)
  if not self.archives[path] then self.archives[path] = Narc.open(self.read(path)) end
  return self.archives[path]
end

function Cart:member(path, index)
  return self:archive(path).member(index)
end

function Cart:readSound() return self.read(Cart.sound) end

return Cart
