-- DS text-background screen entries and linear strips of character tiles.
-- All caller coordinates are original DS pixels. Maps may select multiple
-- 16-color palettes or flip individual tiles along either axis.
local Binary = require("src.import.gen5.Binary")
local Graphics = require("src.import.gen5.Graphics")
local Lz = require("src.import.gen5.Lz")
local PaletteMods = require("src.core.game3.palette_mods")
local Art = {}
local floor = math.floor

function Art.member(cart, path, id)
  return type(id) == "string" and id or Lz.decode(cart:member(path, id))
end

local function raster(cart, path, tilesId, palId, cols, rows, entry, opts)
  assert(cols > 0 and rows > 0 and cols * rows <= 16384, "Invalid UI image dimensions")
  local tiles = Graphics.ncgr(Art.member(cart, path, tilesId))
  local file = Art.member(cart, path, palId)
  local palette = Graphics.nclr(file).colors
  if opts.ramp then
    local first, bank = (opts.palette or 0) * 16, {}
    for i = 1, 16 do bank[i] = palette[first + i] end
    bank = PaletteMods.recolourColours(bank, opts.ramp)
    for i = 2, #bank do palette[first + i] = bank[i] end
  end
  -- wide is for a background with 16 palettes of 256 colors. The reader stops
  -- after the first.
  if opts.wide then
    local r = Binary.reader(file)
    for i = #palette, floor((#file - 0x28) / 2) - 1 do
      local v = r.u16(0x28 + 2*i)
      local red, green, blue = v % 32, floor(v / 32) % 32, floor(v / 1024) % 32
      palette[i+1] = {r=red*8 + floor(red/4), g=green*8 + floor(green/4), b=blue*8 + floor(blue/4)}
    end
  end
  local pixels, colors = {}, {}
  for i,c in ipairs(palette) do colors[i-1] = string.char(c.r,c.g,c.b,255) end
  local blank = "\0\0\0\0"
  for row = 0, rows - 1 do
    for col = 0, cols - 1 do
      local tile, bank, flipX, flipY = entry(col, row)
      local empty = not tile
      tile, bank = tile or 0, bank or 0
      local base = tiles.bpp == 4 and bank * 16 or opts.wide and bank * 256 or 0
      for y = 0, 7 do
        local at = (row * 8 + y) * cols * 8 + col * 8
        for x = 0, 7 do
          local index = tiles:getPixel(tile, flipX and 7-x or x, flipY and 7-y or y)
          if opts.mask then
            pixels[at+x+1] = base + index == opts.mask and "\255\255\255\255" or blank
          else
            -- clear names one more index to leave out, besides 0.
            local shown = not empty and (opts.opaque or index ~= 0) and index ~= opts.clear
            pixels[at+x+1] = shown and colors[base+index] or blank
          end
        end
      end
    end
  end
  local data = love.image.newImageData(cols*8, rows*8, "rgba8", table.concat(pixels))
  local image = love.graphics.newImage(data)
  image:setFilter("nearest","nearest")
  data:release()
  return image
end

function Art.tiles(cart, path, tilesId, palId, columns, rows, opts)
  opts = opts or {}
  return raster(cart, path, tilesId, palId, columns, rows, function(col, row)
    return (opts.first or 0) + row * columns + col, opts.palette or 0
  end, opts)
end

-- banks keeps only the tiles of the banks it names and gives each a new one.
function Art.screen(cart, path, tilesId, mapId, palId, opts)
  opts = opts or {}
  local sections, r = Binary.sections(Art.member(cart, path, mapId), "RCSN")
  local start = sections.NRCS.dataOffset
  local w, h = r.u16(start) / 8, r.u16(start+2) / 8
  r.bounds(start + 12, w*h*2)
  local cols, rows = math.min(w, (opts.width or 256)/8), math.min(h, (opts.height or 192)/8)
  return raster(cart, path, tilesId, palId, cols, rows, function(col, row)
    local offset=opts.at and opts.at(col,row) or row*w+col
    -- Large text backgrounds consist of 32x32 screen blocks in VRAM.
    if opts.blocks and w>32 then
      offset=(floor(row/32)*(w/32)+floor(col/32))*1024+row%32*32+col%32
    end
    local attr = r.u16(start + 12 + offset * 2)
    if opts.banks then
      local bank = opts.banks[floor(attr / 4096)]
      if not bank then return end
      return attr % 1024, bank, attr % 2048 >= 1024, attr % 4096 >= 2048
    end
    return attr % 1024 - (opts.tileBase or 0), floor(attr / 4096) - (opts.bank or 0),
      attr % 2048 >= 1024, attr % 4096 >= 2048
  end, opts)
end
-- Build a drawable from an NCER cell's objects, retaining their draw order
-- and origin. Each object addresses a contiguous strip of tiles. stride is
-- the number of tiles per character unit, 2 on a screen with 64K mapping.
function Art.cell(cart, path, tilesId, cellsId, index, palId, palette, stride, ramp)
  local cells = require("src.import.gen5.Cells").parse(Art.member(cart, path, cellsId))
  local cell = assert(cells.cells[index+1], "Missing UI cell")
  local tiles, colors = Art.member(cart,path,tilesId), Art.member(cart,path,palId)
  local parts = {}
  for i = #cell.oams, 1, -1 do
    local o = cell.oams[i]
    if not o.disabled then
      local image = Art.tiles(cart, path, tiles, colors, o.width/8, o.height/8,
        {first=o.tile_index*(stride or 1), palette=palette or o.palette, ramp=ramp})
      parts[#parts+1] = {image, o.x + (o.flip_h and o.width or 0), o.y + (o.flip_v and o.height or 0),
        o.flip_h and -1 or 1, o.flip_v and -1 or 1}
    end
  end
  return function(x,y)
    for _, p in ipairs(parts) do love.graphics.draw(p[1],x+p[2],y+p[3],0,p[4],p[5]) end
  end
end
return Art
