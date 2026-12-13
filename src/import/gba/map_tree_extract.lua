local MapTree = require("src.import.gba.map_tree")
local Lz77 = require("src.import.gba.lz77")
local Canon = require("src.import.canonical_json")
local Family = require("src.import.gba.family")

local MapTreeExtract = {}

MapTreeExtract.ROOT = "data/generated/gba/map_tree"

MapTreeExtract.REQUIRED = { "map_tree/census.json" }

local function bytes_to_string(bytes)
  if type(bytes) == "string" then return bytes end
  local n = bytes._len or #bytes
  local s = {}
  if bytes._ffi then
    for i = 1, n do
      s[i] = string.char(bytes._ffi[i - 1] or 0)
    end
  else
    for i = 1, n do
      s[i] = string.char(bytes[i] or 0)
    end
  end
  return table.concat(s)
end

local function rom_blob(rom, ptr, nbytes)
  local off = rom:ptrOffset(ptr)
  if not off or not nbytes or nbytes < 1 then return nil end
  if rom.readString then
    return rom:readString(off, nbytes)
  end
  local bytes = rom:readBytes(off, nbytes)
  local s = {}
  for i = 1, #bytes do
    s[i] = string.char(bytes[i])
  end
  return table.concat(s)
end

local function write_json(cache, rel, obj)
  cache:write(rel, Canon.encode(obj, true) .. "\n")
end

