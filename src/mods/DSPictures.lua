local DSArt = require("src.mods.DSArt")
local DSSprites = require("src.mods.DSSprites")
local DSPictures = {}

local options = {
  pokemon = { slot = true, side = true, form = true, shiny = true, gender = true },
  icon = { slot = true, form = true, egg = true },
  item = {},
  person = { facing = true },
}
local sides = { front = true, back = true }
local genders = { male = 0, female = 1, genderless = 2 }
local facings = { up = true, down = true, left = true, right = true }

local function whole(image, extra)
  if not image then return nil, "no picture" end
  local w, h = image:getDimensions()
  local out = { image = image, quad = love.graphics.newQuad(0, 0, w, h, w, h), width = w, height = h }
  for key, value in pairs(extra or {}) do out[key] = value end
  return out
end

local function subject(N, game, id, opts)
  if opts.slot ~= nil then
    local native = type(opts.slot) == "number" and game.player.party[opts.slot]
    if not native then return nil, "invalid party slot" end
    if id ~= nil then return nil, "give a species or a slot" end
    return N.pictured(game, native)
  end
  local number = type(id) == "string" and N.speciesNumber(game, id)
  if not number then return nil, "unknown species: " .. tostring(id) end
  local form = opts.form or 0
  if type(form) ~= "number" or form < 0 or form % 1 ~= 0 then return nil, "invalid form" end
  if opts.gender ~= nil and not genders[opts.gender] then return nil, "invalid gender" end
  return { species = number, form = form, shiny = opts.shiny == true, gender = genders[opts.gender], egg = opts.egg == true }
end

local build = {}

function build.pokemon(N, game, id, opts)
  if opts.side ~= nil and not sides[opts.side] then return nil, "invalid side" end
  local mon, why = subject(N, game, id, opts)
  if not mon then return nil, why end
  if mon.egg then return nil, "an Egg only has an icon" end
  local back = opts.side == "back"
  local path, owner = DSArt.sprite(mon.species, back, "menu", mon.native, mon.shiny)
  local own = path and DSArt.image(path, owner)
  if own then return whole(own.image) end
  return N.portrait(game, mon, back)
end

function build.icon(N, game, id, opts)
  local mon, why = subject(N, game, id, opts)
  if not mon then return nil, why end
  local claimed, sheet = DSArt.iconSheet(mon.species, mon.egg and { egg = true } or mon.native)
  if sheet then return { image = sheet.image, quad = sheet[0], width = sheet.w, height = sheet.h } end
  if claimed then return nil, "no picture" end
  return whole(N.icon(game, mon))
end

function build.item(N, game, id)
  local number = type(id) == "string" and N.itemNumber(game, id)
  if not number then return nil, "unknown item: " .. tostring(id) end
  return whole(N.itemIcon(game, number))
end

function build.person(N, game, id, opts)
  local facing = opts.facing or "down"
  if not facings[facing] then return nil, "invalid facing" end
  local look = id
  if id == nil then look = N.playerSprite(game) end
  local art = look ~= nil and DSSprites.picture(look, facing, 0)
  if art then return whole(art.image, { mirror = art.mirror == true }) end
  local number = tonumber(look)
  if id ~= nil and not (number and number % 1 == 0 and number >= 0 and N.sprite(game, number)) then
    return nil, "unknown sprite: " .. tostring(id)
  end
  return N.person(game, number, facing, id == nil)
end

function DSPictures.get(N, game, kind, id, opts)
  if not build[kind] then return nil, "unknown kind" end
  if opts ~= nil and type(opts) ~= "table" then return nil, "invalid options" end
  for key in pairs(opts or {}) do
    if not options[kind][key] then return nil, "unknown picture option: " .. tostring(key) end
  end
  return build[kind](N, game, id, opts or {})
end

DSPictures.whole = whole

return DSPictures
