local LauncherScene = {}
LauncherScene.__index = LauncherScene

local ART = "assets/launcher/ember/"
local TAU = math.pi * 2
local HORIZON, WATER = 0.72, 0.76
local LEAVES, MOTES, FEATHERS = 46, 44, 4
local FLYBY_EVERY, FLYBY_SECONDS = 26, 9

local SKY = [[
extern Image noise;
extern vec4 drift;
extern vec4 sun;
extern vec2 view;
extern float calm;
extern vec4 night;

float steps(float v, float n) {
  float s = v * n;
  return (floor(s) + smoothstep(0.90, 1.0, fract(s))) / n;
}

float ridge(float x, float row, float base, float amp) {
  return base - amp * Texel(noise, vec2(x, row)).r;
}

vec3 hill(vec3 sky, float y, float top, vec3 body, vec3 edge) {
  sky = mix(sky, edge, smoothstep(top - 0.0025, top, y));
  return mix(sky, body, smoothstep(top + 0.0050, top + 0.0075, y));
}

vec4 effect(vec4 color, Image image, vec2 uv, vec2 screen) {
  float aspect = view.x;
  float horizon = view.y;
  vec2 p = vec2((uv.x - sun.x) * aspect, uv.y - sun.y);
  float d = length(p);
  float rise = sun.w;
  float wob = Texel(noise, vec2(uv.x * aspect * 0.16 + drift.z * 0.4, 0.37)).r - 0.5;
  float y = uv.y / horizon;
  float bands = steps(clamp(y + wob * 0.085, 0.0, 1.05), 8.0);

  vec3 sky = mix(vec3(0.200, 0.045, 0.130), vec3(0.560, 0.085, 0.110), smoothstep(0.0, 0.50, bands));
  sky = mix(sky, vec3(0.960, 0.360, 0.090), smoothstep(0.30, 0.80, bands));
  sky = mix(sky, vec3(1.000, 0.740, 0.270), smoothstep(0.72, 1.0, bands));
  sky *= 0.45 + 0.55 * rise;

  float turn = atan(p.y, p.x) / 6.2831853;
  float beam = Texel(noise, vec2(turn * 2.0 + drift.x, 0.13)).r
             * Texel(noise, vec2(turn * 3.0 - drift.y, 0.61)).g;
  float ray = smoothstep(0.265, 0.280, beam) * (1.0 - steps(clamp(d * 0.95, 0.0, 1.0), 4.0));
  sky += vec3(0.42, 0.21, 0.07) * ray * rise;

  float halo = steps(clamp(exp(-max(0.0, d - sun.z) * 5.2), 0.0, 0.999), 4.0);
  sky = mix(sky, vec3(1.0, 0.780, 0.330), halo * 0.62 * rise);
  float disc = 1.0 - smoothstep(sun.z - 0.004, sun.z, d);
  float core = 1.0 - smoothstep(sun.z * 0.80 - 0.004, sun.z * 0.80, d);
  vec3 face = mix(mix(vec3(1.0, 0.860, 0.460), vec3(1.0, 0.975, 0.780), core),
    mix(vec3(1.0, 0.600, 0.240), vec3(1.0, 0.700, 0.330), core), calm);
  sky = mix(sky, face, disc * rise);

  vec2 q = vec2(uv.x * aspect * 0.40 + drift.z, uv.y * uv.y * 2.1);
  float n = Texel(noise, q).r * 0.72 + Texel(noise, q * vec2(2.0, 3.0) + vec2(drift.w, 0.3)).g * 0.28;
  float over = Texel(noise, q + vec2(0.012, 0.055)).r * 0.72 + Texel(noise, (q + vec2(0.012, 0.055)) * vec2(2.0, 3.0) + vec2(drift.w, 0.3)).g * 0.28;
  float room = smoothstep(-0.05, 0.12, y) * (1.0 - smoothstep(0.66, 0.90, y));
  float cloud = smoothstep(0.555, 0.565, n * room);
  float top = smoothstep(0.590, 0.600, n) * smoothstep(0.004, 0.010, n - over);
  float warm = steps(clamp(exp(-d * 1.7) * 1.25, 0.0, 0.999), 3.0);
  vec3 under = mix(vec3(0.400, 0.070, 0.130), vec3(0.900, 0.320, 0.120), warm);
  vec3 lit = mix(vec3(0.720, 0.170, 0.150), vec3(1.0, 0.800, 0.420), warm);
  sky = mix(sky, mix(under, lit, top) * (0.5 + 0.5 * rise), cloud * 0.92);

  float dark = night.w * smoothstep(night.z - 0.030, night.z, length(vec2((uv.x - night.x) * aspect, uv.y - night.y)));
  vec3 dusk = mix(vec3(0.040, 0.035, 0.125), vec3(0.165, 0.085, 0.270), smoothstep(0.0, 0.62, bands));
  dusk = mix(dusk, vec3(0.460, 0.150, 0.310), smoothstep(0.55, 1.0, bands));
  dusk = mix(dusk, mix(vec3(0.075, 0.050, 0.170), vec3(0.200, 0.110, 0.310), top), cloud * 0.90);
  LOVE_HIGHP_OR_MEDIUMP vec2 cell = floor(vec2(uv.x * aspect, uv.y) * 34.0);
  LOVE_HIGHP_OR_MEDIUMP float seed = fract(sin(dot(cell, vec2(41.3, 289.1))) * 9173.7);
  vec2 at = abs(fract(vec2(uv.x * aspect, uv.y) * 34.0) - 0.5);
  float star = 1.0 - smoothstep(0.10, 0.16, (sqrt(at.x) + sqrt(at.y)) * (0.30 + 0.32 * fract(seed * 77.0)));
  dusk = mix(dusk, vec3(1.0, 0.93, 0.80), star * step(0.955, seed) * (1.0 - cloud) * (1.0 - smoothstep(0.55, 0.75, y)));
  sky = mix(sky, dusk, dark);

  sky.g = min(sky.g, mix(1.0, sky.r * 0.60, calm));
  sky.b = min(sky.b, mix(1.0, sky.r * 0.34, calm * 0.8));

  float x = uv.x * aspect;
  float glow = steps(clamp(exp(-abs(p.x) * 1.5), 0.0, 0.999), 3.0) * rise;
  float r1 = ridge(x * 0.21 + 0.11, 0.21, horizon + 0.060, 0.215);
  float r2 = ridge(x * 0.33 + 0.47, 0.53, horizon + 0.085, 0.190);
  float r3 = ridge(x * 0.47 + 0.73, 0.87, horizon + 0.120, 0.165);
  float gold = rise * (1.0 - dark);
  vec3 b1 = mix(mix(vec3(0.560, 0.120, 0.130), vec3(0.860, 0.300, 0.120), glow), vec3(0.250, 0.085, 0.190), dark);
  vec3 b2 = mix(mix(vec3(0.350, 0.065, 0.110), vec3(0.560, 0.140, 0.110), glow), vec3(0.150, 0.052, 0.140), dark);
  vec3 b3 = mix(mix(vec3(0.190, 0.035, 0.085), vec3(0.300, 0.062, 0.090), glow), vec3(0.080, 0.032, 0.095), dark);
  sky = hill(sky, uv.y, r1, b1, mix(b1 * 1.35, vec3(1.0, 0.660, 0.260), gold * 0.8));
  sky = hill(sky, uv.y, r2, b2, mix(b2 * 1.45, vec3(0.980, 0.460, 0.160), gold * 0.7));
  sky = hill(sky, uv.y, r3, b3, mix(b3 * 1.60, vec3(0.800, 0.270, 0.130), gold * 0.6));
  return vec4(sky, 1.0) * color;
}
]]

