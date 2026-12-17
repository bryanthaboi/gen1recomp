package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq
love = love or require("tests.love_stub")

local G = love.graphics
local model = { stack = {}, canvas = nil }

G.push = function(kind)
  if #model.stack >= 128 then error("Maximum stack depth reached (more pushes than pops?)", 2) end
  model.stack[#model.stack + 1] = { all = kind == "all", canvas = model.canvas }
end
G.pop = function()
  local top = table.remove(model.stack)
  if not top then error("Minimum stack depth reached (more pops than pushes?)", 2) end
  if top.all then model.canvas = top.canvas end
end
G.getStackDepth = function() return #model.stack end
G.getCanvas = function() return model.canvas end
G.setCanvas = function(c) model.canvas = c end

local function fresh()
  model.stack, model.canvas = {}, nil
end

local SCENE = { name = "scene" }
local LOADING = { name = "loading" }

require("src.core.Logger").warn = function() end

local Hooks = require("src.mods.Hooks")
local Runtime = require("src.mods.Runtime")

local function throwInside(nextFn)
  G.push("all")
  G.setCanvas(LOADING)
  G.push()
  error("cover failed")
end

do
  fresh()
  local hooks = Hooks.new()
  hooks:wrap("render.hud", throwInside, 0, "leaky")
  local crashed
  for _ = 1, 200 do
    local ok, err = pcall(hooks.call, hooks, "render.hud", function() end)
    if not ok then crashed = err break end
  end
  eq(crashed, nil, "a render.hud link that throws mid-push never takes the frame down")
  eq(G.getStackDepth(), 0, "200 throwing calls leave the stack at its entry depth")
  eq(G.getCanvas(), nil, "and the link's canvas is not left bound")
end

do
  fresh()
  local hooks = Hooks.new()
  hooks:wrap("render.hud", function(nextFn, ...)
    nextFn(...)
    G.push("all")
    G.setCanvas(LOADING)
    error("after next")
  end, 0, "late")
  for _ = 1, 200 do hooks:call("render.hud", function() end) end
  eq(G.getStackDepth(), 0, "a link that throws after next is unwound too")
  eq(G.getCanvas(), nil, "with the screen bound again")
end

do
  fresh()
  G.setCanvas(SCENE)
  local hooks = Hooks.new()
  hooks:wrap("render.hud", function(nextFn, ...)
    G.push()
    G.setCanvas(LOADING)
    return nextFn(...)
  end, 0, "unbalanced")
  for _ = 1, 200 do hooks:call("render.hud", function() end) end
  eq(G.getStackDepth(), 0, "a link that returns with a push outstanding is unwound")
  eq(G.getCanvas(), SCENE, "and the canvas it found is bound again")
end

do
  fresh()
  local hooks = Hooks.new()
  local depthSeen
  hooks:wrap("core.update", function(nextFn, ...)
    G.push()
    depthSeen = G.getStackDepth()
    G.pop()
    return nextFn(...)
  end, 0, "plain")
  hooks:call("core.update", function() end)
  eq(depthSeen, 1, "non-draw hooks run unchanged")
end

do
  fresh()
  local Pipelines = require("src.render.Pipelines")
  Pipelines.install({ render_pipelines = { fence = {
    drawWorld = function()
      G.push("all")
      G.setCanvas(LOADING)
      G.push("all")
      G.setCanvas(SCENE)
      error("nested bake failed")
    end,
  } } })
  G.setCanvas(nil)
  local out = Pipelines.drawWorld("fence", {})
  eq(out, nil, "the failing pipeline declines the frame")
  eq(G.getStackDepth(), 0, "drawWorld unwinds a nested push the callback stranded")
  eq(G.getCanvas(), nil, "and leaves no scene canvas bound")

  fresh()
  Pipelines.install({ render_pipelines = { quiet = {
    drawWorld = function()
      G.push()
      G.push("all")
      G.setCanvas(LOADING)
      return nil
    end,
  } } })
  for _ = 1, 200 do Pipelines.drawWorld("quiet", {}) end
  eq(G.getStackDepth(), 0, "a pipeline that returns with pushes outstanding is unwound every frame")
  eq(G.getCanvas(), nil, "and its canvas is not carried to present")
end

local function installHud(fn)
  Runtime.hooks = Hooks.new()
  Runtime.hooks:wrap("render.hud", fn, 0, "hud")
end

local function hudCase(label, draw)
  fresh()
  G.setCanvas(SCENE)
  installHud(throwInside)
  for _ = 1, 200 do pcall(draw) end
  eq(G.getStackDepth(), 0, label .. " render.hud leaves the stack depth it had")
  eq(G.getCanvas(), SCENE, label .. " render.hud leaves the target it had")
  fresh()
  installHud(function(nextFn, ...)
    G.setCanvas(LOADING)
    return nextFn(...)
  end)
  draw()
  eq(G.getCanvas(), nil, label .. " render.hud ends on the screen target")
end

local Game = require("src.core.Game")
hudCase("Gen 1", function()
  Game.drawHud(Game, { width = 160, height = 144 })
end)

local Game2 = require("src.core.Game2")
hudCase("Gen 2", function()
  Game2.drawHud({ viewport = function() return { width = 160, height = 144 } end }, 160, 144)
end)

local Game3 = require("src.core.Game3")
hudCase("Gen 3", function()
  Game3._drawHud({}, 240, 160)
end)

Runtime.reset()

do
  fresh()
  local ok, Fence = pcall(require, "src.render.GraphicsFence")
  check(ok, "the graphics fence module loads")
  if ok then
    G.push("all")
    G.setCanvas(LOADING)
    G.push()
    check(Fence.endFrame() > 0, "endFrame reports a frame that ended open")
    eq(G.getStackDepth(), 0, "endFrame empties the stack before present")
    eq(G.getCanvas(), nil, "endFrame puts the screen back before present")
    eq(Fence.endFrame(), 0, "a clean frame ends with nothing to do")
  end
end

T.finish("graphics_fence_test")
