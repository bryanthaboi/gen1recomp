local ffi = require("ffi")
local Crypt = require("src.save_convert.ds.Crypt")
local view = require("src.save_convert.ds.View").new
local BlackImage = {}
BlackImage.__index = BlackImage

local SIZE, COPY, MAGIC = 0x80000, 0x24000, 0x31053527
local LIST, FOOT, LENGTH = 0x23F00, 0x23F8C, 0x23F9C
-- ARM9 0x0209da28: the save blocks in order, each followed by its write count and its CRC.
local ROWS = {
  { "BOXES", 0x3E0 }, { "BOX1", 0xFF0 }, { "BOX2", 0xFF0 }, { "BOX3", 0xFF0 }, { "BOX4", 0xFF0 }, { "BOX5", 0xFF0 },
  { "BOX6", 0xFF0 }, { "BOX7", 0xFF0 }, { "BOX8", 0xFF0 }, { "BOX9", 0xFF0 }, { "BOX10", 0xFF0 }, { "BOX11", 0xFF0 },
  { "BOX12", 0xFF0 }, { "BOX13", 0xFF0 }, { "BOX14", 0xFF0 }, { "BOX15", 0xFF0 }, { "BOX16", 0xFF0 },
  { "BOX17", 0xFF0 }, { "BOX18", 0xFF0 }, { "BOX19", 0xFF0 }, { "BOX20", 0xFF0 }, { "BOX21", 0xFF0 },
  { "BOX22", 0xFF0 }, { "BOX23", 0xFF0 }, { "BOX24", 0xFF0 }, { "BAG", 0x9C0 }, { "PARTY", 0x534 },
  { "TRAINER", 0x68 }, { "PLACE", 0x9C }, { "TOWER", 0x1338 }, { "PALPAD", 0x7C4 }, { "FRIENDS", 0xD54 },
  { "CGEAR", 0x2C }, { "CARD", 0x658 }, { "GIFTS", 0xA94 }, { "DREAM", 0x1AC }, { "CHATTER", 0x3EC },
  { "STARTED", 0x5C }, { "RECORDS", 0x1E0 }, { "BLOCK39", 0xA8 }, { "MAIL", 0x460 }, { "ACTORS", 0x1400 },
  { "MUSICAL", 0x2A4 }, { "CITY", 0x2DC }, { "INFRARED", 0x34C }, { "EVENTS", 0x3EC }, { "GTS", 0xF8 },
  { "TOURNAMENT", 0x2FC }, { "PUZZLE", 0x94 }, { "BATTLEBOX", 0x35C }, { "DAYCARE", 0x1CC }, { "BOULDERS", 0x168 },
  { "MISC", 0xEC }, { "ENTRALINK", 0x1B0 }, { "READY", 0x1C }, { "POKEDEX", 0x4D4 }, { "ROAMERS", 0x34 },
  { "SUBWAYRUN", 0x3C }, { "SUBWAY", 0x1AC }, { "SUBWAYWIFI", 0xB90 }, { "ONLINE", 0x9C }, { "FOREST", 0x850 },
  { "PHRASES", 0x28 }, { "SURVEY", 0x284 }, { "BLOCK64", 0x10 }, { "INSTITUTE", 0x5C }, { "BLOCK66", 0x16C },
  { "BLOCK67", 0x40 }, { "BLOCK68", 0xFC },
}
-- ARM9 0x02019a50: these are scrambled with the seed in their last word.
local SEALED = { GIFTS = { 0, 0xA90 }, RECORDS = { 4, 0x1DC }, FOREST = { 0, 0x84C } }

local CHUNKS, at = {}, 0
for _, row in ipairs(ROWS) do
  CHUNKS[row[1]] = { at, row[2] }
  at = math.ceil((at + row[2] + 4) / 0x100) * 0x100
end
BlackImage.chunks, BlackImage.size = CHUNKS, SIZE

local function footer(bytes, copy)
  local v = view(bytes, copy * COPY)
  if v:u32(FOOT + 4) ~= LENGTH or v:u32(FOOT + 8) ~= MAGIC then return end
  if Crypt.crc16(v:sub(LIST, FOOT - LIST)) ~= v:u16(FOOT + 14) then return end
  return v:u32(FOOT)
end

local function newer(a, b)
  if a == 0xFFFFFFFF and b == 0 then return false end
  if a == 0 and b == 0xFFFFFFFF then return true end
  return a > b
end

local function sound(bytes, copy, index, crc)
  local chunk = CHUNKS[ROWS[index][1]]
  local v = view(bytes, copy * COPY + chunk[1])
  return Crypt.crc16(v:sub(0, chunk[2])) == crc
end

