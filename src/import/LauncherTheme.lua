local Theme = require("src.ui.kit.Theme")
local PAL = Theme.PAL

local LauncherTheme = {}

-- "ember", or nil for the plain graphite launcher and its video intro.
LauncherTheme.ACTIVE = "ember"

local EMBER = {
  field = { 26, 9, 15 }, bg = { 23, 8, 13 },
  surface = { 47, 18, 24 }, rowBg = { 36, 13, 19 }, raised = { 88, 36, 34 },
  ink = { 255, 244, 220 },
  line = { 224, 158, 78 }, lineStrong = { 255, 232, 178 },
  heading = { 255, 243, 218 }, text = { 252, 235, 212 }, detail = { 232, 210, 186 },
  muted = { 236, 206, 178 }, caption = { 206, 172, 146 }, faint = { 156, 118, 102 },
  inverse = { 40, 10, 6 },
  green = { 142, 226, 122 }, yellow = { 255, 198, 72 }, red = { 255, 112, 92 },
  blue = { 255, 194, 96 },
  buttonBlue = { 168, 40, 30 }, buttonPurple = { 132, 72, 20 },
}

local GOLD = { 255, 190, 64 }
LauncherTheme.GOLD = GOLD

local RAIL = {
  { 255, 206, 96 }, { 255, 150, 48 }, { 226, 56, 40 }, { 255, 150, 48 }, { 255, 206, 96 },
  { 255, 246, 214 }, { 255, 128, 108 }, { 255, 206, 96 }, { 150, 226, 128 },
  { 110, 206, 240 }, { 186, 142, 255 }, { 255, 128, 150 },
}

local PANEL = [[
extern vec2 size;
extern float radius;
extern vec4 top;
extern vec4 bottom;
extern vec4 rim;
extern vec4 shine;
extern float rimAlpha;

vec4 effect(vec4 color, Image image, vec2 uv, vec2 screen) {
  vec2 p = (uv - 0.5) * size;
  vec2 q = abs(p) - size * 0.5 + radius;
  float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
  float inside = clamp(0.5 - d, 0.0, 1.0);
  vec4 c = mix(top, bottom, uv.y);
  float band = (uv.x * size.x + (0.5 - uv.y) * size.y * 0.9) / (size.x + size.y);
  c.rgb += vec3(1.0, 0.86, 0.60) * exp(-pow((band - shine.x) / shine.y, 2.0)) * shine.z;
  c.rgb += vec3(1.0, 0.80, 0.50) * exp(-uv.y * size.y / 7.0) * shine.w;
  float edge = clamp(1.0 - abs(d + rim.w * 0.5) / max(rim.w * 0.5, 0.01) + 0.5, 0.0, 1.0) * step(0.01, rim.w);
  float light = 0.45 + 0.55 * (1.0 - uv.y) * (1.0 - 0.45 * uv.x)
              + 0.9 * exp(-pow((band - shine.x) / (shine.y * 1.6), 2.0));
  c = mix(c, vec4(rim.rgb, 1.0), edge * clamp(light, 0.0, 1.0) * rimAlpha);
  return vec4(c.rgb, c.a * inside) * color;
}
]]

local shader, white

local function seconds()
  if require("src.ui.kit.Transition").reduceMotion then return 0 end
  return love.timer and love.timer.getTime() or 0
end

local function panel(x, y, w, h, r, top, bottom, rim, rimW, rimA, at, width, power, lip, alpha)
  local g = love.graphics
  local snap = Theme.snap
  x, y, w, h = snap(x), snap(y), snap(w), snap(h)
  shader:send("size", { w, h })
  shader:send("radius", math.min(r, w / 2, h / 2))
  shader:send("top", top)
  shader:send("bottom", bottom)
  shader:send("rim", { rim[1] / 255, rim[2] / 255, rim[3] / 255, rimW })
  shader:send("rimAlpha", rimA)
  shader:send("shine", { at, width, power, lip })
  local previous = g.getShader()
  g.setShader(shader)
  g.setColor(1, 1, 1, alpha or 1)
  g.draw(white, x, y, 0, w, h)
  g.setShader(previous)
end

local function tone(c, k, a)
  return { math.min(1, c[1] / 255 * k), math.min(1, c[2] / 255 * k), math.min(1, c[3] / 255 * k), a }
end

local Paint = {}

function Paint.card(x, y, w, h, strong)
  local t = (seconds() * 0.085 + (x + y) * 0.0004) % 1.6
  panel(x, y, w, h, Theme.CARD.radius + 3,
    tone(PAL.surface, 1.22, strong and 0.97 or 0.80), tone(PAL.bg, 1.05, strong and 0.97 or 0.84),
    strong and PAL.lineStrong or PAL.line, strong and 1.6 or 1.2, strong and 0.95 or 0.72,
    t - 0.3, 0.07, 0.055, 0.075)
end

function Paint.button(x, y, w, h, fill, r, hot)
  if fill == PAL.ink then fill = GOLD end
  local t = (seconds() * 0.42 + x * 0.0007) % 3.2
  panel(x, y, w, h, r, tone(fill, hot and 1.34 or 1.16, 1), tone(fill, hot and 0.92 or 0.74, 1),
    PAL.lineStrong, 1.1, hot and 0.95 or 0.55, t - 0.3, 0.075, 0.34, 0.16)
end

local function makePaint()
  if Theme.paint or shader == false then return end
  local ok, err = pcall(function()
    local g = love.graphics
    local data = love.image.newImageData(1, 1)
    data:setPixel(0, 0, 1, 1, 1, 1)
    white = g.newImage(data)
    shader = g.newShader(PANEL)
    shader:send("size", { 1, 1 })
  end)
  if ok then Theme.paint = Paint
  else
    shader = false
    print("[launcher theme] flat panels: " .. tostring(err))
  end
end

function LauncherTheme.apply()
  if LauncherTheme.ACTIVE ~= "ember" or LauncherTheme.applied then return end
  LauncherTheme.applied = true
  for name, value in pairs(EMBER) do
    local c = PAL[name]
    c[1], c[2], c[3] = value[1], value[2], value[3]
  end
  local kinds = require("src.ui.kit.Button").KINDS
  kinds.primary.fill, kinds.good.fill = GOLD, GOLD
  Theme.railOverride = RAIL
  if love and love.graphics and love.graphics.newShader then makePaint() end
end

function LauncherTheme.background()
  if LauncherTheme.ACTIVE ~= "ember" then return nil end
  return require("src.import.LauncherScene").new()
end

function LauncherTheme.splash()
  if LauncherTheme.ACTIVE == "ember" then
    return require("src.import.LauncherIntro").new()
  end
  return require("src.import.LauncherSplash").new()
end

return LauncherTheme
