local ffi = require("ffi")
local bit = require("bit")
local Binary = require("src.import.gen5.Binary")
local Cart = require("src.import.gen4.Cart")
local Forms = require("src.core.game4.Forms")
local Inventory = require("src.core.game4.Inventory")
local Text = require("src.save_convert.ds.Text")
local HeartGoldMail = {}

local KINDS, NONE = 12, 0xFFFF
local SPECIES, EGG, MANAPHY = 7, 501, 502
-- src/mail.c:29
local BASE = { [487] = 0x1EE, [492] = 0x1F3, [479] = 0x1E6 }

function HeartGoldMail.item(item) return item ~= nil and Inventory.pocket(item) == 6 end

function HeartGoldMail.kind(data) return data:byte(8) < KINDS and data:byte(8) or nil end

local function stop(field, detail) error({ section = "mail", field = field, detail = detail }, 0) end

local shapes
local function species(icon)
  if icon == EGG then return 1, 0, true end
  if icon == MANAPHY then return 490, 0, true end
  if icon > SPECIES and icon <= SPECIES + 493 then return icon - SPECIES, 0 end
  if not shapes then
    shapes = {}
    for id, count in pairs(Forms.counts) do
      for form = 1, id <= 493 and count - 1 or 0 do
        local file = Forms.icon(id, form)
        if file ~= SPECIES + id then shapes[file] = { id, form } end
      end
    end
  end
  if shapes[icon] then return shapes[icon][1], shapes[icon][2] end
end

function HeartGoldMail.read(data, cart)
  local kind = HeartGoldMail.kind(data)
  if not kind then return end
  local r = Binary.reader(data)
  local units = {}
  for i = 0, 7 do
    local unit = r.u16(8 + i * 2)
    if unit == NONE then break end
    units[#units + 1] = unit
  end
  local author, bad = Text.read(units, 4)
  if not author then stop("author", bad) end
  local letter = { kind = kind, author = author, gender = math.min(2, r.u8(4)), otId = r.u32(0) % 65536,
    icons = {}, messages = {} }
  if r.u8(6) ~= Cart.gameVersionId(cart) then letter.authorGame = r.u8(6) end
  for i = 0, 2 do
    local id, form, egg = species(r.u16(0x18 + i * 2) % 4096)
    if id and r.u16(0x18 + i * 2) ~= NONE then
      local base = math.floor(r.u16(0x1E) / 32 ^ i) % 32
      letter.icons[#letter.icons + 1] = { species = id, form = BASE[id] and form == 0 and base or form, egg = egg }
    end
    local at = 0x20 + i * 8
    local bank, number = r.u16(at), r.u16(at + 2)
    if bank > 4 then letter.messages[i + 1] = { bank = 0, number = NONE }
    else
      local line = { bank = bank, number = number, words = {} }
      for w = 1, 2 do
        local word = r.u16(at + 2 + w * 2)
        if word == NONE then break end
        line.words[w] = word
      end
      letter.messages[i + 1] = line
    end
  end
  return letter
end

-- src/mail.c:43
function HeartGoldMail.blank(cart)
  local out = ffi.new("uint8_t[56]")
  ffi.fill(out + 7, 23, 0xFF)
  out[5], out[6] = 2, Cart.gameVersionId(cart)
  for i = 0, 2 do
    ffi.fill(out + 0x20 + i * 8, 2, 0xFF)
    ffi.fill(out + 0x24 + i * 8, 4, 0xFF)
  end
  return ffi.string(out, 56)
end

function HeartGoldMail.write(cart, letter)
  if not letter then return HeartGoldMail.blank(cart) end
  local out = ffi.new("uint8_t[56]", HeartGoldMail.blank(cart))
  local function put(at, value) out[at], out[at + 1] = value % 256, math.floor(value / 256) end
  local units, bad = Text.write(letter.author, 4, 7)
  if not units then stop("author", bad) end
  put(0, letter.otId or 0)
  out[4], out[6], out[7] = letter.gender or 0, letter.authorGame or Cart.gameVersionId(cart), letter.kind
  for i, unit in ipairs(units) do put(6 + i * 2, unit) end
  local flags = 0
  for i = 0, 2 do
    local icon = letter.icons and letter.icons[i + 1]
    if icon and icon.species > 0 then
      local form = not icon.egg and Forms.valid(icon.species, icon.form) or 0
      if BASE[icon.species] and form > 0 then
        flags = bit.bor(flags, bit.lshift(form, i * 5))
        form = 0
      end
      local file, palette = require("src.core.game4.Mail").icon(cart, { species = icon.species, form = form, egg = icon.egg })
      put(0x18 + i * 2, file + palette * 4096)
    end
    local line, at = letter.messages and letter.messages[i + 1], 0x20 + i * 8
    if line and not (line.bank == 0 and line.number == NONE) then
      put(at, line.bank)
      put(at + 2, line.number)
      for w = 1, 2 do put(at + 2 + w * 2, line.words and line.words[w] or NONE) end
    end
  end
  put(0x1E, flags)
  return ffi.string(out, 56)
end

return HeartGoldMail
