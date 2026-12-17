local GraphicsFence = {}

local unpack = table.unpack or unpack

local function graphics()
  local g = love and love.graphics
  if g and g.getStackDepth and g.pop and g.getCanvas and g.setCanvas then return g end
  return nil
end

function GraphicsFence.mark()
  local g = graphics()
  if not g then return nil end
  return g.getStackDepth(), g.getCanvas()
end

function GraphicsFence.restore(depth, canvas)
  local g = graphics()
  if not (g and depth) then return 0 end
  local n = 0
  while g.getStackDepth() > depth do
    g.pop()
    n = n + 1
  end
  if g.getCanvas() ~= canvas then
    if canvas then g.setCanvas(canvas) else g.setCanvas() end
    n = n + 1
  end
  return n
end

function GraphicsFence.enter()
  local depth, canvas = GraphicsFence.mark()
  love.graphics.push("all")
  return depth, canvas
end

function GraphicsFence.leave(depth, canvas)
  if depth then return GraphicsFence.restore(depth, canvas) end
  love.graphics.pop()
  return 0
end

local function pack(...) return { n = select("#", ...), ... } end

function GraphicsFence.call(fn, ...)
  local depth, canvas = GraphicsFence.enter()
  local res = pack(pcall(fn, ...))
  GraphicsFence.leave(depth, canvas)
  if not res[1] then error(res[2], 0) end
  return unpack(res, 2, res.n)
end

function GraphicsFence.settle()
  return GraphicsFence.restore(0, nil)
end

local warned = false
function GraphicsFence.endFrame()
  local n = GraphicsFence.settle()
  if n > 0 and not warned then
    warned = true
    require("src.core.Logger").warn("frame ended with the graphics stack or a canvas left open, restored")
  end
  return n
end

return GraphicsFence
