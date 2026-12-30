-- Only the last section needs SOULSILVER_ROM=/path/to/your.nds. All writes,
-- including the optional full import, go to the stub's in-memory filesystem.
love = require("tests.love_stub")
local T = require("tests.harness").suite("SoulSilver import")
local Cart = require("src.import.gen4.Cart")
local Tables = require("src.import.gen4.Tables")
local CacheFs = require("src.import.CacheFs")
local Contract = require("src.import.CacheContract")
local Extractor = require("src.import.RomExtractorGen4")
local GameVersion = require("src.core.GameVersion")
local version, other = "soulsilver", "heartgold"
local info = GameVersion.info(version)
local function read(path)
  local f = assert(io.open(path, "rb"))
  local bytes = f:read("*a")
  f:close()
  return bytes
end
love.filesystem.write(info.manifest, read(info.manifest))
local manifest = require("src.import.RomManifest").decode(version)
T.eq(manifest.gameCode, "IPGE", "English cartridge code")
T.eq(manifest.romSize, 128*1024*1024, "untrimmed cartridge size")
T.eq(GameVersion.forSha1(manifest.romSha1), version, "digest resolves to SoulSilver")
T.raises(function() Cart.normalizeVersion("silver") end, "Unsupported", "Gen 2 is a different engine")
T.raises(function() Cart.open((" "):rep(12) .. "IPKE" .. (" "):rep(496), version) end,
  "unexpected NDS game code", "wrong game cannot supply the files")
T.raises(function() Extractor.new("short", manifest, nil, info.sha1, version) end,
  "SoulSilver", "reject a truncated import")

-- The two shifted overlays must use the same bounds at import and at lookup.
for _, row in ipairs({{18,0x13DF0,0x2770},{60,0x5514,0xA4C}}) do
  local id, start, size = unpack(row)
  local member, offset = Tables.locate(id, start, size, version)
  T.eq(offset, 0, "offset for overlay " .. id)
  T.eq(Tables.blocksFor(version)[member+1-#Tables.files][1], id, "archive member for overlay " .. id)
  T.eq(Tables.offset(id, 0x21E5900+start, version), start, "first pointer for overlay " .. id)
  T.raises(function() Tables.locate(id, start, size+1, version) end, "Outside", "bounds for overlay " .. id)
  T.raises(function() Tables.locate(id, start, 1, other) end, "Outside", "HeartGold bounds unchanged")
end

local saved, prefix = GameVersion.get(), CacheFs.prefix
local small = require("tests.gen4.support.heartgold_tables")()
local function fill(id)
  CacheFs.prefix = GameVersion.cachePrefix(id)
  for _, path in ipairs(Contract.requiredFilesFor(id)) do
    assert(CacheFs.write(path, small[path] or id))
  end
end
fill(other)
T.check(Contract.publish(other), "HeartGold is installed")
T.check(not Contract.isReady(version), "HeartGold alone cannot enable SoulSilver")
fill(version)
T.check(not Contract.isReady(version), "files without a marker are incomplete")
assert(CacheFs.write(Contract.MARKER_PATH, Contract.markerFor(other)))
T.check(not Contract.isReady(version), "HeartGold's marker cannot publish SoulSilver")
T.check(Contract.publish(version) and Contract.isReady(version), "publish a complete cache")
T.eq(Contract.readMarker(version), "rom-cache-v2-soulsilver:" .. info.sha1, "versioned marker")
T.eq(Contract.inspect(version, CacheFs).prefix, info.cachePrefix, "launcher sees SoulSilver")

GameVersion.set(version)
local cart = Cart.cached()
T.eq(cart.gameCode, "IPGE", "default cart follows active game")
T.eq(cart.label, "SoulSilver", "SoulSilver diagnostics use the selected edition")
GameVersion.set(other)
CacheFs.prefix = GameVersion.cachePrefix(other)
T.eq(Cart.cached().label, "HeartGold", "HeartGold diagnostics keep their own edition")
T.eq(cart:readPhoneBook(), version, "switching games keeps an existing cart on its own files")
T.eq(Cart.cached(version):readPhoneBook(), version, "explicit cache reads ignore the active game")
T.eq(Cart.cached():readPhoneBook(), other, "HeartGold uses its own files")
local bad = info.cachePrefix .. Cart.fileFor("a/1/3/6")
love.filesystem.write(bad, "truncated")
T.check(not Contract.isReady(version) and not Contract.inspect(version, CacheFs),
  "both readiness checks reject damaged encounters")
T.check(not Contract.publish(version) and not Contract.readMarker(version), "failed publish withdraws the marker")
T.check(Contract.isReady(other), "HeartGold stays playable")
T.eq(CacheFs.prefix, GameVersion.cachePrefix(other), "the caller's prefix is preserved")

local path = os.getenv("SOULSILVER_ROM")
if path and path ~= "" then
  local data, count = read(path), 0
  T.raises(function() Extractor.new(data, manifest, nil, GameVersion.info(other).sha1, version) end,
    "SoulSilver", "reject a mismatched digest")
  T.raises(function() Extractor.new(data, {romSha1=info.sha1, gameCode="IPKE"}, nil, info.sha1, version) end,
    "SoulSilver", "reject a mismatched manifest")
  CacheFs.prefix = info.cachePrefix
  for _, file in ipairs(Cart.files) do CacheFs.remove(file) end
  Extractor.new(data, manifest, function(i, total, label)
    assert(i == count+1 and total == #Cart.files and label == "Importing SoulSilver")
    count = i
  end, info.sha1, version):run()
  T.eq(count, 277, "all files imported")
  T.check(Contract.publish(version) and Contract.isReady(version), "fresh cache is playable")
  local imported = Cart.cached(version)
  for _, archive in ipairs(Cart.paths) do
    local bank = imported:archive(archive)
    for i = 0, bank.count-1 do bank.member(i) end
  end
  for name, row in pairs(Tables.names) do T.eq(#imported:table(name), row[3], "table " .. name) end
  T.eq(imported:table("house.default"):byte(7), 8, "Trainer House origin")
end
GameVersion.set(saved)
CacheFs.prefix = prefix
T.finish()
