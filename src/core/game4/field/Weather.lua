-- Field weather for the active map's header. weather_manager.c starts at
-- full strength after a warp and applies to the whole view, so neighbours
-- seen across a map edge share it. Caves that need Flash (11 and 12) are drawn
-- by the scene itself, which has the depth and the fog flags.
-- Drops and flakes are drawn here, not taken from the cartridge. Each one
-- follows from the field tick alone. Drawing never touches the random numbers
-- used by encounters.
local Movement = require("src.core.game4.field.Movement")
local Weather = {}
Weather.__index = Weather
local g = love and love.graphics
local floor, sin = math.floor, math.sin

-- Twenty drops every second tick, in an area larger than the 256 by 192
-- view so that streaks and splashes also cross its edges.
local batch, every, longest, splash = 20, 2, 5, 4
local width, height, margin = 320, 256, 32

local function noise(a, b, c)
  return sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453 % 1
end

-- Calls visit(x,y,dx,dy,size,landed) in DS pixels. A drop falls to a point
-- on the ground, which moves against the camera like the terrain. landed
-- is nil in the air and counts ticks on the ground.
function Weather.rain(tick, scrollX, scrollY, visit)
  for age = 0, longest + splash - 1 do
    local born = tick - age
    if born % every == 0 then
      local seed = born % 65536
      for i = 1, batch do
        local kind, spread = noise(seed, i, 1), noise(seed, i, 2)
        local size = floor(kind * 3) + 1
        local life = longest - 2 + floor(spread * 3)
        local landed = age - life
        if landed < 0 or landed < splash and kind * 3 % 1 < 0.3 then
          -- Larger drops are nearer and faster. All lean the same way.
          local dy = 20 * size + 12 * spread
          local dx = -dy / 2
          local x = (noise(seed, i, 3) * width - scrollX) % width - margin
          local y = (noise(seed, i, 4) * height - scrollY) % height - margin
          if landed < 0 then visit(x + dx * landed, y + dy * landed, dx, dy, size)
          else visit(x, y, dx, dy, size, landed) end
        end
      end
    end
  end
end

-- Six flakes every third tick. Large ones are nearer and faster, and all of
-- them slow down and drift further left on their way. They end in the air.
-- moved(born) says how far the camera has gone since then, because every flake
-- starts above the view. Calls visit(x,y,size) with a size of 1 to 3.
local slowdown = {16, 32, 16, 10}
function Weather.snow(tick, moved, visit)
  for age = 1, 46 do
    local born = tick - age
    if born % 3 == 0 then
      local seed = born % 65536
      local awayX, awayY = moved(born)
      -- Every hundred ticks the next group of 200 flakes slows down at
      -- another pace.
      local pace = slowdown[floor(born / 100) % 4 + 1]
      for i = 1, 6 do
        local life = 4 + floor(noise(seed, i, 5) * 42)
        if age <= life + 1 then
          local size = floor((life - 4) / 15) + 1
          local x, y, dx, dy = -40 + 20 * size + noise(seed, i, 6) * 420, -8, -size, 2 * size
          for t = 1, age do
            x, y = x + dx, y + dy
            if t % pace == 0 then dx, dy = dx - 1, math.max(1, dy - 1) end
          end
          visit(x - awayX, y - awayY, size)
        end
      end
    end
  end
end

-- Diamond dust: twenty sparkles every third tick, as far as there is room for
-- them among 64. Each has one picture, stays where it is on the ground and is
-- gone after a moment. In a slanting band they last twice as long and take
-- more shapes. state comes from the last call. Answers it again.
local room, shapes = 64, 20
function Weather.dust(state, tick, scrollX, scrollY)
  if not state or tick < state.tick or tick > state.tick + 48 then
    state = {tick = tick, x = scrollX, y = scrollY, wait = 2}
  end
  local function spawn(at)
    for i = 1, batch do
      if #state >= room then return end
      local seed = at % 65536
      local x, y = -64 + floor(noise(seed, i, 7) * 384), -8 + floor(noise(seed, i, 8) * 256)
      local start, reach = 50 - x / 3, 206 - x / 3
      local band = y >= start and y <= start + floor(noise(seed, i, 9) * reach)
      state[#state + 1] = {x = x, y = y, frame = floor(noise(seed, i, 10) * (band and shapes or 4)),
        left = (7 + floor(noise(seed, i, 11) * 5)) * (band and 2 or 1)}
    end
  end
  if #state == 0 then spawn(tick - 1) end
  local dx, dy = scrollX - state.x, scrollY - state.y
  for at = state.tick + 1, tick do
    if state.wait <= 0 then
      spawn(at)
      state.wait = 2
    else state.wait = state.wait - 1 end
    for i = #state, 1, -1 do
      state[i].left = state[i].left - 1
      if state[i].left <= 0 then table.remove(state, i) end
    end
  end
  for _, s in ipairs(state) do
    s.x, s.y = (s.x - dx + 64) % 383 - 64, (s.y - dy + 64) % 320 - 64
  end
  state.tick, state.x, state.y = tick, scrollX, scrollY
  return state
end

