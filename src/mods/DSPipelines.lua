local DSHost = require("src.mods.DSHost")
local DSPipelines = { blankFrames = 0 }
local WIDTH, HEIGHT = 512, 384
local canvases = {}
local override

local function pipelines() return require("src.render.Pipelines") end

local function canvas(name)
  if not canvases[name] then
    canvases[name] = love.graphics.newCanvas(WIDTH, HEIGHT, { dpiscale = 1 })
    canvases[name]:setFilter("nearest", "nearest")
  end
  return canvases[name]
end

function DSPipelines.start(game)
  pipelines().install(game.data, game.mods.generation)
  pipelines().applyOptions(game.host or game.options)
end

function DSPipelines.stop(game)
  override = nil
  if not DSHost.active(game) then return end
  pipelines().invalidate()
  pipelines().install()
  for name, image in pairs(canvases) do
    image:release()
    canvases[name] = nil
  end
end

function DSPipelines.applyOptions(options)
  if DSHost.game() then pipelines().applyOptions(options) end
end

function DSPipelines.update(game, dt)
  if DSHost.active(game) then pipelines().update(dt) end
end

function DSPipelines.hotkey(game, key, free, options)
  if not DSHost.active(game) then return false end
  free = free and not require("src.mods.DSScreens").isOpen(game)
  if not pipelines().hotkey(key, free and game or nil, game) then return false end
  pipelines().syncOptions(options)
  require("src.render.Tilt").setLevel(options.tilt or 0)
  require("src.core.DeferredWrite").schedule("options", function() game:writeOptions() end)
  return true
end

function DSPipelines.takeOverride()
  local image = override
  override = nil
  return image
end

-- x runs east, y up and z south, 16 units to a tile. Returns canvas pixels and pixels per unit.
function DSPipelines.project(cam, x, y, z)
  x, y, z = x - cam.x, y - cam.y, z - cam.z
  x, z = x * cam.rx + z * cam.rz, z * cam.rx - x * cam.rz
  local q = 1 - (z * cam.cos + y * cam.sin) * cam.inv
  if q <= math.max(0, (cam.near or 0) * cam.inv) then return end
  local scale = cam.scale / q
  return WIDTH / 2 + x * scale, HEIGHT / 2 + (z * cam.sin - y * cam.cos) * scale, scale
end

local function run(scene, pass, target, draw)
  local g = love.graphics
  g.push("all")
  g.setCanvas({ target, depth = true })
  g.clear(0, 0, 0, 0, 0, 1)
  g.setColor(1, 1, 1, 1)
  scene.pass = pass
  local ok, err = pcall(draw)
  scene.pass = nil
  g.pop()
  if not ok then error(err, 0) end
end

