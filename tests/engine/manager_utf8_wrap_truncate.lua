package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local Font = require("src.render.Font")
local ManagerState = require("src.mods.ManagerState")

local function isValidUtf8(s)
  local i, n = 1, #s
  while i <= n do
    local b = s:byte(i)
    if b < 0x80 then
      i = i + 1
    else
      local len = b >= 0xF0 and 4 or b >= 0xE0 and 3 or b >= 0xC0 and 2 or 0
      if len == 0 or i + len - 1 > n then return false end
      for k = i + 1, i + len - 1 do
        local c = s:byte(k)
        if c < 0x80 or c > 0xBF then return false end
      end
      i = i + len
    end
  end
  return true
end

local function captureDraw(text, x, y, cols)
  local drawn = ""
  local oldDraw = Font.draw
  Font.draw = function(s) drawn = s return Font.width(s) end
  local ok, err = pcall(ManagerState.drawTruncated, text, x, y, cols)
  Font.draw = oldDraw
  if not ok then error(err, 0) end
  return drawn
end

local CHARMAP = {
  { code = 0x80, seq = "A" },
  { code = 0x84, seq = "E" },
  { code = 0x8B, seq = "L" },
  { code = 0x8E, seq = "O" },
  { code = 0x91, seq = "R" },
  { code = 0x96, seq = "W" },
  { code = 0x7F, seq = " " },
  { code = 0xBA, seq = "é" },
  { code = 0xBB, seq = "É" },
  { code = 0xBC, seq = "ç" },
}
for c = 0x61, 0x7A do
  CHARMAP[#CHARMAP + 1] = { code = 0xA0 + (c - 0x61), seq = string.char(c) }
end
for c = 0x41, 0x5A do
  CHARMAP[#CHARMAP + 1] = { code = 0x80 + (c - 0x41), seq = string.char(c) }
end

Font.load({ font = { charmap = CHARMAP } })

T.same(ManagerState.wrap("HELLO WORLD", 14), { "HELLO WORLD" })
T.same(ManagerState.wrap("HELLO WORLD", 7), { "HELLO", "WORLD" })
T.same(ManagerState.wrap("ABCDEFGHIJ", 4), { "ABCD", "EFGH", "IJ" })
T.eq(captureDraw("HELLO WORLD", 0, 0, 5), "HELLO")

local accentedTile = "Pokémon Édition Française"
local accentedLines = ManagerState.wrap(accentedTile, 12)
T.check(#accentedLines >= 2)
for _, line in ipairs(accentedLines) do
  T.check(isValidUtf8(line))
  T.check(Font.width(line) <= 12 * 8)
end
local accentedCut = captureDraw(accentedTile, 32, 16, 7)
T.eq(accentedCut, "Pokémon")
T.check(isValidUtf8(accentedCut))
T.check(Font.width(accentedCut) <= 7 * 8)

local g = love.graphics
local oldNewFont = g.newFont
local widths = {
  ["…"] = 5,
  ["“"] = 5,
  ["”"] = 5,
}
g.newFont = function()
  return {
    getWidth = function(_, text)
      local w, i, n = 0, 1, #text
      while i <= n do
        local b = text:byte(i)
        local len = b >= 0xF0 and 4 or b >= 0xE0 and 3 or b >= 0xC0 and 2 or 1
        local ch = text:sub(i, i + len - 1)
        if widths[ch] then
          w = w + widths[ch]
        elseif len >= 3 and (b >= 0xE3) then
          w = w + 12
        else
          w = w + 5
        end
        i = i + len
      end
      return w
    end,
    getHeight = function() return 12 end,
    getBaseline = function() return 10 end,
    setFilter = function() end,
  }
end

local ok, err = pcall(function()
  Font.load({ font = { charmap = {}, ttf = {} } })

  local zhName = "口袋妖怪黄简体中文汉化补丁"
  local zhLines = ManagerState.wrap(zhName, 8)
  T.same(zhLines, { "口袋妖怪黄", "简体中文汉", "化补丁" })
  for _, line in ipairs(zhLines) do
    T.check(isValidUtf8(line))
    T.check(Font.width(line) <= 8 * 8)
  end
  local zhCut = captureDraw(zhName, 32, 24, 6)
  T.eq(zhCut, "口袋妖怪")
  T.check(isValidUtf8(zhCut))
  T.check(Font.width(zhCut) <= 6 * 8)

  local accentedTtf = "Édition Spéciale Pokémon"
  local accentedTtfLines = ManagerState.wrap(accentedTtf, 10)
  T.same(accentedTtfLines, { "Édition Spéciale", "Pokémon" })
  for _, line in ipairs(accentedTtfLines) do
    T.check(isValidUtf8(line))
    T.check(Font.width(line) <= 10 * 8)
  end
  local accentedTtfCut = captureDraw(accentedTtf, 32, 24, 10)
  T.eq(accentedTtfCut, "Édition Spéciale")
  T.check(isValidUtf8(accentedTtfCut))

  local narrow3Byte = "A…“B”C"
  T.eq(captureDraw(narrow3Byte, 32, 24, 4), narrow3Byte)
end)
g.newFont = oldNewFont
Font.load({ font = { charmap = {} } })
if not ok then error(err, 0) end

T.finish("manager utf8 wrap truncate")
