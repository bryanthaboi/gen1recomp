local Text = require("src.save_convert.ds.Text")
local BlackMail = { SIZE = 0x38 }

local ENGLISH, BLACK, EMPTY, BLANK = 2, 21, 0xFF, 0xFFFF

-- ARM9 0x02008eac: owner, gender, language, version and kind, then the author and three lines of words.
function BlackMail.blank(v, at, version)
  v:fill(at, 0x38)
  v:put8(at + 5, ENGLISH)
  v:put8(at + 6, version or BLACK)
  v:put8(at + 7, EMPTY)
  v:fill(at + 8, 0x10, 0xFF)
  v:put16(at + 0x1E, BLANK)
  for i = 0, 2 do
    v:put16(at + 0x20 + i * 8, BLANK)
    v:put32(at + 0x24 + i * 8, 0xFFFFFFFF)
  end
end

function BlackMail.read(v, at)
  if v:u8(at + 7) > 11 then return nil end
  local units = {}
  for i = 0, 7 do
    local unit = v:u16(at + 8 + i * 2)
    if unit == BLANK then break end
    units[#units + 1] = unit
  end
  local author, bad = Text.read(units, 5)
  if not author then return nil, bad end
  local letter = { kind = v:u8(at + 7), author = author, gender = v:u8(at + 4) == 1 and "girl" or "boy",
    trainer = v:u16(at), word = v:u16(at + 0x1E), lines = {} }
  for i = 1, 3 do
    local from = at + 0x18 + i * 8
    local kind = v:u16(from)
    letter.lines[i] = { kind <= 6 and kind or 0, v:u16(from + 2), v:u16(from + 4), v:u16(from + 6) }
    if kind > 6 then letter.lines[i][2] = BLANK end
  end
  return letter
end

local function alike(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for key, value in pairs(a) do if not alike(value, b[key]) then return false end end
  for key in pairs(b) do if a[key] == nil then return false end end
  return true
end

function BlackMail.write(v, at, letter, secret, version)
  if not letter then
    if v:u8(at + 7) ~= EMPTY then BlackMail.blank(v, at, version) end
    return true
  end
  if alike(BlackMail.read(v, at), letter) then return true end
  local units, bad = Text.write(letter.author, 5, 7)
  if not units then return nil, bad end
  BlackMail.blank(v, at, version)
  v:put16(at, letter.trainer)
  v:put16(at + 2, secret or 0)
  v:put8(at + 4, letter.gender == "girl" and 1 or 0)
  v:put8(at + 7, letter.kind)
  for i, unit in ipairs(units) do v:put16(at + 6 + i * 2, unit) end
  v:put16(at + 0x1E, letter.word)
  for i, line in ipairs(letter.lines) do
    for k = 1, 4 do v:put16(at + 0x16 + i * 8 + k * 2, line[k]) end
  end
  return true
end

return BlackMail
