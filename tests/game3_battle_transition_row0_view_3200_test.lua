#!/usr/bin/env luajit
package.path = "./?.lua;./?/init.lua;" .. package.path

local bit = require("bit")

local failed = 0
local function check(cond, msg)
  if cond then
    print("[ok] " .. msg)
  else
    failed = failed + 1
    print("[FAIL] " .. msg)
  end
end

local spans, shifts, color = {}, {}, { 1, 1, 1, 1 }
local function newQuad()
  local q = { vp = { 0, 0, 0, 0 } }
  function q:setViewport(x, y, w, h) self.vp = { x, y, w, h } end
  return q
end
local function newCanvas(w, h)
  local c = {}
  function c:getWidth() return w end
  function c:getHeight() return h end
  function c:setFilter() end
  function c:setWrap() end
  return c
end
local noop = function() end
love = {
  graphics = {
    push = noop, pop = noop, origin = noop, setCanvas = noop, translate = noop, clear = noop,
    setBlendMode = noop, polygon = noop,
    newCanvas = newCanvas, newQuad = function() return newQuad() end,
    setColor = function(r, g, b, a) color = { r, g, b, a or 1 } end,
    rectangle = function(_, x, y, w, h)
      if color[1] == 0 and color[2] == 0 and color[3] == 0 and color[4] == 1 then
        for row = y, y + h - 1 do
          local s = spans[row] or {}
          s[#s + 1] = x
          s[#s + 1] = x + w
          spans[row] = s
        end
      end
    end,
    draw = function(_, q, _, y)
      if type(q) == "table" and q.vp then
        for row = y, y + q.vp[4] - 1 do shifts[row] = { q.vp[1], q.vp[2] - y } end
      end
    end,
  },
}

local BattleTransition = require("src.core.game3.battle_transition")
local GameVersion = require("src.core.GameVersion")
local Profile = require("src.core.game3.profile")
local H = BattleTransition.H
local Sin, u16, u8 = H.Sin, H.u16, H.u8

local VW, VH = 256, 192
local GX, GY = math.floor((VW - 240) / 2), math.floor((VH - 160) / 2)
local X0, X1, Y0, Y1 = -GX, VW - GX, -GY, VH - GY
local function hmap(x) return X0 + math.floor(x * (X1 - X0) / 240 + 0.5) end
local function hmapR(x) if x >= 240 then return X1 end return hmap(x) end
local function hdist(v) return math.floor(v * (X1 - X0) / 240 + 0.5) end
local canvas = newCanvas(VW, VH)

local function same(a, b)
  a, b = a or {}, b or {}
  if #a ~= #b then return false end
  for i = 1, #a do if a[i] ~= b[i] then return false end end
  return true
end

local function run(name, frames, perFrame)
  local finished = false
  BattleTransition.start(BattleTransition.ids().ID[name], { skipIntro = true }, function() finished = true end)
  for _ = 1, frames do
    BattleTransition.tick(1 / 60)
    local fx = BattleTransition._fx
    if finished or not fx or fx.pal.slots[0].y > 0 then break end
    spans, shifts = {}, {}
    BattleTransition.drawWorld(canvas, VW, VH)
    perFrame(fx)
  end
  BattleTransition.abort()
end

local function waveX(w, y)
  local x = w.x + Sin(u8(w.idx + 4 * y), 40)
  if x < 0 then x = 0 end
  if x > 240 then x = 240 end
  return x
end

local function waveCase(label)
  local seen, bad, row0Bad = 0, 0, 0
  run("WAVE", 200, function(fx)
    local w = fx.wv1
    if not w then return end
    for y = Y0, Y1 - 1 do
      local x = waveX(w, y - 1)
      local want = x > 0 and { X0, hmapR(x) } or {}
      seen = seen + 1
      if not same(spans[y], want) then
        bad = bad + 1
        if y == 0 then row0Bad = row0Bad + 1 end
      end
    end
  end)
  check(seen > 0 and bad == 0, string.format(
    "%s WAVE in a %dx%d view: every row shows waveX(y-1), GBA row 0 included (%d of %d wrong, %d on row 0)",
    label, VW, VH, bad, seen, row0Bad))
end

local function sliceCase(label)
  local seen, bad = 0, 0
  run("SLICE", 200, function(fx)
    local e = hdist(fx.sl1 or 0)
    if e <= 0 then return end
    for y = Y0, Y1 - 1 do
      local odd = bit.band(y - 1, 1) == 1
      local want = odd and { X1 - e, X1 } or { X0, X0 + e }
      local sh = shifts[y]
      seen = seen + 1
      if not same(spans[y], want) or not sh or sh[1] ~= (odd and e or -e) then bad = bad + 1 end
    end
  end)
  check(seen > 0 and bad == 0, string.format(
    "%s SLICE in a %dx%d view: rows and HOFS follow buffer row y-1, GBA row 0 included (%d of %d wrong)",
    label, VW, VH, bad, seen))
end

local function shiftCase(label, name, field, formula)
  local seen, bad = 0, 0
  run(name, 300, function(fx)
    local w = fx[field]
    if not w then return end
    for y = Y0, Y1 - 1 do
      local dx, dy = formula(w, y - 1)
      local sh = shifts[y]
      seen = seen + 1
      if not sh or sh[1] ~= dx or sh[2] ~= dy + GY then bad = bad + 1 end
    end
  end)
  check(seen > 0 and bad == 0, string.format(
    "%s %s in a %dx%d view: every row scrolls by buffer row y-1, GBA row 0 included (%d of %d wrong)",
    label, name, VW, VH, bad, seen))
end
local function swirl(w, y) return Sin(w.idx + 2 * y, w.amp), 0 end
local function shuffle(s, y) return 0, Sin(bit.rshift(u16(s.sinVal + 4224 * y), 8), s.amp) end
local function ripple(s, y) return 0, Sin(bit.rshift(u16(s.sinVal + 384 * y), 8), s.amp) end

local function cases(label)
  waveCase(label)
  sliceCase(label)
  shiftCase(label, "SWIRL", "wave1", swirl)
  shiftCase(label, "SHUFFLE", "sh1", shuffle)
  shiftCase(label, "RIPPLE", "rp1", ripple)
end

local function shredCase(label)
  local seen, bad = 0, 0
  run("SHRED_SPLIT", 400, function(fx)
    if not fx.shred1 or fx.covered then return end
    local want = BattleTransition.blackSpans(0, X0, X1)
    local wantShift = shifts[0] and shifts[0][1]
    for y = Y0, 0 do
      seen = seen + 1
      if not same(spans[y], want) or (shifts[y] and shifts[y][1]) ~= wantShift then bad = bad + 1 end
    end
  end)
  check(seen > 0 and bad == 0, string.format(
    "%s SHRED_SPLIT in a %dx%d view: GBA row 0 keeps last frame's row 159 and the top margin follows it (%d of %d wrong)",
    label, VW, VH, bad, seen))
end

for _, v in ipairs({ "firered", "emerald", "sapphire" }) do
  Profile.reset()
  GameVersion.set(v)
  cases(v)
  if v == "emerald" then shredCase(v) end
end
Profile.reset()
GameVersion.set("firered")

if failed > 0 then
  print(string.format("[FAIL] %d test(s) failed", failed))
  os.exit(1)
else
  print("[test] all passed")
end
