local Scene = require("src.import.LauncherScene")
local smooth = Scene.smooth

local LauncherIntro = {}
LauncherIntro.__index = LauncherIntro

local TOUCH, UNFURL, SOAR, LOGO, HOME, DONE = 1.60, 1.95, 3.45, 3.95, 5.35, 6.35
local SPARKS = 90
local TAU = math.pi * 2
local SOUND = "assets/launcher/ember/intro.ogg"

local RING = [[
extern vec4 ring;
extern float aspect;
vec4 effect(vec4 color, Image image, vec2 uv, vec2 screen) {
  float d = length(vec2((uv.x - ring.x) * aspect, uv.y - ring.y));
  float outer = 1.0 - smoothstep(0.012, 0.016, abs(d - ring.z + 0.016));
  float inner = 1.0 - smoothstep(0.005, 0.009, abs(d - ring.z + 0.050));
  return vec4(mix(vec3(1.0, 0.560, 0.180), vec3(1.0, 0.900, 0.560), outer), max(outer, inner * 0.8) * smoothstep(0.0, 0.25, ring.w)) * color;
}
]]

local GLINT = [[
extern float at;
vec4 effect(vec4 color, Image image, vec2 uv, vec2 screen) {
  vec4 p = Texel(image, uv);
  float band = exp(-pow((uv.x + uv.y * 0.35 - at) / 0.09, 2.0));
  return vec4(p.rgb + vec3(1.0, 0.88, 0.62) * band * 0.85, p.a) * color;
}
]]

function LauncherIntro.new()
  local okOpt, options = pcall(require("src.core.SaveData").loadOptions)
  if not okOpt or type(options) ~= "table" then options = {} end
  if options.splashVideo == false then return nil end
  local self = setmetatable({ elapsed = 0 }, LauncherIntro)
  local ok, err = pcall(function()
    self.scene = assert(Scene.new(), "no scene")
    self.scene.time = 44
    self.ring = love.graphics.newShader(RING)
    self.glint = love.graphics.newShader(GLINT)
    self.logo = love.graphics.newImage("assets/logo/logo.png")
    self.logo:setFilter("linear", "linear")
  end)
  if not ok then
    self:release()
    print("[launcher intro] unavailable: " .. tostring(err))
    return nil
  end
  if love.audio and options.splashMute ~= true then
    local made, source = pcall(love.audio.newSource, SOUND, "static")
    if made then
      self.volume = math.max(0, math.min(7, tonumber(options.sfxVol) or 7)) / 7
      source:setVolume(self.volume)
      self.source = source
    end
  end
  local rng = love.math.newRandomGenerator(5)
  self.sparks = {}
  for i = 1, SPARKS do
    self.sparks[i] = { angle = rng:random() * TAU, speed = 0.18 + rng:random() ^ 2 * 0.95,
      size = 0.006 + 0.016 * rng:random(), life = 0.8 + rng:random() * 1.5,
      spin = (rng:random() - 0.5) * 7, feather = i % 5 == 0 }
  end
  return self
end

local function pressed()
  if love.mouse and love.mouse.isDown and love.mouse.isDown(1) then return true end
  if love.touch and love.touch.getTouches and #love.touch.getTouches() > 0 then return true end
  if love.keyboard and love.keyboard.isDown
      and love.keyboard.isDown("return", "space", "escape", "x", "z") then return true end
  if love.joystick and love.joystick.getJoysticks then
    for _, stick in ipairs(love.joystick.getJoysticks()) do
      if stick:isGamepad() and stick:isGamepadDown("a", "b", "start") then return true end
    end
  end
  return false
end

function LauncherIntro:update(dt)
  dt = math.max(0, math.min(1 / 20, dt or 0))
  if self.source and not self.started then
    self.started = true
    self.source:play()
  end
  self.elapsed = self.elapsed + dt
  if self.source and not self.skipped and self.source:isPlaying() then
    local heard = self.source:tell("seconds")
    if heard - self.elapsed > 0.10 then self.elapsed = heard end
  end
  local down = pressed()
  if self.elapsed > 0.25 and self.elapsed < HOME and down and self.wasDown == false then
    self.elapsed = HOME
    self.skipped = true
  end
  self.wasDown = down
  if self.skipped and self.source then
    self.source:setVolume(self.volume * math.max(0, 1 - (self.elapsed - HOME) / (DONE - HOME)))
  end
  if not self.owner or self.owner._themeVideo ~= self.scene then self.scene:update(dt) end
  return self.elapsed >= DONE
end

function LauncherIntro:covers()
  local w, h = love.graphics.getDimensions()
  return self.elapsed > 0.20 and self.elapsed < HOME - 0.15 and self.drawnW == w and self.drawnH == h
end

function LauncherIntro:blocksInput()
  return self.elapsed < HOME + 0.35
end

local function outBack(v)
  v = math.max(0, math.min(1, v)) - 1
  return 1 + 2.4 * v * v * v + 1.4 * v * v
end

