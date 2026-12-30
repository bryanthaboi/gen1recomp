local bit = require("bit")
local Crypt = require("src.save_convert.ds.Crypt")
local BlackImage = require("src.save_convert.ds.BlackImage")
local BlackMail = require("src.save_convert.ds.BlackMail")
local Mon = require("src.save_convert.ds.Mon")
local BlackBlank = {}

local EMPTY_BOX, EMPTY_PARTY = Mon.pack(("\0"):rep(Mon.BOX)), Mon.pack(("\0"):rep(Mon.PARTY[5]))
local CONSOLE, SEED, EPOCH = "\0\9\191\17\34\51", 0xCFCB0000, 946684800
-- ARM9 0x0200a544: the Props of a new Prop Case.
local PROPS = "\3\5\1\16\0\0\1\136\68\24\8\2"

local function hex(text)
  return (text:gsub("%s", ""):gsub("%x%x", function(pair) return string.char(tonumber(pair, 16)) end))
end
-- ARM9 0x020a7174
local GEAR = hex("0004000000040400040404000404040481838200040404040404040000040400000400")

local fill = {}

-- ARM9 0x02007464
function fill.BOXES(v)
  for box = 1, 24 do
    local text = "BOX " .. box
    for i = 1, #text do v:put16(4 + (box - 1) * 0x28 + i * 2 - 2, text:byte(i)) end
    v:put16(4 + (box - 1) * 0x28 + #text * 2, 0xFFFF)
    v:put8(0x3C3 + box, (box - 1) % 16)
  end
  v:put8(0x3DD, 8)
end

for box = 1, 24 do
  fill["BOX" .. box] = function(v) for i = 0, 29 do v:set(i * Mon.BOX, EMPTY_BOX) end end
end

function fill.PARTY(v)
  v:put32(0, 6)
  for i = 0, 5 do v:set(8 + i * Mon.PARTY[5], EMPTY_PARTY) end
end

function fill.TRAINER(v, p)
  v:put16(0, 0x201)
  v:put8(0x1E, 2)
  v:put8(0x1F, BlackImage.number(p.version))
  -- Overlay 88 0x021bc4b8
  v:put8(0x20, p.trainerId % 8 + (p.gender == "girl" and 8 or 0))
end

function fill.PLACE(v) v:put16(0x76, 0x1AB) end

local crcs = {}
for i = 0, 255 do
  local value = i
  for _ = 1, 8 do
    value = value % 2 == 1 and bit.bxor(bit.rshift(value, 1), 0xEDB88320) or bit.rshift(value, 1)
  end
  crcs[i] = value
end
local function crc32(text)
  local value = -1
  for i = 1, #text do
    value = bit.bxor(bit.rshift(value, 8), crcs[bit.band(bit.bxor(value, text:byte(i)), 255)])
  end
  return bit.bnot(value) % 4294967296
end

function fill.PALPAD(v)
  v:set(0, hex("400000005209000028f966b87e88e69e"))
  v:set(0x24, "JARI")
  v:put32(0x3C, crc32(v:sub(0, 0x3C)))
end

function fill.CGEAR(v) v:set(0, GEAR) end
local SEALED = { GIFTS = 0xA90, RECORDS = 0x1DC, FOREST = 0x84C }

function fill.DREAM(v)
  v:set(0, hex("000101daffffffff"))
  for at = 0x120, 0x188, 0x1A do v:put8(at, 0x7E) end
  v:put8(0x1A6, 0x7F)
end

function fill.STARTED(v, p, now)
  now = math.max(EPOCH, now)
  local date, elapsed = os.date("!*t", now), now - EPOCH
  v:set(8, CONSOLE)
  v:put8(0xE, 1)
  v:put8(0xF, 1)
  v:put8(0x10, 1)
  for i, value in ipairs({ date.year - 2000, date.month, date.day, date.wday - 1, date.hour, date.min, date.sec }) do
    v:put32(0x10 + i * 4, value)
  end
  v:put32(0x30, math.floor(elapsed / 86400))
  v:put32(0x34, elapsed)
end

function fill.BLOCK39(v)
  v:put32(0, 2)
  for at = 0xC, 0xA4, 8 do v:put32(at, 0xFFFFFFFF) end
end

function fill.MAIL(v, p)
  for i = 0, 19 do BlackMail.blank(v, i * BlackMail.SIZE, BlackImage.number(p.version)) end
end

function fill.MUSICAL(v)
  for at = 0x1B0, 0x1DA, 6 do v:put8(at, 10) end
  for at = 0x1E0, 0x204, 4 do v:put8(at, 4) end
  v:set(0x258, PROPS)
  v:set(0x278, PROPS)
end

function fill.CITY(v)
  v:put8(2, 2)
  v:fill(0x1E8, 20, 0xFF)
  v:put8(0x1FE, 10)
end

function fill.INFRARED(v) v:put8(0x348, 0x7F) end
function fill.PUZZLE(v) v:put32(0, 0xFFFFFFFF) end

function fill.BATTLEBOX(v)
  for i = 0, 5 do v:set(i * Mon.BOX, EMPTY_BOX) end
  v:set(0x330, hex("42004f00580020003100ffff"))
end

function fill.BOULDERS(v) v:fill(0, 0x168, 0xFF) end

function fill.MISC(v)
  for at, text in pairs({ [0x20] = "Hello!", [0x32] = "Thanks!" }) do
    for i = 1, #text do v:put8(at + i * 2 - 2, text:byte(i)) end
    v:put16(at + #text * 2, 0xFFFF)
  end
  v:fill(0x47, 3, 0xFF)
end

function fill.ENTRALINK(v)
  v:set(0, hex("43152fdd8d4b"))
  v:put8(0x1A0, 0x30)
end

function fill.READY(v) v:fill(0, 26, 0x19) end
function fill.POKEDEX(v) v:put32(0, 0xBEEFCAFE) end
function fill.SUBWAY(v) v:put8(3, 1) end
function fill.ONLINE(v) v:set(0, CONSOLE) end
function fill.PHRASES(v)
  v:set(0, hex("000001008f05ffff 01000000d205ffff 02000000cd05ffff 030000006706ffff 02000d007305ffff"))
end
function fill.SURVEY(v) v:set(0x281, "\8\29") end

function BlackBlank.new(p, now)
  local image = BlackImage.new()
  for name, run in pairs(fill) do run(image:chunk(name), p, now) end
  for name, at in pairs(SEALED) do
    local plain = image:unseal(name)
    plain:fill(0, at)
    image:chunk(name):put32(at, SEED)
    image:seal(name, plain)
  end
  return image
end

BlackBlank.EMPTY_BOX, BlackBlank.EMPTY_PARTY = EMPTY_BOX, EMPTY_PARTY
return BlackBlank