local LAKE = [[
extern Image noise;
extern Image mirror;
extern vec4 drift;
extern vec4 sun;
extern vec4 ripple;
extern vec3 view;

vec4 effect(vec4 color, Image image, vec2 uv, vec2 screen) {
  float line = view.y;
  float depth = uv.y;
  float x = (uv.x - 0.5) * view.x;
  float far = 1.0 / (depth + 0.16);
  float a = Texel(noise, vec2(x * far * 0.045 + drift.x, far * 0.23 + drift.z)).r;
  float b = Texel(noise, vec2(x * far * 0.110 - drift.y, far * 0.61 + drift.w)).g;
  float wave = a * 0.6 + b * 0.4 - 0.5;
  wave = (floor(wave * 9.0) + smoothstep(0.80, 1.0, fract(wave * 9.0))) / 9.0;

  float y = line + depth * (1.0 - line);
  float ring = length(vec2((uv.x - ripple.x) * view.x, (y - line - 0.05) * 3.6)) - ripple.z;
  float band = (1.0 - smoothstep(0.016, 0.021, abs(ring))) * smoothstep(0.02, 0.10, ripple.w);
  band += (1.0 - smoothstep(0.006, 0.010, abs(ring + 0.075))) * smoothstep(0.25, 0.45, ripple.w);

  vec2 at = vec2(uv.x + wave * (0.012 + 0.085 * depth), line - depth * (1.0 - line) * 1.75 + wave * 0.10 * depth);
  vec3 c = Texel(mirror, clamp(at, vec2(0.002), vec2(0.998, line))).rgb;
  float deep = (floor(depth * 4.0 + wave * 1.5) + 1.0) * 0.25;
  c = mix(c, c * vec3(0.66, 0.50, 0.76), clamp(0.42 + 0.42 * deep, 0.0, 0.95));
  c += vec3(0.022, 0.008, 0.045) * (0.6 + deep);

  float lane = exp(-abs(uv.x - sun.x) * view.x * (3.6 - 1.8 * depth)) * sun.w;
  float foam = a * 0.45 + b * 0.55;
  float cut = 0.735 - 0.150 * lane;
  float dash = smoothstep(cut, cut + 0.012, foam);
  vec3 spark = mix(c * 1.35 + vec3(0.07, 0.04, 0.07), vec3(1.0, 0.840, 0.450), clamp(lane * 1.6 + 0.35 * sun.w, 0.0, 1.0));
  c = mix(c, spark, dash * 0.88);
  c = mix(c, mix(c * 1.5, vec3(1.0, 0.760, 0.380), sun.w), 1.0 - smoothstep(0.014, 0.022, depth));
  c = mix(c, vec3(1.0, 0.860, 0.480), clamp(band, 0.0, 1.0) * 0.92);
  return vec4(c, 1.0) * color;
}
]]

