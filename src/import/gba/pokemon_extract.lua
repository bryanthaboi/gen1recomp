-- Extract FRLG species pack from ROM into data/generated/gba/pokemon/.
-- FireRed USA 1.0: names, types, base stats, abilities, national dex, icons.
-- Also runs party_chrome_extract into pokemon/party/.

local Versions = require("src.import.gba.versions")
local TextIR = require("src.core.game3.scripting.text_ir")
local Lz77 = require("src.import.gba.lz77")

local PokemonExtract = {}

PokemonExtract.MAGIC = "SVPK"
PokemonExtract.FORMAT_VERSION = 6
PokemonExtract.CACHE_SUB = "pokemon"

local function default_cache_root()
  local ok, Extract = pcall(require, "src.import.gba.extract_island1")
  if ok and Extract and Extract.CACHE_ROOT then
    return Extract.CACHE_ROOT
  end
  return "data/generated/gba"
end

local function put(cache, rel, bytes)
  local ok, err = cache:write(rel, bytes)
  if ok == false then
    error("pokemon_extract: could not write " .. rel .. ": " .. tostring(err))
  end
  require("src.import.gba.art").writePicture(cache, rel, bytes)
  return true
end

local function bgr555_to_rgb8(c)
  c = (tonumber(c) or 0) % 32768
  local r5 = c % 32
  local g5 = math.floor(c / 32) % 32
  local b5 = math.floor(c / 1024) % 32
  return math.floor(r5 * 255 / 31 + 0.5),
    math.floor(g5 * 255 / 31 + 0.5),
    math.floor(b5 * 255 / 31 + 0.5)
end

local function need(key)
  local v = Versions[key]
  if v == nil then
    error("pokemon_extract: Versions." .. key .. " is not set for " .. tostring(Versions.active and Versions.active()))
  end
  return v
end

local function species_id(name)
  local Constants = require("src.core.game3.constants")
  return Constants.of(Versions.active and Versions.active() or "firered"):require("species", name)
end

local function pic_table(key, introKey)
  local v = Versions[key] or (Versions.INTRO and Versions.INTRO[introKey])
  if v == nil then
    error("pokemon_extract: Versions." .. key .. " is not set for " .. tostring(Versions.active and Versions.active()))
  end
  return v
end

local function gba_off(ptr)
  return Versions.gbaToFile(ptr)
end

