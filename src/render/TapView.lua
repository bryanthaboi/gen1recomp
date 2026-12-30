-- Keep the transform of the last *drawn* field. A pointer can arrive between
-- fixed steps, while the camera, zoom or tilt is changing.
local Tilt = require("src.render.Tilt")
local Viewport = require("src.render.GameViewport")
local View = {}

function View.capture(v, ox, oy, sx, sy, width, height, tilted)
  v.worldX, v.worldY, v.sx, v.sy = ox, oy, sx, sy
  v.width, v.height = width, height
  v.angle = tilted and Tilt.angle or 0
  return v
end

function View.pick(v, x, y)
  local lx, ly, inside = Viewport.toLocal(x, y)
  if not inside or lx < v.vux or ly < v.vuy
      or lx >= v.vux + v.vuw or ly >= v.vuy + v.vuh then return end
  local u, w = (lx - v.worldX) / v.sx, (ly - v.worldY) / v.sy
  if v.angle > 0 then
    -- Inverse of Tilt.groundPoint, in unscaled world pixels.
    local cx, cy = v.width / 2, v.height / 2
    local dy = w - cy
    local k = dy * math.sin(v.angle) / (Tilt.FOCAL * v.height)
    local denom = math.cos(v.angle) + k
    if denom <= 0 then return end
    u, w = cx + (u - cx) * math.cos(v.angle) / denom, cy + dy / denom
  end
  if u < 0 or w < 0 or u >= v.width or w >= v.height then return end
  return math.floor((u + v.camX) / 16), math.floor((w + v.camY) / 16)
end

function View.draw(game)
  local v, route = game.tapView, game.tapWalk
  if not v or not route or v.map ~= route.map then return end
  local goal = route.goal
  local x, y = goal.x * 16 - v.camX, goal.y * 16 - v.camY
  local points = {}
  for _, corner in ipairs({{1,1}, {15,1}, {15,15}, {1,15}}) do
    local u, w = x + corner[1], y + corner[2]
    if v.angle > 0 then u, w = Tilt.groundPoint(u, w, v.width, v.height) end
    points[#points+1], points[#points+2] = v.worldX + u * v.sx, v.worldY + w * v.sy
  end
  local g = love.graphics
  g.push("all")
  g.setScissor(v.vux, v.vuy, v.vuw, v.vuh)
  g.setLineStyle("rough")
  g.setLineWidth(4)
  g.setColor(0, 0, 0, 0.55)
  g.polygon("line", points)
  g.setLineWidth(2)
  if goal.use or goal.warp then g.setColor(1, 0.85, 0.25, 1)
  else g.setColor(1, 1, 1, 0.95) end
  g.polygon("line", points)
  g.pop()
end

return View
