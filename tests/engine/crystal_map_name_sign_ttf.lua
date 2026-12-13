#!/usr/bin/env luajit
package.path = "./?.lua;./?/init.lua;" .. package.path
_G.love = _G.love or require("tests.love_stub")

local T = require("tests.harness")

T.suite("crystal map name sign ttf")

package.loaded["src.core.GameVersion"] = { engine = function() return "crystal" end }
package.loaded["src.render.Assets"] = {
  register = function() end,
  resolve = function(path) return path end,
  exists = function() return true end,
  image = function() return { getDimensions = function() return 14 * 8, 8 end } end,
}

local GbcPalette = require("src.render.GbcPalette")
local shading, through = false, nil
GbcPalette.available = function() return true end
GbcPalette.with = function(_, body)
  shading = true
  body()
  shading = false
  return true
end
GbcPalette.useRaw = function(pal) through = pal return true end
local setShader = love.graphics.setShader
love.graphics.setShader = function(sh) through = nil return setShader(sh) end

local TTF_BASE = 0x400000
local ttf = false
local lines, glyphs
package.loaded["src.render.Font"] = {
  TTF_BASE = TTF_BASE,
  ttfActive = function() return ttf end,
  encode = function(text)
    local out = {}
    for i = 1, #text do
      local byte = text:byte(i)
      out[i] = (ttf and not text:sub(i, i):match("%d")) and TTF_BASE + byte or byte
    end
    return out
  end,
  width = function(text) return #text * 6 end,
  advanceOf = function(code) return code >= TTF_BASE and 6 or 8 end,
  draw = function(text)
    lines[#lines + 1] = { text = text, shaded = shading, color = { love.graphics.getColor() } }
  end,
  drawCode = function(code)
    glyphs[#glyphs + 1] = { code = code, through = through, color = { love.graphics.getColor() } }
  end,
}
package.loaded["src.world.gen2.MapNameSign"] = nil
package.loaded["src.ui.gen2.Chrome"] = nil
local Sign = require("src.world.gen2.MapNameSign")

-- ../pokecrystal/gfx/tilesets/bg_tiles.pal:9
local TEXT_ROW = {
  { 255, 255, 132 }, { 255, 255, 132 }, { 115, 74, 0 }, { 0, 0, 0 },
}

local function show(palettes)
  local world = {
    mapSignState = { prev = "LANDMARK_NEW_BARK_TOWN" },
    map = { id = "ROUTE_29", def = { landmark = "LANDMARK_ROUTE_29", environment = "ROUTE" } },
    palettes = palettes,
    fitScale = function() return 1 end,
    currentLandmarkId = function() return "LANDMARK_ROUTE_29" end,
    landmarkName = function() return "ROUTE 29" end,
  }
  Sign.init(world)
  for _ = 1, 4 do Sign.frame(world) end
  lines, glyphs = {}, {}
  Sign.draw(world, 160, 144, 0)
  return lines, glyphs
end

local function find(list, code)
  for _, glyph in ipairs(list) do if glyph.code == code then return glyph end end
end

ttf = false
local tiles, tileGlyphs = show({ bg = { [8] = TEXT_ROW } })
T.eq(#tiles, 1, "the tile font prints the name once")
T.check(tiles[1] and tiles[1].shaded, "inside the palette")
T.same(tiles[1] and tiles[1].color, { 1, 1, 1, 1 }, "untinted")
T.eq(#tileGlyphs, 0, "and nothing outside it")

ttf = true
local _, font = show({ bg = { [8] = TEXT_ROW } })
T.eq(#font, 8, "a TTF font prints every glyph of the name")
local r = find(font, TTF_BASE + string.byte("R"))
if T.check(r ~= nil, "a TTF glyph") then
  T.eq(r.through, nil, "outside the palette")
  T.same(r.color, { 0, 0, 0, 1 }, "in PAL_BG_TEXT color 3")
end
local two = find(font, string.byte("2"))
if T.check(two ~= nil, "a glyph the TTF font keeps as a tile") then
  T.check(two.through ~= nil, "goes through the palette")
  T.same(two.color, { 1, 1, 1, 1 }, "untinted")
end

GbcPalette.setCustomRamp({ { 224, 248, 208 }, { 136, 192, 112 }, { 52, 104, 86 }, { 16, 32, 48 } })
_, font = show({ bg = { [8] = TEXT_ROW } })
r = find(font, TTF_BASE + string.byte("R"))
T.same(r and r.color, { 16 / 255, 32 / 255, 48 / 255, 1 }, "a custom ramp's darkest colour")
two = find(font, string.byte("2"))
T.eq(two and two.through and two.through[4][3], 48, "is the tile glyph's ink too")
GbcPalette.setCustomRamp(nil)

local plain, plainGlyphs = show(nil)
T.eq(#plain, 1, "without a palette a TTF font prints the name once")
T.check(plain[1] and not plain[1].shaded, "in the plain blit")
T.eq(#plainGlyphs, 0, "and nothing outside it")

T.finish("crystal map name sign ttf")
