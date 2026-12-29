-- Indexed GBA metatile layers.
-- pret DrawMetatile (field_camera.c): bottom entries 0–3, top 4–7.
-- Layer type picks which BG gets each half:
--   NORMAL  → bottom BG1 (under sprites), top BG2 (covers sprites)
--   COVERED → bottom BG3, top BG1 (both under sprites)
--   SPLIT   → bottom BG3, top BG2 (covers sprites)

local Tileset = require("src.import.gba.tileset")
local Family = require("src.import.gba.family")

local Metatile = {}

Metatile.LAYER_NORMAL = 0
Metatile.LAYER_COVERED = 1
Metatile.LAYER_SPLIT = 2

local function flip_coords(x, y, hflip, vflip)
  if hflip then x = 7 - x end
  if vflip then y = 7 - y end
  return x, y
end

-- pokefirered/include/global.fieldmap.h:32, pokeemerald/include/global.fieldmap.h:40
function Metatile.layerType(bundle, mid)
  local F = Family.active()
  local nPri = F.numPrimaryMetatiles
  local attrs
  if mid < nPri then
    attrs = bundle.primaryAttr
  else
    attrs = bundle.secondaryAttr
  end
  if not attrs then return Metatile.LAYER_NORMAL end
  local _, w = Tileset.attrOf(attrs, mid, mid < nPri and nil or nPri)
  return F.layerOf(w)
end

--- Blit one metatile half (layer 0=bottom, 1=top) into idxBuf.
-- Top: colorIndex 0 leaves dest unchanged. Bottom: colorIndex 0 writes 0.
local function blit_layer(bundle, entries, layer, idxBuf)
  local isTop = layer == 1
  local nPriTiles = Family.active().numPrimaryTiles
  for slot = 0, 3 do
    local e = entries[layer * 4 + slot + 1]
    local tid = e % 1024
    local hflip = math.floor(e / 1024) % 2 == 1
    local vflip = math.floor(e / 2048) % 2 == 1
    local palSlot = math.floor(e / 4096) % 16
    local tiles
    local localTid = tid
    if tid < nPriTiles then
      tiles = bundle.primaryTiles
    else
      tiles = bundle.secondaryTiles
      localTid = tid - nPriTiles
    end
    if localTid >= 0 and localTid < (tiles.count or 0) then
      local ox = (slot % 2) * 8
      local oy = math.floor(slot / 2) * 8
      for y = 0, 7 do
        for x = 0, 7 do
          local sx, sy = flip_coords(x, y, hflip, vflip)
          local colorIndex = Tileset.tileIndex(tiles, localTid, sx, sy)
          local di = (oy + y) * 16 + (ox + x) + 1
          if isTop then
            if colorIndex ~= 0 then
              idxBuf[di] = (palSlot % 16) * 16 + (colorIndex % 16)
            end
          elseif colorIndex == 0 then
            idxBuf[di] = 0
          else
            idxBuf[di] = (palSlot % 16) * 16 + (colorIndex % 16)
          end
        end
      end
    end
  end
end

local function empty_idx()
  local idxBuf = {}
  for i = 1, 256 do idxBuf[i] = 0 end
  return idxBuf
end

--- Bottom half only (entries 0–3).
function Metatile.compositeIndexedBottom(bundle, mid)
  local entries = Tileset.metatileEntries(bundle.primaryMt, bundle.secondaryMt, mid)
  local idxBuf = empty_idx()
  if not entries then return idxBuf end
  blit_layer(bundle, entries, 0, idxBuf)
  return idxBuf
end

--- Top half only (entries 4–7). Transparent (0) where colorIndex 0.
function Metatile.compositeIndexedTop(bundle, mid)
  local entries = Tileset.metatileEntries(bundle.primaryMt, bundle.secondaryMt, mid)
  local idxBuf = empty_idx()
  if not entries then return idxBuf end
  blit_layer(bundle, entries, 1, idxBuf)
  return idxBuf
end

--- Pixels drawn under object sprites (BG3 + BG1).
-- COVERED: bottom+top. NORMAL/SPLIT: bottom only.
function Metatile.compositeIndexedUnder(bundle, mid)
  local idxBuf = Metatile.compositeIndexedBottom(bundle, mid)
  if Metatile.layerType(bundle, mid) == Metatile.LAYER_COVERED then
    local top = Metatile.compositeIndexedTop(bundle, mid)
    for i = 1, 256 do
      local t = top[i]
      if t and t ~= 0 then idxBuf[i] = t end
    end
  end
  return idxBuf
end

--- Pixels drawn over object sprites (BG2). NORMAL/SPLIT top; COVERED empty.
function Metatile.compositeIndexedOver(bundle, mid)
  local lt = Metatile.layerType(bundle, mid)
  if lt == Metatile.LAYER_COVERED then
    return empty_idx()
  end
  return Metatile.compositeIndexedTop(bundle, mid)
end

-- pokeemerald/src/field_camera.c:245
function Metatile.compositeIndexedMiddle(bundle, mid)
  local lt = Metatile.layerType(bundle, mid)
  if lt == Metatile.LAYER_NORMAL then
    return Metatile.compositeIndexedBottom(bundle, mid)
  elseif lt == Metatile.LAYER_COVERED then
    return Metatile.compositeIndexedTop(bundle, mid)
  end
  return empty_idx()
end

--- Flat composite (bottom then top).
function Metatile.compositeIndexed(bundle, mid)
  local entries = Tileset.metatileEntries(bundle.primaryMt, bundle.secondaryMt, mid)
  local idxBuf = empty_idx()
  if not entries then return idxBuf end
  blit_layer(bundle, entries, 0, idxBuf)
  blit_layer(bundle, entries, 1, idxBuf)
  return idxBuf
end

return Metatile
