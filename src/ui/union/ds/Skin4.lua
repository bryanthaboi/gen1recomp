local Art = require("src.core.game4.UiArt")
local TextSpeed = require("src.core.game4.TextSpeed")

local Skin = {}
Skin.__index = Skin

Skin.tagHeight, Skin.tagText = 15, 0
Skin.COLORS = {
  title = { color = { 82 / 255, 82 / 255, 90 / 255 }, shadow = { 165 / 255, 165 / 255, 173 / 255 } },
  chosen = { color = { 24 / 255, 99 / 255, 206 / 255 }, shadow = { 148 / 255, 189 / 255, 231 / 255 } },
  dim = { color = { 165 / 255, 165 / 255, 165 / 255 }, shadow = { 214 / 255, 214 / 255, 214 / 255 } },
}
Skin.SOUNDS = { select = 1500, cancel = 2368, prompt = 1508, wrong = 1522, call = 1508 }

function Skin.new(game) return setmetatable({ game = game }, Skin) end

function Skin:hud()
  local hud, p = self.game.hud, self.game.player
  hud.frameId = p.settings and p.settings[6] or 0
  return hud
end

function Skin:rate() return TextSpeed(self.game.player.settings) end
function Skin:sfx(name) self.game:effect(Skin.SOUNDS[name]) end
function Skin:wrap(text) return self.game.hud.font:wrap(text, 216) end
function Skin:lines(text, width) return self.game.hud.regular:wrap(text, width) end
function Skin:width(text) return self.game.hud.regular:width(text) end
function Skin:message(text) self:hud():message(text) end
function Skin:arrow(time) self:hud():arrow(time) end
function Skin:yesNo(at) self:hud():yesNo(at == 2) end

function Skin:yesNoAt(x, y)
  if x >= 208 and y >= 80 and y < 144 then return y < 112 and 1 or 2 end
end

function Skin:window(x, y, w, h) self:hud():window(x, y, w, h) end
function Skin:typeName(name) return name end
function Skin:cursor(x, y) self:text("‣", x, y) end

function Skin:text(text, x, y, opts)
  opts = opts or {}
  local ink = Skin.COLORS[opts.color or ""] or {}
  local font = self.game.hud.regular
  if opts.maxWidth and font:width(text) > opts.maxWidth then
    while text ~= "" and font:width(text .. "…") > opts.maxWidth do text = text:gsub("[^\128-\191][\128-\191]*$", "") end
    text = text .. "…"
  end
  love.graphics.setColor(1, 1, 1, 1)
  font:draw(text, x, y, { align = opts.align, color = ink.color, shadow = ink.shadow })
end

function Skin:background()
  self.back = self.back or Art.screen(self.game.cart, "a/0/1/4", 76, 77, 75, { opaque = true })
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(self.back)
end

function Skin:more(x, y, up)
  local d = up and -1 or 1
  love.graphics.setColor(0.93, 0.35, 0.25, 1)
  love.graphics.polygon("fill", x - 4, y, x + 4, y, x, y + 4 * d)
  love.graphics.setColor(1, 1, 1, 1)
end

return Skin
