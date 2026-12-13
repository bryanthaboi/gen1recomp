package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq

love = love or require("tests.love_stub")

package.loaded["src.core.Logger"] = {
  info = function() end, warn = function() end, error = function() end,
}

local g = love.graphics
love.filesystem.write = function() return true end
g.getRendererInfo = function() return "OpenGL", "4.1 stub", "stub", "stub" end
g.getSupported = function() return { glsl3 = true } end
g.flushBatch = function() end
g.validateShader = function() return true end
g.newShader = function(frag, vert)
  return { frag = frag, vert = vert, send = function() end }
end
love.timer = love.timer or {}
love.timer.getDelta = love.timer.getDelta or function() return 1 / 60 end

local Renderer = require("src.render.Renderer")
local Zoom = require("src.render.Zoom")

local draws
local realDraw = g.draw
g.draw = function(img, x, y, r, sx, sy)
  draws[#draws + 1] = { img = img, x = x, y = y, sx = sx, sy = sy,
                        filter = img and img.minF }
end

Renderer:init()
Zoom.offset = 0

local function override(w, h)
  local o = { w = w, h = h, minF = "nearest", magF = "nearest" }
  function o:getWidth() return self.w end
  function o:getHeight() return self.h end
  function o:getDimensions() return self.w, self.h end
  function o:getFilter() return self.minF, self.magF end
  function o:setFilter(a, b) self.minF, self.magF = a, b end
  return o
end

local function frame(W, H, dpi, ov)
  g.getDimensions = function() return W, H end
  g.getPixelDimensions = function() return W * dpi, H * dpi end
  Renderer:beginFrame(true)
  local vw, vh = Renderer:worldViewSize()
  if not Renderer.worldCanvas or Renderer.worldCanvas:getWidth() ~= vw
     or Renderer.worldCanvas:getHeight() ~= vh then
    Renderer.worldCanvas = g.newCanvas(vw, vh)
  end
  Renderer.worldActive = true
  Renderer:setWorldOverride(ov)
  draws = {}
  local R = Renderer:frameRects()
  Renderer:endFrame(nil)
  for _, d in ipairs(draws) do
    if d.img == ov then return R, d end
  end
  return R, nil
end

for _, dpi in ipairs({ 1, 2 }) do
  local probe = override(1, 1)
  local R = frame(1024, 768, dpi, probe)
  local full = override(R.pw, R.ph)
  local _, d = frame(1024, 768, dpi, full)
  check(d ~= nil, ("dpi %d: a view-size override is drawn"):format(dpi))
  if d then
    eq(d.sx, 1 / R.dpiX, ("dpi %d: a view-size override keeps the 1:1 x scale"):format(dpi))
    eq(d.sy, 1 / R.dpiY, ("dpi %d: and the 1:1 y scale"):format(dpi))
    eq(d.filter, "nearest", ("dpi %d: and its filter is left alone"):format(dpi))
  end

  local sw = math.floor(R.pw * 0.33 + 0.5)
  local sh = math.floor(R.ph * 0.33 + 0.5)
  local small = override(sw, sh)
  local _, s = frame(1024, 768, dpi, small)
  check(s ~= nil, ("dpi %d: a reduced override is drawn"):format(dpi))
  if s then
    eq(s.x, R.vux, ("dpi %d: at the view's left edge"):format(dpi))
    eq(s.y, R.vuy, ("dpi %d: at the view's top edge"):format(dpi))
    check(math.abs(s.sx * sw - R.vuw) < 1e-9,
      ("dpi %d: scaled to cover the view width"):format(dpi))
    check(math.abs(s.sy * sh - R.vuh) < 1e-9,
      ("dpi %d: scaled to cover the view height"):format(dpi))
    eq(s.filter, "linear", ("dpi %d: sampled linear while drawn"):format(dpi))
  end
  eq(small.minF, "nearest", ("dpi %d: the previous filter is restored after"):format(dpi))
end

g.draw = realDraw
T.finish()
