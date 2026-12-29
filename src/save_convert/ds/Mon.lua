local Binary = require("src.import.gen5.Binary")
local Crypt = require("src.save_convert.ds.Crypt")
local char, floor = string.char, math.floor
local Mon = { BOX = 136, PARTY = { [4] = 236, [5] = 220 } }

local function bits(value, at, count) return floor(value / 2 ^ at) % 2 ^ count end

local function units(r, at, count)
  local out = {}
  for i = 0, count - 1 do
    local unit = r.u16(at + i * 2)
    if unit == 0xFFFF then break end
    out[#out + 1] = unit
  end
  return out
end

local function date(r, at)
  local year, month, day = r.u8(at), r.u8(at + 1), r.u8(at + 2)
  if month == 0 or day == 0 then return nil end
  return { year = 2000 + year, month = month, day = day }
end

function Mon.unpack(data, encrypted)
  local r = Binary.reader(data)
  local pid = r.u32(0)
  local body, tail = data:sub(9, 136), data:sub(137)
  if encrypted then
    body = Crypt.gather(Crypt.stream(body, r.u16(6)), pid)
    if #tail > 0 then tail = Crypt.stream(tail, pid) end
  end
  return data:sub(1, 8) .. body .. tail, Crypt.sum(body) == r.u16(6)
end

function Mon.pack(plain)
  local r = Binary.reader(plain)
  local pid, body, tail = r.u32(0), plain:sub(9, 136), plain:sub(137)
  local sum = Crypt.sum(body)
  if #tail > 0 then tail = Crypt.stream(tail, pid) end
  return plain:sub(1, 4) .. "\0\0" .. char(sum % 256, floor(sum / 256))
    .. Crypt.stream(Crypt.scatter(body, pid), sum) .. tail
end

-- include/pokemon_types_def.h:44
function Mon.decode(plain, generation)
  local r = Binary.reader(plain)
  local ivs, flags = r.u32(0x38), r.u8(0x40)
  local out = { generation = generation, pid = r.u32(0), species = r.u16(8), item = r.u16(10), otId = r.u32(12),
    experience = r.u32(16), friendship = r.u8(20), ability = r.u8(21), markings = r.u8(22), language = r.u8(23),
    evs = {}, contest = {}, moves = {}, pp = {}, ppUps = {}, ivs = {},
    ribbons = { r.u32(0x24), r.u32(0x3C), r.u32(0x60), r.u32(0x64) },
    egg = bits(ivs, 30, 1) == 1, nicknamed = bits(ivs, 31, 1) == 1,
    fateful = flags % 2 == 1, gender = bits(flags, 1, 2), form = bits(flags, 3, 5),
    nickname = units(r, 0x48, 11), origin = r.u8(0x5F), ot = units(r, 0x68, 8),
    eggDate = date(r, 0x78), metDate = date(r, 0x7B), pokerus = r.u8(0x82),
    metLevel = r.u8(0x84) % 128, otGender = floor(r.u8(0x84) / 128), terrain = r.u8(0x85) }
  for i = 1, 6 do
    out.evs[i], out.contest[i], out.ivs[i] = r.u8(23 + i), r.u8(29 + i), bits(ivs, i * 5 - 5, 5)
  end
  for i = 1, 4 do
    local move = r.u16(0x26 + i * 2)
    if move ~= 0 then
      local n = #out.moves + 1
      out.moves[n], out.pp[n], out.ppUps[n] = move, r.u8(0x2F + i), r.u8(0x33 + i)
    end
  end
  if generation == 4 then
    out.shinyLeaves = r.u8(0x41) % 64
    -- src/pokemon.c:813
    out.eggLocation, out.metLocation = r.u16(0x7E), r.u16(0x80)
    if out.eggLocation == 3002 and r.u16(0x44) ~= 0 then out.eggLocation = r.u16(0x44) end
    if out.metLocation == 3002 and r.u16(0x46) ~= 0 then out.metLocation = r.u16(0x46) end
    out.oldBall = r.u8(0x86) == 0
    out.ball = (out.origin == 7 or out.origin == 8) and not out.oldBall and r.u8(0x86) or r.u8(0x83)
    out.mood = r.u8(0x87) - (r.u8(0x87) >= 128 and 256 or 0)
  else
    out.nature, out.hiddenAbility = r.u8(0x41), r.u8(0x42) % 2 == 1
    out.eggLocation, out.metLocation, out.ball = r.u16(0x7E), r.u16(0x80), r.u8(0x83)
  end
  if r.size > Mon.BOX then
    out.status, out.level, out.capsule = r.u32(0x88), r.u8(0x8C), r.u8(0x8D)
    out.hp, out.maxHp, out.stats = r.u16(0x8E), r.u16(0x90), {}
    for i = 1, 5 do out.stats[i] = r.u16(0x90 + i * 2) end
    out.mail = plain:sub(0x9D, 0xD4)
    out.seals = generation == 4 and plain:sub(0xD5, 0xEC) or nil
  end
  return out
end

-- src/map_section.c:35
function Mon.placeDP(id)
  if id >= 0 and id <= 111 or id >= 2000 and id <= 2010 or id >= 3000 and id <= 3076 then return id end
  return 3002
end

local function buffer(size, base)
  local bytes = {}
  for i = 1, size do bytes[i] = base and base:byte(i) or 0 end
  local w = {}
  function w.u8(at, value)
    assert(type(value) == "number" and value % 1 == 0 and value >= 0 and value < 256, "byte out of range")
    bytes[at + 1] = value
  end
  function w.u16(at, value)
    assert(type(value) == "number" and value % 1 == 0 and value >= 0 and value < 65536, "halfword out of range")
    bytes[at + 1], bytes[at + 2] = value % 256, floor(value / 256)
  end
  function w.u32(at, value)
    w.u16(at, value % 65536)
    w.u16(at + 2, floor(value / 65536))
  end
  function w.raw(at, text) for i = 1, #text do bytes[at + i] = text:byte(i) end end
  function w.done()
    local parts = {}
    for i = 1, size, 4096 do parts[#parts + 1] = char(unpack(bytes, i, math.min(size, i + 4095))) end
    return table.concat(parts)
  end
  return w
end
Mon.buffer = buffer

local function writeUnits(w, at, count, list)
  assert(#list < count, "name too long")
  for i = 1, count do w.u16(at + i * 2 - 2, list[i] or (i == #list + 1 and 0xFFFF or 0)) end
end

local function writeDate(w, at, when)
  w.u8(at, when and when.year % 100 or 0)
  w.u8(at + 1, when and when.month or 0)
  w.u8(at + 2, when and when.day or 0)
end

function Mon.encode(raw, party)
  local generation = raw.generation
  local w = buffer(party and Mon.PARTY[generation] or Mon.BOX)
  w.u32(0, raw.pid)
  w.u16(8, raw.species)
  w.u16(10, raw.item or 0)
  w.u32(12, raw.otId)
  w.u32(16, raw.experience)
  w.u8(20, raw.friendship)
  w.u8(21, raw.ability)
  w.u8(22, raw.markings or 0)
  w.u8(23, raw.language)
  local ivs = (raw.egg and 2 ^ 30 or 0) + (raw.nicknamed and 2 ^ 31 or 0)
  for i = 1, 6 do
    w.u8(23 + i, raw.evs[i])
    w.u8(29 + i, raw.contest and raw.contest[i] or 0)
    ivs = ivs + raw.ivs[i] * 2 ^ (i * 5 - 5)
  end
  for i = 1, 4 do
    w.u16(0x26 + i * 2, raw.moves[i] or 0)
    w.u8(0x2F + i, raw.moves[i] and raw.pp[i] or 0)
    w.u8(0x33 + i, raw.moves[i] and raw.ppUps[i] or 0)
  end
  w.u32(0x38, ivs)
  for i, at in ipairs({ 0x24, 0x3C, 0x60, 0x64 }) do w.u32(at, raw.ribbons and raw.ribbons[i] or 0) end
  w.u8(0x40, (raw.fateful and 1 or 0) + raw.gender * 2 + (raw.form or 0) * 8)
  writeUnits(w, 0x48, 11, raw.nickname)
  w.u8(0x5F, raw.origin)
  writeUnits(w, 0x68, 8, raw.ot)
  writeDate(w, 0x78, raw.eggDate)
  writeDate(w, 0x7B, raw.metDate)
  w.u8(0x82, raw.pokerus or 0)
  w.u8(0x84, raw.metLevel + raw.otGender * 128)
  w.u8(0x85, raw.terrain or 0)
  local eggAt, metAt = raw.eggLocation or 0, raw.metLocation or 0
  if generation == 4 then
    w.u8(0x41, raw.shinyLeaves or 0)
    w.u16(0x44, eggAt)
    w.u16(0x46, metAt)
    w.u16(0x7E, Mon.placeDP(eggAt))
    w.u16(0x80, Mon.placeDP(metAt))
    w.u8(0x83, raw.ball > 16 and 4 or raw.ball)
    w.u8(0x86, raw.oldBall and 0 or raw.ball)
    w.u8(0x87, (raw.mood or 0) % 256)
  else
    w.u8(0x41, raw.nature)
    w.u8(0x42, raw.hiddenAbility and 1 or 0)
    w.u16(0x7E, eggAt)
    w.u16(0x80, metAt)
    w.u8(0x83, raw.ball)
  end
  if party then
    w.u32(0x88, raw.status or 0)
    w.u8(0x8C, raw.level)
    w.u8(0x8D, raw.capsule or 0)
    w.u16(0x8E, raw.hp)
    w.u16(0x90, raw.maxHp)
    for i = 1, 5 do w.u16(0x90 + i * 2, raw.stats[i]) end
    if raw.mail then w.raw(0x9C, raw.mail) end
    if raw.seals then w.raw(0xD4, raw.seals) end
  end
  return w.done()
end

return Mon