-- Weather also starts the DS fog unit, whose table has 32 entries with a
-- density rising by 4 of 127. Solve the ground's 15-bit depth at a row of the
-- original view. In rain and snow only the distant top of the screen is
-- affected. The low light of one tower covers all of it.
local rain = {offset = 0x726F, step = 0x80, rows = 96, shade = 26 / 31}
local snow = {offset = 0x726F, step = 0x80, rows = 96, shade = 24 / 31}
local dim = {offset = 0x4B6F, step = 0x200, rows = 192, shade = 1 / 31}
local glitter = {offset = 0x716F, step = 0x80, rows = 104, shade = 26 / 31}
local kinds = {rain, rain, rain, snow, snow, snow, [8] = glitter, [13] = dim}
function Weather.haze(camera, row, fog)
  fog = fog or rain
  local pitch = (65536 - camera.angle) * math.pi / 32768
  local s, c, distance = sin(pitch), math.cos(pitch), 1 / camera.inv
  local near, far, depth = camera.near, camera.far or 1200, nil
  if camera.ortho then
    -- src/field/field_camera.c:99
    distance, far = camera.ortho.distance, camera.ortho.far
    depth = (distance - (row - 96) * c / s - near) / (far - near) * 0x7FFF
  else
    local k = (row - 96) / 96 * (camera.fov and math.tan(camera.fov * math.pi / 32768) or 96 / distance)
    local w = distance - k * distance / (s + k * c) * c
    depth = ((far + near - 2 * far * near / w) / (far - near) + 1) / 2 * 0x7FFF
  end
  local entry = (depth - fog.offset) / fog.step - 1
  return math.max(0, math.min(31, entry)) * 4 / 127
end

function Weather.new(world)
  return setmetatable({world = world, meshes = {}}, Weather)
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

local function hazeMesh(camera, fog)
  local vertices, shade = {}, fog.shade
  for row = 0, fog.rows, 8 do
    local alpha = Weather.haze(camera, row, fog)
    vertices[#vertices + 1] = {0, row, 0, 0, shade, shade, shade, alpha}
    vertices[#vertices + 1] = {256, row, 0, 0, shade, shade, shade, alpha}
  end
  return g.newMesh(vertices, "strip", "static")
end

local function drop(x, y, dx, dy, size, landed)
  if landed then
    g.setColor(0.86, 0.92, 1, 0.5 * (1 - landed / splash))
    g.ellipse("line", x, y, 1 + landed, 0.5 + landed / 2)
  else
    local length = 0.1 + 0.06 * size
    g.setColor(0.86, 0.92, 1, 0.3 + 0.1 * size)
    g.line(x, y, x - dx * length, y - dy * length)
  end
end

-- The three flakes of the original, as rows and columns of pixels.
local flakes = {{{0,1,3,1},{1,0,1,3}}, {{0,2,5,1},{1,1,3,3},{2,0,1,5}}, {{0,1,4,2},{1,0,2,4}}}
local function flake(x, y, size)
  x, y = floor(x), floor(y)
  for _, r in ipairs(flakes[size]) do g.rectangle("fill", x + r[1], y + r[2], r[3], r[4]) end
end

-- Resource 4 of the weather: a column of 24 small pictures.
local function sparkles(self)
  if not self.sheet then
    local Art = require("src.core.game4.UiArt")
    self.sheet, self.quads = Art.tiles(self.world.cart, "a/0/6/3", 24, 25, 1, 24), {}
    for i = 0, shapes - 1 do self.quads[i] = g.newQuad(0, i * 8, 8, 8, 8, 192) end
  end
  return self.sheet, self.quads
end

-- Remembers the camera for as long as a flake can live.
local function track(self, tick, x, y)
  local path = self.path
  if not path or tick < path.tick or tick > path.tick + 48
      or math.abs(x - path.x) + math.abs(y - path.y) > 64 then
    path = {tick = tick - 1, x = x, y = y}
    self.path = path
  end
  for t = path.tick + 1, tick do path[t % 48] = {x, y} end
  path.tick, path.x, path.y = tick, x, y
  return function(born)
    local at = path[born % 48]
    if at then return x - at[1], y - at[2] end
    return 0, 0
  end
end

-- Draws over the finished field and under the HUD. scrollX and scrollY are
-- the camera's position in DS pixels.
function Weather:draw(map, time, camera, scrollX, scrollY)
  local white = Weather.flash(self.world, time)
  if white and white > 0 then
    -- FADE_MAIN_ONLY: the lower screen stays as it is.
    g.push("all")
    g.setColor(1, 1, 1, white)
    g.rectangle("fill", 0, 0, 512, 384)
    g.pop()
  end
  local kind = kinds[self.world:weather(map)]
  if not kind then return end
  local meshes = self.meshes[kind] or {}
  self.meshes[kind] = meshes
  meshes[camera] = meshes[camera] or hazeMesh(camera, kind)
  g.push("all")
  g.scale(2)
  g.setColor(1, 1, 1, 1)
  g.draw(meshes[camera])
  local tick = floor(time * Movement.rate + 1e-6)
  if kind == rain then
    g.setLineStyle("rough")
    g.setLineWidth(1)
    Weather.rain(tick, scrollX, scrollY, drop)
  elseif kind == snow then
    g.setColor(0.91, 0.94, 0.97, 1)
    Weather.snow(tick, track(self, tick, scrollX, scrollY), flake)
  elseif kind == glitter then
    self.dusted = Weather.dust(self.dusted, tick, scrollX, scrollY)
    local sheet, quads = sparkles(self)
    for _, s in ipairs(self.dusted) do g.draw(sheet, quads[s.frame], floor(s.x), floor(s.y)) end
  end
  g.pop()
end

return Weather
