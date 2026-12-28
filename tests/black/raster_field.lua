-- Play on a copy of the winter save standing at the Icirrus Gym exit,
-- or the Icirrus save at (171,169) just before Dragonspiral Tower.
-- BLACK_RASTER_ROUTE=trail takes the seamless exit instead of the cave.
assert(os.getenv("BLACK_CONTINUE") == "1")
if os.getenv("BLACK_RASTER_DUMP") == "1" then
  local ffi = require("ffi")
  F(314)
  local dump = assert(io.open(home .. "/top.rgba", "wb"))
  for _ = 1, 380 do
    T(0, c.BLACK_VIDEO)
    dump:write(ffi.string(core.top, c.BLACK_SCREEN))
  end
  dump:close()
else
  F(610)
end
assert(free(), "expected the field after Continue")
local src = f.zone
local trail = os.getenv("BLACK_RASTER_ROUTE") == "trail"
assert(src == 113 or src == 114 and not trail, "expected Icirrus or its Gym")
local id = src == 114 and 0 or trail and 7 or 4
local target = src == 114 and 113 or trail and 205 or 202
S("before")
T(0, c.BLACK_INSPECT)
local _, x, z, h = core:inspect():match("object " .. id .. " (%d+) (%-?%d+) (%-?%d+) (%-?%d+)")
assert(x, "missing exit")
host.route = {x=tonumber(x), z=tonumber(z), h=tonumber(h), map=f.map,
              zone=src, kind=2, id=id, use=false, age=0}

local function brightness()
  local sum = 0
  for j = 0, c.BLACK_SCREEN - 1, 4 do
    sum = sum + core.top[j] + core.top[j+1] + core.top[j+2]
  end
  return sum / (256 * 192 * 3)
end

local levels, dark, lit, wipes, arrived = {}, {}, {}, 0, 0
for i = 1, 2300 do
  T(0, c.BLACK_DETAILS + c.BLACK_VIDEO)
  levels[i] = brightness()
  if core:inspect():find("scanlines 1 0") then
    wipes = wipes + 1
    if wipes <= 3 then snapshot("wipe-" .. wipes) end
  end
  if levels[i] == 0 and levels[i-1] ~= 0 then
    dark[#dark+1] = i
  elseif levels[i] > 0 and levels[i-1] == 0 then
    lit[#lit+1] = i
  end
  if #lit > 0 and i == lit[#lit] + 30 then snapshot("reveal-" .. #lit) end
  if f.zone == target and free() and not host.route then
    arrived = arrived + 1
    if arrived >= 30 then break end
  else
    arrived = 0
  end
end
snapshot("after")
assert(arrived >= 30 and levels[#levels] > 5, "failed to return to a visible field")
assert(core:inspect():find("scanlines 0 0"), "wipe leaked into the field")
if trail then
  assert(#dark == 0, "black flash crossing a seamless map boundary")
else
  assert(#dark > 0 and #dark == #lit, "incomplete fade")
  local a, b = dark[1], lit[#lit]
  local season = target == 113 and levels[b+3] < 5
  for i = 0, 3 do
    assert(levels[a-i] < levels[a-i-1], "expected four steps to black")
    if not season then
      assert(levels[b+i] > levels[b+i-1], "expected four steps out of black")
    end
  end
  if season then
    -- The season card holds on black, then reveals the scenery in a
    -- longer fade. Consecutive ticks can show the same brightness.
    local steps = 0
    for i = b, #levels do
      if levels[i] > levels[i-1] + 1 then steps = steps + 1 end
    end
    assert(steps >= 12, "incomplete season reveal")
  end
  if target == 202 then assert(wipes >= 3, "missing cave entrance scanlines") end
end
print(("Field %d to %d in %d ticks, %d black intervals, %d wipe frames"):format(
      src, target, #levels, #dark, wipes))
