local DSHost = require("src.mods.DSHost")
local GameViewport = require("src.render.GameViewport")
local Runtime = require("src.mods.Runtime")
local DSRender = {}
local output

local function sameZones(_, zones) return zones end

function DSRender.begin(game)
  if DSHost.active(game) then
    GameViewport.begin(game.mods.generation)
    GameViewport.setTarget()
  else
    if GameViewport.rect then GameViewport.reset() end
    love.graphics.setCanvas()
  end
end

function DSRender.finish(game)
  if GameViewport.active() then GameViewport.finish(game) end
end

local function call(name, vanilla, ...)
  return require("src.render.GraphicsFence").call(Runtime.call, name, vanilla, ...)
end

function DSRender.present(canvas, bottom, left, top, scale, across, down, r, green, b)
  local game = DSHost.game()
  if not game then return false end
  local composing, letterbox = Runtime.wantsHook("render.compose"), Runtime.wantsHook("render.letterbox")
  local enabled = Runtime.wantsHook("render.output")
    and Runtime.call("render.output_enabled", function() return false end) == true
  local zones
  if Runtime.wantsHook("render.zones") then zones = Runtime.call("render.zones", sameZones, game, nil) end
  local Pipelines = require("src.render.Pipelines")
  local presenting = Pipelines.wantsPresent()
  local override = require("src.mods.DSPipelines").takeOverride()
  if not (composing or letterbox or enabled or presenting or zones and zones[1]) then return false end

  local Preferences = require("src.core.game4.Preferences")
  local g = love.graphics
  local width, height = GameViewport.dimensions()
  local pw, ph = GameViewport.pixelDimensions()
  local dpiX, dpiY = width > 0 and pw / width or 1, height > 0 and ph / height or 1
  local field = not game.battle and game.player ~= nil
  if game.mode then field = game.mode == "field" end
  local renderer = setmetatable({ canvas = canvas, worldCanvas = canvas, bottomCanvas = bottom,
    worldActive = field, uiOpaque = true }, { __index = require("src.render.Renderer") })
  local ctx = { renderer = renderer, worldCanvas = canvas, uiCanvas = canvas, sceneCanvas = canvas,
    bottomCanvas = bottom, worldOverride = override, worldActive = field, zones = zones, ww = width, wh = height, pw = pw, ph = ph,
    ox = left, oy = top, vpw = 512 * scale, vph = 384 * scale, uiw = 512, uih = 384,
    scale = scale * dpiX, Sx = scale, Sy = scale, dpiX = dpiX, dpiY = dpiY,
    viewX = 0, viewY = 0, viewWidth = width, viewHeight = height, generation = game.mods.generation }
  if composing then
    ctx.secondScreen = require("src.render.SecondScreen")
    if call("render.compose", function() return false end, renderer, ctx) == true then return true end
  end

  local target = g.getCanvas()
  if enabled or presenting then
    if not output or output:getWidth() ~= width or output:getHeight() ~= height then
      if output then output:release() end
      output = g.newCanvas(width, height, { dpiscale = dpiY })
      output:setFilter("linear", "linear")
    end
    g.setCanvas(output)
  end
  g.clear(r, green, b)
  if letterbox then call("render.letterbox", function() end, ctx) end
  if zones and zones[1] then
    local x, y = math.max(0, left), math.max(0, top)
    renderer:blitCanvas(canvas, scale, scale, zones, 2 * scale, 2 * scale, left, top, x, y,
      math.min(width, left + 512 * scale) - x, math.min(height, top + 384 * scale) - y, dpiX, dpiY)
  end
  g.push()
  g.translate(left, top)
  g.scale(scale, scale)
  if not (zones and zones[1]) then Preferences.display(canvas) end
  if bottom then
    g.translate(across, down)
    Preferences.display(bottom)
  end
  g.pop()
  if enabled or presenting then
    g.setCanvas(target)
    local composed = output
    if presenting then
      composed = Pipelines.present(output, { width = width, height = height, scale = scale * dpiX,
        dpi = dpiY, dpiX = dpiX, dpiY = dpiY, generation = game.mods.generation })
    end
    local handled = enabled and call("render.output", function() return false end, {
      canvas = composed, width = width, height = height, gameX = left, gameY = top,
      gameWidth = 512 * scale, gameHeight = 384 * scale, scale = scale * dpiX,
      dpiX = dpiX, dpiY = dpiY, generation = game.mods.generation }) == true
    if not handled then g.draw(composed, 0, 0) end
  end
  return true
end

return DSRender