local function context(game, scene, draw, id, actors, transition)
  local Pipelines = pipelines()
  local cam, scale = scene.view, scene.view.scale
  local world, upright = canvas("world"), canvas("upright")
  local renderer = setmetatable({ canvas = game.canvas, worldCanvas = world, uprightCanvas = upright,
    bottomCanvas = game.dualScreen and game.bottom or nil, worldActive = true },
    { __index = require("src.render.Renderer") })
  local rects = { ww = WIDTH, wh = HEIGHT, pw = WIDTH, ph = HEIGHT, dpiX = 1, dpiY = 1, vx = 0, vy = 0,
    vux = 0, vuy = 0, vuw = WIDTH, vuh = HEIGHT, ox = 0, oy = 0, uox = 0, uoy = 0,
    vpw = WIDTH, vph = HEIGHT, uiw = WIDTH / 2, uih = HEIGHT / 2, Sp = 2, Sx = 2, Sy = 2, lift = 0 }
  local ctx = { renderer = renderer, rects = rects, game = game, state = game, scene = scene,
    generation = game.mods.generation, claimed = true, worldActive = true, transition = transition == true,
    level = Pipelines.level(id), actorMode = actors, cam = cam, actors = scene.people,
    worldCanvas = world, uiCanvas = game.canvas, bottomCanvas = renderer.bottomCanvas,
    width = WIDTH, height = HEIGHT, vw = WIDTH / scale, vh = HEIGHT / scale, scale = scale,
    ww = WIDTH, wh = HEIGHT, pw = WIDTH, ph = HEIGHT, ox = 0, oy = 0, vpw = WIDTH, vph = HEIGHT,
    uiw = WIDTH / 2, uih = HEIGHT / 2, Sx = 2, Sy = 2, dpiX = 1, dpiY = 1,
    viewX = 0, viewY = 0, viewWidth = WIDTH, viewHeight = HEIGHT }
  function ctx.project(x, y, z) return DSPipelines.project(cam, x, y, z) end
  local drawn = actors == "engine"
  function ctx.drawActors()
    if not drawn then run(scene, "actors", upright, draw) end
    drawn = true
    return upright
  end
  function ctx.drawFx(project, size)
    local g = love.graphics
    local mirror = renderer.mirrorsWorldOverride()
    g.push("all")
    g.setShader()
    g.setDepthMode()
    g.setColor(1, 1, 1, 1)
    if mirror then
      local bound = g.getCanvas()
      if bound and not bound.getHeight then bound = bound[1] end
      if bound and not bound.getHeight then bound = bound.canvas end
      g.translate(0, bound and bound:getHeight() or HEIGHT)
      g.scale(1, -1)
    end
    for _, person in ipairs(ctx.actors) do
      if person.emote then
        local at = person.emote.x and person.emote or person
        local x, y, near = (project or ctx.project)(at.x, at.y, at.z)
        if x then scene:emote(person, x, y, near or size or scale) end
      end
    end
    g.pop()
  end
  ctx.fx = { emote = function() ctx.drawFx() end }
  return ctx
end

local function composite(renderer, image)
  local g = love.graphics
  local minF, magF = image:getFilter()
  local w, h = image:getDimensions()
  g.push("all")
  g.origin()
  g.setShader()
  g.setDepthMode()
  g.setColor(1, 1, 1, 1)
  g.clear(0, 0, 0, 1, 0, 1)
  g.setBlendMode("alpha", "premultiplied")
  if w ~= WIDTH or h ~= HEIGHT then image:setFilter("linear", "linear") end
  if renderer.mirrorsWorldOverride() then g.draw(image, 0, HEIGHT, 0, WIDTH / w, -HEIGHT / h)
  else g.draw(image, 0, 0, 0, WIDTH / w, HEIGHT / h) end
  image:setFilter(minF, magF)
  g.pop()
end

-- True once a pipeline has drawn the field into the bound canvas, or blanked it.
local function claim(game, scene, draw, overlay, transition)
  if not DSHost.active(game) then return false end
  local Pipelines = pipelines()
  local id = Pipelines.worldPipeline()
  local owner = Pipelines.fieldOwner()
  if not (id or owner) then return false end
  local g = love.graphics
  local actors = id and Pipelines.actorMode(id) or "mod"
  scene.view, scene.people = nil, {}
  run(scene, actors == "engine" and "actors" or "none", canvas("upright"), draw)
  if id and scene.view then
    g.push("all")
    g.setCanvas({ canvas("world"), depth = true })
    g.clear(0, 0, 0, 0, 0, 1)
    overlay()
    g.pop()
    local ctx = context(game, scene, draw, id, actors, transition)
    local image = Pipelines.drawWorld(id, ctx)
    if image then image = Pipelines.worldPresent(image, ctx) end
    ctx.renderer:setWorldOverride(image)
    override = ctx.renderer.worldOverride
    if override then
      composite(ctx.renderer, override)
      return true
    end
    owner = Pipelines.fieldOwner()
  end
  if not owner then
    g.clear(false, false, true)
    return false
  end
  g.clear(0, 0, 0, 1, 0, 1)
  DSPipelines.blankFrames = DSPipelines.blankFrames + 1
  return true
end

function DSPipelines.draw(game, scene, draw, overlay, transition)
  if not claim(game, scene, draw, overlay, transition) then draw() end
end

return DSPipelines
