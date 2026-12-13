local Assets = require("src.render.Assets")
local Art = require("src.import.gba.art")
local Blob = require("src.import.CacheBlob")
local Family = require("src.import.gba.family")
local Pack = require("src.import.gba.native_pack")
local Png = require("src.core.game3.indexed_png")

local Overrides = {}

local function override(file)
  local key = "assets/generated/gba/" .. file
  local path = Assets.resolve(key)
  if path ~= key then return path end
end

function Overrides.picture(rel, width, height, size)
  if not Assets.loader then return end
  local file, frameWidth = Art.picture(rel)
  if not file then return end
  if size then width, height = frameWidth, size / (4 * frameWidth) end
  local path = override(file)
  if not path then return end
  local w, h = Assets.pngSize(path)
  if w == width and h == height then
    local ok, data = pcall(love.image.newImageData, path)
    if ok and data:getFormat() == "rgba8" then return data end
  end
  print(("[game3] ignoring %s, expected %dx%d 8-bit PNG"):format(path, width, height))
end

local function loadSheet(cache, root, symbol, replacement)
  local dir = root .. "/map_tree/tilesets/" .. symbol .. "/"
  local meta = require("src.link.Json").decode(assert(cache:read(dir .. "meta.json")))
  local count = math.floor(meta.tiles_bytes / 32)
  local height = math.ceil(meta.tiles_bytes / 512) * 8
  local bytes
  if replacement then
    local w, h = Assets.pngSize(replacement)
    assert(w == 128 and h == height, replacement .. " needs 128x" .. height)
    bytes = assert(love.filesystem.read(replacement))
  else
    bytes = assert(cache:read(dir .. "tiles.png"))
  end
  assert(bytes:byte(26) == 3 and bytes:byte(29) == 0, "expected non-interlaced indexed PNG")
  local sheet = Png.decode(bytes, Blob.inflate)
  assert(sheet.w == 128 and sheet.h == height, "wrong tileset dimensions")
  local raw = {}
  for tile = 0, count - 1 do
    local start = math.floor(tile / 16) * 1024 + tile % 16 * 8
    for row = 0, 7 do
      for col = 1, 8, 2 do
        local i = start + row * 128 + col
        local a, b = sheet.index[i], sheet.index[i + 1]
        assert(a < 16 and b < 16, "tile palette index exceeds 15")
        raw[#raw + 1] = string.char(a + b * 16)
      end
    end
  end
  local mt = assert(cache:read(dir .. "metatiles.bin"))
  local attrs = assert(cache:read(dir .. "attributes.bin"))
  return { raw = table.concat(raw), count = count }, { data = mt, count = #mt / 16 },
    { data = attrs, count = #attrs / Family.active().attrBytes }
end

local function rebuild(cache, root, data, primary, secondary, a, b)
  local bundle = {}
  bundle.primaryTiles, bundle.primaryMt, bundle.primaryAttr = loadSheet(cache, root, primary, a)
  bundle.secondaryTiles, bundle.secondaryMt, bundle.secondaryAttr = loadSheet(cache, root, secondary, b)
  local base = assert(Pack.decodeIdx(data.idxBlob))
  local layers = { Pack.buildLayeredIdx(bundle, base.midIds) }
  local rgb = Pack.palsToRgb8(data.bgr)
  local images = {}
  for i, layer in ipairs(layers) do
    local rgba = Pack.bakeRgba(layer, rgb, { transparentZero = i ~= 1 })
    images[i] = love.image.newImageData(data.cols * 16, data.rows * 16, "rgba8", rgba)
  end
  data.idxBlob, data.overBlob = Pack.encodeIdx(layers[1]), Pack.encodeIdx(layers[2])
  for i, layer in ipairs(data.layers) do layer.data = images[i] end
end

function Overrides.pair(cache, root, data)
  if not Assets.loader then return end
  local names = cache:read(root .. "/native/" .. data.pair .. "/tilesets.txt")
  if not names then return end
  local primary, secondary = names:match("^(%w[%w_]*)\n(%w[%w_]*)\n")
  if not primary then return end
  local a = override("map_tree/tilesets/" .. primary .. "/tiles.png")
  local b = override("map_tree/tilesets/" .. secondary .. "/tiles.png")
  if a or b then
    local ok, err = pcall(rebuild, cache, root, data, primary, secondary, a, b)
    if not ok then print("[game3] ignoring tileset override for " .. data.pair .. ": " .. tostring(err)) end
    return ok
  end
end

return Overrides
