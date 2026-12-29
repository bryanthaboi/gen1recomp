local ffi = require("ffi")
local bit = require("bit")
local Crypt = require("src.save_convert.ds.Crypt")
local HeartGoldImage = {}
HeartGoldImage.__index = HeartGoldImage

local SIZE, COPY, MAGIC = 0x80000, 0x40000, 0x20060623
-- src/save.c:770
local BLOCKS = { { at = 0, size = 0xF628 }, { at = 0xF700, size = 0x12310 } }
-- src/save_arrays.c:57
local CHUNKS = {
  SYSINFO = { 0x0, 0x60 }, PLAYERDATA = { 0x60, 0x30 }, PARTY = { 0x90, 0x5B4 }, BAG = { 0x644, 0x7A0 },
  FLAGS = { 0xDE4, 0x450 }, FIELD = { 0x1234, 0x84 }, POKEDEX = { 0x12B8, 0x344 }, DAYCARE = { 0x15FC, 0x1E4 },
  PALPAD = { 0x17E0, 0x884 }, MISC = { 0x2064, 0x2E4 }, MAPOBJ = { 0x2348, 0x1404 }, LINKRULE = { 0x374C, 0x24 },
  DRESSUP = { 0x3770, 0x838 }, MAILBOX = { 0x3FA8, 0x464 }, FRIENDGROUP = { 0x440C, 0x10C },
  TRAINERCARD = { 0x4518, 0x624 }, GAMESTATS = { 0x4B3C, 0x1C4 }, SEALCASE = { 0x4D00, 0x174 },
  CHATOT = { 0x4E74, 0x3F0 }, FRONTIER = { 0x5264, 0x162C }, SPRIBBONS = { 0x6890, 0x14 }, ROAMER = { 0x68A4, 0x6C },
  GTS = { 0x6910, 0xFC }, UPLOAD = { 0x6A0C, 0xBCC, true }, RANKINGS = { 0x75D8, 0xEA4, true },
  FRIENDROSTER = { 0x847C, 0x8C4 }, WIFIHIST = { 0x8D40, 0xFFC, true }, MYSTERYGIFT = { 0x9D3C, 0x1684, true },
  PKATHFRIEND = { 0xBA4C, 0x2C }, EASYCHAT = { 0xBA78, 0xC, true }, WII = { 0xBA84, 0x44, true },
  PLAZA = { 0xBAC8, 0xC }, FOLLOWMON = { 0xBAD4, 0xC }, POKEGEAR = { 0xBAE0, 0x65C }, SAFARI = { 0xC13C, 0x600 },
  PHOTO = { 0xC73C, 0x1298 }, POKEATHLON = { 0xD9D4, 0xB84 }, APRICORN = { 0xE558, 0x84 },
  POKEWALKER = { 0xE5DC, 0x138 }, TRAINERHOUSE = { 0xE714, 0xF04 }, PC = { 0xF700, 0x12300 },
}
HeartGoldImage.chunks, HeartGoldImage.size = CHUNKS, SIZE

local View = {}
View.__index = View

function View:u8(at) return self.p[at] end
function View:s8(at) return self.p[at] >= 128 and self.p[at] - 256 or self.p[at] end
function View:u16(at) return self.p[at] + self.p[at + 1] * 256 end
function View:u32(at) return self:u16(at) + self:u16(at + 2) * 65536 end
function View:sub(at, count) return ffi.string(self.p + at, count) end

local function whole(value, most)
  if type(value) ~= "number" or value % 1 ~= 0 or value < 0 or value > most then
    error("value out of range: " .. tostring(value) .. " above " .. most, 3)
  end
end
function View:put8(at, value) whole(value, 255); self.p[at] = value end
function View:put16(at, value)
  whole(value, 65535)
  self.p[at], self.p[at + 1] = value % 256, math.floor(value / 256)
end
function View:put32(at, value)
  whole(value, 4294967295)
  self:put16(at, value % 65536)
  self:put16(at + 2, math.floor(value / 65536))
