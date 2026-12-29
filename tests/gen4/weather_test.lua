-- luajit tests/gen4/weather_test.lua
-- The weather of the field against the rules in src/field/weather_manager.c.
local T = require("tests.harness").suite("HeartGold weather")
local Tasks = require("src.core.game4.field.WeatherTasks")
local Weather = require("src.core.game4.field.Weather")
local check, eq = T.check, T.eq
local view = Tasks.view(require("src.core.game4.maps.Cameras")[0])

local function run(tasks, n, x, z)
  for _ = 1, n do tasks:tick(x or 100, z or 100, view) end
end

-- The generator is the reference MT19937.
local roll = math.random
math.random = function() error("weather used the gameplay random numbers") end
local clear = Tasks.new(0, 100, 100, view, 5489)
eq(clear:random(2^32), 3499211612, "first number")
eq(clear:random(2^32), 581869302, "second number")
for _ = 3, 9999 do clear:random(2) end
eq(clear:random(2^32), 4123659995, "number 10000")

-- What a warp shows at once.
for _, row in ipairs({{1, 0, 4, 0x726F, 26}, {5, 1, 3, 0x726F, 24}, {8, 4, 20, 0x716F, 26}}) do
  local id, set, frames, offset, shade = unpack(row)
  local tasks = Tasks.new(id, 100, 100, view, 7)
  run(tasks, 1)
  local name = "weather " .. id
  eq(tasks.kind.set, set, name .. " pictures")
  check(#tasks.list > 0 and tasks.phase == "main", name .. " starts at full strength")
  eq(tasks.fog[0], 0, name .. " is clear in front")
  eq(tasks.fog[31], 124, name .. " is thickest at the end")
  eq(tasks.fog.offset, offset, name .. " fog offset")
  eq(tasks.fog.color[1], shade, name .. " fog color")
  local most, seen = 0, true
  for _ = 1, 400 do
    run(tasks, 1)
    most = math.max(most, #tasks.list)
    for _, o in ipairs(tasks.list) do
      seen = seen and o.frame >= 0 and o.frame < frames and o.x % 1 == 0 and o.slot <= 64
    end
  end
  check(seen and most <= 64 and most >= 30, name .. " fills up to 64 sprites, had " .. most)
end

-- Rain is heard one second after it starts, and no longer than it falls.
local rain = Tasks.new(1, 100, 100, view, 3)
run(rain, 30)
check(not rain.sound, "no sound yet")
run(rain, 1)
eq(rain.sound, 1592, "the sound of rain")

-- Sprites stay with the ground when the camera moves.
local a, b = Tasks.new(8, 100, 100, view, 11), Tasks.new(8, 100, 100, view, 11)
run(a, 1)
run(b, 1, 104, 100)
local held = 0
for i, o in ipairs(a.list) do
  local away = (o.x - b.list[i].x) / 4096
  if away > 3.9 and away < 4.2 then held = held + 1 end
end
check(held > #a.list * 0.9, "dust moves against the camera")

-- Over the edge of a map it fades out and in again.
rain:turn(0)
run(rain, 2)
eq(rain.phase, "out", "fades out")
check(not rain.sound, "the sound stops with the request")
eq(rain.fog[31], 124, "fog is still thick")
local ticks = 2
while rain.kind and ticks < 400 do run(rain, 1); ticks = ticks + 1 end
check(ticks > 127 and ticks < 140, "gone after " .. ticks .. " updates")
run(rain, 20)
eq(rain.weather, 0, "clear")
eq(#rain.list, 0, "nothing falls")
rain:turn(1)
while #rain.list == 0 do run(rain, 1) end
check(rain.phase == "in" and #rain.list == 1, "starts with one drop")
run(rain, 200)
eq(rain.phase, "main", "at full strength again")
eq(rain.flow.count, 20, "twenty drops")
math.random = roll

-- Only a field in the picture keeps its weather.
local id = 1
local weather = Weather.new({weather = function() return id end})
local first = weather:advance(37, 10, 100, 100, view)
eq(first.phase, "main", "full at once")
weather:sound()
eq(weather:advance(37, 12, 100, 100, view), first, "goes on while it is shown")
eq(weather:sound(), 1592, "it is heard")
id = 0
eq(weather:advance(38, 12.5, 100, 100, view), first, "the next map takes over")
eq(first.phase, "out", "and lets it fade")
weather:sound()
weather:stay(12.6)
weather:sound()
eq(weather:advance(38, 12.7, 100, 100, view), first, "the main menu does not end it")
weather:sound()
eq(weather:sound(), nil, "silent behind another screen")
id = 1
check(weather:advance(37, 13, 100, 100, view) ~= first, "starts anew after that")
T.finish("HeartGold weather")
