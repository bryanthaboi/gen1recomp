local Cache = require("tests.game3_cache")
local root = Cache.mount("firered", "meta.json")
if not root then print("[skip] " .. tostring(Cache.reason)) os.exit(0) end

local cache = Cache.cache(root)
local function read(path)
  return (assert(cache:read(path), path))
end

local sheet = "map_tree/tilesets/gTileset_PalletTown/tiles.png"
local bytes = read(sheet)
assert(bytes:byte(26) == 3)
local header = require("src.link.Json").decode(read("map_tree/maps/PalletTown/header.json"))
assert(header.primaryTileset == "gTileset_General" and header.secondaryTileset == "gTileset_PalletTown")
assert(header.events.objects and header.width > 0)
for _, file in ipairs({ "trainers/front/professor_oak.png", "pokemon/front/bulbasaur.png",
    "pokemon/back/charizard.png", "ow/red_normal.png" }) do
  assert(read(file):byte(26) == 3, file)
end
assert(#read("audio/songs/mus_pallet.bin") > 0)

local modPath = "mods/test/overrides/gba/" .. sheet
local Assets = require("src.render.Assets")
Assets.loader = {
  overrideOrder = function() return { { path = "mods/test" } } end,
  derivedPath = function() end,
}
love = {
  filesystem = {
    getInfo = function(path) if path == modPath then return {} end end,
    read = function(path) assert(path == modPath) return bytes end,
  },
  image = { newImageData = function(_, _, _, rgba) return rgba end },
}
local Pack = require("src.import.gba.native_pack")
local pair = "native/pallet_outdoor/"
local original = read(pair .. "mids.idx")
local over = read(pair .. "mids_over.idx")
local data = { pair = "pallet_outdoor", idxBlob = original, overBlob = over,
  bgr = assert(Pack.decodePalettes(read(pair .. "palettes.bin"))), layers = { {}, {}, {} },
  cols = 16, rows = Pack.decodeIdx(original).atlasRows }
local Overrides = require("src.core.game3.art_overrides")
assert(Overrides.pair(cache, "data/generated/gba", data))
assert(data.idxBlob == original and data.overBlob == over, "unchanged sheet changed the pair")
local png = require("src.core.game3.indexed_png").decode(bytes, require("src.import.CacheBlob").inflate)
local K = require("src.import.gba.rse.boot_gfx")
for i = 1, #png.index do png.index[i] = 1 end
bytes = K.encodeIndexed(png.w, png.h, png.index, {}, false)
assert(Overrides.pair(cache, "data/generated/gba", data))
assert(data.idxBlob ~= original or data.overBlob ~= over, "mod sheet did not replace the tiles")
local changed = data.idxBlob
bytes = K.encodeIndexed(1, 1, { 1 }, {}, false)
assert(Overrides.pair(cache, "data/generated/gba", data) == false and data.idxBlob == changed)
assert(read(pair .. "mids.idx") == original)
print("PASS readable cache, indexed round trip, replacement and size rejection")