local function simplify_events(ev)
  if not ev then
    return { objects = {}, warps = {}, bgEvents = {}, coordEvents = {} }
  end
  local function slim_obj(o)
    local t = o.cloneTarget
    if t then
      return {
        localId = o.localId,
        graphicsId = o.graphicsId,
        kind = o.kind,
        x = o.x,
        y = o.y,
        targetLocalId = t.localId,
        targetMapNum = t.mapNum,
        targetMapGroup = t.mapGroup,
        flag = o.flag,
      }
    end
    return {
      localId = o.localId,
      graphicsId = o.graphicsId,
      x = o.x,
      y = o.y,
      elevation = o.elevation,
      movementType = o.movementType,
      movement = o.movement,
      range = o.range,
      scriptKey = o.scriptKey,
      flag = o.flag,
      berryTreeId = o.berryTreeId,
    }
  end
  local objects = {}
  for _, o in ipairs(ev.objects or {}) do
    objects[#objects + 1] = slim_obj(o)
  end
  local warps = {}
  for _, w in ipairs(ev.warps or {}) do
    warps[#warps + 1] = {
      x = w.x,
      y = w.y,
      destMap = w.destMap,
      destWarp = w.destWarp,
      mapGroup = w.mapGroup,
      mapNum = w.mapNum,
    }
  end
  local bgs = {}
  for _, b in ipairs(ev.bgEvents or {}) do
    bgs[#bgs + 1] = {
      type = b.type,
      x = b.x,
      y = b.y,
      elevation = b.elevation,
      kind = b.kind,
      scriptKey = b.scriptKey,
      item = b.item,
      hiddenItemId = b.hiddenItemId,
      quantity = b.quantity,
      underfoot = b.underfoot,
      flag = b.flag,
      secretBaseId = b.secretBaseId,
    }
  end
  local coords = {}
  for _, c in ipairs(ev.coordEvents or {}) do
    coords[#coords + 1] = {
      x = c.x,
      y = c.y,
      elevation = c.elevation,
      var = c.var,
      value = c.value,
      scriptKey = c.scriptKey,
    }
  end
  return {
    objects = objects,
    warps = warps,
    bgEvents = bgs,
    coordEvents = coords,
  }
end

local function pack_tileset(rom, cache, root, ts)
  local dir = root .. "/tilesets/" .. ts.id
  local tilesOff = rom:ptrOffset(ts.tilesPtr)
  local tilesBlob
  if ts.compressed and tilesOff then
    local raw = Lz77.decompress(function(i) return rom:get(i) end, tilesOff)
    tilesBlob = bytes_to_string(raw)
  elseif tilesOff then
    local palsOff = rom:ptrOffset(ts.palettesPtr)
    local n = Family.active():uncompressedTileBytes(rom, tilesOff, palsOff, ts.secondary)
    if n then
      tilesBlob = rom_blob(rom, ts.tilesPtr, n)
    end
  else
    tilesBlob = nil
  end
  local pals = rom_blob(rom, ts.palettesPtr, ts.palette_count * 32)
  local mts = rom_blob(rom, ts.metatilesPtr, ts.metatile_bytes)
  local attrs = rom_blob(rom, ts.attributesPtr, ts.attr_bytes)

  write_json(cache, dir .. "/meta.json", {
    id = ts.id,
    ptr = ts.ptr,
    compressed = ts.compressed,
    secondary = ts.secondary,
    mid_count = ts.mid_count,
    metatile_bytes = ts.metatile_bytes,
    attr_bytes = ts.attr_bytes,
    palette_count = ts.palette_count,
    tiles_bytes = tilesBlob and #tilesBlob or 0,
  })
  local sheet = require("src.import.gba.art").tiles(assert(tilesBlob), assert(pals), ts.secondary)
  assert(cache:write(dir .. "/tiles.png", sheet) ~= false, dir)
  if pals then cache:write(dir .. "/palettes.bin", pals) end
  if mts then cache:write(dir .. "/metatiles.bin", mts) end
  if attrs then cache:write(dir .. "/attributes.bin", attrs) end
  return dir
end

local function pack_map(rom, cache, root, entry)
  local dir = root .. "/maps/" .. entry.id
  local h = entry.header
  local L = entry.layout
  write_json(cache, dir .. "/header.json", {
    events = simplify_events(entry.events),
    id = entry.id,
    pretName = entry.pretName,
    group = entry.group,
    num = entry.num,
    groupName = entry.groupName,
    width = L.width,
    height = L.height,
    music = h.music,
    weather = h.weather,
    mapType = h.mapType,
    cave = h.cave,
    regionMapSectionId = h.regionMapSectionId,
    bikingAllowed = h.bikingAllowed,
    allowCycling = h.allowCycling,
    allowEscaping = h.allowEscaping,
    allowRunning = h.allowRunning,
    showMapName = h.showMapName,
    floorNum = h.floorNum,
    battleType = h.battleType,
    layoutId = h.layoutId,
    primaryTileset = entry.primaryTileset,
    secondaryTileset = entry.secondaryTileset,
    borderWidth = L.borderWidth,
    borderHeight = L.borderHeight,
    connections = entry.connections,
    headerOff = h.headerOff,
    layoutOff = L.layoutOff,
  })
  local grid = MapTree.readGridBytes(rom, L)
  if grid then cache:write(dir .. "/grid.bin", grid) end
  local border = MapTree.readBorderBytes(rom, L)
  if border then cache:write(dir .. "/border.bin", border) end
  return dir
end

--- Full procedural extract.
-- @return ok, detail
function MapTreeExtract.ready(cache, cacheRoot)
  return cache:exists((cacheRoot or "data/generated/gba") .. "/map_tree/census.json")
end

function MapTreeExtract.run(rom, cache, opts)
  opts = opts or {}
  local root = opts.root or (opts.cacheRoot and (opts.cacheRoot .. "/map_tree")) or MapTreeExtract.ROOT
  local census, err = MapTree.walk(rom, opts.version, opts)
  if not census then
    if opts.strict then error("map_tree: " .. tostring(err), 0) end
    return false, err
  end
  if opts.strict then
    local want = 0
    for _, g in pairs(MapTree.loadGroups().groups or {}) do want = want + #(g.maps or {}) end
    if census.map_count ~= want then
      error(string.format("map_tree: census has %d of %d maps", census.map_count, want), 0)
    end
  end

  local tilesetIds = {}
  for ptr, ts in pairs(census.tilesets) do
    pack_tileset(rom, cache, root, ts)
    tilesetIds[#tilesetIds + 1] = ts.id
  end
  table.sort(tilesetIds)

  local mapIndex = {}
  for _, entry in ipairs(census.maps) do
    if opts.progress then
      opts.progress("map_tree", #mapIndex, census.map_count)
    end
    pack_map(rom, cache, root, entry)
    mapIndex[#mapIndex + 1] = {
      slot = entry.slot,
      id = entry.id,
      group = entry.group,
      num = entry.num,
      width = entry.layout.width,
      height = entry.layout.height,
      primaryTileset = entry.primaryTileset,
      secondaryTileset = entry.secondaryTileset,
    }
  end

  write_json(cache, root .. "/census.json", {
    version = "map_tree_v2",
    g_map_groups = census.g_map_groups,
    map_count = census.map_count,
    tileset_count = census.tileset_count,
    tilesets = tilesetIds,
    groups = census.groups,
    maps = mapIndex,
  })

  return true, {
    root = root,
    map_count = census.map_count,
    tileset_count = census.tileset_count,
  }
end

return MapTreeExtract