-- ARM9 0x02031fe0: a damaged block comes from the other copy if that one still matches.
local function complete(bytes, copy)
  local list, borrow = view(bytes, copy * COPY + LIST), {}
  for index in ipairs(ROWS) do
    local crc = list:u16(index * 2 - 2)
    if not sound(bytes, copy, index, crc) then
      if not sound(bytes, 1 - copy, index, crc) then return end
      borrow[#borrow + 1] = index
    end
  end
  return borrow
end

local function choose(bytes)
  local counts = { [0] = footer(bytes, 0), footer(bytes, 1) }
  local first = counts[1] and (not counts[0] or newer(counts[1], counts[0])) and 1 or 0
  for _, copy in ipairs({ first, 1 - first }) do
    local borrow = counts[copy] and complete(bytes, copy)
    if borrow then return copy, counts[copy], borrow, copy ~= first end
  end
end

function BlackImage.recognized(data)
  if type(data) ~= "string" or #data < SIZE then return false end
  local mark = ffi.string(ffi.new("uint32_t[2]", LENGTH, MAGIC), 8)
  for copy = 0, 1 do
    local from = copy * COPY + FOOT + 4
    if data:sub(from + 1, from + 8) == mark then return true end
  end
  return false
end

function BlackImage.open(data)
  if type(data) ~= "string" or #data < SIZE then return nil, "size" end
  local bytes = ffi.new("uint8_t[?]", SIZE)
  ffi.copy(bytes, data, SIZE)
  local copy, count, borrow, damaged = choose(bytes)
  if not copy then return nil, BlackImage.recognized(data) and "damaged" or "unknown" end
  for _, index in ipairs(borrow) do
    local chunk = CHUNKS[ROWS[index][1]]
    ffi.copy(bytes + copy * COPY + chunk[1], bytes + (1 - copy) * COPY + chunk[1], chunk[2] + 4)
  end
  return setmetatable({ bytes = bytes, copy = copy, count = count, damaged = damaged }, BlackImage)
end

function BlackImage.new()
  local bytes = ffi.new("uint8_t[?]", SIZE)
  ffi.fill(bytes, SIZE, 0xFF)
  ffi.fill(bytes, 2 * COPY)
  local image = setmetatable({ bytes = bytes, copy = 0, count = 1, fresh = true }, BlackImage)
  for _, row in ipairs(ROWS) do image:chunk(row[1]):put16(row[2], 1) end
  return image
end

function BlackImage:chunk(name) return view(self.bytes, self.copy * COPY + CHUNKS[name][1]) end

local VERSIONS = { [20] = "white", [21] = "black" }
function BlackImage.number(version) return version == "white" and 20 or 21 end
function BlackImage:version() return VERSIONS[self:chunk("TRAINER"):u8(0x1F)] end

-- ARM9 0x0209da10: a file outside the main save, its two copies, its size and its number.
local FILES = { FAME = { 0x7C800, 0x7E000, 0x155C, 8 } }
-- ARM9 0x020087a8
local PRESENT, MARKS, COUNTS = 0xC21E, 0x30, 0x44

local function pad(size) return math.ceil((size + 4) / 0x100) * 0x100 end

local function fileCount(bytes, at, size)
  local v, foot = view(bytes, at), pad(size) + 4
  if v:u32(foot + 4) ~= foot + 16 or v:u32(foot + 8) ~= MAGIC then return end
  if Crypt.crc16(v:sub(foot - 4, 4)) ~= v:u16(foot + 14) then return end
  if Crypt.crc16(v:sub(0, size)) ~= v:u16(foot - 4) then return end
  return v:u32(foot)
end

function BlackImage:file(name)
  local row, trainer = FILES[name], self:chunk("TRAINER")
  if trainer:u16(MARKS + row[4] * 2) ~= PRESENT then return end
  local first, second = fileCount(self.bytes, row[1], row[3]), fileCount(self.bytes, row[2], row[3])
  if not first and not second then return end
  local other = second and (not first or newer(second, first))
  return view(self.bytes, other and row[2] or row[1]), other and second or first
end

function BlackImage:putFile(name, fill)
  local row, trainer = FILES[name], self:chunk("TRAINER")
  local _, count = self:file(name)
  local size, foot = row[3], pad(row[3]) + 4
  count = (count or 0) + 1
  local bytes = ffi.new("uint8_t[?]", foot + 16)
  local v = view(bytes, 0)
  fill(v)
  local crc = Crypt.crc16(v:sub(0, size))
  v:put16(size, count % 65536)
  v:put16(size + 2, crc)
  v:put16(foot - 4, crc)
  v:put32(foot, count)
  v:put32(foot + 4, foot + 16)
  v:put32(foot + 8, MAGIC)
  v:put16(foot + 14, Crypt.crc16(v:sub(foot - 4, 4)))
  ffi.copy(self.bytes + row[1], bytes, foot + 16)
  ffi.copy(self.bytes + row[2], bytes, foot + 16)
  trainer:put16(MARKS + row[4] * 2, PRESENT)
  trainer:put32(COUNTS + row[4] * 4, count)
end

local function total(text)
  local sum = 0
  for i = 1, #text do sum = sum + text:byte(i) end
  return sum % 65536
end

function BlackImage:unseal(name)
  local v, from, to = self:chunk(name), SEALED[name][1], SEALED[name][2]
  local bytes = ffi.new("uint8_t[?]", CHUNKS[name][2])
  ffi.copy(bytes, v:sub(0, from), from)
  ffi.copy(bytes + from, Crypt.stream(v:sub(from, to - from), v:u32(to)), to - from)
  local plain = view(bytes, 0)
  plain.keep = bytes
  return plain
end

function BlackImage:seal(name, plain)
  local v, from, to = self:chunk(name), SEALED[name][1], SEALED[name][2]
  local body = plain:sub(from, to - from)
  v:set(0, plain:sub(0, from))
  if name == "RECORDS" then v:put16(to, total(body)) end
  v:set(from, Crypt.stream(body, v:u32(to)))
end

function BlackImage:data()
  local base = self.copy * COPY
  local list = view(self.bytes, base + LIST)
  for index, row in ipairs(ROWS) do
    local v, size = self:chunk(row[1]), row[2]
    local crc = Crypt.crc16(v:sub(0, size))
    v:put16(size + 2, crc)
    list:put16(index * 2 - 2, crc)
  end
  local v = view(self.bytes, base)
  v:put32(FOOT, self.count)
  v:put32(FOOT + 4, LENGTH)
  v:put32(FOOT + 8, MAGIC)
  v:put16(FOOT + 12, 0)
  v:put16(FOOT + 14, Crypt.crc16(v:sub(LIST, FOOT - LIST)))
  ffi.copy(self.bytes + (1 - self.copy) * COPY, self.bytes + base, COPY)
  return ffi.string(self.bytes, SIZE)
end

return BlackImage
