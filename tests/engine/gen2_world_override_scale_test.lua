package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.harness")
local check, eq = T.check, T.eq

local G = love.graphics
local W, H = 640, 576
G.getDimensions = function() return W, H end
G.getPixelDimensions = function() return W, H end
G.getWidth = function() return W end
G.getHeight = function() return H end

local Pipelines = require("src.render.Pipelines")
local World = require("src.world.gen2.World")
local Playfield = require("src.render.Playfield")

local function override(w, h)
  local o = { w = w, h = h, minF = "nearest", magF = "nearest" }
  function o:getWidth() return self.w end
  function o:getHeight() return self.h end
  function o:getDimensions() return self.w, self.h end
  function o:getFilter() return self.minF, self.magF end
  function o:setFilter(a, b) self.minF, self.magF = a, b end
  return o
end

local function noop() end
local function world(ov)
  local wd = setmetatable({
    mapImage = {}, player = { px = 0, py = 0 },
    camera = { x = 0, y = 0, follow = noop },
    viewW = 0, viewH = 0,
  }, { __index = World })
  wd.refreshColorMode = noop
  wd.rebuildNeighbors = noop
  wd.rebuildPeople = noop
  wd.pixelZoomScale = function() return 4 end
  wd.pixelFitScale = function() return 4 end
  wd.fitScale = function() return 4 end
  wd.drawPipeline = function() return ov end
  return wd
end

local savedPipe = Pipelines.worldPipeline
Pipelines.worldPipeline = function() return "f16" end
local realDraw = G.draw

local function drawWith(ov)
  local seen
  G.draw = function(img, x, y, r, sx, sy)
    if img == ov and not seen then
      seen = { x = x, y = y, sx = sx or 1, sy = sy or 1, filter = ov.minF }
    end
  end
  pcall(World.draw, world(ov))
  G.draw = realDraw
  return seen
end

local w, h = Playfield.dimensions()

local full = override(w, h)
local d = drawWith(full)
check(d ~= nil, "a view-size override is drawn")
if d then
  eq(d.x, 0, "at the origin")
  eq(d.sx, 1, "unscaled in x")
  eq(d.sy, 1, "unscaled in y")
  eq(d.filter, "nearest", "with its own filter")
end

local sw, sh = math.floor(w * 0.33 + 0.5), math.floor(h * 0.33 + 0.5)
local small = override(sw, sh)
local s = drawWith(small)
check(s ~= nil, "a reduced override is drawn")
if s then
  eq(s.x, 0, "at the origin")
  check(math.abs(s.sx * sw - w) < 1e-9, "stretched to the view width")
  check(math.abs(s.sy * sh - h) < 1e-9, "stretched to the view height")
  eq(s.filter, "linear", "sampled linear while drawn")
end
eq(small.minF, "nearest", "the previous filter is restored after")

Pipelines.worldPipeline = savedPipe
T.finish()
