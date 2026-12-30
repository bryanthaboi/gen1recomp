-- The weather on screen: the sprites, the fog and the sound of WeatherTasks,
-- and the light of Flash. Caves that need Flash (11 and 12) are drawn by the
-- scene itself.
local Movement = require("src.core.game4.field.Movement")
local Tasks = require("src.core.game4.field.WeatherTasks")
local Weather = {}
Weather.__index = Weather
local FieldLayer = require("src.core.ds.FieldLayer")
local g = love and love.graphics
local floor = math.floor

function Weather.new(world)
  return setmetatable({world = world, sprites = {}}, Weather)
end

-- src/field/fieldmap.c:207: the field starts again at full strength.
function Weather:reset() self.tasks = nil end

-- Runs the updates that are due. x and z are where the camera looks.
local longest = 90
function Weather:advance(map, time, x, z, view)
  local id, now = self.world:weather(map), floor(time * Movement.rate + 1e-6)
  local tasks = self.tasks
  self.shown, self.map, self.view = true, map, view
  if not tasks or now < self.at or now - self.at > longest then
    self.tasks, self.at = Tasks.new(id, x, z, view, now), now
    self.wanted, self.x, self.z = id, x, z
    self.tasks:tick(x, z, view)
    return self.tasks
  end
  -- src/field/fieldmap.c:408
  if self.wanted ~= id then tasks:turn(id) end
  self.wanted = id
  local fromX, fromZ, due = self.x, self.z, now - self.at
  for i = 1, due do
    tasks:tick(fromX + (x - fromX) * i / due, fromZ + (z - fromZ) * i / due, view)
  end
  if due > 0 then self.x, self.z = x, z end
  self.at = now
  return tasks
end

-- The main menu covers the field here, but does not unload it.
function Weather:stay(time)
  if self.tasks then self:advance(self.map, time, self.x, self.z, self.view) end
end

-- After each picture: the sound that belongs to it. A field that was not in
-- the picture has been unloaded.
function Weather:sound()
  if not self.shown then self:reset() end
  self.shown = nil
  return self.tasks and self.tasks.sound
end

-- 11 is a black cave. 12 is the same cave once Flash has lit it.
function Weather.dark(kind)
  return kind == 11 or kind == 12
end

-- WeatherTask_Flash: six updates to a white screen, one of rest, six back, and
-- then the light grows for 24. world.flashing is the time when Flash was used.
-- Answers how white the screen is and the size of the light, or nil when it is
-- over. That is before the script lets the player go.
function Weather.flash(world, time)
  if not world.flashing then return end
  local n = floor((time - world.flashing) * Movement.rate + 1e-6)
  if n < 0 or n >= 40 then return end
  return n < 7 and math.min(1, n / 6) or math.max(0, (13 - n) / 6), 1 + math.max(0, n - 15) / 8
end

-- How large the light around the player is: four times as wide after Flash.
function Weather.light(world, player, time)
  local _, size = Weather.flash(world, time)
  return size or player.flags and player.flags["2419"] and 4 or 1
end

-- src/field/weather_manager.c:90: characters, cells, sequences, palette
local resources = {[0] = {6, 5, 4, 7}, {20, 19, 18, 21}, [4] = {24, 23, 22, 25}}
local function pictures(self, set)
  if not self.sprites[set] then
    local r = resources[set]
    self.sprites[set] = require("src.core.game4.hall.Sprites").new(self.world.cart, "a/0/6/3", r[1], r[2], r[3], r[4])
  end
  return self.sprites[set]
end

-- Draws over the finished field and under the HUD.
function Weather:draw(time)
  local white = Weather.flash(self.world, time)
  if white and white > 0 then
    -- FADE_MAIN_ONLY: the lower screen stays as it is.
    g.push("all")
    g.setColor(1, 1, 1, white)
    g.rectangle("fill", FieldLayer.bounds(1))
    g.pop()
  end
  local tasks = self.tasks
  local set = tasks and tasks.kind and tasks.kind.set
  if not set or #tasks.list == 0 then return end
  local sheet = pictures(self, set)
  local frames = sheet.bank.animations[1].frames
  g.push("all")
  g.scale(2)
  g.setColor(1, 1, 1, 1)
  FieldLayer.tile(2, function(x, y)
    for i = #tasks.list, 1, -1 do
      local o = tasks.list[i]
      local image = sheet:image(frames[o.frame + 1].cell_id)
      g.draw(image.image, floor(o.x / 4096) + image.x + x, floor(o.y / 4096) + image.y + y)
    end
  end)
  g.pop()
end

return Weather
