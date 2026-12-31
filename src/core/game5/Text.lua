-- English message banks. Layout and string iteration follow Aletheia's
-- arm9/msgdata.c (MSGDATA_ReadString). Keep variable slots until display.
local Species = require("src.core.game5.Species")
local Binary = require("src.import.gen5.Binary")
local bxor = require("bit").bxor
local DSHooks = require("src.mods.DSHooks")
local Text = {}
Text.__index = Text

local function character(c)
  if c < 128 then return string.char(c) end
  if c < 2048 then return string.char(192 + math.floor(c/64), 128 + c%64) end
  return string.char(224 + math.floor(c/4096), 128 + math.floor(c/64)%64, 128 + c%64)
end

Text.character = character

-- WORDSET_AppendUnpackedString stores nine-bit character indices least
-- significant bit first. The early English trainer names are all Latin-1.
local function unpackName(units)
  local out, word, bits = {}, 0, 0
  for i=2,#units do
    word, bits = word + units[i]*2^bits, bits+16
    while bits>=9 do
      local code = word%512
      if code==511 then return table.concat(out) end
      out[#out+1] = code<256 and character(code) or "?"
      word,bits = math.floor(word/512),bits-9
    end
  end
  return table.concat(out)
end

function Text.new(cart)
  return setmetatable({cart=cart, banks={{},{}}}, Text)
end

function Text:bank(id, story)
  local cache = self.banks[story and 2 or 1]
  if not cache[id] then
    cache[id] = Binary.reader(self.cart:member(story and "a/0/0/3" or "a/0/0/2", id))
  end
  return cache[id]
end

function Text:get(bank, index, story)
  local words = self.cart.words and self.cart.words[story and "story:"..bank or bank]
  if words and words[index] then return DSHooks.tokens(words[index]) end
  if not story then index = Species.line(bank, index) end
  local r = self:bank(bank, story)
  assert(index >= 0 and index < r.u16(2), "Missing Black message")
  local base = r.u32(12)
  local entry = base + 4 + index * 8
  local pos, size = base + r.u32(entry), r.u16(entry + 4)
  local mask = ((index + 3) * 0x2983) % 65536
  local units = {}
  for i = 1, size do
    local c = bxor(r.u16(pos + (i-1)*2), mask)
    if c == 0xffff then break end
    units[i] = c
    mask = mask * 8 % 65536 + math.floor(mask / 8192)
  end
  if units[1]==0xf100 then return unpackName(units) end
  local out, i = {}, 1
  while i <= #units do
    local c = units[i]
    if c == 0xf000 then
      local kind, n = units[i+1], units[i+2]
      out[#out+1] = ("{%04x:%d}"):format(kind, n > 0 and units[i+3] or 0)
      i = i + n + 2
    else
      out[#out+1] = c == 0xfffe and "\n" or character(c)
    end
    i = i + 1
  end
  return table.concat(out)
end

return Text