end
function View:set(at, text) ffi.copy(self.p + at, text, #text) end
function View:fill(at, count, value) ffi.fill(self.p + at, count, value or 0) end
function View:bits(at, shift, count) return bit.band(bit.rshift(self:u16(at), shift), 2 ^ count - 1) end
function View:putBits(at, shift, count, value)
  whole(value, 2 ^ count - 1)
  self:put16(at, self:u16(at) + (value - self:bits(at, shift, count)) * 2 ^ shift)
end
function View:flag(at, index) return bit.band(self.p[at + math.floor(index / 8)], 2 ^ (index % 8)) ~= 0 end
function View:putFlag(at, index, on)
  local cell, mask = at + math.floor(index / 8), 2 ^ (index % 8)
  self.p[cell] = on and bit.bor(self.p[cell], mask) or bit.band(self.p[cell], 255 - mask)
end

local function view(bytes, base) return setmetatable({ p = bytes + base }, View) end

local function check(bytes, copy, index)
  local block = BLOCKS[index]
  local v = view(bytes, copy * COPY + block.at)
  local foot = block.size - 16
  if v:u32(foot + 8) ~= MAGIC or v:u32(foot + 4) ~= block.size or v:u16(foot + 12) ~= index - 1 then return end
  if Crypt.crc16(v:sub(0, block.size - 16)) ~= v:u16(foot + 14) then return end
  return v:u32(foot)
end

-- src/save.c:378
local function newer(a, b)
  if a == 0xFFFFFFFF and b == 0 then return false end
  if a == 0 and b == 0xFFFFFFFF then return true end
  return a > b
end

-- src/save.c:429
local function choose(bytes)
  local best, count, damaged
  for copy = 0, 1 do
    local first, second = check(bytes, copy, 1), check(bytes, copy, 2)
    if first and first == second then
      if not best or newer(first, count) then best, count = copy, first end
    elseif first or second then damaged = true end
  end
  return best, count, damaged
end

function HeartGoldImage.recognized(data)
  if type(data) ~= "string" or #data < SIZE then return false end
  for copy = 0, 1 do
    for _, block in ipairs(BLOCKS) do
      local foot = copy * COPY + block.at + block.size - 16
      if data:sub(foot + 5, foot + 12) == ffi.string(ffi.new("uint32_t[2]", block.size, MAGIC), 8) then return true end
    end
  end
  return false
end

function HeartGoldImage.open(data)
  if type(data) ~= "string" or #data < SIZE then return nil, "size" end
  local bytes = ffi.new("uint8_t[?]", SIZE)
  ffi.copy(bytes, data, SIZE)
  local copy, count, damaged = choose(bytes)
  if not copy then return nil, HeartGoldImage.recognized(data) and "damaged" or "unknown" end
  return setmetatable({ bytes = bytes, copy = copy, count = count, damaged = damaged }, HeartGoldImage)
end

function HeartGoldImage.new()
  local bytes = ffi.new("uint8_t[?]", SIZE)
  ffi.fill(bytes, SIZE, 0xFF)
  for _, block in ipairs(BLOCKS) do ffi.fill(bytes + block.at, block.size) end
  return setmetatable({ bytes = bytes, copy = 0, count = 1, fresh = true }, HeartGoldImage)
end

function HeartGoldImage:chunk(name) return view(self.bytes, self.copy * COPY + CHUNKS[name][1]) end

-- Both games use the same save blocks. Read the Trainer's game from the
-- chosen copy, since the first copy may be stale or damaged.
local VERSIONS = { [7] = "heartgold", [8] = "soulsilver" }
function HeartGoldImage:version() return VERSIONS[self:chunk("PLAYERDATA"):u8(0x20)] end

-- src/save.c:1200
function HeartGoldImage:stamp(name)
  local v, size = self:chunk(name), CHUNKS[name][2]
  v:put16(size - 4, Crypt.crc16(v:sub(0, size - 4)))
end

-- src/save.c:840
local function footer(v, size, count, index)
  v:put32(size, MAGIC)
  v:put32(size + 4, count)
  v:put32(size + 8, size)
  v:put16(size + 12, index)
  v:put16(size + 14, Crypt.crc16(v:sub(0, size + 14)))
end

-- src/save.c:950
function HeartGoldImage:extra(sector, size, index)
  local found, count
  for mirror = 0, 1 do
    local v = view(self.bytes, (sector + mirror * 64) * 0x1000)
    if v:u32(size) == MAGIC and v:u32(size + 8) == size and v:u16(size + 12) == index
        and v:u16(size + 14) == Crypt.crc16(v:sub(0, size + 14)) then
      local at = v:u32(size + 4)
      if not found or newer(at, count) then found, count = v, at end
    end
  end
  return found, count
end

function HeartGoldImage:putExtra(sector, size, index, write)
  local old, count = self:extra(sector, size, index)
  local body = old and old:sub(0, size) or ("\0"):rep(size)
  for mirror = 0, 1 do
    local v = view(self.bytes, (sector + mirror * 64) * 0x1000)
    v:set(0, body)
    write(v)
    footer(v, size, ((count or 0) + 1) % 4294967296, index)
  end
end

-- src/save.c:362
function HeartGoldImage:data()
  local base = self.copy * COPY
  for name, chunk in pairs(CHUNKS) do if chunk[3] then self:stamp(name) end end
  for index, block in ipairs(BLOCKS) do
    local v, foot = view(self.bytes, base + block.at), block.size - 16
    v:put32(foot, self.count)
    v:put32(foot + 4, block.size)
    v:put32(foot + 8, MAGIC)
    v:put16(foot + 12, index - 1)
    v:put16(foot + 14, Crypt.crc16(v:sub(0, foot)))
  end
  if self.fresh then ffi.copy(self.bytes + COPY, self.bytes, BLOCKS[2].at + BLOCKS[2].size) end
  return ffi.string(self.bytes, SIZE)
end

return HeartGoldImage
