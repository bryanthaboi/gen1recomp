local ffi = require("ffi")
local bit = require("bit")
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

function View.new(bytes, base) return setmetatable({ p = bytes + base }, View) end

return View
