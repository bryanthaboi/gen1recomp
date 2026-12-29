local Text = {}

local pattern = "[%z\1-\127\194-\244][\128-\191]*"

local function code(ch)
  local a, b, c, d = ch:byte(1, 4)
  if a < 128 then return a end
  if a < 224 then return (a - 192) * 64 + b - 128 end
  if a < 240 then return (a - 224) * 4096 + (b - 128) * 64 + c - 128 end
  return (a - 240) * 262144 + (b - 128) * 4096 + (c - 128) * 64 + d - 128
end

-- charmap.txt:2
local kana = "　ぁあぃいぅうぇえぉおかがきぎくぐけげこごさざしじすずせぜそぞただちぢっつづてでとどなにぬねのはばぱひびぴふぶぷへべぺほぼぽまみむめもゃやゅゆょよらりるれろわをんァアィイゥウェエォオカガキギクグケゲコゴサザシジスズセゼソゾタダチヂッツヅテデトドナニヌネノハバパヒビピフブプヘベペホボポマミムメモャヤュユョヨラリルレロワヲン０１２３４５６７８９ＡＢＣＤＥＦＧＨＩＪＫＬＭＮＯＰＱＲＳＴＵＶＷＸＹＺａｂｃｄｅｆｇｈｉｊｋｌｍｎｏｐｑｒｓｔｕｖｗｘｙｚ"
local toId, fromId = {}, {}
do
  local id = 1
  for ch in kana:gmatch(pattern) do toId[ch], fromId[id], id = id, ch, id + 1 end
end

local function font() return require("src.core.game4.Font") end

function Text.glyph4(id)
  if id == 0x1E2 then return " " end
  return font().character(id) or fromId[id]
end

function Text.read(units, generation)
  local out = {}
  for i, unit in ipairs(units) do
    local ch
    if generation == 4 then ch = Text.glyph4(unit)
    elseif unit >= 32 and (unit < 0xD800 or unit > 0xDFFF) and unit < 0xFFF0 then
      ch = require("src.core.game5.Text").character(unit)
    end
    if not ch then return nil, unit end
    out[i] = ch
  end
  return table.concat(out)
end

function Text.write(text, generation, most)
  local out = {}
  for ch in tostring(text):gmatch(pattern) do
    local unit
    if generation == 4 then unit = font().id(ch) or toId[ch] else unit = code(ch) end
    if not unit or unit > 0xFFEF then return nil, ch end
    out[#out + 1] = unit
  end
  if #out > most then return nil, "length" end
  return out
end

function Text.field(v, at, count)
  local units = {}
  for i = 0, count - 1 do
    local unit = v:u16(at + i * 2)
    if unit == 0xFFFF then break end
    units[#units + 1] = unit
  end
  return Text.read(units, 4)
end

function Text.putField(v, at, count, text)
  if v:u16(at) ~= 0 and Text.field(v, at, count) == text then return true end
  local units, bad = Text.write(text or "", 4, count - 1)
  if not units then return nil, bad end
  units[#units + 1] = 0xFFFF
  for i, unit in ipairs(units) do v:put16(at + i * 2 - 2, unit) end
  return true
end

return Text
