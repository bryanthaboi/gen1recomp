-- Cache only what Black's Lua host needs. The worker extracts its own game data.
local Nds = require("src.import.gen5.Nds")
local Narc = require("src.import.gen5.Narc")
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
Cart.paths = {
  "a/0/0/2", "a/0/0/3", "a/0/2/3", -- interface, field messages, fonts
  "a/0/3/5", -- single-screen title menu and Continue card
  "a/0/2/7", "a/0/8/3", -- RECOMP settings and buttons
  "a/0/0/7", "a/0/2/5", -- party icons and item art
  "a/0/1/6", "a/0/1/7", -- transfer species and growth data
  Cart.sound,
}
local files = {}
Cart.files = {}
for i, path in ipairs(Cart.paths) do
  local name = path == Cart.sound and path or path:gsub("/", "") .. ".narc"
  files[path] = "data/generated/nds/" .. name
  Cart.files[i] = files[path]
end
function Cart.fileFor(path) return files[path] end

function Cart.new(read)
  return setmetatable({read=read, archives={}}, Cart)
end

function Cart.open(data)
  return Cart.new(Nds.open(data, "IRBO").file)
end

function Cart.cached()
  local fs = require("src.import.CacheFs")
  return Cart.new(function(path)
    return assert(fs.readActive(assert(files[path])), "Missing Black data. Please re-import.")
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
