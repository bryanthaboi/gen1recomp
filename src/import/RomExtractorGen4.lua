local Cart = require("src.import.gen4.Cart")
local Narc = require("src.import.gen5.Narc")
local GameVersion = require("src.core.GameVersion")
local Lighting = require("src.core.game4.field.Lighting")
local CacheFs = require("src.import.CacheFs")
local Extractor = {}
Extractor.__index = Extractor

function Extractor.new(data, manifest, progress, sha1)
  local info = GameVersion.info("heartgold")
  assert(#data == info.romSize and sha1 == info.sha1 and manifest.romSha1 == sha1
    and manifest.gameCode == "IPKE", "Expected a verified US HeartGold ROM")
  return setmetatable({cart = Cart.open(data), progress = progress}, Extractor)
end

function Extractor:run()
  local count, pending = 0, 0
  local function write(bytes)
    count = count + 1
    assert(CacheFs.write(Cart.files[count], bytes))
    self.progress(count, #Cart.files, "Importing HeartGold", count, #Cart.files)
    -- LuaJIT frees the archives late, and phones do this import.
    pending = pending + #bytes
    if pending > 8*1024*1024 then collectgarbage(); pending = 0 end
  end
  for _, path in ipairs(Cart.paths) do
    local bytes = self.cart.read(path)
    -- Validate before writing. The importer publishes the cache marker last.
    local archive = Narc.open(bytes)
    archive.member(archive.count - 1)
    write(bytes)
  end
  for _, path in ipairs(Cart.lights) do
    local bytes = self.cart.read(path)
    Lighting.parse(bytes)
    write(bytes)
  end
  local sound = self.cart:readSound()
  assert(sound:sub(1, 4) == "SDAT", "Missing HeartGold sound archive")
  write(sound)
  write(self.cart:readPhoneBook())
  local tutors = self.cart.read(Cart.tutors)
  assert(#tutors % 8 == 0 and #tutors >= 493*8, "Missing HeartGold tutor moves")
  write(tutors)
  local babies = self.cart.read(Cart.babies)
  assert(#babies % 2 == 0 and #babies >= 494*2, "Missing HeartGold Egg species")
  write(babies)
  write(self.cart.read(Cart.azalea))
  assert(count == #Cart.files, "Incomplete HeartGold import")
  self.cart = nil
end

return Extractor
