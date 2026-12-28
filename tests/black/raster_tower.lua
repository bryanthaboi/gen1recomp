-- Continue a copy of the Dragonspiral summit save before approaching N.
-- Optional BLACK_RASTER_DUMP=1 writes all top-screen samples to top.rgba
-- in the isolated QA profile (about 356 MiB).
local ffi = require("ffi")
assert(os.getenv("BLACK_CONTINUE") == "1")
F(610)
assert(free() and f.zone == 213 and f.x == 16 and f.z == 22,
       "expected the summit before N's cutscene")
S("before")
local dump = os.getenv("BLACK_RASTER_DUMP") == "1" and
             assert(io.open(home .. "/top.rgba", "wb"))
local first, last, peakRed, mist = nil, nil, 0, 0
local dark, intervals = false, 0
local shots = {[60]="fade-in", [250]="floor", [460]="mist",
               [800]="eyes", [1040]="fade-out"}
for i = 1, 1900 do
  T(i <= 36 and "U" or 0, c.BLACK_VIDEO)
  local rgb = core.top
  if dump then dump:write(ffi.string(rgb, c.BLACK_SCREEN)) end
  local total, red, bright = 0, 0, 0
  for j = 0, c.BLACK_SCREEN - 1, 4 do
    local r, g, b = rgb[j], rgb[j+1], rgb[j+2]
    total = total + r + g + b
    if r > 110 and g < 92 and b < 92 and r-g > 65 then red = red + 1 end
    if r > 185 and g > 185 and b > 185 then bright = bright + 1 end
  end
  if total == 0 and not dark then intervals = intervals + 1 end
  dark = total == 0
  if f.overlay == 203 and not dark then
    first, last = first or i, i
    if shots[i-first] then snapshot(shots[i-first]) end
    if i-first > 300 and i-first < 600 then mist = math.max(mist, bright) end
    peakRed = math.max(peakRed, red)
  end
end
if dump then dump:close() end
snapshot("after")
assert(first and last-first > 1070 and last-first < 1100, "unexpected reveal length")
assert(intervals == 2, "expected two black loads bracketing the reveal")
assert(mist > 1000 and peakRed > 100, "missing bright mist or red eyes")
assert(f.overlay == 21 and f.zone == 213 and f.z == 14 and not dark,
       "failed to return to the summit dialogue")
print(("Dragonspiral reveal from tick %d to %d, %d ticks visible"):format(
      first, last, last-first+1))
