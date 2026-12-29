local Cart = require("src.import.gen5.Cart")
local Narc = require("src.import.gen5.Narc")
local GameVersion = require("src.core.GameVersion")
local CacheFs = require("src.import.CacheFs")
local Extractor = {}
Extractor.__index = Extractor

function Extractor.new(data, manifest, progress, sha1)
  local info = GameVersion.info("black")
  assert(#data == info.romSize and sha1 == info.sha1 and manifest.romSha1 == sha1
    and manifest.gameCode == "IRBO", "Expected a verified English Black ROM")
  return setmetatable({cart=Cart.open(data), progress=progress}, Extractor)
end

function Extractor:run()
  for i, path in ipairs(Cart.paths) do
    local bytes = self.cart.read(path)
    assert(Cart.validHeader(path, bytes, #bytes), "Invalid Black archive: " .. path)
    if path ~= Cart.sound then
      local archive = Narc.open(bytes)
      archive.member(0)
      archive.member(archive.count - 1)
    end
    assert(CacheFs.write(Cart.files[i], bytes))
    self.progress(i, #Cart.paths, "Importing Black", i, #Cart.paths)
  end
  self.cart = nil
end

return Extractor
