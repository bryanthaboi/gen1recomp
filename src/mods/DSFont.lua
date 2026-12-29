local FontMods = require("src.ui.game3.font_mods")
local DSFont = {}
local ink, none = {}, function() end

DSFont.active, DSFont.install = FontMods.active, FontMods.install

local function find(ch, code)
  if FontMods.ttfEligible(ch) then return true end
  local own = FontMods.overrides()
  code = own and own[ch] or code
  return code and FontMods.glyph(code) or nil
end

function DSFont.advance(ch, code)
  local glyph = find(ch, code)
  if glyph == true then return FontMods.ttfAdvance(ch) end
  return glyph and glyph.advance
end

function DSFont.draw(ch, code, layer, x, y)
  local glyph = find(ch, code)
  if glyph == true then FontMods.ttfDraw(ch, x, y, layer == 1 and ink or nil, layer == 2 and ink or nil, none)
  elseif glyph then love.graphics.draw(layer == 1 and glyph.fg or glyph.sh, glyph.quad, x, y + glyph.dy) end
end

return DSFont
