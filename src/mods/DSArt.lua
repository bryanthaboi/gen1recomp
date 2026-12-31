local Assets = require("src.render.Assets")
local DSHost = require("src.mods.DSHost")
local DSRecords = require("src.mods.DSRecords")
local Logger = require("src.core.Logger")
local Runtime = require("src.mods.Runtime")
local DSArt = {}

local loaded = setmetatable({}, { __mode = "k" })

local function same(path) return path end

local function picture(game, kind, path, build)
  local list = loaded[game]
  if not list then
    list = {}
    loaded[game] = list
  end
  local key = kind .. ":" .. path
  if list[key] == nil then
    local ok, result = pcall(build, path)
    if not ok then
      Logger.error("mod picture %s could not be loaded: %s", path, tostring(result))
      result = false
    end
    list[key] = result
  end
  return list[key] or nil
end

local function named(game, species)
  return DSRecords.id(species, "species", game.mods.generation, game.data)
end

local function replaced(path, vanilla)
  return type(path) == "string" and path ~= "" and path ~= vanilla
end

local function iconSheet(path)
  local image = Assets.image(path)
  if image.setFilter then image:setFilter("nearest", "nearest") end
  local w, h = image:getDimensions()
  local size = h >= 2 * w and math.floor(h / 2) or h
  local sheet = { image = image, w = w, h = size }
  for i = 0, 1 do sheet[i] = love.graphics.newQuad(0, h >= 2 * w and i * size or 0, w, size, w, h) end
  return sheet
end

function DSArt.iconSheet(species, mon, name)
  local game = DSHost.game()
  local words = game and game.cart and game.cart.words
  local own = words and words.icons and not (mon and mon.egg) and words.icons[species]
  if not (game and (own or Runtime.wantsHook("pokemon.icon"))) then return false end
  local vanilla = game.mods.version .. "/icons/" .. tostring(mon and mon.egg and "EGG" or named(game, species))
  local path = Runtime.call("pokemon.icon", same, own or vanilla, { species = species, name = name,
    mon = mon and mon.level and mon or nil,
    data = game.data, kind = "icon" })
  if path == nil or path == false then return true end
  local sheet = replaced(path, vanilla) and picture(game, "icon", path, iconSheet)
  return sheet and true or false, sheet or nil
end

function DSArt.icon(species, mon, frame, x, y, name)
  local claimed, sheet = DSArt.iconSheet(species, mon, name)
  if not sheet then return claimed end
  love.graphics.draw(sheet.image, sheet[frame % 2], x, y, 0, 32 / sheet.w, 32 / sheet.h)
  return true
end

-- The icon of a type that a mod added, in the middle of the cartridge's place.
function DSArt.typeIcon(kind, x, y, w, h)
  local game = DSHost.game()
  local words = game and game.cart and game.cart.words
  local path = words and words.typeIcons and words.typeIcons[kind]
  local image = path and picture(game, "type", path, function(name)
    local own = Assets.image(name)
    if own.setFilter then own:setFilter("nearest", "nearest") end
    return own
  end)
  if not image then return false end
  local iw, ih = image:getDimensions()
  local scale = math.min(w / iw, h / ih)
  love.graphics.draw(image, x + (w - iw * scale) / 2, y + (h - ih * scale) / 2, 0, scale, scale)
  return true
end

function DSArt.sprite(species, back, kind, mon, shiny)
  local game = DSHost.game()
  if not game then return end
  local side = back and "back" or "front"
  local words = game.cart.words and game.cart.words[back and "spriteBack" or "spriteFront"]
  local own = words and words[species]
  if not (own or Runtime.wantsHook("pokemon.sprite")) then return end
  local vanilla = game.mods.version .. "/pokemon/" .. side .. "/" .. tostring(named(game, species))
  local path = Runtime.call("pokemon.sprite", same, own or vanilla, { species = species, side = side, kind = kind or "menu",
    mon = mon, shiny = shiny and true or false, trueColor = true, data = game.data })
  if replaced(path, vanilla) then return path, game end
end

function DSArt.image(path, game)
  return picture(game, "image", path, function()
    local image = Assets.image(path)
    if image.setFilter then image:setFilter("nearest", "nearest") end
    local w, h = image:getDimensions()
    return { image = image, w = w, h = h, quad = love.graphics.newQuad(0, 0, w, h, w, h) }
  end)
end

function DSArt.portrait(path, game)
  return picture(game, "portrait", path, function()
    local source = Assets.imageData(path)
    local w, h = source:getDimensions()
    local frames = w == 2 * h and 2 or 1
    w = w / frames
    local scale = math.max(1, w / 80, h / 80)
    local left, top = math.floor((80 - w / scale) / 2), 80 - math.floor(h / scale)
    local out = {}
    for i = 1, frames do
      local data = love.image.newImageData(80, 80)
      for y = 0, math.floor(h / scale) - 1 do
        for x = 0, math.floor(w / scale) - 1 do
          data:setPixel(left + x, top + y, source:getPixel((i - 1) * w + math.floor(x * scale), math.floor(y * scale)))
        end
      end
      out[i] = love.graphics.newImage(data)
      out[i]:setFilter("nearest", "nearest")
      data:release()
    end
    out[2] = out[2] or out[1]
    return out
  end)
end

local function shown() return true end

function DSArt.level(mon, where)
  local game = DSHost.game()
  if not (game and Runtime.wantsHook("pokemon.level_visible")) then return true end
  return Runtime.call("pokemon.level_visible", shown, mon, { where = where, game = game }) ~= false
end

return DSArt
