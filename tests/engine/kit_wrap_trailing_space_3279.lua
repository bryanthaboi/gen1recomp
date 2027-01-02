-- #3279: LOVE's Font:getWrap keeps the space it broke on, uncounted, so a full
-- line measured wider than its box and centring pushed the first letter of the
-- launcher's trust note under the scroll region's clip.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check = T.check
love = love or require("tests.love_stub")

local Kit = require("src.ui.kit.Kit")

local CHAR = 6
local face = {}
function face:getWidth(str) return #str * CHAR end
function face:getHeight() return 12 end
-- Same rule as LOVE 11: the break space stays on the line and is free.
function face:getWrap(str, limit)
  local lines, line = {}, ""
  for word, space in str:gmatch("(%S+)(%s*)") do
    if line ~= "" and self:getWidth(line .. word) > limit then
      lines[#lines + 1] = line
      line = ""
    end
    line = line .. word .. space
  end
  lines[#lines + 1] = line
  return limit, lines
end

Kit.clearCaches()
Kit.fonts = { micro = face, small = face }

local NOTE = "if you did not get this from the github or a link from the discord"
local _, raw = face:getWrap(NOTE, 18 * CHAR)
check(face:getWidth(raw[1]) > 18 * CHAR, "the stub face overhangs like LOVE's")

local overhang, trailing, lost = 0, 0, 0
for w = 10 * CHAR, 80 * CHAR do
  local lines = Kit.wrapLines("micro", NOTE, w)
  for _, line in ipairs(lines) do
    if Kit.textWidth("micro", line) > w then overhang = overhang + 1 end
    if line:find(" $") then trailing = trailing + 1 end
  end
  if table.concat(lines, " ") ~= NOTE then lost = lost + 1 end
end
check(overhang == 0, "no wrapped line is wider than its box (" .. overhang .. ")")
check(lost == 0, "every word survives the wrap (" .. lost .. ")")
check(trailing == 0, "no wrapped line ends in a space (" .. trailing .. ")")

Kit.clearCaches()
T.finish("kit_wrap_trailing_space_3279")
