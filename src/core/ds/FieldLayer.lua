-- A canvas for the field alone: wider than the DS picture when one screen fills
-- the window, and finer than it when the view is zoomed out.
local Layer = {}
local width, height = 512, 384
local widest, tallest = 1792, 1152
local painting
local budget = 9e6

function Layer.modded(game)
  if not require("src.mods.DSHost").active(game) then return false end
  local Pipelines, Runtime = require("src.render.Pipelines"), require("src.mods.Runtime")
  if Pipelines.worldPipeline() or Pipelines.fieldOwner() or Pipelines.wantsPresent() then return true end
  for _, hook in ipairs({ "render.compose", "render.letterbox", "render.output", "render.zones" }) do
    if Runtime.wantsHook(hook) then return true end
  end
  return false
end

-- Whole DS pixels on both sides, so the picture in the middle stays as it is.
local function whole(size, before, after, limit)
  local side = math.ceil(math.max(0, before, after) / 4 - 0.01) * 4
  return math.min(limit, size + 2 * side)
end

function Layer.size(left, top, scale, area)
  if not area or scale <= 0 then return width, height end
  local w = whole(width, (left - area.x) / scale, (area.x + area.w - left) / scale - width, widest)
  local h = whole(height, (top - area.y) / scale, (area.y + area.h - top) / scale - height, tallest)
  if w == width and h == height then return w, h end
  -- The outlines darken the last pixels, so those lie outside.
  return math.min(widest, w + 8), math.min(tallest, h + 8)
end

-- Canvas pixels for each of the 512 by 384.
function Layer.detail(w, h, pixels, sharp)
  if not sharp then return 1 end
  local most = math.sqrt(budget / (w * h))
  local limits = love.graphics.getSystemLimits and love.graphics.getSystemLimits()
  most = math.min(most, (limits and limits.texturesize or math.huge) / math.max(w, h))
  return math.max(1, math.min(most, math.ceil(pixels * 64 - 1e-6) / 64))
end

function Layer.release(game)
  local wide = game.wide
  if wide then
    wide.canvas:release()
    wide.depth:release()
  end
  game.wide, game.layer, game.layerVeil = nil, nil, nil
end

local function open(game, w, h, dpi, stencil)
  local wide = game.wide
  if wide and wide.width == w and wide.height == h and wide.modelDpi == dpi then return wide end
  Layer.release(game)
  local g = love.graphics
  local format = stencil and "depth24stencil8" or
    (g.getCanvasFormats and g.getCanvasFormats(false).depth24 and "depth24" or "depth16")
  wide = { width = w, height = h, modelDpi = dpi, x = (w - width) / 2, y = (h - height) / 2,
    canvas = g.newCanvas(w, h, { dpiscale = dpi }),
    depth = g.newCanvas(w, h, { format = format, readable = false, dpiscale = dpi }) }
  wide.canvas:setFilter(dpi > 1 and "linear" or "nearest", "nearest")
  game.wide = wide
  return wide
end

-- draw(layer) paints the field in the coordinates of the DS picture. Without a
-- layer it goes straight to the bound canvas.
function Layer.draw(game, zoom, options, stencil, draw)
  game.layer = nil
  if game.flat or not game.canvas or Layer.modded(game) then return draw() end
  local left, top, scale, area = require("src.core.game4.Preferences").field(game.dualScreen)
  local w, h = Layer.size(left, top, scale, area)
  local high = options.highResModels == true
  if zoom >= 1 and w == width and h == height or high and w == width and h == height then return draw() end
  local pixels, units = require("src.render.GameViewport").pixelDimensions(), require("src.render.GameViewport").dimensions()
  local dpi = Layer.detail(w, h, scale * pixels / math.max(1, units), high or zoom < 1)
  local wide = open(game, w, h, dpi, stencil)
  local g = love.graphics
  g.push("all")
  g.origin()
  g.setScissor()
  g.setCanvas({ wide.canvas, depthstencil = wide.depth })
  g.clear(0, 0, 0, 1, 0, 1)
  g.setColor(1, 1, 1, 1)
  g.translate(wide.x, wide.y)
  game.layer, painting = wide, wide
  local ok, err = pcall(draw, wide)
  painting = nil
  if not ok then error(err, 0) end
  g.pop()
  g.clear(0, 0, 0, 0, 0, 1)
end

-- All that is being painted on, as x, y, width and height in units of size pixels.
function Layer.bounds(size)
  local wide = painting
  if not wide then return 0, 0, width / size, height / size end
  return -wide.x / size, -wide.y / size, wide.width / size, wide.height / size
end

