package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local Font = require("src.render.Font")
local PixelCanvas = require("src.render.PixelCanvas")
local Renderer = require("src.render.Renderer")
local PaletteFX = require("src.render.PaletteFX")
local Runtime = require("src.mods.Runtime")
local Schemas = require("src.mods.Schemas")

local BASE = Font.TTF_BASE

do
  local spec = Schemas.REGISTRIES["font"]
  T.check(select(1, Schemas.check(spec, "font", "ttf", { hd = true })) == true)
  T.check(Schemas.check(spec, "font", "ttf", { hd = "yes" }) == nil)
  local target = { charmap = {}, pages = {} }
  local reg = { order = { "ttf" }, get = function() return { size = 10, hd = true } end }
  spec.write(target, reg)
  T.eq(target.ttf and target.ttf.hd, true)
  spec.write(target, { order = {}, get = function() return nil end })
  T.check(target.ttf == nil)
end

local g = love.graphics
local orig = {
  getDimensions = g.getDimensions,
  getPixelDimensions = g.getPixelDimensions,
  getDPIScale = g.getDPIScale,
  newFont = g.newFont,
  print = g.print,
  rectangle = g.rectangle,
  draw = g.draw,
  clear = g.clear,
  newShader = g.newShader,
  setShader = g.setShader,
}

local function restoreAll()
  for k, v in pairs(orig) do g[k] = v end
  Font.load({ font = { charmap = {} } })
  Renderer:init()
end

