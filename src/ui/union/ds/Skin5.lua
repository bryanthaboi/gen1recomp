local Art = require("src.core.game4.UiArt")
local Identity = require("src.online.xgen.Identity")
local View = require("src.core.game5.View")

local Skin = {}
Skin.__index = Skin

local INK, SHADOW = { 11 / 31, 10 / 31, 10 / 31 }, { 20 / 31, 20 / 31, 21 / 31 }

Skin.tagHeight, Skin.tagText = 15, 0
Skin.COLORS = {
  title = { color = { 0, 11 / 31, 21 / 31 }, shadow = { 18 / 31, 24 / 31, 29 / 31 } },
  chosen = { color = { 27 / 31, 7 / 31, 6 / 31 }, shadow = { 31 / 31, 23 / 31, 21 / 31 } },
  dim = { color = { 21 / 31, 21 / 31, 22 / 31 }, shadow = { 28 / 31, 28 / 31, 28 / 31 } },
}
Skin.SOUNDS = { select = 1352, cancel = 1361, prompt = 1356, wrong = 1370, call = 1351 }

local TYPE = {}
for id, name in pairs(Identity.GEN5_TYPES) do TYPE[name] = id end

function Skin.new(game) return setmetatable({ game = game }, Skin) end

function Skin:rate() return ({ 30, 60, 120 })[self.game.player.speed] end
function Skin:sfx(name) self.game.audio:effect(Skin.SOUNDS[name]) end
function Skin:wrap(text) return self.game.font:wrap(text, 216) end
function Skin:lines(text, width) return self.game.font:wrap(text, width) end
function Skin:width(text) return self.game.font:width(text) end

function Skin:message(text)
  View.frame(self.game, 0, 144, 256, 48, true)
  local y = 152
  for line in (text .. "\n"):gmatch("(.-)\n") do
    self:text(line, 16, y)
    y = y + 16
  end
end

function Skin:arrow(time)
  love.graphics.draw(self.game.arrow, 240, 176 + math.floor(1.5 * math.sin(6 * time)))
end

function Skin:yesNo(at)
  local g = self.game
  View.frame(g, 184, 96, 72, 48)
  for i = 1, 2 do
    self:text(g.text:get(430, 21 + i, true), 204, 104 + (i - 1) * 16)
    if i == at then self:cursor(192, 104 + (i - 1) * 16) end
  end
end

function Skin:yesNoAt(x, y)
  if x >= 184 and y >= 96 and y < 144 then return y < 120 and 1 or 2 end
end

function Skin:window(x, y, w, h) View.frame(self.game, x - 8, y - 8, w + 16, h + 16) end

function Skin:typeName(name)
  local id = TYPE[name]
  return id and self.game.text:get(199, id) or name
end

function Skin:cursor(x, y)
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(self.game.arrow, x + 2, y + 12, -math.pi / 2)
end

function Skin:text(text, x, y, opts)
  opts = opts or {}
  local ink = Skin.COLORS[opts.color or ""]
  local font = self.game.font
  if opts.maxWidth and font:width(text) > opts.maxWidth then
    while text ~= "" and font:width(text .. "…") > opts.maxWidth do text = text:gsub("[^\128-\191][\128-\191]*$", "") end
    text = text .. "…"
  end
  love.graphics.setColor(1, 1, 1, 1)
  font:draw(text, x, y, { align = opts.align, color = ink and ink.color or INK, shadow = ink and ink.shadow or SHADOW })
end

function Skin:background()
  self.back = self.back or Art.screen(self.game.cart, "a/0/3/5", 1, 0, 4, { opaque = true })
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(self.back)
end

function Skin:more(x, y, up)
  local d = up and -1 or 1
  love.graphics.setColor(27 / 31, 7 / 31, 6 / 31, 1)
  love.graphics.polygon("fill", x - 4, y, x + 4, y, x, y + 4 * d)
  love.graphics.setColor(1, 1, 1, 1)
end

return Skin
