-- Use BLACK_CONTINUE=1 on a copy of the pre-Lenora save, facing her
-- with Pignite leading and Flame Charge in slot one. No playback.
--
-- Optional timing comparison with black_continue.py battle attack.
-- In the reference directory, alongside attack.tsv, run
--   ffmpeg -v error -i attack-%03d.png -f rawvideo -pix_fmt rgba attack.rgba
-- Set BLACK_ATTACK_DIR to that directory. The captures use wall time,
-- so the fitted rate includes any slowdown in the reference run.
local ffi = require("ffi")
-- Average 4x4 blocks so isolated differences in sprite outlines don't
-- disproportionately influence matching of the moving flame arc.
local channels = 64 * 48 * 3
local function thumbnail(image)
  local out = ffi.new("uint8_t[?]", channels)
  local at = 0
  for y = 0, 191, 4 do
    for x = 0, 255, 4 do
      for k = 0, 2 do
        local sum = 0
        for row = y, y+3 do
          local i = 1024*row + 4*x + k
          sum = sum + image[i] + image[i+4] + image[i+8] + image[i+12]
        end
        out[at] = bit.rshift(sum + 8, 4)
        at = at + 1
      end
    end
  end
  return out
end

local function flamePixels(image)
  local orange = 0
  for i = 0, c.BLACK_SCREEN-1, 4 do
    if image[i] >= 225 and image[i+1] > 75
      and image[i+1] < 225 and image[i+2] < 61 then
      orange = orange + 1
    end
  end
  return orange
end

local function references(dir)
  local images = assert(io.open(dir .. "/attack.rgba", "rb"))
  local longest, series = {}, {}
  local data = ffi.new("uint8_t[?]", c.BLACK_SCREEN)
  for line in io.lines(dir .. "/attack.tsv") do
    local index, time = line:match("^(%d+)%s+([%d%.]+)")
    index = assert(tonumber(index))
    assert(images:seek("set", index * 2 * c.BLACK_SCREEN))
    local rgb = assert(images:read(c.BLACK_SCREEN))
    assert(#rgb == c.BLACK_SCREEN)
    ffi.copy(data, rgb, #rgb)
    -- The arc is the longest uninterrupted sequence of bright flames.
    -- This allows either turn order and excludes the short impact burst.
    if flamePixels(data) > 1000 then
      series[#series+1] = {time=tonumber(time), rgb=thumbnail(data), error=math.huge}
      if #series > #longest then longest = series end
    else
      series = {}
    end
  end
  images:close()
  assert(#longest >= 8, "expected the Flame Charge reference sequence")
  return longest
end

local function compare(series, frame)
  local current = thumbnail(core.top)
  for _, ref in ipairs(series) do
    local error = 0
    for i = 0, channels-1 do
      error = error + math.abs(current[i]-ref.rgb[i])
    end
    if error < ref.error then
      ref.error, ref.frame = error, frame
    end
  end
end

local function timing(series)
  local sx, sy, sxx, sxy, n = 0, 0, 0, 0, #series
  for _, p in ipairs(series) do
    sx, sy = sx + p.time, sy + p.frame
    sxx, sxy = sxx + p.time^2, sxy + p.time*p.frame
  end
  local rate = (n*sxy - sx*sy) / (n*sxx - sx*sx)
  local offset = (sy - rate*sx) / n
  local residual = 0
  for _, p in ipairs(series) do
    residual = residual + (p.frame - rate*p.time - offset)^2
  end
  print(("Flame Charge matched %d samples at %.3f frames/s, RMS residual %.3f frames")
        :format(n, rate, math.sqrt(residual / n)))
end

local function ready()
  return f.battle_screen == 1 and f.battle_busy == 0
end

local function stats()
  local info = core:inspect()
  local pp = info:match("side 2 499 %d+ %d+ %d+ 488 (%d+)")
  local hp = info:match("side 3 507 %d+ (%d+)")
  assert(pp and hp, "expected Pignite with Flame Charge against Herdier")
  return tonumber(pp), tonumber(hp)
end

local dir = os.getenv("BLACK_ATTACK_DIR")
local series = dir and references(dir)
assert(os.getenv("BLACK_CONTINUE") == "1")
F(355)
assert(free() and f.zone == 19, "expected Nacrene Gym")
for i = 1, 3200 do
  if ready() then break end
  T(i%16 <= 3 and "A" or 0)
end
assert(ready(), "did not reach the battle commands")
F(465)
S("command", 0, c.BLACK_DETAILS)
local pp, hp = stats()
tap(125, 90, 7, 48)
S("moves")

local lit, peak = 0, 0
local start, last = nil, f.message
local shots = {[50]="announcement", [154]="ring", [250]="charge",
               [289]="impact", [461]="speed"}
for frame = 0, 1800 do
  local flags = start and c.BLACK_VIDEO or c.BLACK_VIDEO + c.BLACK_DETAILS
  if frame < 7 then T(0, flags, 62, 54)
  else T(0, flags) end
  -- The two combatants can move in either order. Synchronize on the
  -- announcement, independently of the opponent's choice and speed tie.
  if not start and last ~= f.message then
    last = f.message
    local text = core:inspect():match("text ([^\n]*)") or ""
    print("battle message", frame, text)
    if text:find("Flame Charge", 1, true) then start = frame end
  end
  local age = start and frame-start or -1
  if shots[age] then snapshot(shots[age]) end
  if age >= 50 and age < 320 then
    if series then compare(series, age) end
    local orange = flamePixels(core.top)
    peak = math.max(peak, orange)
    if orange > 1000 then lit = lit + 1 end
  end
  if frame > 370 and ready() then break end
end
assert(ready(), "battle did not return to command selection")
assert(start, "missing Flame Charge announcement")
S("next", 0, c.BLACK_DETAILS)
local newPP, newHP = stats()
assert(newPP == pp-1 and newHP < hp, "Flame Charge did not connect")
print(("Flame Charge visible for %d samples above threshold, peak %d pixels"):format(lit, peak))
assert(lit >= 100 and peak >= 2200, "missing or abbreviated fire effect")
if series then timing(series) end
