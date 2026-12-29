local mod = ...
local out = mod.exports
out.calls = {}
out.stage = "world"

local function count(name) out.calls[name] = (out.calls[name] or 0) + 1 end
local world, tinted, screen

local function target(old, w, h)
  if old and old:getWidth() == w and old:getHeight() == h then return old end
  return love.graphics.newCanvas(w, h, { dpiscale = 1 })
end

local function blocks(ctx, k)
  local g, cam = love.graphics, ctx.cam
  local tx, tz = math.floor(cam.x / 16), math.floor(cam.z / 16)
  for top = 0, 1 do
    for at = 0, 29 * 23 - 1 do
      local x, z = tx - 14 + at % 29, tz - 12 + math.floor(at / 29)
      local odd = (x + z) % 2 == 0
      local function face(r, gr, b, ...)
        local points, corners = {}, { ... }
        for i = 1, #corners, 3 do
          local sx, sy = ctx.project(corners[i], corners[i + 1], corners[i + 2])
          if not sx then return end
          points[#points + 1], points[#points + 2] = sx * k, sy * k
        end
        g.setColor(r, gr, b, 1)
        g.polygon("fill", points)
      end
      local l, r, n, f = x * 16, x * 16 + 16, z * 16, z * 16 + 16
      local low, y = cam.y - 8, cam.y
      if top == 0 then face(0.35, 0.25, 0.2, l, y, f, r, y, f, r, low, f, l, low, f)
      else face(odd and 0.35 or 0.25, odd and 0.7 or 0.55, 0.35, l, y, n, r, y, n, r, y, f, l, y, f) end
    end
  end
end

function out.people(ctx, k)
  for _, a in ipairs(ctx.actors) do
    local x, y, s = ctx.project(a.x, a.y, a.z)
    if x then
      s = s * k * (a.scale or 1)
      love.graphics.draw(a.image, x * k, y * k - a.jump * s, 0, a.mirror and -s or s, s, a.width / 2, a.height - a.foot)
    end
  end
  ctx.drawFx(function(x, y, z)
    local sx, sy, near = ctx.project(x, y, z)
    if sx then return sx * k, sy * k, near * k end
  end, ctx.scale * k)
end

mod.content.render_pipelines:register("ds_layers:world", {
  label = "LAYERS", levels = { "OFF", "ENGINE", "MOD" }, hotkey = "f8", priority = 5,
  gen4 = true, gen5 = true,
  actors = function(level) return level == 2 and "mod" or "engine" end,
  available = function() return out.available ~= false end,
  update = function(dt, level) count("update") out.dt, out.level = dt, level end,
  invalidate = function() count("invalidate") end,
  drawWorld = function(ctx)
    count("drawWorld")
    out.ctx = ctx
    if out.stage == "decline" then return nil end
    if out.stage == "throw" then error("probe") end
    local g = love.graphics
    local k = out.size or 1
    world = target(world, ctx.width * k, ctx.height * k)
    g.push("all")
    g.setCanvas(world)
    g.origin()
    g.clear(0.45, 0.7, 0.95, 1)
    blocks(ctx, k)
    g.setColor(1, 1, 1, 1)
    if ctx.actorMode == "mod" then out.people(ctx, k) end
    g.setBlendMode("alpha", "premultiplied")
    if ctx.actorMode == "engine" then g.draw(ctx.renderer.uprightCanvas, 0, 0, 0, k, k) end
    g.draw(ctx.worldCanvas, 0, 0, 0, k, k)
    g.pop()
    return world
  end,
  worldPresent = function(canvas, ctx)
    count("worldPresent")
    if not out.tint then return canvas end
    local g = love.graphics
    tinted = target(tinted, canvas:getWidth(), canvas:getHeight())
    g.push("all")
    g.setCanvas(tinted)
    g.origin()
    g.setColor(1, 0.6, 0.6, 1)
    g.setBlendMode("replace", "premultiplied")
    g.draw(canvas)
    g.pop()
    return tinted
  end,
})

mod.content.render_pipelines:register("ds_layers:owner", {
  label = "OWNER", gen4 = true, gen5 = true, ownsField = true,
  drawWorld = function() count("owner") return nil end,
})

mod.content.render_pipelines:register("ds_layers:screen", {
  label = "SCREEN",
  present = function(canvas, ctx)
    count("present")
    out.present = ctx
    local g = love.graphics
    screen = target(screen, canvas:getWidth(), canvas:getHeight())
    g.push("all")
    g.setCanvas(screen)
    g.origin()
    g.setColor(0.6, 1, 0.6, 1)
    g.setBlendMode("replace", "premultiplied")
    g.draw(canvas)
    g.pop()
    return screen
  end,
})

mod.content.render_pipelines:register("ds_layers:old", {
  label = "OLD", defaultLevel = 1, drawWorld = function() count("old") end,
})

mod.hooks:wrap("render.compose", function(next, renderer, ctx)
  out.override = ctx.worldOverride
  return next(renderer, ctx)
end)
