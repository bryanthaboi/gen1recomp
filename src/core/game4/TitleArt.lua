-- HeartGold/SoulSilver title, main-menu window frames and Oak's trainer selection.
-- Member numbers follow title_screen.c, main_menu.c and oaks_speech.c.
local Animation = require("src.import.gen5.Animation")
local Binary = require("src.import.gen5.Binary")
local Graphics = require("src.import.gen5.Graphics")
local Art = require("src.core.game4.UiArt")
local TitleArt = {}
local ARCHIVE = "a/0/4/6"
local FRAMES, INTRO, MENU = "a/0/3/8", "a/1/2/0", "a/1/1/3"

local function isSoulSilver(cart)
  return cart and cart.version == "soulsilver"
end

-- Only the logo needs a tight crop. Its map has 64 extra off-screen rows.
function TitleArt.logo(cart)
  local ss = isSoulSilver(cart)
  local tiles = Graphics.ncgr(cart:member(ARCHIVE, ss and 1 or 3))
  local palette = Graphics.nclr(cart:member(ARCHIVE, ss and 2 or 4))
  local sections, r = Binary.sections(cart:member(ARCHIVE, 0), "RCSN")
  local map = assert(sections.NRCS, "Missing title screen map")
  local at = map.dataOffset
  local width, height = r.u16(at), r.u16(at + 2)
  local columns, rows = width / 8, height / 8
  local size = columns * rows * 2
  assert(width > 0 and width <= 256 and width % 8 == 0
    and height > 0 and height <= 256 and height % 8 == 0
    and tiles.bpp == 8 and r.u32(at + 4) == 1
    and r.u32(at + 8) == size and map.size == size + 20, "Invalid title screen map")

  local colors = {}
  for i, c in ipairs(palette.colors) do
    colors[i - 1] = i == 1 and "\0\0\0\0" or string.char(c.r, c.g, c.b, c.a)
  end

  -- Text-mode screen entries address 8x8 tiles with two flip bits.
  local pixels = {}
  local left, top, right, bottom = width, height, -1, -1
  for row = 0, rows - 1 do
    for column = 0, columns - 1 do
      local x, y = column * 8, row * 8
      local entry = r.u16(at + 12 + (row * columns + column) * 2)
      local tile = entry % 1024
      assert(entry < 4096 and tile < tiles.tileCount, "Invalid title screen tile")
      local flipX, flipY = entry % 2048 >= 1024, entry >= 2048
      for v = 0, 7 do
        for u = 0, 7 do
          local index = tiles:getPixel(tile, flipX and 7 - u or u, flipY and 7 - v or v)
          pixels[(y + v) * width + x + u + 1] = assert(colors[index], "Missing title color")
          if index ~= 0 then
            left, right = math.min(left, x + u), math.max(right, x + u)
            top, bottom = math.min(top, y + v), math.max(bottom, y + v)
          end
        end
      end
    end
  end

  -- Discard the logo's transparent margins so it can be positioned independently.
  assert(left <= right, "Empty title screen logo")
  local lines = {}
  for y = top, bottom do
    lines[#lines + 1] = table.concat(pixels, "", y * width + left + 1, y * width + right + 1)
  end
  local data = love.image.newImageData(right - left + 1, bottom - top + 1, "rgba8", table.concat(lines))
  local image = love.graphics.newImage(data)
  data:release()
  image:setFilter("nearest", "nearest")
  return image, left, top
end

function TitleArt.background(cart)
  if isSoulSilver(cart) then
    return Art.screen(cart, ARCHIVE, 36, 37, 2, {opaque = true})
  end
  return Art.screen(cart, ARCHIVE, 34, 35, 4, {opaque = true})
end

function TitleArt.credits(cart)
  return Art.screen(cart, ARCHIVE, 15, 17, isSoulSilver(cart) and 2 or 4)
end

local function rgb(cart, path, id, index)
  local c = Graphics.nclr(cart:member(path, id)).colors[index + 1]
  return {c.r / 255, c.g / 255, c.b / 255}
end

-- DrawFrame1Tilemap uses a 3x3 set of tiles. The four edges and
-- center are constant along their repeated axes, so stretch each once.
function TitleArt.menu(cart)
  local quads = {}
  for i = 0, 8 do
    quads[i] = love.graphics.newQuad(i % 3 * 8, math.floor(i / 3) * 8, 8, 8, 24, 24)
  end
  local normal = Art.tiles(cart, FRAMES, 0, 25, 3, 3)
  local active = Art.tiles(cart, FRAMES, 1, 25, 3, 3)
  local gray = Art.tiles(cart, FRAMES, 0, 25, 3, 3, {mask = 1})
  local pulse = Art.tiles(cart, FRAMES, 1, 25, 3, 3, {mask = 6})
  local function panel(image, x, y, w, h)
    for i = 0, 8 do
      local col, row = i % 3, math.floor(i / 3)
      love.graphics.draw(image, quads[i], x + (col == 0 and -8 or col == 1 and 0 or w),
        y + (row == 0 and -8 or row == 1 and 0 or h), 0,
        col == 1 and w / 8 or 1, row == 1 and h / 8 or 1)
    end
  end
  local function window(x, y, w, h, selected, frame)
    local g = love.graphics
    g.setColor(1,1,1)
    panel(selected and active or normal, x, y, w, h)
    if selected then
      -- AdvanceButtonBorderAnimation cycles palette entry 54 every 30 ticks.
      g.setColor((31 - 2 * math.abs(frame % 30 - 15)) / 31, 28 / 31, 20 / 31)
      panel(pulse, x, y, w, h)
    else
      g.setColor(26 / 31, 26 / 31, 26 / 31)
      panel(gray, x, y, w, h)
    end
    g.setColor(1,1,1)
  end
  local function ink(i)
    return {color = rgb(cart, "a/0/1/6", 7, i), shadow = rgb(cart, "a/0/1/6", 7, i + 1)}
  end
  -- src/application/main_menu/main_menu.c:803
  local arrows = {}
  local anim = Animation.nanr(Art.member(cart, MENU, 45))
  for i = 1, 2 do
    arrows[i] = Art.cell(cart, MENU, 47, 46, Animation.frame(anim, i - 1, 0).cell_id, 44)
  end
  return {window = window, arrows = arrows, male = ink(7), female = ink(3)}
end

function TitleArt.trainers(cart)
  local pal = isSoulSilver(cart) and 31 or 30 -- src/oaks_speech.c:1165
  -- Each portrait is two vertically stacked 64x64 objects (cells 53/55).
  -- On confirmation the other half of the touch layer is replaced by tile 1.
  local out = {
    background = Art.screen(cart, INTRO, 32, 51, pal),
    fill = rgb(cart, INTRO, pal, 3),
    base = rgb(cart, INTRO, pal, 12),
    buttons = Art.screen(cart, INTRO, 37, 48, 33),
    cursor = Art.screen(cart, INTRO, 42, 50, pal), -- src/oaks_speech.c:1173 and 1267
  }
  for i = 1, 2 do
    local index = i == 1 and 12 or 14
    out[i] = {
      portrait = Art.tiles(cart, INTRO, i == 1 and 12 or 17, i == 1 and 16 or 21, 8, 16),
      light = Art.screen(cart, INTRO, 32, 51, pal, {mask = index}),
      border = Art.screen(cart, INTRO, 32, 51, pal, {mask = index + 1}),
    }
  end
  return out
end

return TitleArt