function LauncherIntro:_feather(w, h, unit)
  local t = self.elapsed
  if t > TOUCH + 0.12 then return end
  local g, scene = love.graphics, self.scene
  local k = math.min(1, t / TOUCH)
  local function pos(v)
    local swing = (1 - v) ^ 0.8
    return w * 0.5 + math.sin(v * 8.4 + 0.6) * unit * 0.15 * swing,
      h * (-0.16 + 0.66 * (v * 0.75 + 0.25 * v * v))
  end
  local x, y = pos(k)
  local gw = scene.glow:getWidth()
  local fade = 1 - smooth((t - TOUCH) / 0.12)
  g.setBlendMode("add")
  for i = 1, 22 do
    local v = k - i * 0.020
    if v > 0 then
      local px, py = pos(v)
      local s = unit * 0.020 * (1 - i / 23) * (0.6 + 0.4 * math.sin(t * 17 + i * 2.1)) / gw
      g.setColor(1, 0.76, 0.34, 0.75 * (1 - i / 23) * fade)
      g.draw(scene.glow, px + math.sin(i * 5.3) * unit * 0.018, py + math.cos(i * 3.1) * unit * 0.012,
        0, s, s, gw / 2, gw / 2)
    end
  end
  g.setColor(1, 0.50, 0.18, 0.42 * fade)
  g.draw(scene.glow, x, y, 0, unit * 0.62 / gw, unit * 0.62 / gw, gw / 2, gw / 2)
  local fh = scene.feather:getHeight()
  local s = unit * 0.24 / fh
  local turn = 1.15 * math.cos(k * 8.4 + 0.6) * (1 - k * 0.8) + 0.5
  scene:drawFeather(x, y, turn, s * (0.82 + 0.18 * math.cos(t * 5)), s, fade, t * 0.42 + turn * 0.12, 1)
  local reach = unit * 0.24 * 0.485
  local twinkle = 0.65 + 0.35 * math.sin(t * 13)
  scene:drawStar(x - math.sin(turn) * reach, y + math.cos(turn) * reach, unit * 0.10 * twinkle, fade)
  scene:drawStar(x + math.sin(turn) * reach * 0.62, y - math.cos(turn) * reach * 0.62,
    unit * 0.11 * math.max(0, math.sin(t * 4.1)) ^ 2, 0.9 * fade)
end

function LauncherIntro:_burst(w, h, unit, at, power, cx, cy)
  local age = self.elapsed - at
  if age < 0 or age > 2.6 then return end
  local g, scene = love.graphics, self.scene
  local gw = scene.glow:getWidth()
  local fh = scene.feather:getHeight()
  for _, p in ipairs(self.sparks) do
    local k = age / p.life
    if k < 1 then
      local reach = p.speed * power * (1 - math.exp(-age * 2.4))
      local x = cx + math.cos(p.angle) * reach * unit
      local y = cy + math.sin(p.angle) * reach * unit + 0.10 * age * age * unit
      if p.feather then
        local s = unit * 0.085 / fh
        scene:drawFeather(x, y, p.angle + age * p.spin, s, s, (1 - k) ^ 0.6, p.angle + age * 0.3, 1)
      else
        local s = unit * p.size * 1.7 * (1 - k) / gw
        g.setBlendMode("add")
        g.setColor(1, 0.80 - 0.35 * k, 0.40 - 0.25 * k, 1 - k)
        g.draw(scene.glow, x, y, 0, s, s, gw / 2, gw / 2)
      end
    end
  end
end

function LauncherIntro:_poseBird(w, h)
  local t = self.elapsed
  self.bird = nil
  if t < UNFURL - 0.30 or t > SOAR + 0.85 then return end
  local grow = smooth((t - UNFURL + 0.30) / 0.95)
  local soar = math.max(0, (t - SOAR) / 0.80)
  local pull = soar * soar
  self.bird = {
    x = w * 0.5, y = h * (0.56 - 0.07 * grow) - pull * h * 1.10,
    size = math.min(h, w * 0.80) * (0.10 + 0.27 * grow) * (1 + 1.9 * pull),
    flap = t < UNFURL and 0.7 or math.cos((t - UNFURL) * 4.9) * 0.92,
    open = smooth((t - UNFURL + 0.12) / 0.85), time = t,
    alpha = smooth((t - UNFURL + 0.30) / 0.28) * (1 - smooth((soar - 0.62) / 0.38)),
    shade = 1 - smooth((t - 2.55) / 0.75),
  }
end

function LauncherIntro:_bird(plain)
  local b = self.bird
  if not b then return end
  b.plain = plain
  self.scene:drawBird(b.x, b.y, b.size, b)
end