local ok, err = pcall(function()
  g.getDimensions = function() return 640, 576 end
  g.getPixelDimensions = function() return 640, 576 end
  g.getDPIScale = function() return 1 end

  Font.load({ font = { charmap = {}, ttf = { size = 10, hd = true } } })
  T.check(Font.hdActive())
  Renderer:init()
  Renderer:beginFrame(false)
  T.eq(Renderer.canvas:getWidth(), 160)
  T.eq(Renderer.canvas:getHeight(), 144)
  T.eq(Renderer.canvas:getDPIScale(), 4)
  local pxw, pxh = Renderer.canvas:getPixelDimensions()
  T.eq(pxw, 640)
  T.eq(pxh, 576)

  local ops = {}
  g.print = function(text, x, y)
    ops[#ops + 1] = {
      op = "print", text = text, x = x, y = y,
      canvas = g.getCanvas(), font = g.getFont(),
    }
  end
  g.rectangle = function(mode, x, y, w, h)
    ops[#ops + 1] = { op = "rect", canvas = g.getCanvas(), mode = mode, x = x, y = y, w = w, h = h }
  end
  g.draw = function(drawable, x, y)
    ops[#ops + 1] = { op = "draw", canvas = g.getCanvas(), drawable = drawable, x = x, y = y }
  end
  g.clear = function()
    ops[#ops + 1] = { op = "clear", canvas = g.getCanvas() }
  end

  local sprite = g.newImage("nonexistent.png")
  Font.draw("汉A", 8, 8)
  g.rectangle("fill", 0, 0, 64, 32)
  g.draw(sprite, 0, 0)

  local printIdx, rectIdx, drawIdx = nil, nil, nil
  for i, ev in ipairs(ops) do
    if ev.op == "print" then
      T.eq(ev.canvas, Renderer.canvas)
      T.eq(ev.font and ev.font.dpiscale, 4)
      printIdx = i
    elseif ev.op == "rect" and ev.canvas == Renderer.canvas then
      rectIdx = i
    elseif ev.op == "draw" and ev.canvas == Renderer.canvas then
      drawIdx = i
    end
  end
  T.check(printIdx ~= nil)
  T.check(rectIdx ~= nil and rectIdx > printIdx)
  T.check(drawIdx ~= nil and drawIdx > printIdx)

  local endOpsStart = #ops + 1
  local zones = { { colors = { { 1, 1, 1 }, { 0.7, 0.7, 0.7 }, { 0.4, 0.4, 0.4 }, { 0, 0, 0 } }, x = 0, y = 0, w = 160, h = 144 } }
  local fakeShader = { send = function() end }
  local sawShaderBlit = false
  g.setShader = function(sh)
    if sh == fakeShader then sawShaderBlit = true end
    orig.setShader(sh)
  end
  local oldPaletteShader = PaletteFX.shader
  PaletteFX.shader = function() return fakeShader end
  local okEnd, errEnd = pcall(function()
    Renderer:endFrame(zones)
  end)
  PaletteFX.shader = oldPaletteShader
  g.setShader = orig.setShader
  if not okEnd then error(errEnd, 0) end
  T.check(sawShaderBlit)
  for i = endOpsStart, #ops do
    T.neq(ops[i].op, "print")
  end

  local clearOps = {}
  ops = clearOps
  Renderer:beginFrame(false)
  Font.draw("汉", 8, 8)
  g.clear(1, 1, 1, 1)
  local cPrint, cClear = nil, nil
  for i, ev in ipairs(clearOps) do
    if ev.op == "print" and ev.canvas == Renderer.canvas then cPrint = i end
    if ev.op == "clear" and ev.canvas == Renderer.canvas then cClear = i end
  end
  T.check(cPrint ~= nil and cClear ~= nil and cClear > cPrint)
  local beforeEnd = #clearOps
  Renderer:endFrame()
  for i = beforeEnd + 1, #clearOps do
    T.neq(clearOps[i].op, "print")
  end

  local offOps = {}
  ops = offOps
  Renderer:beginFrame(false)
  local offscreen = PixelCanvas.new(64, 32, "nearest")
  g.setCanvas(offscreen)
  Font.draw("汉", 0, 0)
  g.setCanvas(Renderer.canvas)
  local sawOff = false
  for _, ev in ipairs(offOps) do
    if ev.op == "print" then
      sawOff = true
      T.eq(ev.canvas, offscreen)
      T.eq(ev.font and ev.font.dpiscale, 1)
    end
  end
  T.check(sawOff)
  local offBeforeEnd = #offOps
  Renderer:endFrame()
  for i = offBeforeEnd + 1, #offOps do
    T.neq(offOps[i].op, "print")
  end

  local outputSeen = false
  local origWants = Runtime.wantsHook
  local origCall = Runtime.call
  Runtime.wantsHook = function(name)
    if name == "render.output" or name == "render.output_enabled" then return true end
    return origWants(name)
  end
  Runtime.call = function(name, fallback, ...)
    if name == "render.output_enabled" then return true end
    if name == "render.output" then
      outputSeen = true
      return true
    end
    return origCall(name, fallback, ...)
  end
  local okOut, errOut = pcall(function()
    local outOps = {}
    ops = outOps
    Renderer:beginFrame(false)
    Font.draw("汉", 8, 8)
    local b = #outOps
    Renderer:endFrame()
    for i = b + 1, #outOps do
      T.neq(outOps[i].op, "print")
    end
  end)
  Runtime.wantsHook = origWants
  Runtime.call = origCall
  if not okOut then error(errOut, 0) end
  T.check(outputSeen)

  local w1x = { i = 2, m = 6, ["…"] = 3, ["汉"] = 8 }
  local w4x = { i = 3, m = 7, ["…"] = 4, ["汉"] = 10 }
  g.newFont = function(_, _, _, dpi)
    local tbl = (dpi and dpi > 1) and w4x or w1x
    return {
      dpiscale = dpi or 1,
      getWidth = function(_, text)
        local w = tbl[text]
        if w then return w end
        return #tostring(text) * 5
      end,
      getHeight = function() return 10 end,
      getBaseline = function() return 8 end,
      setFilter = function() end,
    }
  end
  Font.load({ font = { charmap = {}, ttf = { size = 10, hd = true } } })
  Renderer:beginFrame(false)
  T.eq(Font.advanceOf(BASE + string.byte("i")), 3)
  T.eq(Font.advanceOf(BASE + string.byte("m")), 7)
  T.eq(Font.advanceOf(BASE + 0x2026), 4)
  T.eq(Font.advanceOf(BASE + 0x6C49), 10)
  local xs = {}
  g.print = function(_, x) xs[#xs + 1] = x end
  local total = Font.draw("im…汉", 10, 20)
  T.same(xs, { 10, 13, 20, 24 })
  T.eq(total, 24)
  T.eq(Font.width("im…汉"), 24)

  Font.load({ font = { charmap = {} } })
  T.check(not Font.hdActive())
  Renderer:beginFrame(false)
  T.eq(Renderer.canvas:getDPIScale(), 1)
end)

restoreAll()
if not ok then error(err, 0) end

T.finish("ttf hd mode")
