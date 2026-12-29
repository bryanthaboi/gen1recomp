local Badge = require("src.online.union.Badge")

local Tag = {}

function Tag.draw(skin, x, y, name, digit, withName)
  local G = love.graphics
  local bw, bh = Badge.size(1)
  local style = skin.game.unionRoom.host.gen
  x, y = math.floor(x + 0.5), math.floor(y + 0.5)
  if not withName then return Badge.draw(x - math.floor(bw / 2), y - bh - 2, digit, style, 1) end
  local nw = skin:width(name)
  local w, h = nw + bw + 6, skin.tagHeight
  local left = math.max(1, math.min(255 - w, x - math.floor(w / 2)))
  local top = math.max(1, y - h - 2)
  G.setColor(0, 0, 0, 1)
  G.rectangle("fill", left, top, w, h)
  G.setColor(1, 1, 1, 1)
  G.rectangle("fill", left + 1, top + 1, w - 2, h - 2)
  skin:text(name, left + 2, top + skin.tagText)
  Badge.drawBeside(left + 2 + nw, top, h, digit, style, 1, 2)
end

return Tag
