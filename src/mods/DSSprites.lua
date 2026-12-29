local Assets = require("src.render.Assets")
local DSHost = require("src.mods.DSHost")
local DSRecords = require("src.mods.DSRecords")
local Logger = require("src.core.Logger")
local PaletteMods = require("src.core.game3.palette_mods")
local SpriteRenderer = require("src.render.SpriteRenderer")
local DSSprites = {}

local built = setmetatable({}, { __mode = "k" })

local function records(game) return game and game.data and game.data.sprites end
function DSSprites.record(game, id)
  local rows = records(game)
  return rows and id ~= nil and rows[tostring(id)] or nil
end

local function whole(value, fallback) return math.max(1, math.floor(tonumber(value) or fallback)) end

local function poses(record)
  local source = Assets.imageData(record.image)
  local sheetWidth, sheetHeight = source:getDimensions()
  local width, height = whole(record.frameWidth, 16), whole(record.frameHeight, 16)
  local columns, offset = whole(record.frameColumns, 1), math.max(0, math.floor(record.frameOffset or 0))
  local count = whole(record.frames, 1)
  local ax, ay = record.anchorX or width / 2, record.anchorY or height
  local half = math.max(1, math.ceil(math.max(ax, width - ax)))
  local shift = math.floor(half - ax)
  local out = {}

  local function piece(target, sx, sy, w, h, dx, dy, flipX, flipY)
    for y = 0, h - 1 do
      for x = 0, w - 1 do
        local px, py = dx + (flipX and w - 1 - x or x), dy + (flipY and h - 1 - y or y)
        local ix, iy = sx + x, sy + y
        if px >= 0 and px < 2 * half and py >= 0 and py < height and ix < sheetWidth and iy < sheetHeight then
          local r, g, b, a = source:getPixel(ix, iy)
          if a > 0 then target:setPixel(px, py, r, g, b, a) end
        end
      end
    end
  end

  local function bake(frame, mirror)
    local data = love.image.newImageData(2 * half, height)
    local left = mirror and 2 * half - shift - width or shift
    local cells = type(record.cells) == "table" and record.cells[frame + 1]
    if cells and #cells > 0 then
      local w, h = whole(record.cellWidth, 8), whole(record.cellHeight, 8)
      local perRow = whole(record.cellColumns, math.max(1, math.floor(sheetWidth / w)))
      for _, cell in ipairs(cells) do
        local dx, flipX = cell.dx or 0, cell.flipX == true
        if mirror then dx, flipX = SpriteRenderer.mirrorCell(dx, w, width, flipX) end
        piece(data, cell.tile % perRow * w, math.floor(cell.tile / perRow) * h, w, h, left + dx, cell.dy or 0,
          flipX, cell.flipY == true)
      end
    else
      local index = frame + offset
      piece(data, index % columns * width, math.floor(index / columns) * height, width, height, left, 0, mirror)
    end
    local image = love.graphics.newImage(data)
    image:setFilter("nearest", "nearest")
    data:release()
    return { image = image, width = 2 * half, height = height, feet = ay }
  end

  return function(dir, phase)
    local frame, mirror = 0, false
    if count > 1 then
      frame = record.walker and phase > 0 and SpriteRenderer.WALK[dir] or SpriteRenderer.STAND[dir] or 0
      if frame >= count then frame = 0 end
      mirror = dir == "right" or (dir == "up" or dir == "down") and record.walker and phase == 2 or false
    end
    local key = frame .. (mirror and "m" or "")
    out[key] = out[key] or bake(frame, mirror)
    return out[key]
  end
end

function DSSprites.picture(id, dir, frame, tick)
  local game = DSHost.game()
  local record = DSSprites.record(game, id)
  if not record then return nil end
  local list = built[game]
  if not list then
    list = {}
    built[game] = list
  end
  id = tostring(id)
  if list[id] == nil then
    local ok, result = pcall(poses, record)
    if not ok then Logger.error("sprite %s could not be loaded: %s", id, tostring(result)) end
    list[id] = ok and result or false
  end
  if tick then
    local quarter = math.floor(tick / 4) % 4
    frame = quarter % 2 == 1 and (quarter + 1) / 2 or 0
  end
  return list[id] and list[id](dir or "down", (frame == 1 or frame == 2) and frame or 0) or nil
end

local function textures(game)
  return game and type(game.field) == "table" and game.field.models or nil
end

function DSSprites.look(texture)
  local game = DSHost.game()
  local rows, models = records(game), textures(game)
  if not (rows and models and next(rows)) then return nil end
  local list = built[rows]
  if not list then
    list = {}
    built[rows] = list
    for id in pairs(rows) do
      local model = models[tonumber(id)]
      if model then list[model] = id end
    end
  end
  return list[texture]
end

local function ramps()
  local game = DSHost.game()
  local rows = game and game.data and game.data.dsPalettes
  if not (rows and next(rows)) then return nil end
  local set = built[rows]
  if set then return set end
  set = { mon = {}, monShiny = {}, object = {}, sheets = {} }
  built[rows] = set
  local generation, models = game.mods.generation, textures(game)
  for id, value in pairs(rows) do
    local kind, name = PaletteMods.idKind(id)
    local colors, number = PaletteMods.rampOf(value), nil
    if kind == "object" then
      number = tonumber(name:sub(#PaletteMods.OBJECT_PREFIX + 1))
      if colors and number and models and models[number] then set.sheets[models[number]] = colors end
    elseif kind then
      local known, species = pcall(DSRecords.number, name, "species", generation, game.data)
      number = known and species or nil
    end
    if colors and number then set[kind][number] = colors
    else
      Logger.warn("palette %s ignored: expected four colors named <SPECIES>MON, <SPECIES>MON_SHINY or "
        .. "OBJ_EVENT_GFX_<sprite number>", tostring(id))
    end
  end
  return set
end

function DSSprites.monRamp(species, shiny)
  local set = ramps()
  return set and set[shiny and "monShiny" or "mon"][species]
end

function DSSprites.objectRamp(number)
  local set = ramps()
  return set and set.object[number]
end

function DSSprites.sheetRamp(texture)
  local set = ramps()
  return set and set.sheets[texture]
end

function DSSprites.recolor(palette, colors)
  if not colors then return palette end
  local out = setmetatable({}, { __index = palette })
  out.colors = PaletteMods.recolourColours(palette.colors, colors)
  if palette.raw_colors then
    out.raw_colors = {}
    for i, c in ipairs(out.colors) do
      out.raw_colors[i] = math.floor(c.r / 8) + math.floor(c.g / 8) * 32 + math.floor(c.b / 8) * 1024
    end
  end
  return out
end

DSSprites.recolorRgba = PaletteMods.recolourRgba

return DSSprites
