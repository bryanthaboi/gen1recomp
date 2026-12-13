local K = require("src.import.gba.rse.boot_gfx")
local Constants = require("src.core.game3.constants")
local Versions = require("src.import.gba.versions")
local Family = require("src.import.gba.family")
local Art = {}

local function label(kind, prefix, id)
  local name = Constants.of(Versions.active()):name(kind, tonumber(id), prefix)
  return name and name:sub(#prefix + 1):lower() or "unused_" .. id
end

function Art.picture(rel)
  local id = rel:match("/trainers/front/(%d+)%.rgba$")
  if id then return "trainers/front/" .. label("trainer_classes", "TRAINER_PIC_", id) .. ".png", 64 end
  id = rel:match("/trainers/back_(%d+)%.rgba$")
  if id then return "trainers/back/" .. label("trainer_classes", "TRAINER_BACK_PIC_", id) .. ".png", 64 end
  id = rel:match("/ow/(%d+)%.rgba$")
  if id then return "ow/" .. label("event_objects", "OBJ_EVENT_GFX_", id) .. ".png" end
  local kind, sp, suffix = rel:match("/pokemon/([%w_]+)/(%d+)([%w_]*)%.rgba$")
  if kind and (kind:match("^front") or kind:match("^back") or kind == "icons") then
    local name = label("species", "SPECIES_", sp)
    return "pokemon/" .. kind .. "/" .. name .. suffix .. ".png", kind == "icons" and 32 or 64
  end
  if rel:match("/pokemon/front/ghost%.rgba$") then return "pokemon/front/ghost.png", 64 end
end

local function bgr(r, g, b)
  return math.floor(r * 31 / 255 + 0.5) + 32 * math.floor(g * 31 / 255 + 0.5)
    + 1024 * math.floor(b * 31 / 255 + 0.5)
end

function Art.writePicture(cache, rel, rgba, width)
  local file, w = Art.picture(rel)
  if not file then return end
  w = width or w
  local root = assert(rel:match("^(.*)/" .. file:match("^[^/]+") .. "/"))
  local pixels, palette, colors = {}, { [0] = 0 }, {}
  for i = 1, #rgba, 4 do
    local color = rgba:sub(i, i + 3)
    local ix = colors[color]
    if not ix then
      ix = 0
      if color:byte(4) ~= 0 then
        ix = #palette + 1
        palette[ix] = bgr(color:byte(1, 3))
      end
      colors[color] = ix
    end
    pixels[#pixels + 1] = ix
  end
  local png = K.encodeIndexed(w, #pixels / w, pixels, palette, true)
  assert(cache:write(root .. "/" .. file, png) ~= false, file)
end

function Art.tiles(blob, pals, secondary)
  local pixels, palette = {}, {}
  local family = Family.active()
  local first = secondary and family.numPalsInPrimary or 0
  local last = secondary and family.numPalsTotal - 1 or family.numPalsInPrimary - 1
  local best = -1
  for bank = first, last do
    local seen, colors, count = {}, {}, 0
    for i = 0, 15 do
      local lo, hi = pals:byte(bank * 32 + i * 2 + 1, bank * 32 + i * 2 + 2)
      local c = lo + hi * 256
      colors[i] = c
      if not seen[c] then seen[c], count = true, count + 1 end
    end
    if count > best then best, palette = count, colors end
  end
  local height = math.ceil(#blob / 512) * 8
  for y = 0, height - 1 do
    for x = 0, 127, 2 do
      local tile = math.floor(y / 8) * 16 + math.floor(x / 8)
      local b = blob:byte(tile * 32 + y % 8 * 4 + x % 8 / 2 + 1) or 0
      pixels[#pixels + 1] = b % 16
      pixels[#pixels + 1] = math.floor(b / 16)
    end
  end
  return K.encodeIndexed(128, height, pixels, palette, false, 16)
end

return Art
