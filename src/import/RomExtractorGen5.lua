local Cart = require("src.import.gen5.Cart")
local GameVersion = require("src.core.GameVersion")
local CacheFs = require("src.import.CacheFs")
local Extractor = {}
Extractor.__index = Extractor

function Extractor.new(data, manifest, progress, sha1, version)
  version = version or "black"
  local code = Cart.gameCodeFor(version)
  local info = GameVersion.info(version)
  assert(type(data) == "string" and #data == info.romSize and sha1 == info.sha1
    and type(manifest) == "table" and manifest.romSha1 == sha1 and manifest.gameCode == code,
    "Expected a verified English " .. info.label .. " ROM")
  return setmetatable({cart=Cart.open(data, version), progress=progress, info=info}, Extractor)
end

function Extractor:run()
  local info = self.info
  local total = #Cart.importPaths
  for i, path in ipairs(Cart.importPaths) do
    -- The coroutine fallback yields between writes on the launcher thread.
    assert(CacheFs.prefix == info.cachePrefix, "Incorrect cache prefix for " .. info.label)
    local bytes = self.cart.read(path)
    assert(Cart.validHeader(path, bytes, #bytes), "Invalid " .. info.label .. " archive: " .. path)
    if path ~= Cart.sound then
      local archive = Cart.openArchive(path, bytes, info.id)
      archive.member(0)
      archive.member(archive.count - 1)
    end
    assert(CacheFs.write(assert(Cart.fileFor(path)), bytes))
    self.progress(i, total, "Importing " .. info.label, i, total)
  end
  self.cart = nil
end

return Extractor
