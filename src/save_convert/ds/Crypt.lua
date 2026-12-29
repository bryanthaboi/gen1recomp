local bit = require("bit")
local bxor, band, rshift, lshift = bit.bxor, bit.band, bit.rshift, bit.lshift
local char, byte, concat = string.char, string.byte, table.concat
local Crypt = {}

-- src/math_util.c:154
local function advance(seed)
  local low = seed % 65536
  local high = (seed - low) / 65536
  return (((high * 0x4E6D + low * 0x41C6) % 65536) * 65536 + low * 0x4E6D + 0x6073) % 4294967296
end
Crypt.advance = advance

-- src/math_util.c:143
function Crypt.stream(data, seed)
  assert(#data % 2 == 0)
  local out, n = {}, 0
  for at = 1, #data, 2 do
    seed = advance(seed)
    local key = (seed - seed % 65536) / 65536
    local a, b = byte(data, at, at + 1)
    n = n + 1
    out[n] = char(bxor(a, key % 256), bxor(b, rshift(key, 8)))
  end
  return concat(out)
end

-- src/pokemon.c:3941
function Crypt.sum(data)
  local total = 0
  for at = 1, #data, 2 do
    local a, b = byte(data, at, at + 1)
    total = total + a + b * 256
  end
  return total % 65536
end

local orders = {}
for a = 0, 3 do
  for b = 0, 3 do
    for c = 0, 3 do
      if a ~= b and b ~= c and a ~= c then orders[#orders + 1] = { a, b, c, 6 - a - b - c } end
    end
  end
end

local function order(pid) return orders[band(rshift(pid % 0x40000, 13), 31) % 24 + 1] end

function Crypt.gather(data, pid)
  local out = {}
  for at, block in ipairs(order(pid)) do out[block + 1] = data:sub(at * 32 - 31, at * 32) end
  return concat(out)
end

function Crypt.scatter(data, pid)
  local out = {}
  for at, block in ipairs(order(pid)) do out[at] = data:sub(block * 32 + 1, block * 32 + 32) end
  return concat(out)
end

local crc = {}
for i = 0, 255 do
  local value = lshift(i, 8)
  for _ = 1, 8 do
    value = band(value, 0x8000) ~= 0 and bxor(lshift(value, 1), 0x1021) or lshift(value, 1)
    value = band(value, 0xFFFF)
  end
  crc[i] = value
end

-- src/math_util.c:159
function Crypt.crc16(data, from, to)
  local value = 0xFFFF
  for at = from or 1, to or #data do
    value = bxor(band(lshift(value, 8), 0xFFFF), crc[bxor(rshift(value, 8), byte(data, at))])
  end
  return value
end

return Crypt
