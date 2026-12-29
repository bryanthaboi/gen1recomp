local Buttons = require("src.core.game5.menu.Buttons")
local Shared = require("src.core.game4.gts.Draw")
local View = require("src.core.game5.View")
local Draw = {}
local INK, SHADOW = { 11 / 31, 10 / 31, 10 / 31 }, { 20 / 31, 20 / 31, 21 / 31 }
local DARK = { plate = 0, form = 0, offer = 80 }
local EDGE = { 1, .72, .13 }
local WHITE, GRAY = { 1, 1, 1 }, { .5, .5, .5 }

Draw.sets = { main = { 17, 18, 19, 7, stride = 4, own = true }, room = { 36, 37, 38, 7, stride = 4, own = true } }
Draw.art = { menu = { 3, { 13, 31, 3 }, { 13, 32, 3 } }, empty = { 3, { 13, 31, 3 } }, detail = { 6, { 16, 22, 6 } },
  offer = { 0, { 9, 20, 0 } }, form = { 2 }, grid = { 1, { 10, 21, 1 } }, room = { 4, { 14, 33, 4 } },
  plate = { nil, { 15, 34, 6 } }, counter = { nil, { 15, 35, 6 } } }
Draw.formLayer = { 11, 23, 2 }
Draw.chooser = { 12, -6, 2 }
Draw.cells = { { 2, 5 }, { 6, 5 }, { 10, 5 }, { 2, 8 }, { 6, 8 }, { 10, 8 }, { 2, 11 }, { 6, 11 }, { 10, 11 } }
Draw.groups = {}
for i = 1, 9 do
  local row = i - (i - 1) % 3
  Draw.groups[i] = { i > 3 and i - 3 or 10, i < 7 and i + 3 or 10, row + (i - row - 1) % 3, row + (i - row + 1) % 3 }
end
Draw.groups[10] = { 9, 1, 10, 10 }
function Draw.lit(i, found) return i == 1 and not found end

function Draw:backdrop(name)
  self.on = name
  Shared.backdrop(self, name)
end

function Draw:put(text, x, y, light, align)
  Shared.put(self, text, x, y, light or DARK[self.on] ~= nil and y >= DARK[self.on], align)
end

function Draw:ring(anim, x, y)
  if anim ~= 61 then return self.kit:sprite("main", anim, x, y, { tick = self.tick / 2 }) end
  local g = love.graphics
  g.setColor(unpack(EDGE))
  g.setLineWidth(2)
  g.rectangle("line", x - 2, y - 2, 30, 22, 2)
  g.setLineWidth(1)
  g.setColor(1, 1, 1)
end

function Draw:faces()
  local game, out = self.game, {}
  for name, font in pairs({ normal = game.font, small = game.small }) do
    local opts = {}
    out[name] = { draw = function(_, text, x, y, given)
      opts.align, opts.color, opts.shadow = given and given.align, given and given.color or INK, given and given.shadow or SHADOW
      love.graphics.setColor(1, 1, 1)
      font:draw(text, x, y, opts)
    end }
  end
  return out
end

local light, dim = { color = WHITE, shadow = GRAY }, { color = SHADOW, shadow = GRAY }
function Draw.printed(kit, text, x, y, _, _, ink, _, align, font)
  local opts = ink == 15 and light or ink == 8 and dim or {}
  opts.align = align
  kit.ui[font == 4 and "bold" or "normal"]:draw(text, x, y, opts)
end

local function cut(text, count)
  while count > 0 and (text:byte(count + 1) or 0) >= 128 and text:byte(count + 1) < 192 do count = count - 1 end
  return text:sub(1, count)
end

local function cursor(game, x, y)
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(game.arrow, x + 2, y + 12, -math.pi / 2)
end

function Draw:speech()
  self.on = nil
  local game, words = self.game, self.words
  if words then
    if not words.lines then
      words.lines = game.font:wrap(words.text, 232)
      words.laid = table.concat(words.lines, "\n", math.max(1, #words.lines - 1))
    end
    local top = #words.lines == 1 and self.scene and not self.scene.swap and 160 or 144
    View.frame(game, 0, top, 256, 192 - top, true)
    self:put(cut(words.laid, math.min(#words.laid, self.shown)), 12, top + 8)
    if words.waits then
      love.graphics.setColor(1, 1, 1)
      love.graphics.draw(game.arrow, 240, 176 + math.floor(1.5 * math.sin(self.tick / 10)))
    end
  end
  local menu = self.menu
  if menu then
    View.frame(game, 144, menu.top - 8, 112, 16 * #menu + 16, true)
    for i, row in ipairs(menu) do self:put(row, 166, menu.top + 16 * i - 16) end
    cursor(game, 154, menu.top + 16 * menu.at - 16)
  end
  local q = self.question
  if q then
    self.buttons = self.buttons or Buttons.new(game.cart, game.font)
    for i = 0, 1 do
      self.buttons:draw(self:text(57 + i), 184, 88 + 24 * i, 72, not q.dim and (i == 1) == q.no, i == 1)
    end
  end
end

local function shiny(mon)
  return mon.shiny == true
end

function Draw:own(mon)
  return self:sheet({ species = mon.id, level = mon.level, gender = ({ [0] = 1, 2 })[mon.gender] or 3, form = mon.form,
    nickname = mon.nickname, ot = mon.otName or self.player.name, item = mon.item, shiny = shiny(mon), pid = mon.pid })
end

function Draw:portrait(mon, x, y)
  local look = { id = mon.species, form = mon.form, shiny = mon.shiny, gender = ({ 0, 1 })[mon.gender] }
  self.game.battle:sprite(look, x + 40, y + 40, 1, self.game.time)
  love.graphics.setColor(1, 1, 1)
end

function Draw:paint(index)
  love.graphics.setColor(1, 1, 1)
  if index == 1 then self:upperScreen()
  elseif index == 2 then self:lowerScreen()
  elseif self.view == 1 then
    self:upperScreen()
    self:speech()
  else self:lowerScreen() end
  love.graphics.setColor(1, 1, 1)
end

return Draw
