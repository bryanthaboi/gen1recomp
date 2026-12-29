local DSPictures = {}

local function image(width, height, pixels)
  local data = type(pixels) == "string" and love.image.newImageData(width, height, "rgba8", pixels) or pixels
  local out = love.graphics.newImage(data)
  out:setFilter("nearest", "nearest")
  data:release()
  return out
end

local MAKE = { [4] = {}, [5] = {} }

MAKE[4].front = function(game, mon)
  local Portrait, Forms = require("src.core.game4.battle.Portrait"), require("src.core.game4.Forms")
  local look = mon.egg and 494 or Forms.look(mon.species, mon.form, mon.pid)
  local shiny = not mon.egg and require("src.core.game4.battle.Shiny").of({}, mon) == true
  return image(80, 80, (Portrait.decode(game.cart, look, false, not mon.egg and mon.gender == 1, 0, 0, shiny)))
end

MAKE[4].icon = function(game, mon)
  local member, palette = require("src.core.game4.Mail").icon(game.cart, mon)
  return require("src.core.game4.UiArt").tiles(game.cart, "a/0/2/0", member, 0, 4, 8, { palette = palette })
end

MAKE[5].front = function(game, mon)
  local Art, Composer = require("src.core.game5.battle.Art"), require("src.import.gen5.Composer")
  game.art = game.art or Art.new(game.cart)
  local sprite = game.art:actor(mon.egg and 650 or mon, false).sprite
  local pixels, width, height, bounds = Composer.renderIndexed(sprite.graphics, sprite.normal, sprite.cells, sprite.nanr,
    sprite.nmcr, sprite.map, 0)
  local palette = mon.shiny and not mon.egg and sprite.shiny or sprite.normal
  local size = math.max(width, height, 96)
  local data = love.image.newImageData(size, size)
  local left, top = math.floor((size - width) / 2), size - height
  for offset, color in pairs(pixels) do
    local c = palette.colors[color + 1]
    data:setPixel(left + (offset - 1) % width, top + math.floor((offset - 1) / width), c.r / 255, c.g / 255, c.b / 255, 1)
  end
  return image(size, size, data), bounds
end

MAKE[5].icon = function(game, mon)
  local id = mon.egg and 650 or mon.id
  local palette = mon.egg and 1 or game.cart:member("menu_tables", 0):byte(id + 1) % 16
  return require("src.core.game4.UiArt").tiles(game.cart, "a/0/0/7", id * 2 + 7, 0, 4, 8, { palette = palette })
end

function DSPictures.of(game, mon)
  local entry = { iconW = 32, iconH = 32, mirror = false }
  return setmetatable(entry, { __index = function(_, key)
    local make = MAKE[game.generation][key]
    if not make then return nil end
    local ok, made = pcall(make, game, mon)
    entry[key] = ok and made or false
    if not ok then entry.why = made end
    return entry[key]
  end })
end

return DSPictures
