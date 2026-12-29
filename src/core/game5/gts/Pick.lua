local Storage = require("src.core.game5.Storage")
local Pick = { boxCount = Storage.boxes }

function Pick:slots(box)
  local from = box == 0 and self.player.party or self.player.boxes[box] or {}
  local out = {}
  for i = 1, Storage.slots do out[i] = from[i] end
  return out
end

function Pick:reference(box, slot)
  if box == 0 then return { where = "party", index = slot } end
  return { where = "box", box = box, index = slot }
end

function Pick:boxName(box) return ("Box %02d"):format(box) end

function Pick:small(mon, x, y)
  love.graphics.setColor(1, 1, 1)
  self.game.battle:icon(mon, x, y, 0)
end

function Pick:look(page)
  self:turn({ lower = self.detail4, mon = self:own(page.slots[page.at]) })
  repeat
    local key, x = self:poll()
  until key == "z" or key == "x" or x
  self:effect("select")
  self:turn(page)
end

return Pick
