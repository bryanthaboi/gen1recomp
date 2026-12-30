-- Run with tests/black/play.lua on a copy of the first-badge save,
-- standing in front of the Gym Leaders in Striaton. The torches, carpet
-- and walls cover nearly the entire six-bit range in a single frame.
local ffi = require("ffi")
assert(os.getenv("BLACK_CONTINUE") == "1")
F(355)
assert(free() and f.zone == 7, "expected the Striaton Gym")
S("continued")
local field = ffi.new("uint8_t[?]", c.BLACK_SCREEN)
ffi.copy(field, core.top, c.BLACK_SCREEN)
P("X")
F(85)
S("menu")

-- Only compare above the menu bar. As in the original field capture,
-- the menu darkens the scene by 6/16, including odd six-bit values.
local samples, matches, levels, seen = 0, 0, {}, {}
for i = 0, 167 * 256 * 4 - 1, 4 do
  for j = i, i + 2 do
    local v = bit.rshift(field[j], 2)
    local dim = bit.rshift(v * 10 + 8, 4)
    local expected = dim * 4 + bit.rshift(dim, 4)
    samples = samples + 1
    seen[v] = true
    if core.top[j] == expected then
      matches = matches + 1
      levels[v] = true
    end
  end
end
local fraction = matches / samples
print(("Field menu brightness matched %.3f%% of RGB samples"):format(100 * fraction))
-- Characters can blink or move between the two captures.
assert(fraction > 0.98, "unexpected menu brightness")
local count = 0
for v in pairs(seen) do
  count = count + 1
  assert(levels[v], "missing brightness level " .. v)
end
assert(count >= 60, "insufficient field colours for the brightness test")
-- Optional paired reference of the menu, including its pulsing cursor.
require("tests.black.compare")(90, "menu")
P("B")
F(90)
assert(free(), "expected to return to the field")