-- Rain and snow repeat past the edges of the DS picture.
function Layer.tile(size, draw)
  local x, y = Layer.bounds(size)
  local across, down = math.ceil(-x * size / width), math.ceil(-y * size / height)
  if across == 0 and down == 0 then return draw(0, 0) end
  for j = -down, down do
    for i = -across, across do draw(i * width / size, j * height / size) end
  end
end

-- Paints on the layer after the field is done. False without one.
function Layer.paint(game, size, draw)
  local wide = game.layer
  if not wide then return false end
  local g = love.graphics
  g.push("all")
  g.setCanvas({ wide.canvas, depthstencil = wide.depth })
  g.origin()
  g.translate(wide.x, wide.y)
  g.scale(size)
  painting = wide
  local x, y, w, h = Layer.bounds(size)
  painting = nil
  draw(x, y, w, h)
  g.pop()
  return true
end

-- Whatever covers the whole DS picture, such as a fade, covers the rest of the
-- window as well. Text and windows never reach all of these points.
local spread = [[
  uniform Image picture;
  vec4 least(vec4 a, vec4 b) { return b.a < a.a ? b : a; }
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 at) {
    vec4 c = Texel(picture, vec2(0.002, 0.003));
    c = least(c, Texel(picture, vec2(0.998, 0.003)));
    c = least(c, Texel(picture, vec2(0.002, 0.997)));
    c = least(c, Texel(picture, vec2(0.998, 0.997)));
    c = least(c, Texel(picture, vec2(0.002, 0.35)));
    c = least(c, Texel(picture, vec2(0.998, 0.35)));
    c = least(c, Texel(picture, vec2(0.35, 0.003)));
    return least(c, Texel(picture, vec2(0.65, 0.003)));
  }
]]
local program

local function margins(wide)
  local g = love.graphics
  local w, h, x, y = wide.width, wide.height, wide.x, wide.y
  if y > 0 then
    g.rectangle("fill", 0, 0, w, y)
    g.rectangle("fill", 0, h - y, w, y)
  end
  if x > 0 then
    g.rectangle("fill", 0, y, x, h - 2 * y)
    g.rectangle("fill", w - x, y, x, h - 2 * y)
  end
end

-- In the units of the layer, from its top left corner.
local function compose(wide, picture)
  local g = love.graphics
  g.setColor(1, 1, 1, 1)
  g.setBlendMode("alpha", "premultiplied")
  g.draw(wide.canvas)
  if picture then
    program = program or g.newShader(spread)
    g.setShader(program)
    program:send("picture", picture)
    margins(wide)
    g.setShader()
    g.draw(picture, wide.x, wide.y)
  end
end

local flat
local function flatten(wide, picture)
  local g = love.graphics
  if not flat or flat:getWidth() ~= wide.width or flat:getHeight() ~= wide.height
      or flat:getDPIScale() ~= wide.modelDpi then
    if flat then flat:release() end
    flat = g.newCanvas(wide.width, wide.height, { dpiscale = wide.modelDpi })
    flat:setFilter(wide.modelDpi > 1 and "linear" or "nearest", "nearest")
  end
  g.push("all")
  g.setCanvas(flat)
  g.origin()
  g.setScissor()
  g.clear(0, 0, 0, 1)
  compose(wide, picture)
  g.pop()
  return flat
end

local function show(wide, picture, left, top, scale, area, display, filtered, r, green, b, veil)
  local g = love.graphics
  local whole = filtered and flatten(wide, picture)
  g.push("all")
  if area then g.setScissor(area.x, area.y, area.w, area.h) end
  g.translate(left - wide.x * scale, top - wide.y * scale)
  g.scale(scale)
  if whole then
    g.setColor(1, 1, 1, 1)
    display(whole)
  else
    compose(wide, picture)
  end
  if veil > 0 then
    g.setBlendMode("alpha")
    g.setColor(r, green, b, veil)
    margins(wide)
  end
  g.pop()
end

-- filtered pictures go through display, with the palette and the shaders.
function Layer.present(game, picture, left, top, scale, area, display, filtered)
  game.layerVeil = not area and 0 or math.max(0, (game.layerVeil or 0) - love.timer.getDelta() * 6)
  show(game.layer, picture, left, top, scale, area, display, filtered, 0, 0, 0, game.layerVeil)
end

-- A battle or a menu took the place of the field: its surroundings go dark.
function Layer.leave(game, left, top, scale, area, display, filtered, r, green, b)
  local wide = game.wide
  if not wide or not area or (game.layerVeil or 0) >= 1 then return end
  local w, h = Layer.size(left, top, scale, area)
  if w ~= wide.width or h ~= wide.height then game.layerVeil = 1 return end
  game.layerVeil = math.min(1, (game.layerVeil or 0) + love.timer.getDelta() * 6)
  show(wide, nil, left, top, scale, area, display, filtered, r, green, b, game.layerVeil)
end

return Layer