local function decode_name(rom, off, length)
  length = length or Versions.SPECIES_NAME_LENGTH
  local chars = {}
  for i = 0, length - 1 do
    local b = rom:get(off + i)
    -- GBA charmap: 0x00 is space; only 0xFF is EOS.
    if b == 0xFF then break end
    local ch = TextIR.CHARMAP[b]
    if ch and ch ~= "" then
      chars[#chars + 1] = ch
    elseif b >= 0xBB and b <= 0xD4 then
      chars[#chars + 1] = string.char(string.byte("A") + (b - 0xBB))
    elseif b >= 0xD5 and b <= 0xEE then
      chars[#chars + 1] = string.char(string.byte("a") + (b - 0xD5))
    else
      chars[#chars + 1] = "?"
    end
  end
  return table.concat(chars)
end

local function decode_text(rom, off, max)
  max = max or 256
  local chars = {}
  for i = 0, max - 1 do
    local b = rom:get(off + i)
    if b == 0xFF then break end
    if b == 0xFE or b == 0xFA or b == 0xFB then
      chars[#chars + 1] = "\n"
    else
      local ch = TextIR.CHARMAP[b]
      if ch and ch ~= "" then
        chars[#chars + 1] = ch
      elseif b >= 0xBB and b <= 0xD4 then
        chars[#chars + 1] = string.char(string.byte("A") + (b - 0xBB))
      elseif b >= 0xD5 and b <= 0xEE then
        chars[#chars + 1] = string.char(string.byte("a") + (b - 0xD5))
      else
        chars[#chars + 1] = "?"
      end
    end
  end
  return table.concat(chars)
end

local ffi
do
  local ok, mod = pcall(require, "ffi")
  if ok and mod and mod.new and mod.string then
    ffi = mod
  end
end

local bit = rawget(_G, "bit") or rawget(_G, "bit32")
if not bit then
  local ok, mod = pcall(require, "bit")
  if ok and mod then bit = mod end
end

local static_rgba_buf = nil
local static_rgba_cap = 0
local function get_rgba_buffer(size_bytes)
  if not ffi then return nil end
  if static_rgba_cap < size_bytes then
    static_rgba_cap = math.max(size_bytes + 1024, 65536)
    static_rgba_buf = ffi.new("uint8_t[?]", static_rgba_cap)
  end
  return static_rgba_buf
end

--- Decode GBA 4bpp tiles → flat 1-based index buffer (w*h).
local function decode_4bpp(bytes, w, h)
  local tilesW = bit and bit.rshift(w, 3) or math.floor(w / 8)
  local tilesH = bit and bit.rshift(h, 3) or math.floor(h / 8)
  local pixels = {}
  local ti = 0
  local band = bit and bit.band
  local rshift = bit and bit.rshift
  local isStr = type(bytes) == "string"
  local bytes_ptr = (isStr and ffi) and ffi.cast("const uint8_t*", bytes) or nil
  local bytes_len = isStr and #bytes or (bytes and #bytes or 0)

  for ty = 0, tilesH - 1 do
    for tx = 0, tilesW - 1 do
      local tileOff = ti * 32 -- 32 bytes / 4bpp tile
      for row = 0, 7 do
        for bx = 0, 3 do
          local bi = tileOff + row * 4 + bx
          local byte = 0
          if bytes_ptr then
            if bi < bytes_len then byte = bytes_ptr[bi] end
          elseif isStr then
            byte = string.byte(bytes, bi + 1) or 0
          else
            byte = bytes[bi + 1] or 0
          end
          local p0, p1
          if band and rshift then
            p0 = band(byte, 0x0F)
            p1 = rshift(byte, 4)
          else
            p0 = byte % 16
            p1 = math.floor(byte / 16) % 16
          end
          local x0 = tx * 8 + bx * 2
          local y0 = ty * 8 + row
          pixels[y0 * w + x0 + 1] = p0
          pixels[y0 * w + x0 + 2] = p1
        end
      end
      ti = ti + 1
    end
  end
  return pixels
end

local function load_icon_pals(rom)
  local base = Versions.MON_ICON_PALETTES
  local pals = {}
  for i = 0, Versions.MON_ICON_PAL_COUNT - 1 do
    local colors = {}
    local off = base + i * 32 -- 16 × u16
    for c = 0, 15 do
      colors[c] = rom:u16(off + c * 2)
    end
    pals[i] = colors
  end
  return pals
end

local function bake_icon_rgba(pixels, pal, w, h)
  local rgb = {}
  for c = 0, 15 do
    local r, g, b = bgr555_to_rgb8(pal[c] or 0)
    rgb[c] = { r, g, b }
  end
  local total_pixels = w * h
  local total_bytes = total_pixels * 4
  local buf = get_rgba_buffer(total_bytes)
  if buf then
    local ptr = 0
    for i = 1, total_pixels do
      local idx = pixels[i] or 0
      if idx == 0 then
        buf[ptr] = 0
        buf[ptr + 1] = 0
        buf[ptr + 2] = 0
        buf[ptr + 3] = 0
      else
        local c = rgb[idx] or rgb[0]
        buf[ptr] = c[1]
        buf[ptr + 1] = c[2]
        buf[ptr + 2] = c[3]
        buf[ptr + 3] = 255
      end
      ptr = ptr + 4
    end
    return ffi.string(buf, total_bytes)
  end

  local chunks = {}
  for i = 1, total_pixels do
    local idx = pixels[i] or 0
    if idx == 0 then
      chunks[i] = string.char(0, 0, 0, 0)
    else
      local c = rgb[idx] or rgb[0]
      chunks[i] = string.char(c[1], c[2], c[3], 255)
    end
  end
  return table.concat(chunks)
end

local function decode_pic_sheet(tiles, palBytes, frame, bank)
  if not tiles or not palBytes then return nil end
  local palBase = (tonumber(bank) or 0) * 32
  local tileBase = (tonumber(frame) or 0) * 2048
  local pal = {}
  local isStrPal = type(palBytes) == "string"
  local isStrTiles = type(tiles) == "string"
  local pal_ptr = (isStrPal and ffi) and ffi.cast("const uint8_t*", palBytes) or nil
  local tiles_ptr = (isStrTiles and ffi) and ffi.cast("const uint8_t*", tiles) or nil
  local pal_len = isStrPal and #palBytes or (palBytes and #palBytes or 0)
  local tiles_len = isStrTiles and #tiles or (tiles and #tiles or 0)

  for c = 0, 15 do
    local lo, hi
    if pal_ptr then
      local idx = palBase + c * 2
      lo = (idx < pal_len) and pal_ptr[idx] or 0
      hi = (idx + 1 < pal_len) and pal_ptr[idx + 1] or 0
    elseif isStrPal then
      lo = string.byte(palBytes, palBase + c * 2 + 1) or 0
      hi = string.byte(palBytes, palBase + c * 2 + 2) or 0
    else
      lo = palBytes[palBase + c * 2 + 1] or 0
      hi = palBytes[palBase + c * 2 + 2] or 0
    end
    pal[c] = lo + hi * 256
  end
  local w, h = 64, 64
  local rgb = {}
  for c = 0, 15 do
    local r, g, b = bgr555_to_rgb8(pal[c] or 0)
    rgb[c] = { r, g, b }
  end
  local tilesW, tilesH = 8, 8
  local total_bytes = w * h * 4
  local buf = get_rgba_buffer(total_bytes)
  local band = bit and bit.band
  local rshift = bit and bit.rshift

  if buf and band and rshift then
    local ti = 0
    for ty = 0, tilesH - 1 do
      for tx = 0, tilesW - 1 do
        local tileOff = ti * 32
        for row = 0, 7 do
          for bx = 0, 3 do
            local bi = tileBase + tileOff + row * 4 + bx
            local byte = 0
            if tiles_ptr then
              if bi < tiles_len then byte = tiles_ptr[bi] end
            elseif isStrTiles then
              byte = string.byte(tiles, bi + 1) or 0
            else
              byte = tiles[bi + 1] or 0
            end
            local p0 = band(byte, 0x0F)
            local p1 = rshift(byte, 4)
            local x0 = tx * 8 + bx * 2
            local y0 = ty * 8 + row

            local offset0 = (y0 * w + x0) * 4
            if p0 == 0 then
              buf[offset0] = 0
              buf[offset0 + 1] = 0
              buf[offset0 + 2] = 0
              buf[offset0 + 3] = 0
            else
              local c = rgb[p0] or rgb[0]
              buf[offset0] = c[1]
              buf[offset0 + 1] = c[2]
              buf[offset0 + 2] = c[3]
              buf[offset0 + 3] = 255
            end

            local offset1 = (y0 * w + x0 + 1) * 4
            if p1 == 0 then
              buf[offset1] = 0
              buf[offset1 + 1] = 0
              buf[offset1 + 2] = 0
              buf[offset1 + 3] = 0
            else
              local c = rgb[p1] or rgb[0]
              buf[offset1] = c[1]
              buf[offset1 + 1] = c[2]
              buf[offset1 + 2] = c[3]
              buf[offset1 + 3] = 255
            end
          end
        end
        ti = ti + 1
      end
    end
    return ffi.string(buf, total_bytes)
  end

  local chunks = {}
  local ti = 0
  for ty = 0, tilesH - 1 do
    for tx = 0, tilesW - 1 do
      local tileOff = ti * 32
      for row = 0, 7 do
        for bx = 0, 3 do
          local bi = tileBase + tileOff + row * 4 + bx
          local byte = isStrTiles and (string.byte(tiles, bi + 1) or 0) or (tiles[bi + 1] or 0)
          local p0 = byte % 16
          local p1 = math.floor(byte / 16) % 16
          local x0 = tx * 8 + bx * 2
          local y0 = ty * 8 + row
          local i0 = y0 * w + x0 + 1
          if p0 == 0 then
            chunks[i0] = string.char(0, 0, 0, 0)
          else
            local c = rgb[p0] or rgb[0]
            chunks[i0] = string.char(c[1], c[2], c[3], 255)
          end
          local i1 = y0 * w + x0 + 2
          if p1 == 0 then
            chunks[i1] = string.char(0, 0, 0, 0)
          else
            local c = rgb[p1] or rgb[0]
            chunks[i1] = string.char(c[1], c[2], c[3], 255)
          end
        end
      end
      ti = ti + 1
    end
  end
  return table.concat(chunks)
end

local function lua_escape(s)
  return (tostring(s or ""):gsub("\\", "\\\\"):gsub("\"", "\\\""):gsub("\n", "\\n"))
end

local function write_names_lua(names)
  local lines = {
    "-- Auto-generated FRLG gSpeciesNames (internal SPECIES id).",
    "return {",
  }
  for id = 0, #names do
    local n = names[id]
    if n and n ~= "" then
      lines[#lines + 1] = string.format("  [%d] = \"%s\",", id, lua_escape(n))
    end
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_types_lua(types)
  local lines = {
    "-- Auto-generated FRLG BaseStats type1/type2 (internal SPECIES id).",
    "return {",
  }
  local ids = {}
  for id in pairs(types) do
    if type(id) == "number" then ids[#ids + 1] = id end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local t = types[id]
    lines[#lines + 1] = string.format(
      "  [%d] = { %d, %d },", id, t[1] or 0, t[2] or 0)
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_national_lua(toNat)
  local lines = {
    "-- Auto-generated sSpeciesToNationalPokedexNum (+ reverse).",
    "local M = { toNational = {}, toSpecies = {} }",
  }
  local ids = {}
  for sp in pairs(toNat) do
    if type(sp) == "number" then ids[#ids + 1] = sp end
  end
  table.sort(ids)
  for _, sp in ipairs(ids) do
    local nat = toNat[sp]
    if nat and nat > 0 then
      lines[#lines + 1] = string.format("M.toNational[%d] = %d", sp, nat)
      lines[#lines + 1] = string.format("M.toSpecies[%d] = %d", nat, sp)
    end
  end
  lines[#lines + 1] = "return M"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_stats_lua(stats)
  local lines = {
    "-- Auto-generated FRLG BaseStats (hp/atk/def/spe/spa/spd).",
    "return {",
  }
  local ids = {}
  for id in pairs(stats) do
    if type(id) == "number" then ids[#ids + 1] = id end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local s = stats[id]
    lines[#lines + 1] = string.format(
      "  [%d] = { hp = %d, atk = %d, def = %d, spe = %d, spa = %d, spd = %d },",
      id, s.hp or 0, s.atk or 0, s.def or 0, s.spe or 0, s.spa or 0, s.spd or 0)
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_abilities_lua(abilities)
  local lines = {
    "-- Auto-generated FRLG BaseStats abilities[2] (ability ids).",
    "return {",
  }
  local ids = {}
  for id in pairs(abilities) do
    if type(id) == "number" then ids[#ids + 1] = id end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local a = abilities[id]
    lines[#lines + 1] = string.format(
      "  [%d] = { %d, %d },", id, a[1] or 0, a[2] or 0)
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_ability_names_lua(names)
  local lines = {
    "-- Auto-generated FRLG gAbilityNames.",
    "return {",
  }
  for id = 0, #names do
    local n = names[id]
    if n and n ~= "" then
      lines[#lines + 1] = string.format("  [%d] = \"%s\",", id, lua_escape(n))
    end
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_species_meta_lua(meta)
  local lines = {
    "-- Auto-generated FRLG BaseStats catch/exp/gender/growth/egg extras.",
    "return {",
  }
  local ids = {}
  for id in pairs(meta) do
    if type(id) == "number" then ids[#ids + 1] = id end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local m = meta[id]
    local link = ""
    if type(m.linkStats) == "table" then
      local ls = m.linkStats
      link = string.format(", linkStats = { %d, %d, %d, %d, %d, %d }",
        ls[1], ls[2], ls[3], ls[4], ls[5], ls[6])
    end
    lines[#lines + 1] = string.format(
      "  [%d] = { catchRate = %d, expYield = %d, genderRatio = %d, eggCycles = %d, friendship = %d, growthRate = %d, eggGroup1 = %d, eggGroup2 = %d, itemCommon = %d, itemRare = %d, evHp = %d, evAtk = %d, evDef = %d, evSpe = %d, evSpa = %d, evSpd = %d, safariZoneFleeRate = %d%s },",
      id,
      m.catchRate or 0, m.expYield or 0, m.genderRatio or 0,
      m.eggCycles or 0, m.friendship or 0, m.growthRate or 0,
      m.eggGroup1 or 0, m.eggGroup2 or 0,
      m.itemCommon or 0, m.itemRare or 0,
      m.evHp or 0, m.evAtk or 0, m.evDef or 0,
      m.evSpe or 0, m.evSpa or 0, m.evSpd or 0,
      m.safariZoneFleeRate or 0, link)
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_manifest(count, version)
  return string.format(
    "return { magic = \"%s\", format = %d, pokemonVersion = %d, numSpecies = %d, iconW = %d, iconH = %d, iconSheetH = %d, iconFrames = %d, abilitiesCount = %d, movesCount = %d }\n",
    PokemonExtract.MAGIC,
    PokemonExtract.FORMAT_VERSION,
    version or need("POKEMON_VERSION"),
    count,
    need("MON_ICON_W"),
    need("MON_ICON_H"),
    64,
    2,
    need("ABILITIES_COUNT"),
    need("MOVES_COUNT"))
end

local function write_move_names_lua(names)
  local lines = {
    "-- Auto-generated FRLG gMoveNames.",
    "return {",
  }
  local count = need("MOVES_COUNT")
  for id = 0, count - 1 do
    local n = names[id]
    if n and n ~= "" then
      lines[#lines + 1] = string.format("  [%d] = \"%s\",", id, lua_escape(n))
    end
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_learnsets_lua(learnsets)
  local lines = {
    "-- Auto-generated FRLG gLevelUpLearnsets (packed level/move).",
    "return {",
  }
  local ids = {}
  for id in pairs(learnsets) do
    if type(id) == "number" then ids[#ids + 1] = id end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local list = learnsets[id] or {}
    local parts = {}
    for _, e in ipairs(list) do
      parts[#parts + 1] = string.format("{%d,%d}", e.level or 0, e.move or 0)
    end
    lines[#lines + 1] = string.format("  [%d] = { %s },", id, table.concat(parts, ", "))
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_egg_moves_lua(eggMoves)
  local lines = {
    "-- Auto-generated FRLG gEggMoves: [species] = { move ids }.",
    "return {",
  }
  local ids = {}
  for id in pairs(eggMoves) do
    if type(id) == "number" then ids[#ids + 1] = id end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local list = eggMoves[id] or {}
    if #list > 0 then
      lines[#lines + 1] = string.format("  [%d] = { %s },",
        id, table.concat(list, ", "))
    end
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_evolutions_lua(evos)
  local lines = {
    "-- Auto-generated FRLG gEvolutionTable (method, param, targetSpecies).",
    "return {",
  }
  local ids = {}
  for id in pairs(evos) do
    if type(id) == "number" then ids[#ids + 1] = id end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local list = evos[id] or {}
    if #list > 0 then
      local parts = {}
      for _, e in ipairs(list) do
        parts[#parts + 1] = string.format(
          "{method=%d,param=%d,target=%d}",
          e.method or 0, e.param or 0, e.target or 0)
      end
      lines[#lines + 1] = string.format("  [%d] = { %s },", id, table.concat(parts, ", "))
    end
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_tmhm_lua(tmhm, tmMoves)
  local lines = {
    "-- Auto-generated FRLG sTMHMLearnsets + sTMHMMoves.",
    "local M = { machines = {}, learnsets = {} }",
  }
  for i = 0, need("TMHM_COUNT") - 1 do
    lines[#lines + 1] = string.format("M.machines[%d] = %d", i, tmMoves[i] or 0)
  end
  local ids = {}
  for id in pairs(tmhm) do
    if type(id) == "number" then ids[#ids + 1] = id end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local bits = tmhm[id]
    if bits and (bits.lo ~= 0 or bits.hi ~= 0) then
      lines[#lines + 1] = string.format(
        "M.learnsets[%d] = { lo = %u, hi = %u }",
        id, bits.lo or 0, bits.hi or 0)
    end
  end
  lines[#lines + 1] = "return M"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_dex_lua(dex)
  local lines = {
    "-- Auto-generated FRLG gPokedexEntries (national index): category/height/weight.",
    "return {",
  }
  local ids = {}
  for id in pairs(dex) do
    if type(id) == "number" then ids[#ids + 1] = id end
  end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local e = dex[id]
    lines[#lines + 1] = string.format(
      "  [%d] = { category = \"%s\", height = %d, weight = %d },",
      id, lua_escape(e.category or ""), e.height or 0, e.weight or 0)
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

--- Decode gEggMoves into `{ [species] = { moveId, … } }`.
---
--- Not a pointer table: one flat u16 stream of runs, each opened by
--- `species + EGG_MOVES_SPECIES_OFFSET` (a move id is always < 355, so the
--- offset is what tells a header from a move) and closed by 0xFFFF.  The table
--- stops after its last run, so the first word that is neither a header nor a
--- plausible move id ends the scan.  Species without egg moves are absent.
local function extract_egg_moves(rom, num)
  local eggMoves = {}
  local base = need("EGG_MOVES")
  local offset = need("EGG_MOVES_SPECIES_OFFSET")
  local terminator = need("EGG_MOVES_TERMINATOR")
  local maxMoves = need("EGG_MOVES_MAX")
  local moveCount = need("MOVES_COUNT")
  local limit = math.min(rom.size or Versions.ROM_SIZE or base, base + 0x10000)
  local species
  local o = base
  while o + 1 < limit do
    local word = rom:u16(o)
    o = o + 2
    if word == terminator then
      if not species then break end -- the table's own terminator
      species = nil
    elseif word >= offset then
      local id = word - offset
      species = (id < num) and id or nil
      if species then eggMoves[species] = eggMoves[species] or {} end
    elseif species and word > 0 and word < moveCount then
      local list = eggMoves[species]
      if #list < maxMoves then list[#list + 1] = word end
    else
      break -- not a gEggMoves stream: stop rather than invent data
    end
  end
  return eggMoves
end

-- gMonIconTable / gMonIconPaletteIndices entry for one species, both frames
-- (32x64 RGBA); they run past NUM_SPECIES, so SPECIES_EGG has its own icon.
local function icon_rgba(rom, sp, pals, opts)
  pals = pals or load_icon_pals(rom)
  local w = need("MON_ICON_W")
  local iconH = need("MON_ICON_H") * 2 -- 64 (2 frames)
  local iconBytes = need("MON_ICON_BYTES")
  local off = gba_off(rom:u32(need("MON_ICON_TABLE") + sp * 4) + (opts and opts.byteOffset or 0))
  if not off then return string.rep(string.char(0, 0, 0, 0), w * iconH * 4) end
  local palIdx = rom:get(Versions.MON_ICON_PAL_INDICES + sp) or 0
  if palIdx >= Versions.MON_ICON_PAL_COUNT then palIdx = 0 end
  local pixels = decode_4bpp(rom:readBytes(off, iconBytes), w, iconH)
  return bake_icon_rgba(pixels, pals[palIdx] or pals[0], w, iconH)
end

-- Exposed for tests (tests/engine/game3_egg_moves.lua).
PokemonExtract.eggMovesFromRom = extract_egg_moves
PokemonExtract.writeEggMovesLua = write_egg_moves_lua
-- src/import/gba/egg_extract.lua bakes the SPECIES_EGG icon with it.
PokemonExtract.iconRgba = icon_rgba

local function write_descriptions_lua(abils, mvs)
  local lines = {
    "-- Auto-generated FRLG Ability & Move Descriptions from ROM.",
    "return {",
    "  ABILITIES = {",
  }
  local a_keys = {}
  for k in pairs(abils) do a_keys[#a_keys + 1] = k end
  table.sort(a_keys)
  for _, k in ipairs(a_keys) do
    lines[#lines + 1] = string.format("    [%q] = %q,", k, abils[k])
  end
  lines[#lines + 1] = "  },"
  lines[#lines + 1] = "  MOVES = {"
  local m_keys = {}
  for k in pairs(mvs) do m_keys[#m_keys + 1] = k end
  table.sort(m_keys)
  for _, k in ipairs(m_keys) do
    lines[#lines + 1] = string.format("    [%q] = %q,", k, mvs[k])
  end
  lines[#lines + 1] = "  },"
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_hoenn_lua(toHoenn)
  local lines = { "local M = { toHoenn = {}, toSpecies = {} }" }
  for sp = 1, #toHoenn do
    local n = toHoenn[sp]
    if n and n > 0 then
      lines[#lines + 1] = string.format("M.toHoenn[%d] = %d", sp, n)
      lines[#lines + 1] = string.format("M.toSpecies[%d] = %d", n, sp)
    end
  end
  lines[#lines + 1] = "return M"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_regional_dex_lua(region, count, order)
  local lines = {
    "return {",
    string.format("  region = %q,", region),
    string.format("  count = %d,", count),
    "  order = {",
  }
  for i = 1, #order do
    lines[#lines + 1] = string.format("    [%d] = %d,", i, order[i])
  end
  lines[#lines + 1] = "  },"
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_type_names_lua(names)
  local lines = { "return {" }
  for id = 0, #names do
    lines[#lines + 1] = string.format("  [%d] = \"%s\",", id, lua_escape(names[id] or ""))
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_exp_table_lua(rows)
  local lines = { "return {" }
  for rate = 0, #rows do
    lines[#lines + 1] = string.format("  [%d] = { [0] = %s },", rate, table.concat(rows[rate], ", "))
  end
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function extract_data(rom, cache, root, num, progress)
  local names = {}
  local types = {}
  local stats = {}
  local abilities = {}
  local meta = {}
  local toNat = {}
  local nameBase = need("SPECIES_NAMES")
  local nameLen = need("SPECIES_NAME_LENGTH")
  local infoBase = need("SPECIES_INFO")
  local infoSize = need("SPECIES_INFO_SIZE")
  local natBase = need("SPECIES_TO_NATIONAL")
  local deoxysStats = Versions.DEOXYS_BASE_STATS
  local deoxys = deoxysStats and species_id("SPECIES_DEOXYS")

  for sp = 0, num - 1 do
    names[sp] = decode_name(rom, nameBase + sp * nameLen)
    local ioff = infoBase + sp * infoSize
    stats[sp] = {
      hp = rom:get(ioff + 0),
      atk = rom:get(ioff + 1),
      def = rom:get(ioff + 2),
      spe = rom:get(ioff + 3),
      spa = rom:get(ioff + 4),
      spd = rom:get(ioff + 5),
    }
    local linkStats
    if sp == deoxys then
      local r = stats[sp]
      -- pokefirered/src/pokemon.c:6163
      -- pokeemerald/src/pokemon.c:2704
      linkStats = { r.hp, r.atk, r.def, r.spe, r.spa, r.spd }
      for i, key in ipairs({ "hp", "atk", "def", "spe", "spa", "spd" }) do
        stats[sp][key] = rom:u16(deoxysStats + (i - 1) * 2)
      end
    end
    types[sp] = { rom:get(ioff + 6), rom:get(ioff + 7) }
    abilities[sp] = { rom:get(ioff + 0x16), rom:get(ioff + 0x17) }
    local evLo, evHi = rom:get(ioff + 0x0A), rom:get(ioff + 0x0B)
    meta[sp] = {
      catchRate = rom:get(ioff + 0x08),
      expYield = rom:get(ioff + 0x09),
      evHp = evLo % 4,
      evAtk = math.floor(evLo / 4) % 4,
      evDef = math.floor(evLo / 16) % 4,
      evSpe = math.floor(evLo / 64) % 4,
      evSpa = evHi % 4,
      evSpd = math.floor(evHi / 4) % 4,
      itemCommon = rom:u16(ioff + 0x0C),
      itemRare = rom:u16(ioff + 0x0E),
      genderRatio = rom:get(ioff + 0x10),
      eggCycles = rom:get(ioff + 0x11),
      friendship = rom:get(ioff + 0x12),
      growthRate = rom:get(ioff + 0x13),
      eggGroup1 = rom:get(ioff + 0x14),
      eggGroup2 = rom:get(ioff + 0x15),
      safariZoneFleeRate = rom:get(ioff + 0x18),
      linkStats = linkStats,
    }
    toNat[sp] = (sp >= 1) and rom:u16(natBase + (sp - 1) * 2) or 0
  end

  local abilityNames = {}
  local abilBase = need("ABILITY_NAMES")
  local abilLen = need("ABILITY_NAME_LENGTH") + 1
  local abilCount = need("ABILITIES_COUNT")
  for id = 0, abilCount - 1 do
    abilityNames[id] = decode_name(rom, abilBase + id * abilLen, abilLen)
  end

  local moveNames = {}
  local moveNameBase = need("MOVE_NAMES")
  local moveNameLen = need("MOVE_NAME_LENGTH") + 1
  local moveCount = need("MOVES_COUNT")
  for id = 0, moveCount - 1 do
    moveNames[id] = decode_name(rom, moveNameBase + id * moveNameLen, moveNameLen)
  end

  local learnsets = {}
  local learnPtrBase = need("LEVEL_UP_LEARNSETS")
  for sp = 0, num - 1 do
    if progress and sp % 80 == 0 then
      progress("learnsets", sp, num)
    end
    local ptr = rom:u32(learnPtrBase + sp * 4)
    local off = gba_off(ptr)
    local list = {}
    if off then
      for i = 0, 39 do
        local word = rom:u16(off + i * 2)
        if word == 0xFFFF then break end
        list[#list + 1] = {
          move = word % 512,
          level = math.floor(word / 512) % 128,
        }
      end
    end
    learnsets[sp] = list
  end

  local evolutions = {}
  local evoBase = need("EVOLUTION_TABLE")
  local evoPer = need("EVOS_PER_MON")
  local evoSize = need("EVOLUTION_ENTRY_SIZE")
  local evoStride = evoPer * evoSize
  for sp = 0, num - 1 do
    local list = {}
    local base = evoBase + sp * evoStride
    for slot = 0, evoPer - 1 do
      local off = base + slot * evoSize
      local method = rom:u16(off)
      if method ~= 0 then
        list[#list + 1] = {
          method = method,
          param = rom:u16(off + 2),
          target = rom:u16(off + 4),
        }
      end
    end
    evolutions[sp] = list
  end

  local tmhm = {}
  local tmMoves = {}
  local tmBase = need("TMHM_LEARNSETS")
  local tmMoveBase = need("TMHM_MOVES")
  local tmCount = need("TMHM_COUNT")
  for i = 0, tmCount - 1 do
    tmMoves[i] = rom:u16(tmMoveBase + i * 2)
  end
  for sp = 0, num - 1 do
    local off = tmBase + sp * 8
    tmhm[sp] = {
      lo = rom:u32(off),
      hi = rom:u32(off + 4),
    }
  end

  local eggMoves = extract_egg_moves(rom, num)

  local dex = {}
  local dexBase = need("POKEDEX_ENTRIES")
  local dexSize = need("POKEDEX_ENTRY_SIZE")
  local dexCount = need("NATIONAL_DEX_COUNT") + 1
  for nat = 0, dexCount - 1 do
    local off = dexBase + nat * dexSize
    dex[nat] = {
      category = decode_name(rom, off, 12),
      height = rom:u16(off + 0x0C),
      weight = rom:u16(off + 0x0E),
    }
  end

  local abilityDescs = {}
  local abilityDescBase = need("ABILITY_DESCRIPTIONS")
  for i = 0, abilCount - 1 do
    local ptr = rom:u32(abilityDescBase + i * 4)
    local off = gba_off(ptr)
    local name = abilityNames[i] or ("ABILITY_" .. i)
    local desc = off and decode_text(rom, off, 256) or ""
    local const = "ABILITY_" .. name:upper():gsub("%s+", "_"):gsub("[^%w_]", "")
    abilityDescs[const] = desc
  end

  local moveDescs = {}
  local moveDescBase = need("MOVE_DESCRIPTIONS")
  for i = 0, moveCount - 2 do
    local ptr = rom:u32(moveDescBase + i * 4)
    local off = gba_off(ptr)
    local name = moveNames[i + 1] or ("MOVE_" .. (i + 1))
    local desc = off and decode_text(rom, off, 256) or ""
    local const = "MOVE_" .. name:upper():gsub("%s+", "_"):gsub("[^%w_]", "")
    moveDescs[const] = desc
  end

  put(cache, root .. "/names.lua", write_names_lua(names))
  put(cache, root .. "/types.lua", write_types_lua(types))
  put(cache, root .. "/stats.lua", write_stats_lua(stats))
  put(cache, root .. "/abilities.lua", write_abilities_lua(abilities))
  put(cache, root .. "/ability_names.lua", write_ability_names_lua(abilityNames))
  put(cache, root .. "/descriptions.lua", write_descriptions_lua(abilityDescs, moveDescs))
  put(cache, root .. "/meta.lua", write_species_meta_lua(meta))
  put(cache, root .. "/national.lua", write_national_lua(toNat))
  put(cache, root .. "/move_names.lua", write_move_names_lua(moveNames))
  put(cache, root .. "/learnsets.lua", write_learnsets_lua(learnsets))
  put(cache, root .. "/evolutions.lua", write_evolutions_lua(evolutions))
  put(cache, root .. "/tmhm.lua", write_tmhm_lua(tmhm, tmMoves))
  put(cache, root .. "/egg_moves.lua", write_egg_moves_lua(eggMoves))
  put(cache, root .. "/dex.lua", write_dex_lua(dex))

  local out = {
    names = names,
    types = types,
    stats = stats,
    abilities = abilities,
    abilityNames = abilityNames,
    moveNames = moveNames,
    learnsets = learnsets,
    eggMoves = eggMoves,
    evolutions = evolutions,
  }

  -- pokeemerald/src/pokemon.c:5685
  if Versions.SPECIES_TO_HOENN then
    local toHoenn = {}
    for sp = 1, num - 1 do
      toHoenn[sp] = rom:u16(Versions.SPECIES_TO_HOENN + (sp - 1) * 2)
    end
    put(cache, root .. "/hoenn.lua", write_hoenn_lua(toHoenn))
    out.toHoenn = toHoenn
  end
  -- pokeemerald/src/pokemon.c:5693
  if Versions.HOENN_TO_NATIONAL then
    local order = {}
    for i = 1, num - 1 do
      local nat = rom:u16(Versions.HOENN_TO_NATIONAL + (i - 1) * 2)
      if nat == 0 then break end
      order[i] = nat
    end
    local count = species_id("HOENN_DEX_COUNT")
    put(cache, root .. "/regional_dex.lua", write_regional_dex_lua("hoenn", count, order))
    out.regionalOrder = order
  end
  if Versions.TYPE_NAMES then
    local typeNames = {}
    local stride = need("TYPE_NAME_LENGTH") + 1
    for id = 0, need("TYPE_COUNT") - 1 do
      typeNames[id] = decode_name(rom, Versions.TYPE_NAMES + id * stride, stride)
    end
    put(cache, root .. "/type_names.lua", write_type_names_lua(typeNames))
    out.typeNames = typeNames
  end
  if Versions.EXPERIENCE_TABLES then
    local rows = {}
    local levels = need("EXPERIENCE_LEVELS")
    for rate = 0, need("GROWTH_RATE_COUNT") - 1 do
      local row = {}
      for lv = 0, levels - 1 do
        row[lv + 1] = tostring(rom:u32(Versions.EXPERIENCE_TABLES + (rate * levels + lv) * 4))
      end
      rows[rate] = row
    end
    put(cache, root .. "/exp_table.lua", write_exp_table_lua(rows))
    out.expTable = rows
  end

  put(cache, root .. "/manifest.lua", write_manifest(num, need("POKEMON_VERSION")))
  return out
end

--- Extract full pack into cache under {cacheRoot}/pokemon/.
function PokemonExtract.run(rom, cache, opts)
  opts = opts or {}
  local cacheRoot = opts.cacheRoot or default_cache_root()
  local root = cacheRoot .. "/" .. PokemonExtract.CACHE_SUB
  local num = opts.numSpecies or Versions.NUM_SPECIES
  local spMin = opts.spMin or 0
  local spMax = opts.spMax or (num - 1)
  local onlySpeciesGfx = opts.onlySpeciesGfx == true
  local progress = opts.progress

  if opts.part then
    return PokemonExtract.runPart(rom, cache, opts)
  end

  local pals = load_icon_pals(rom)
  local frontPicTable = pic_table("MON_FRONT_PIC_TABLE", "mon_front_pic_table")
  local backPicTable = need("MON_BACK_PIC_TABLE")
  local palTable = pic_table("MON_PALETTE_TABLE", "mon_palette_table")
  local SPECIES_CASTFORM = species_id("SPECIES_CASTFORM")
  local SPECIES_SPINDA = species_id("SPECIES_SPINDA")
  local SPECIES_DEOXYS = Versions.MON_PIC_DUPLICATE_DEOXYS and species_id("SPECIES_DEOXYS") or nil

  local picsWritten = { icons = 0, front = 0, back = 0 }
  local picsMissing = {}
  local function noteMissing(kind, sp)
    picsMissing[#picsMissing + 1] = kind .. "/" .. sp
  end

  local function lz(off)
    local ok, out = pcall(Lz77.decompressString, rom, off)
    if ok and out then return out end
    local ok2, out2 = pcall(Lz77.decompress, function(i) return rom:get(i) end, off)
    if ok2 then return out2 end
    return nil
  end

  -- src/pokemon.c:5904
  local function write_pics(sp)
    local palOff = gba_off(rom:u32(palTable + sp * 8))
    local shinyOff = gba_off(rom:u32(Versions.MON_SHINY_PALETTE_TABLE + sp * 8))
    local palBytes = palOff and lz(palOff)
    local shinyBytes = shinyOff and lz(shinyOff)
    for _, kind in ipairs({ "front", "back" }) do
      local tableOff = kind == "front" and frontPicTable or backPicTable
      local picOff = gba_off(rom:u32(tableOff + sp * 8))
      if picOff and palOff then
        local tiles = lz(picOff)
        local rgba = tiles and palBytes and decode_pic_sheet(tiles, palBytes)
        local shiny = tiles and shinyBytes and decode_pic_sheet(tiles, shinyBytes)
        if rgba and shiny then
          put(cache, root .. "/" .. kind .. "/" .. sp .. ".rgba", rgba)
          put(cache, root .. "/" .. kind .. "_shiny/" .. sp .. ".rgba", shiny)
          picsWritten[kind] = picsWritten[kind] + 1
          -- pokefirered/graphics_file_rules.mk:29
          -- src/pokemon.c:1350, :5339
          if sp == SPECIES_SPINDA and kind == "front" then
            local function raw(t, n)
              if type(t) == "string" then return t:sub(1, n) end
              local out = {}
              for i = 1, n do out[i] = string.char(t[i] or 0) end
              return table.concat(out)
            end
            local spots = {}
            for i = 0, 143 do spots[i + 1] = string.char(rom:get(Versions.SPINDA_SPOT_GRAPHICS + i)) end
            put(cache, root .. "/spinda/front.4bpp", raw(tiles, 2048))
            put(cache, root .. "/spinda/normal.gbapal", raw(palBytes, 32))
            put(cache, root .. "/spinda/shiny.gbapal", raw(shinyBytes, 32))
            put(cache, root .. "/spinda/spots.bin", table.concat(spots))
          end
          if sp == SPECIES_CASTFORM then
            for form = 1, 3 do
              put(cache, root .. "/" .. kind .. "/" .. sp .. "_" .. form .. ".rgba",
                decode_pic_sheet(tiles, palBytes, form, form))
              put(cache, root .. "/" .. kind .. "_shiny/" .. sp .. "_" .. form .. ".rgba",
                decode_pic_sheet(tiles, shinyBytes, form, form))
            end
          end
          -- pokefirered/src/decompress.c:108
          if sp == SPECIES_DEOXYS then
            if #tiles < 2 * 2048 then error("pokemon_extract: Deoxys " .. kind .. " pic has no second frame") end
            put(cache, root .. "/" .. kind .. "/" .. sp .. "_handled.rgba", decode_pic_sheet(tiles, palBytes, 1, 0))
            put(cache, root .. "/" .. kind .. "_shiny/" .. sp .. "_handled.rgba",
              decode_pic_sheet(tiles, shinyBytes, 1, 0))
          end
        else
          noteMissing(kind, sp)
        end
      end
    end
  end

  local totalGfxCount = spMax - spMin + 1
  for sp = spMin, spMax do
    if progress and (sp - spMin) % 40 == 0 then
      progress("pokemon", sp - spMin, totalGfxCount)
    end
    put(cache, root .. "/icons/" .. sp .. ".rgba", icon_rgba(rom, sp, pals))
    picsWritten.icons = picsWritten.icons + 1
    -- pokefirered/src/pokemon_icon.c:1111
    if sp == SPECIES_DEOXYS then
      put(cache, root .. "/icons/" .. sp .. "_handled.rgba",
        icon_rgba(rom, sp, pals, { byteOffset = need("MON_ICON_DEOXYS_OFFSET") }))
    end
    write_pics(sp)
  end

  if not onlySpeciesGfx and spMax >= num - 1 then
    -- include/constants/species.h:425
    for sp = Versions.SPECIES_UNOWN_B, Versions.SPECIES_UNOWN_QMARK do
      put(cache, root .. "/icons/" .. sp .. ".rgba", icon_rgba(rom, sp, pals))
      write_pics(sp)
    end
  end

  if onlySpeciesGfx then
    return {
      root = root,
      numSpecies = totalGfxCount,
      picsWritten = picsWritten,
    }
  end

  if #picsMissing > 0 then
    local shown = {}
    for i = 1, math.min(8, #picsMissing) do shown[i] = picsMissing[i] end
    error(("pokemon_extract: %d species sprites with valid ROM pointers produced no file (%s%s)")
      :format(#picsMissing, table.concat(shown, ", "), #picsMissing > #shown and ", ..." or ""))
  end
  local expectedIcons = (spMin == 0 and spMax >= num - 1) and num or (spMax - spMin + 1)
  if picsWritten.icons < expectedIcons or picsWritten.front < 1 or picsWritten.back < 1 then
    error(("pokemon_extract: sprite pass wrote %d icons, %d front, %d back for %d species")
      :format(picsWritten.icons, picsWritten.front, picsWritten.back, expectedIcons))
  end

  -- pokefirered/src/battle_gfx_sfx_util.c:422
  local ghostPic = Versions.GHOST_FRONT_PIC
  local ghostPal = Versions.GHOST_PALETTE
  if ghostPic and ghostPal then
    local okT, tiles = pcall(Lz77.decompressString, rom, ghostPic)
    local okP, palBytes = pcall(Lz77.decompressString, rom, ghostPal)
    if okT and okP and tiles and palBytes then
      local rgba = decode_pic_sheet(tiles, palBytes)
      if rgba then put(cache, root .. "/front/ghost.rgba", rgba) end
    end
  end

  local data = extract_data(rom, cache, root, num, progress)

  if progress then progress("battle_moves", 0, 1) end
  local BattleMovesExtract = require("src.import.gba.battle_moves_extract")
  local battle = BattleMovesExtract.run(rom, cache, { cacheRoot = cacheRoot })
  if progress then progress("battle_moves", 1, 1) end

  local PartyChromeExtract = require("src.import.gba.party_chrome_extract")
  if progress then progress("party_chrome", 0, 1) end
  local chrome = PartyChromeExtract.run(rom, cache, {
    cacheRoot = cacheRoot,
  })
  if progress then progress("party_chrome", 1, 1) end

  if progress then progress("battle_chrome", 0, 1) end
  local BattleChromeExtract = require("src.import.gba.battle_chrome_extract")
  local battleChrome = BattleChromeExtract.run(rom, cache, {
    cacheRoot = cacheRoot,
  })
  if progress then progress("battle_chrome", 1, 1) end

  local BallOpenExtract = require("src.import.gba.ball_open_extract")
  BallOpenExtract.run(rom, cache, { cacheRoot = cacheRoot })

  local PokedexChromeExtract = require("src.import.gba.pokedex_chrome_extract")
  pcall(function()
    PokedexChromeExtract.run(rom, cache, { cacheRoot = cacheRoot, progress = progress })
  end)

  local StorageChromeExtract = require("src.import.gba.storage_chrome_extract")
  pcall(function()
    StorageChromeExtract.run(rom, cache, { cacheRoot = cacheRoot })
  end)

  if progress then progress("battle_transition", 0, 1) end
  local BattleTransitionExtract = require("src.import.gba.battle_transition_extract")
  local battleTransition = BattleTransitionExtract.run(rom, cache, {
    cacheRoot = cacheRoot,
  })
  if progress then progress("battle_transition", 1, 1) end

  if progress then progress("summary_chrome", 0, 1) end
  local SummaryChromeExtract = require("src.import.gba.summary_chrome_extract")
  local summaryChrome = SummaryChromeExtract.run(rom, cache, {
    cacheRoot = cacheRoot,
  })
  if progress then progress("summary_chrome", 1, 1) end

  if progress then progress("bag_chrome", 0, 1) end
  local BagChromeExtract = require("src.import.gba.bag_chrome_extract")
  BagChromeExtract.run(rom, cache, { cacheRoot = cacheRoot })
  if progress then progress("bag_chrome", 1, 1) end

  if progress then progress("shop_chrome", 0, 1) end
  local ShopChromeExtract = require("src.import.gba.shop_chrome_extract")
  ShopChromeExtract.run(rom, cache, { cacheRoot = cacheRoot })
  if progress then progress("shop_chrome", 1, 1) end

  local TextChromeExtract = require("src.import.gba.text_chrome_extract")
  pcall(function()
    TextChromeExtract.run(rom, cache, { cacheRoot = cacheRoot })
  end)

  local ItemsExtract = require("src.import.gba.items_extract")
  pcall(function()
    ItemsExtract.run(rom, cache, { cacheRoot = cacheRoot })
  end)

  local TrainerCardExtract = require("src.import.gba.trainer_card_extract")
  pcall(function()
    TrainerCardExtract.run(rom, cache, { cacheRoot = cacheRoot })
  end)

  local BerryPouchExtract = require("src.import.gba.berry_pouch_extract")
  pcall(function()
    BerryPouchExtract.run(rom, cache, { cacheRoot = cacheRoot })
  end)

  require("src.import.gba.easy_chat_extract").run(rom, cache, { cacheRoot = cacheRoot })

  return {
    root = root,
    numSpecies = num,
    picsWritten = picsWritten,
    names = data.names,
    types = data.types,
    stats = data.stats,
    abilities = data.abilities,
    abilityNames = data.abilityNames,
    moveNames = data.moveNames,
    learnsets = data.learnsets,
    eggMoves = data.eggMoves,
    evolutions = data.evolutions,
    battleMoves = battle and battle.pack,
    partyChrome = chrome,
    battleChrome = battleChrome,
    battleTransition = battleTransition,
    summaryChrome = summaryChrome,
  }
end

local PIC_BYTES = 2048

local function as_string(t)
  if t == nil or type(t) == "string" then return t end
  return Lz77.toString(t)
end

local function lz_string(rom, off)
  local ok, out = pcall(Lz77.decompressString, rom, off)
  if ok and out then return out end
  local ok2, out2 = pcall(Lz77.decompress, function(i) return rom:get(i) end, off)
  if ok2 and out2 then return as_string(out2) end
  return nil
end

local function stack_frames(tiles, palBytes, frames, bank)
  local parts = {}
  for i, f in ipairs(frames) do parts[i] = decode_pic_sheet(tiles, palBytes, f, bank) end
  return table.concat(parts)
end

local function pic_writer(rom, cache, root)
  local frontTable = pic_table("MON_FRONT_PIC_TABLE", "mon_front_pic_table")
  local backTable = need("MON_BACK_PIC_TABLE")
  local stillTable = Versions.MON_STILL_FRONT_PIC_TABLE
  local palTable = pic_table("MON_PALETTE_TABLE", "mon_palette_table")
  local shinyTable = need("MON_SHINY_PALETTE_TABLE")
  local castform = species_id("SPECIES_CASTFORM")
  local spinda = species_id("SPECIES_SPINDA")
  local deoxys = Versions.MON_PIC_DUPLICATE_DEOXYS and species_id("SPECIES_DEOXYS") or nil
  local state = { written = { front = 0, back = 0, still = 0, anim = 0 }, missing = {} }

  local function ptr(tableOff, sp) return gba_off(rom:u32(tableOff + sp * 8)) end

  local function out(kind, sp, suffix, normal, shiny)
    put(cache, root .. "/" .. kind .. "/" .. sp .. suffix .. ".rgba", normal)
    put(cache, root .. "/" .. kind .. "_shiny/" .. sp .. suffix .. ".rgba", shiny)
  end

  function state.write(sp)
    local palOff, shinyOff = ptr(palTable, sp), ptr(shinyTable, sp)
    local pal = palOff and lz_string(rom, palOff)
    local shiny = shinyOff and lz_string(rom, shinyOff)
    local jobs = { { "front", frontTable }, { "back", backTable } }
    if stillTable then jobs[#jobs + 1] = { "front_still", stillTable } end
    for _, job in ipairs(jobs) do
      local kind, picOff = job[1], ptr(job[2], sp)
      if picOff and palOff then
        local tiles = lz_string(rom, picOff)
        local frames = tiles and math.floor(#tiles / PIC_BYTES) or 0
        if not (tiles and pal and shiny and frames >= 1) then
          state.missing[#state.missing + 1] = kind .. "/" .. sp
        else
          out(kind, sp, "", decode_pic_sheet(tiles, pal, 0, 0), decode_pic_sheet(tiles, shiny, 0, 0))
          state.written[kind == "front_still" and "still" or kind] =
            state.written[kind == "front_still" and "still" or kind] + 1
          -- pokeemerald/src/data/pokemon_graphics/front_pic_anims.h:5194
          if sp == castform then
            for form = 1, frames - 1 do
              out(kind, sp, "_" .. form, decode_pic_sheet(tiles, pal, form, form),
                decode_pic_sheet(tiles, shiny, form, form))
            end
          elseif kind == "front" and frames == 2 and Versions.MON_FRONT_PIC_ANIM ~= false then
            out("front_anim", sp, "", stack_frames(tiles, pal, { 0, 1 }, 0),
              stack_frames(tiles, shiny, { 0, 1 }, 0))
            state.written.anim = state.written.anim + 1
          end
          -- pokeemerald/src/decompress.c:407
          if sp == deoxys and kind ~= "front_still" and frames >= 2 then
            out(kind, sp, "_handled", decode_pic_sheet(tiles, pal, 1, 0), decode_pic_sheet(tiles, shiny, 1, 0))
            if kind == "front" then
              out("front_anim", sp, "_handled", stack_frames(tiles, pal, { 1, 1 }, 0),
                stack_frames(tiles, shiny, { 1, 1 }, 0))
            end
          end
          -- pokeemerald/src/pokemon.c:5808
          if sp == spinda and kind == "front" then
            local spots = {}
            for i = 0, 143 do spots[i + 1] = string.char(rom:get(need("SPINDA_SPOT_GRAPHICS") + i)) end
            put(cache, root .. "/spinda/front.4bpp", tiles:sub(1, PIC_BYTES))
            put(cache, root .. "/spinda/normal.gbapal", pal:sub(1, 32))
            put(cache, root .. "/spinda/shiny.gbapal", shiny:sub(1, 32))
            put(cache, root .. "/spinda/spots.bin", table.concat(spots))
          end
        end
      end
    end
  end

  function state.check(label)
    if #state.missing > 0 then
      local shown = {}
      for i = 1, math.min(8, #state.missing) do shown[i] = state.missing[i] end
      error(("pokemon_extract(%s): %d species sprites with valid ROM pointers produced no file (%s%s)")
        :format(label, #state.missing, table.concat(shown, ", "), #state.missing > #shown and ", ..." or ""))
    end
  end

  return state
end

local function write_icons_lua(pals, indices, count)
  local lines = {
    "return {",
    string.format("  count = %d,", count),
    "  palettes = {",
  }
  for i = 0, #pals do
    local row = {}
    for c = 0, 15 do row[c + 1] = tostring(pals[i][c] or 0) end
    lines[#lines + 1] = string.format("    [%d] = { [0] = %s },", i, table.concat(row, ", "))
  end
  lines[#lines + 1] = "  },"
  lines[#lines + 1] = "  palIndex = {"
  for sp = 0, count - 1 do
    lines[#lines + 1] = string.format("    [%d] = %d,", sp, indices[sp] or 0)
  end
  lines[#lines + 1] = "  },"
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

local function write_pics_manifest(info)
  local lines = {
    "return {",
    string.format("  format = %d,", 1),
    string.format("  picBytes = %d,", PIC_BYTES),
    string.format("  frontAnimFrames = %d,", info.animFrames),
    string.format("  still = %s,", tostring(info.still)),
    string.format("  forms = { [%d] = %d },", info.castform, info.castformForms),
    string.format("  unown = { first = %d, last = %d },", info.unownFirst, info.unownLast),
    string.format("  noFrontAnim = { [%d] = true },", info.castform),
  }
  if info.deoxys then
    lines[#lines + 1] = string.format(
      "  handled = { [%d] = { \"front\", \"front_anim\", \"back\", \"icons\" } },", info.deoxys)
  end
  lines[#lines + 1] = string.format("  footprint = { width = 16, height = 16, colorIndex = %d },",
    info.footprintColor)
  lines[#lines + 1] = "}"
  lines[#lines + 1] = ""
  return table.concat(lines, "\n")
end

-- pokeemerald/src/pokedex.c:4587
local function bake_footprint(bytes)
  local on, off = string.char(0, 0, 0, 255), string.char(0, 0, 0, 0)
  local px = {}
  for y = 0, 15 do
    for x = 0, 15 do
      local tile = math.floor(x / 8) + 2 * math.floor(y / 8)
      local byte = bytes[tile * 8 + (y % 8) + 1] or 0
      px[#px + 1] = (math.floor(byte / 2 ^ (x % 8)) % 2 == 1) and on or off
    end
  end
  return table.concat(px)
end

function PokemonExtract.runPart(rom, cache, opts)
  local cacheRoot = opts.cacheRoot or default_cache_root()
  local root = cacheRoot .. "/" .. PokemonExtract.CACHE_SUB
  local num = opts.numSpecies or need("NUM_SPECIES")
  local progress = opts.progress
  local part = opts.part

  if part == "data" then
    local data = extract_data(rom, cache, root, num, progress)
    data.root = root
    data.numSpecies = num
    return data
  end

  local pals = load_icon_pals(rom)
  local writer = pic_writer(rom, cache, root)

  if part == "gfx" then
    local spMin = opts.spMin or 0
    local spMax = opts.spMax or (num - 1)
    local icons = 0
    for sp = spMin, spMax do
      if progress and (sp - spMin) % 40 == 0 then progress("pokemon", sp - spMin, spMax - spMin + 1) end
      put(cache, root .. "/icons/" .. sp .. ".rgba", icon_rgba(rom, sp, pals))
      icons = icons + 1
      writer.write(sp)
    end
    writer.check("gfx " .. spMin .. "-" .. spMax)
    local w = writer.written
    if icons < spMax - spMin + 1 or w.front < 1 or w.back < 1 then
      error(("pokemon_extract: sprite pass wrote %d icons, %d front, %d back for species %d-%d")
        :format(icons, w.front, w.back, spMin, spMax))
    end
    return { root = root, picsWritten = w, icons = icons }
  end

  if part == "forms" then
    local first, last = need("SPECIES_UNOWN_B"), need("SPECIES_UNOWN_QMARK")
    for sp = first, last do
      put(cache, root .. "/icons/" .. sp .. ".rgba", icon_rgba(rom, sp, pals))
      writer.write(sp)
    end
    writer.check("forms")

    local deoxys = Versions.MON_PIC_DUPLICATE_DEOXYS and species_id("SPECIES_DEOXYS") or nil
    if deoxys and Versions.MON_ICON_DEOXYS_OFFSET then
      put(cache, root .. "/icons/" .. deoxys .. "_handled.rgba",
        icon_rgba(rom, deoxys, pals, { byteOffset = Versions.MON_ICON_DEOXYS_OFFSET }))
    end

    local iconCount = need("MON_ICON_COUNT")
    local indices = {}
    for sp = 0, iconCount - 1 do indices[sp] = rom:get(need("MON_ICON_PAL_INDICES") + sp) end
    put(cache, root .. "/icons.lua", write_icons_lua(pals, indices, iconCount))

    local fpBase = need("MON_FOOTPRINT_TABLE")
    local fpCount = need("MON_FOOTPRINT_COUNT")
    local footprints = 0
    for sp = 0, fpCount - 1 do
      local off = gba_off(rom:u32(fpBase + sp * 4))
      if off then
        local bytes = {}
        for i = 0, 31 do bytes[i + 1] = rom:get(off + i) end
        put(cache, root .. "/footprints/" .. sp .. ".rgba", bake_footprint(bytes))
        footprints = footprints + 1
      end
    end

    local castform = species_id("SPECIES_CASTFORM")
    local castTiles = lz_string(rom, gba_off(rom:u32(pic_table("MON_FRONT_PIC_TABLE", "mon_front_pic_table")
      + castform * 8)))
    put(cache, root .. "/pics.lua", write_pics_manifest({
      animFrames = Versions.MON_FRONT_PIC_ANIM == false and 1 or 2,
      still = Versions.MON_STILL_FRONT_PIC_TABLE ~= nil,
      castform = castform,
      castformForms = castTiles and math.floor(#castTiles / PIC_BYTES) or 1,
      unownFirst = first,
      unownLast = last,
      deoxys = deoxys,
      footprintColor = need("MON_FOOTPRINT_COLOR_IDX"),
    }))
    return { root = root, picsWritten = writer.written, footprints = footprints }
  end

  error("pokemon_extract: unknown part " .. tostring(part))
end

local RSE_READY = {
  { "manifest.lua", 20 }, { "names.lua", 20 }, { "stats.lua", 20 }, { "learnsets.lua", 20 },
  { "egg_moves.lua", 20 }, { "move_names.lua", 20 }, { "hoenn.lua", 20 }, { "regional_dex.lua", 20 },
  { "type_names.lua", 20 }, { "exp_table.lua", 20 }, { "pics.lua", 20 }, { "icons.lua", 20 },
  { "footprints/1.rgba", 16 * 16 * 4 },
}

PokemonExtract.REQUIRED = {
  "pokemon/manifest.lua", "pokemon/names.lua", "pokemon/types.lua", "pokemon/stats.lua",
  "pokemon/abilities.lua", "pokemon/ability_names.lua", "pokemon/descriptions.lua", "pokemon/meta.lua",
  "pokemon/national.lua", "pokemon/move_names.lua", "pokemon/learnsets.lua", "pokemon/evolutions.lua",
  "pokemon/tmhm.lua", "pokemon/egg_moves.lua", "pokemon/dex.lua", "pokemon/hoenn.lua",
  "pokemon/regional_dex.lua", "pokemon/type_names.lua", "pokemon/exp_table.lua", "pokemon/pics.lua",
  "pokemon/icons.lua",
  "pokemon/front/1.rgba", "pokemon/front/205.rgba", "pokemon/front/411.rgba", "pokemon/front/439.rgba",
  "pokemon/front_anim/1.rgba", "pokemon/front_anim/411.rgba", "pokemon/front_still/1.rgba",
  "pokemon/back/1.rgba", "pokemon/back/411.rgba", "pokemon/back/439.rgba",
  "pokemon/icons/1.rgba", "pokemon/icons/411.rgba", "pokemon/icons/439.rgba",
  "pokemon/footprints/1.rgba",
  "pokemon/front/410_handled.rgba", "pokemon/front_anim/410_handled.rgba", "pokemon/back/410_handled.rgba",
  "pokemon/icons/410_handled.rgba",
}

function PokemonExtract.requiredForPlan(planId)
  if planId ~= "rs" then return PokemonExtract.REQUIRED end
  local required = {}
  for _, path in ipairs(PokemonExtract.REQUIRED) do
    if not path:match("^pokemon/front_anim/") and not path:match("^pokemon/front_still/")
        and not path:match("_handled%.rgba$") then
      required[#required + 1] = path
    end
  end
  return required
end

function PokemonExtract.ready(cache, cacheRoot)
  local baseRoot = cacheRoot or default_cache_root()
  local root = baseRoot .. "/" .. PokemonExtract.CACHE_SUB
  local last = (Versions.NUM_SPECIES or 412) - 1
  local iconBytes = (Versions.MON_ICON_W or 32) * (Versions.MON_ICON_H or 32) * 2 * 4
  local function valid_file(rel, minSize)
    minSize = minSize or 1
    if cache then
      if cache.read then
        local data = cache:read(rel)
        return (data and #data >= minSize) or false
      elseif cache.exists then
        return cache:exists(rel) or false
      end
      return false
    end
    local okC, CacheFs = pcall(require, "src.import.CacheFs")
    if okC and CacheFs and CacheFs.readActive then
      local data = CacheFs.readActive(rel)
      if data and #data >= minSize then return true end
    end
    if love and love.filesystem and love.filesystem.read then
      local ok, data = pcall(love.filesystem.read, rel)
      if ok and data and #data >= minSize then return true end
    end
    local f = io.open(rel, "rb")
    if f then
      local data = f:read(minSize)
      f:close()
      if data and #data >= minSize then return true end
    end
    return false
  end

  local function manifest_text()
    if cache then
      if cache.read then return cache:read(root .. "/manifest.lua") end
      return nil
    end
    local okC, CacheFs = pcall(require, "src.import.CacheFs")
    if okC and CacheFs and CacheFs.readActive then
      local data = CacheFs.readActive(root .. "/manifest.lua")
      if data then return data end
    end
    if love and love.filesystem and love.filesystem.read then
      local okL, data = pcall(love.filesystem.read, root .. "/manifest.lua")
      if okL and data then return data end
    end
    local f = io.open(root .. "/manifest.lua", "rb")
    if f then
      local data = f:read("*a")
      f:close()
      return data
    end
    return nil
  end

  local manifest = manifest_text()
  if type(manifest) == "string" then
    local format = tonumber(manifest:match("format%s*=%s*(%d+)"))
    if format ~= PokemonExtract.FORMAT_VERSION then return false end
    local count = tonumber(manifest:match("numSpecies%s*=%s*(%d+)"))
    if count and count < (Versions.NUM_SPECIES or 412) then return false end
  end

  local function deoxys_ready()
    if not Versions.MON_PIC_DUPLICATE_DEOXYS then return true end
    local sp = species_id("SPECIES_DEOXYS")
    local pic = 64 * 64 * 4
    return valid_file(root .. "/front/" .. sp .. "_handled.rgba", pic)
      and valid_file(root .. "/back/" .. sp .. "_handled.rgba", pic)
      and valid_file(root .. "/icons/" .. sp .. "_handled.rgba", iconBytes)
  end

  if Versions.MON_FRONT_PIC_ANIM ~= nil then
    if not deoxys_ready() then return false end
    for _, row in ipairs(RSE_READY) do
      if not valid_file(root .. "/" .. row[1], row[2]) then return false end
    end
    local pic = 64 * 64 * 4
    local unown = Versions.SPECIES_UNOWN_QMARK
    for _, sp in ipairs({ 1, last, unown }) do
      if not (valid_file(root .. "/front/" .. sp .. ".rgba", pic)
          and (Versions.MON_FRONT_PIC_ANIM == false
            or valid_file(root .. "/front_anim/" .. sp .. ".rgba", pic * 2))
          and valid_file(root .. "/back/" .. sp .. ".rgba", pic)
          and valid_file(root .. "/icons/" .. sp .. ".rgba", iconBytes)) then
        return false
      end
    end
    return true
  end

  if valid_file(root .. "/manifest.lua", 20)
      and valid_file(root .. "/names.lua", 20)
      and valid_file(root .. "/stats.lua", 20)
      and valid_file(root .. "/learnsets.lua", 20)
      and valid_file(root .. "/egg_moves.lua", 20)
      and valid_file(root .. "/move_names.lua", 20)
      and valid_file(root .. "/party/slot_main.rgba", 80 * 56 * 4)
      and valid_file(root .. "/summary/page_info.rgba", 240 * 160 * 4)
      and valid_file(root .. "/storage/manifest.lua", 20)
      and valid_file(baseRoot .. "/chrome/menu_message_rgba.rgba", 20)
      and valid_file(baseRoot .. "/trainer_card/bg.rgba", 240 * 160 * 4)
      and valid_file(baseRoot .. "/items/pack.lua", 20)
      and valid_file(baseRoot .. "/chrome/fonts/braille.lua", 20)
      and valid_file(baseRoot .. "/seagallop/manifest.lua", 20)
      and valid_file(baseRoot .. "/seagallop/wb.rgba", 32 * 8 * 32 * 8 * 4)
      and valid_file(root .. "/pokedex/paper_bg.rgba", 240 * 160 * 4)
      and valid_file(root .. "/pokedex/footprints/1.rgba", 16 * 16 * 4)
      and valid_file(root .. "/pokedex/footprints/question_mark.rgba", 16 * 16 * 4)
      and valid_file(root .. "/battle/terrain_cave.rgba", 256 * 256 * 4)
      and valid_file(root .. "/battle/terrain_water.rgba", 256 * 256 * 4)
      and valid_file(root .. "/battle/terrain_champion.rgba", 256 * 256 * 4)
      and valid_file(root .. "/front/1.rgba", 64 * 64 * 4)
      and valid_file(root .. "/back/1.rgba", 64 * 64 * 4)
      and valid_file(root .. "/icons/1.rgba", iconBytes)
      and valid_file(root .. "/front/" .. last .. ".rgba", 64 * 64 * 4)
      and valid_file(root .. "/back/" .. last .. ".rgba", 64 * 64 * 4)
      and valid_file(root .. "/icons/" .. last .. ".rgba", iconBytes)
      and deoxys_ready() then
    return true
  end
  return false
end

return PokemonExtract
