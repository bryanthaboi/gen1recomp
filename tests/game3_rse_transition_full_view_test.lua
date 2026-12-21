package.path = "./?.lua;./?/init.lua;" .. package.path

local failures = 0
local function check(ok, label)
  print((ok and "PASS " or "FAIL ") .. label)
  if not ok then failures = failures + 1 end
end

love = require("tests.love_stub")

local BT = require("src.core.game3.battle_transition")
local A = require("src.core.game3.battle_transition_rse_a")
local H = BT.H
local DW, DH = H.DW, H.DH

local function upvalue(fn, wanted)
  for i = 1, 255 do
    local name, value = debug.getupvalue(fn, i)
    if not name then return nil end
    if name == wanted then return value end
  end
end
local viewFor = upvalue(BT.drawWorld, "viewFor")
check(type(viewFor) == "function", "found viewFor")
if not viewFor then os.exit(1) end

local rects
local G = {
  setColor = function() end,
  rectangle = function(_, x, y, w, h) rects[#rects + 1] = { x, y, w, h } end,
}

local function whiteBars(emptyWin0, x)
  local DEF = {}
  A.registerWhiteBars(DEF, { WHITE_BARS_FADE = 1 }, H, emptyWin0)
  local def = DEF[1]
  local fx = { def = def, buf1 = {}, T = {} }
  for y = 0, DH - 1 do
    fx.buf1[y] = 16
    fx.buf1[y + DH] = x
  end
  local R = viewFor(8, 16, DW + 16, DH + 32)
  rects = {}
  def.post(fx, R, G)
  local above, below, xs = false, false, {}
  for _, r in ipairs(rects) do
    if r[2] < 0 then above = true end
    if r[2] >= DH then below = true end
    if r[2] < 0 or r[2] >= DH then xs[r[1]] = true end
  end
  return above, below, xs, R
end

local above, below = whiteBars(false, 0)
check(above and below, "Emerald white bars cover the rows above and below the GBA screen")
local _, _, xs, R = whiteBars(false, 120)
local only = next(xs)
check(only == R.hmap(120) and next(xs, only) == nil,
  "rows outside the GBA screen slide in with their bar: " .. tostring(only))
above, below = whiteBars(true, 0)
check(above and below, "Ruby and Sapphire white bars cover the whole view")

local ID = setmetatable({}, { __index = function(_, k) return k end })
local RSE = {}
A.register(RSE, ID, H)
local draws
local GR = { draw = function(_, q, x, y) draws[#draws + 1] = { q.vx, q.vy, q.vw, x, y } end }
GR.newQuad = function()
  return { setViewport = function(self, x, y, w) self.vx, self.vy, self.vw = x, y, w end }
end
local img = { getDimensions = function() return 256, 256 end }
local function rows(view)
  draws = {}
  A.drawRows(GR, img, function() return 0 end, function() return 0 end, view)
  local top, bottom, cover = math.huge, -math.huge, {}
  for _, d in ipairs(draws) do
    top, bottom = math.min(top, d[5]), math.max(bottom, d[5])
    cover[d[5]] = (cover[d[5]] or 0) + d[3]
  end
  return top, bottom, cover
end
local top, bottom, cover = rows(viewFor(8, 16, DW + 16, DH + 32))
check(top == -16 and bottom == DH + 15, "a BG layer fills every row of the view: " .. top .. ".." .. bottom)
check(cover[-16] == DW + 16 and cover[0] == DW + 16, "a BG layer fills every column of the view")
draws = {}
A.drawRows(GR, img, function() return 0 end, function() return 0 end, viewFor(0, 0, DW, DH))
check(#draws == DH and draws[1][1] == 0 and draws[1][3] == DW and draws[1][4] == 0,
  "the GBA screen alone draws exactly as before")

local backdrop = { getDimensions = function() return 256, 512 end }
draws = {}
A.drawRows(GR, backdrop, function() return 0 end, function() return 256 end, viewFor(8, 16, DW + 16, DH + 32), DW, DH)
local inside, rowsSeen = true, {}
for _, d in ipairs(draws) do
  if d[1] < 0 or d[1] + d[3] > DW or d[2] < 256 or d[2] >= 256 + DH then inside = false end
  rowsSeen[d[5]] = (rowsSeen[d[5]] or 0) + d[3]
end
check(inside, "a backdrop past the GBA screen samples the visible screen, never the unused tilemap")
check(rowsSeen[-16] == DW + 16 and rowsSeen[DH + 15] == DW + 16, "the backdrop fills the whole view")

GR.setColor = function() end
GR.setBlendMode = function() end
local aqua = RSE.AQUA
local fx = { def = aqua, pattern = true, patternImage = function() return img end,
  bldAlpha1 = { 16, 0 }, hofs1 = { const = 40 } }
draws = {}
aqua.draw(fx, viewFor(80, 16, DW + 160, DH + 32), GR)
local left, right, low, high = math.huge, -math.huge, math.huge, -math.huge
for _, d in ipairs(draws) do
  left, right = math.min(left, d[4]), math.max(right, d[4] + d[3])
  low, high = math.min(low, d[5]), math.max(high, d[5])
end
check(#draws > 0 and left == 0 and right == DW and low == 0 and high == DH - 1,
  "a pattern logo stays on the GBA screen and never repeats into a wide view")

print((failures == 0 and "PASS " or "FAIL ") .. "game3_rse_transition_full_view_test")
os.exit(failures == 0 and 0 or 1)