local SHEEN = [[
extern float phase;
extern float amount;

vec3 spectrum(float t) {
  return vec3(0.70, 0.50, 0.84) + vec3(0.30, 0.34, 0.16) * cos(6.2831853 * (t + vec3(0.0, 0.42, 0.62)));
}

vec4 effect(vec4 color, Image image, vec2 uv, vec2 screen) {
  vec4 p = Texel(image, uv);
  float light = dot(p.rgb, vec3(0.40, 0.45, 0.15));
  float along = 1.0 - uv.y;
  float line = smoothstep(0.16, 0.30, light);
  vec3 gold = mix(vec3(0.900, 0.360, 0.040), vec3(1.0, 0.660, 0.120), smoothstep(0.52, 0.56, light));
  gold = mix(gold, vec3(1.0, 0.930, 0.560), smoothstep(0.80, 0.84, light));
  float place = along * 0.95 + abs(uv.x - 0.47) * 0.35;
  float k = floor(place * 9.0) + smoothstep(0.88, 1.0, fract(place * 9.0));
  vec3 film = spectrum(k / 9.0 + phase) * (0.74 + 0.36 * smoothstep(0.52, 0.56, light)) + 0.22 * smoothstep(0.80, 0.84, light);
  float tip = smoothstep(0.50, 0.53, place) * amount;
  vec3 c = mix(gold, film, tip);
  return vec4(mix(vec3(0.200, 0.035, 0.090), c, line), p.a) * color;
}
]]

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function smooth(v)
  local t = clamp(v, 0, 1)
  return t * t * (3 - 2 * t)
end
LauncherScene.smooth = smooth

local RAINBOW = {
  { 0.95, 0.26, 0.20 }, { 1.00, 0.50, 0.16 }, { 1.00, 0.82, 0.30 }, { 0.62, 0.88, 0.40 },
  { 0.34, 0.80, 0.80 }, { 0.40, 0.52, 0.94 }, { 0.72, 0.38, 0.86 },
}
LauncherScene.RAINBOW = RAINBOW

local function image(name, wrap)
  local img = love.graphics.newImage(ART .. name .. ".png")
  img:setFilter("linear", "linear")
  if wrap then img:setWrap("repeat", "repeat") end
  return img
end