function LauncherIntro:_logo(w, h, unit)
  local t = self.elapsed
  if t < LOGO then return end
  local g = love.graphics
  local lw, lh = self.logo:getDimensions()
  local full = math.min(w * 0.62 / lw, h * 0.34 / lh)
  local cx, cy, s = w * 0.5, h * 0.47, full
  local home = self.owner and self.owner._logoRect
  local go = smooth((t - HOME) / 0.72)
  if home and home.w and home.w > 0 then
    cx = cx + (home.x + home.w / 2 - cx) * go
    cy = cy + (home.y + home.h / 2 - cy) * go
    s = s + (home.w / lw - s) * go
  end
  local pop = self.skipped and 1 or outBack((t - LOGO) / 0.55)
  local alpha = self.skipped and 1 or smooth((t - LOGO) / 0.20)
  local gw = self.scene.glow:getWidth()
  g.setBlendMode("add")
  g.setColor(1, 0.60, 0.20, 0.52 * alpha * (1 - go))
  g.draw(self.scene.glow, cx, cy, 0, lw * s * 1.9 / gw, lh * s * 2.6 / gw, gw / 2, gw / 2)
  g.setBlendMode("alpha")
  g.setShader(self.glint)
  self.glint:send("at", -0.3 + 1.9 * math.max(0, math.min(1, (t - LOGO - 0.40) / 0.75)))
  g.setColor(1, 1, 1, alpha)
  g.draw(self.logo, cx, cy, 0, s * pop, s * pop, lw / 2, lh / 2)
  g.setShader()
end

function LauncherIntro:draw(owner)
  if owner and self.owner ~= owner then self.owner = owner end
  if self.owner then self.owner._logoHeld = true end
  local g = love.graphics
  local w, h = g.getDimensions()
  if w <= 0 or h <= 0 then return end
  local unit, t = math.min(w, h), self.elapsed
  self.drawnW, self.drawnH = w, h
  local cover = 1 - smooth((t - HOME - 0.08) / 0.72)

  if cover > 0 then
    local fading = cover < 1
    if fading and (not self.stage or self.stageW ~= w or self.stageH ~= h) then
      if self.stage then self.stage:release() end
      self.stage = g.newCanvas(w, h)
      self.stageW, self.stageH = w, h
    end
    local target = g.getCanvas()
    g.push("all")
    g.origin()
    g.setScissor()
    g.setShader()
    if fading then g.setCanvas(self.stage) end
    g.clear(0.035, 0.008, 0.020, 1)
    g.setBlendMode("alpha", "alphamultiply")
    self:_poseBird(w, h)
    local calm = smooth((t - LOGO) / 1.1)
    local spread = smooth((t - TOUCH) / 1.45)
    local reach = t < TOUCH and 0 or 0.10 + 2.6 * spread
    self.scene:draw({ rise = smooth((t - TOUCH) / 1.5), dim = 0.46 * calm,
      gust = 0.30 * smooth((t - UNFURL) / 2.2), stage = 1 - smooth((t - LOGO) / 1.9),
      night = { 0.5, 0.5, reach, reach < 2.6 and 1 or 0 },
      ripple = { 0.5, 0, 0.05 + 1.5 * (t - TOUCH), t < TOUCH and 0 or math.max(0, 1 - (t - TOUCH) / 1.5) },
      subject = function()
        self:_feather(w, h, unit)
        self:_bird(true)
      end })
    if t > TOUCH and spread < 1 then
      self.ring:send("aspect", w / h)
      self.ring:send("ring", { 0.5, 0.5, reach, 1 - smooth((t - TOUCH) / 1.2) })
      g.setShader(self.ring)
      g.setBlendMode("alpha")
      g.setColor(1, 1, 1, 1)
      local nw, nh = self.scene.noise:getDimensions()
      g.draw(self.scene.noise, 0, 0, 0, w / nw, h / nh)
      g.setShader()
    end
    self:_feather(w, h, unit)
    self:_burst(w, h, unit, TOUCH, 0.72, w * 0.5, h * 0.5)
    self:_bird()
    self:_burst(w, h, unit, SOAR + 0.38, 1.25, w * 0.5, h * 0.42)
    local flash = math.max(0, 1 - math.abs(t - TOUCH - 0.10) / 0.16) * 0.34
      + math.max(0, 1 - math.abs(t - LOGO + 0.02) / 0.32) * 0.62
    if flash > 0 then
      local gw = self.scene.glow:getWidth()
      g.setBlendMode("add")
      g.setColor(1, 0.80, 0.46, flash)
      g.draw(self.scene.glow, w / 2, h * 0.48, 0, 2.6 * w / gw, 2.6 * h / gw, gw / 2, gw / 2)
    end
    local black = 1 - smooth(t / 0.45)
    if black > 0 then
      g.setBlendMode("alpha")
      g.setColor(0.018, 0.012, 0.040, black)
      g.rectangle("fill", 0, 0, w, h)
    end
    if fading then
      g.setCanvas(target)
      g.setBlendMode("alpha", "premultiplied")
      g.setColor(cover, cover, cover, cover)
      g.draw(self.stage, 0, 0)
    end
    g.pop()
  end
  g.push("all")
  g.origin()
  g.setScissor()
  self:_logo(w, h, unit)
  g.pop()
end

function LauncherIntro:release()
  if self.owner then self.owner._logoHeld = nil end
  self.owner = nil
  if self.source then
    if self.elapsed < DONE then self.source:stop() end
    self.source = nil
  end
  for _, key in ipairs({ "scene", "ring", "glint", "logo", "stage" }) do
    local resource = self[key]
    if resource then resource:release(); self[key] = nil end
  end
end

return LauncherIntro