local function rainbowImage(colors)
  local data = love.image.newImageData(1, #colors)
  for i, c in ipairs(colors) do data:setPixel(0, i - 1, c[1], c[2], c[3], 1) end
  local img = love.graphics.newImage(data)
  data:release()
  img:setFilter("linear", "linear")
  return img
end

local function glowImage(size)
  local data = love.image.newImageData(size, size)
  local c = (size - 1) / 2
  data:mapPixel(function(x, y)
    local d = math.min(1, math.sqrt((x - c) ^ 2 + (y - c) ^ 2) / c)
    local a = (1 - d) ^ 2.4
    return 1, 1, 1, a
  end)
  local img = love.graphics.newImage(data)
  data:release()
  img:setFilter("linear", "linear")
  return img
end

local live

function LauncherScene.new()
  if live then
    live.users = live.users + 1
    return live
  end
  local self = setmetatable({ time = 0, rise = 1, px = 0, py = 0, users = 1 }, LauncherScene)
  local ok, err = pcall(function()
    local g = love.graphics
    self.noise = image("noise", true)
    self.pagoda = image("pagoda")
    self.leaves = image("leaves")
    self.feather = image("feather")
    self.plume = image("plume")
    self.glow = glowImage(128)
    self.quill, self.body = image("quill"), image("body")
    self.rainbow = rainbowImage(RAINBOW)
    self.sky = g.newShader(SKY)
    self.lake = g.newShader(LAKE)
    self.sheen = g.newShader(SHEEN)
    self.sky:send("noise", self.noise)
    self.lake:send("noise", self.noise)
    self.leafQuads = {}
    local lw, lh = self.leaves:getDimensions()
    local cell = lh / 2
    for i = 0, 15 do
      self.leafQuads[i + 1] = g.newQuad((i % 8) * cell, math.floor(i / 8) * cell, cell, cell, lw, lh)
    end
    self.leafCell = cell
    self.leafBatch = g.newSpriteBatch(self.leaves, LEAVES, "stream")
    self.moteBatch = g.newSpriteBatch(self.glow, MOTES, "stream")
  end)
  if not ok then
    self:release()
    print("[launcher scene] unavailable: " .. tostring(err))
    return nil
  end
  local rng = love.math.newRandomGenerator(29)
  self.leafSeeds, self.moteSeeds, self.featherSeeds = {}, {}, {}
  for i = 1, LEAVES do
    self.leafSeeds[i] = { x = rng:random(), y = rng:random(), z = rng:random() ^ 1.8,
      spin = 0.7 + rng:random() * 1.3, phase = rng:random() * TAU, frame = rng:random() * 16 }
  end
  for i = 1, MOTES do
    self.moteSeeds[i] = { x = rng:random(), y = rng:random(), z = rng:random(),
      phase = rng:random() * TAU }
  end
  for i = 1, FEATHERS do
    self.featherSeeds[i] = { x = (i - 0.5) / FEATHERS + (rng:random() - 0.5) * 0.12,
      y = (i * 0.37) % 1, z = 0.4 + 0.6 * rng:random(), phase = rng:random() * TAU }
  end
  live = self
  return self
end

function LauncherScene:update(dt)
  local Transition = require("src.ui.kit.Transition")
  self.still = Transition.reduceMotion == true
  if self.still then return end
  dt = math.min(0.1, dt or 0)
  self.time = self.time + dt
  if love.mouse and love.mouse.getPosition then
    local w, h = love.graphics.getDimensions()
    local mx, my = love.mouse.getPosition()
    local ease = 1 - math.exp(-dt * 3)
    self.px = self.px + (clamp(mx / math.max(1, w) - 0.5, -0.5, 0.5) - self.px) * ease
    self.py = self.py + (clamp(my / math.max(1, h) - 0.5, -0.5, 0.5) - self.py) * ease
  end
end

function LauncherScene:sunAt(w, h)
  local wide = w >= h
  return wide and 0.60 or 0.56, wide and 0.44 or 0.40, wide and 0.105 or 0.062
end

function LauncherScene:_ensureCanvas(w, h)
  local k = math.min(1, 1100 / math.max(w, h))
  local cw, ch = math.max(64, math.floor(w * k)), math.max(64, math.floor(h * k))
  if self.canvas and self.cw == cw and self.ch == ch then return end
  if self.canvas then self.canvas:release() end
  if self.mirror then self.mirror:release() end
  self.canvas = love.graphics.newCanvas(cw, ch, { dpiscale = 1 })
  self.canvas:setFilter("linear", "linear")
  self.mirror = love.graphics.newCanvas(cw, ch, { dpiscale = 1 })
  self.mirror:setFilter("linear", "linear")
  self.cw, self.ch = cw, ch
end

function LauncherScene:drawFeather(x, y, turn, sx, sy, alpha, phase, amount)
  local g = love.graphics
  local fw, fh = self.feather:getDimensions()
  self.sheen:send("phase", phase % 1)
  self.sheen:send("amount", amount)
  g.setBlendMode("alpha")
  g.setShader(self.sheen)
  g.setColor(1, 1, 1, alpha)
  g.draw(self.feather, x, y, turn, sx, sy, fw / 2, fh / 2)
  g.setShader()
end

function LauncherScene:drawStar(x, y, size, alpha)
  local g, gw = love.graphics, self.glow:getWidth()
  g.setBlendMode("add")
  g.setColor(1, 0.88, 0.62, alpha)
  g.draw(self.glow, x, y, 0, size * 2.0 / gw, size * 0.10 / gw, gw / 2, gw / 2)
  g.draw(self.glow, x, y, 0, size * 0.10 / gw, size * 1.1 / gw, gw / 2, gw / 2)
  g.draw(self.glow, x, y, 0, size * 0.42 / gw, size * 0.42 / gw, gw / 2, gw / 2)
end

local function quill(img, x, y, dir, len, width, r, g, b, a)
  local iw, ih = img:getDimensions()
  love.graphics.setColor(r, g, b, a)
  love.graphics.draw(img, x, y, dir + math.pi / 2, width / iw, len / ih, iw * 0.44, ih * 0.985)
end

local TAIL = { -3, 3, -2, 2, -1, 1, 0 }
local CRIMSON, SCARLET, AMBER = { 0.80, 0.13, 0.17 }, { 0.96, 0.33, 0.14 }, { 1, 0.56, 0.15 }
local GOLD, CREAM = { 1, 0.76, 0.24 }, { 1, 0.94, 0.72 }

function LauncherScene:drawBird(x, y, scale, opts)
  local g = love.graphics
  local flap, open, alpha = opts.flap or 0, opts.open or 1, opts.alpha or 1
  local t = opts.time or self.time
  local shade = opts.shade or 0
  local lit = 1 - shade
  if alpha <= 0 or scale <= 0 then return end
  g.push("all")
  g.translate(x, y)
  g.rotate(opts.tilt or 0)
  g.scale(scale, scale)

  local red, green, blue = 1 - 0.93 * shade, 1 - 0.985 * shade, 1 - 0.95 * shade
  if not opts.plain then
    local gw = self.glow:getWidth()
    g.setBlendMode("add")
    g.setColor(1, 0.40, 0.10, 0.34 * alpha * lit)
    g.draw(self.glow, 0, 0, 0, 3.4 * (0.35 + 0.65 * open) / gw, 1.9 / gw, gw / 2, gw / 2)
  end
  g.setBlendMode("alpha")

  local img = self.quill
  for _, i in ipairs(TAIL) do
    local k = i / 3
    local sway = math.sin(t * 2.1 - math.abs(k) * 0.7) * 0.05
    local c = RAINBOW[i + 4]
    quill(img, k * 0.045, 0.16, math.pi / 2 - k * 0.54 * open + sway,
      (1.22 - 0.34 * math.abs(k)) * (0.55 + 0.45 * open), 0.26, c[1] * red, c[2] * green, c[3] * blue, alpha)
  end

  local fold = 1 - open
  local a1 = 0.40 + flap * 0.40 + fold * 0.75
  local a2 = 0.10 + flap * 0.675 + fold * 1.25
  local sx, sy = 0.07, -0.05
  local ex, ey = sx + math.cos(a1) * 0.36, sy - math.sin(a1) * 0.36
  local wx, wy = ex + math.cos(a2) * 0.44, ey - math.sin(a2) * 0.44
  for side = -1, 1, 2 do
    local function blade(px, py, ang, len, width, c)
      quill(img, side * px, py, side > 0 and -ang or math.pi + ang, len, width,
        c[1] * red, c[2] * green, c[3] * blue, alpha)
    end
    for i = 5, 0, -1 do
      local k = i / 5
      blade(ex + (sx - ex) * k, ey + (sy - ey) * k, a1 - 1.42 * open - fold * 0.5, 0.52 - 0.10 * k, 0.190, CRIMSON)
    end
    for i = 5, 0, -1 do
      local k = i / 5
      blade(ex + (wx - ex) * (1 - k), ey + (wy - ey) * (1 - k),
        a2 - (0.95 + 0.42 * k) * open - fold * 0.35, 0.64 - 0.14 * k, 0.200, i % 2 == 0 and CRIMSON or SCARLET)
    end
    for i = 6, 0, -1 do
      local k = i / 6
      blade(wx, wy, a2 + 0.42 - 1.32 * k * open, 0.92 - 0.28 * k, 0.200, i % 2 == 0 and SCARLET or AMBER)
    end
    for i = 0, 7 do
      local k = i / 7
      local px, py
      if k < 0.5 then px, py = wx + (ex - wx) * k * 2, wy + (ey - wy) * k * 2
      else px, py = ex + (sx - ex) * (k * 2 - 1), ey + (sy - ey) * (k * 2 - 1) end
      blade(px, py, (k < 0.5 and a2 or a1) - 0.72 * open, 0.34, 0.165, GOLD)
    end
    for i = 4, 0, -1 do
      local k = i / 4
      blade(wx - 0.05 * math.cos(a2), wy + 0.05 * math.sin(a2), a2 + 0.44 - 1.36 * k * open, 0.42 - 0.08 * k, 0.165, CREAM)
    end
  end
  local bw, bh = self.body:getDimensions()
  g.setColor(red, green, blue, alpha)
  g.draw(self.body, 0, -0.08, 0, 0.51 / bw, 1.02 / bh, bw / 2, bh / 2)
  g.pop()
end

function LauncherScene:_poseFlyby(w, h)
  self.flyby = nil
  if self.still then return end
  local at = (self.time + FLYBY_EVERY - 7) % FLYBY_EVERY
  if at > FLYBY_SECONDS then return end
  local k = at / FLYBY_SECONDS
  local size = math.min(w, h) * 0.058
  self.flyby = { k = k, size = size, opts = { flap = math.sin(self.time * 5.2), open = 1,
    alpha = smooth(k * 6) * smooth((1 - k) * 6) } }
end

function LauncherScene:_drawFlyby(w, h)
  local fly = self.flyby
  if not fly then return end
  local g = love.graphics
  local k, fade = fly.k, fly.opts.alpha
  local unit = math.min(w, h)
  local function pos(v)
    return w * (-0.10 + 1.20 * v), h * (0.33 - 0.20 * math.sin(v * math.pi * 0.95) + 0.015 * math.sin(v * 21))
  end
  g.setBlendMode("add")
  local steps = 24
  if not self.trail then
    self.trail = g.newMesh((steps + 1) * 2, "strip", "stream")
    self.trail:setTexture(self.rainbow)
  end
  local trail = self.trail
  for i = 0, steps do
    local v = k - i * 0.0106
    local x, y = pos(v)
    local x2, y2 = pos(v + 0.004)
    local len = math.max(0.001, math.sqrt((x2 - x) ^ 2 + (y2 - y) ^ 2))
    local nx, ny = -(y2 - y) / len, (x2 - x) / len
    local wide = unit * (0.0105 + 0.012 * i / steps)
    local a = 0.42 * fade * (1 - i / steps) ^ 1.4
    trail:setVertex(i * 2 + 1, x - nx * wide, y - ny * wide, 0.5, 0, 1, 1, 1, a)
    trail:setVertex(i * 2 + 2, x + nx * wide, y + ny * wide, 0.5, 1, 1, 1, 1, a)
  end
  g.setColor(1, 1, 1, 1)
  g.draw(trail)
  local x, y = pos(k)
  local x2, y2 = pos(k + 0.01)
  fly.opts.tilt = math.pi / 2 + math.atan2(y2 - y, x2 - x)
  self:drawBird(x, y, fly.size, fly.opts)
end

function LauncherScene:_drawMotes(w, h)
  local g = love.graphics
  local batch, unit = self.moteBatch, math.min(w, h)
  batch:clear()
  local gw = self.glow:getWidth()
  for _, m in ipairs(self.moteSeeds) do
    local t = self.time
    local y = 1.05 - ((m.y + t * (0.010 + 0.020 * m.z)) % 1.1)
    local x = (m.x + 0.018 * math.sin(t * 0.5 + m.phase) - self.px * 0.02 * m.z) % 1
    local tw = 0.5 + 0.5 * math.sin(t * (1.2 + m.z * 2) + m.phase)
    local s = unit * (0.006 + 0.014 * m.z) * (0.6 + 0.4 * tw) / gw
    batch:setColor(1, 0.72 + 0.2 * tw, 0.32 + 0.3 * tw, 0.25 + 0.65 * tw)
    batch:add(x * w, y * h, 0, s, s, gw / 2, gw / 2)
  end
  g.setBlendMode("add")
  g.setColor(1, 1, 1, 1)
  g.draw(batch)
end

function LauncherScene:_drawLeaves(w, h, gust, rise)
  local g = love.graphics
  local batch, unit, t = self.leafBatch, math.min(w, h), self.time
  local half = self.leafCell / 2
  batch:clear()
  for _, l in ipairs(self.leafSeeds) do
    local fall = 0.026 + 0.050 * l.z
    local y = ((l.y + t * fall) % 1.16) - 0.08
    local x = ((l.x - t * fall * 0.75 + 0.030 * math.sin(t * l.spin + l.phase)
      - self.px * 0.05 * l.z - (gust or 0) * (0.3 + l.z)) % 1.16) - 0.08
    local frame = math.floor(l.frame + t * l.spin * 7) % 16 + 1
    local s = unit * (0.034 + 0.070 * l.z) / self.leafCell
    local shade = 0.80 + 0.20 * l.z
    batch:setColor(shade, shade * (0.80 + 0.20 * math.sin(l.phase)), shade * 0.85, 0.55 + 0.45 * l.z)
    batch:add(self.leafQuads[frame], x * w, y * h,
      l.phase + math.sin(t * l.spin * 0.8 + l.phase) * 0.9, s, s, half, half)
  end
  g.setBlendMode("alpha")
  g.setColor(0.46 + 0.54 * rise, 0.36 + 0.64 * rise, 0.52 + 0.48 * rise, 0.70 + 0.30 * rise)
  g.draw(batch)
  local fh = self.feather:getHeight()
  for _, f in ipairs(self.featherSeeds) do
    local y = ((f.y + t * 0.020 * (0.7 + f.z)) % 1.3) - 0.15
    local swing = math.sin(t * 0.85 + f.phase)
    local s = unit * 0.115 * f.z / fh
    self:drawFeather((f.x + swing * 0.035 - self.px * 0.04) * w, y * h,
      1.25 * math.cos(t * 0.85 + f.phase) * 0.7 + 1.2, s, s, 0.35 + 0.55 * rise, t * 0.10 + f.phase, 0.60)
  end
end

function LauncherScene:_drawPagoda(w, h, rise)
  local g, t = love.graphics, self.time
  local aspect = w / h
  local pw, ph = self.pagoda:getDimensions()
  local tall = aspect >= 1 and h * 0.58 or math.min(h * 0.40, w * 0.92)
  local ps = tall / ph
  local cx = (aspect >= 1 and 0.865 or 0.80) * w - self.px * w * 0.022
  local base = h * (WATER + 0.008)
  local gw = self.glow:getWidth()
  local flicker = 0.92 + 0.08 * math.sin(t * 2.3) * math.sin(t * 3.7 + 1)
  g.setBlendMode("alpha", "alphamultiply")
  g.setColor(0.66 + 0.34 * rise, 0.56 + 0.41 * rise, 0.62 + 0.32 * rise, 1)
  g.draw(self.pagoda, cx, base, 0, ps, ps, pw / 2, ph)
  g.setBlendMode("add")
  g.setColor(1, 0.42, 0.10, (0.12 + 0.05 * rise) * flicker)
  g.draw(self.glow, cx, base - tall * 0.36, 0, tall * 1.05 / gw, tall * 1.10 / gw, gw / 2, gw / 2)
  g.setBlendMode("alpha", "alphamultiply")
end

function LauncherScene:draw(opts)
  opts = opts or {}
  local g = love.graphics
  local w, h = g.getDimensions()
  if w <= 0 or h <= 0 then return end
  local rise = opts.rise or 1
  local dim = opts.dim == nil and 0.46 or opts.dim
  local t = self.time
  local sx, sy, sr = self:sunAt(w, h)
  local stage = opts.stage or 0
  sx, sr = sx + (0.5 - sx) * stage, sr * (1 + 0.45 * stage)
  local aspect = w / h
  local night = opts.night or { 0.5, 0.5, 0, 0 }
  local target = g.getCanvas()

  g.push("all")
  g.origin()
  g.setScissor()
  g.setBlendMode("alpha", "alphamultiply")
  g.setColor(1, 1, 1, 1)
  self:_ensureCanvas(w, h)
  self:_poseFlyby(w, h)
  local nw, nh = self.noise:getDimensions()
  local sun = { sx - self.px * 0.012, sy + (1 - rise) * 0.32 - self.py * 0.010, sr, rise }
  self.sky:send("view", { aspect, HORIZON })
  self.sky:send("sun", sun)
  self.sky:send("night", night)
  self.sky:send("calm", dim / 0.46)
  self.sky:send("drift", { (t * 0.0050) % 1, (t * 0.0037) % 1, (t * 0.0048) % 1, (t * 0.0061) % 1 })
  g.setCanvas(self.canvas)
  g.setShader(self.sky)
  g.draw(self.noise, 0, 0, 0, self.cw / nw, self.ch / nh)
  g.setShader()

  local function backdrop(mirrored)
    g.setColor(1, 1, 1, 1)
    g.setBlendMode("replace", "premultiplied")
    g.draw(self.canvas, 0, 0, 0, w / self.cw, h / self.ch)
    g.setBlendMode("alpha", "alphamultiply")
    if not mirrored then self:_drawFlyby(w, h) end
    self:_drawPagoda(w, h, rise)
  end

  g.setCanvas(self.mirror)
  g.push()
  g.scale(self.cw / w, self.ch / h)
  backdrop(true)
  if opts.subject then opts.subject() end
  g.pop()
  g.setCanvas(target)
  backdrop()

  g.setBlendMode("alpha", "alphamultiply")
  local lakeY = math.floor(h * WATER)
  self.lake:send("mirror", self.mirror)
  self.lake:send("view", { aspect, WATER, 0 })
  self.lake:send("sun", sun)
  self.lake:send("ripple", opts.ripple or { 0.5, 0, 0, 0 })
  self.lake:send("drift", { (t * 0.0040 + self.px * 0.01) % 1, (t * 0.0062) % 1, (t * 0.0110) % 1, (t * 0.0190) % 1 })
  g.setShader(self.lake)
  g.setColor(1, 1, 1, 1)
  g.draw(self.noise, 0, lakeY, 0, w / nw, (h - lakeY) / nh)
  g.setShader()

  self:_drawMotes(w, h)
  self:_drawLeaves(w, h, opts.gust, rise)

  if dim > 0 then
    g.setBlendMode("multiply", "premultiplied")
    g.setColor(1 - 0.84 * dim, 1 - 1.22 * dim, 1 - 1.34 * dim, 1)
    g.rectangle("fill", 0, 0, w, h)
  end
  g.pop()
end

function LauncherScene:drawAura(x, y, size)
  local g, t = love.graphics, self.time
  local gw = self.glow:getWidth()
  g.push("all")
  g.setBlendMode("add")
  local pulse = 0.5 + 0.5 * math.sin(t * 1.3)
  g.setColor(1, 0.62, 0.20, 0.44 + 0.12 * pulse)
  g.draw(self.glow, x, y, 0, size * 2.7 / gw, size * 1.75 / gw, gw / 2, gw / 2)
  for i = 0, 11 do
    local a = i / 12 * TAU + t * 0.11
    local len = size * (1.00 + 0.16 * math.sin(t * 0.9 + i * 2.3))
    g.setColor(1, 0.76, 0.34, 0.34 + 0.12 * math.sin(t * 1.1 + i * 1.7))
    g.draw(self.glow, x, y, a, len * 2 / gw, size * 0.15 / gw, gw / 2, gw / 2)
  end
  for i = 1, 14 do
    local a = i * 2.399 + t * (0.22 + 0.02 * (i % 5))
    local r = size * (0.60 + 0.24 * ((i * 0.618) % 1))
    local tw = 0.5 + 0.5 * math.sin(t * 2.4 + i * 1.9)
    local s = size * 0.055 * (0.4 + 0.6 * tw) / gw
    g.setColor(1, 0.86, 0.52, 0.25 + 0.7 * tw)
    g.draw(self.glow, x + math.cos(a) * r * 1.15, y + math.sin(a) * r * 0.72, 0, s, s, gw / 2, gw / 2)
  end
  g.pop()
end

function LauncherScene:release()
  self.users = self.users - 1
  if self.users > 0 then return end
  if live == self then live = nil end
  for _, key in ipairs({ "canvas", "mirror", "trail", "rainbow", "leafBatch", "moteBatch", "noise", "pagoda", "leaves",
    "feather", "plume", "quill", "body", "glow", "sky", "lake", "sheen" }) do
    local resource = self[key]
    if resource then resource:release(); self[key] = nil end
  end
  self.leafQuads = nil
end

return LauncherScene
