local TradeConvert = require("src.online.xgen.TradeConvert")

-- The letter a Pokemon carries, as it goes to another player: numbers, and the
-- writer's name.
local DSLetter = {}

local NONE, NAME = 0xffff, 8

local function whole(v, high)
  return type(v) == "number" and v % 1 == 0 and v >= 0 and v <= high
end

local function list(v, most)
  if type(v) ~= "table" then return false end
  local count = 0
  for _ in pairs(v) do count = count + 1 end
  return count == #v and count <= most
end

local function author(v)
  return type(v) == "string" and TradeConvert.dsNameFits(v, NAME)
end

local CLEAN = {}

CLEAN[4] = function(raw)
  if not (whole(raw.gender, 255) and whole(raw.otId, 65535) and list(raw.icons, 3) and list(raw.messages, 3)) then return nil end
  local out = { kind = raw.kind, author = raw.author, gender = raw.gender, otId = raw.otId, icons = {}, messages = {} }
  for i, icon in ipairs(raw.icons) do
    if type(icon) ~= "table" or not whole(icon.species, 493) or not whole(icon.form or 0, 63)
      or icon.egg ~= nil and type(icon.egg) ~= "boolean" then return nil end
    out.icons[i] = { species = icon.species, form = icon.form or 0, egg = icon.egg or nil }
  end
  for i = 1, 3 do
    local line = raw.messages[i] or { bank = 0, number = NONE }
    if type(line) ~= "table" or not whole(line.bank, 4) or not (whole(line.number, 19) or line.number == NONE) then return nil end
    local words = line.words or {}
    if type(words) ~= "table" then return nil end
    out.messages[i] = { bank = line.bank, number = line.number, words = {} }
    for w = 1, 2 do
      local word = words[w] == nil and NONE or words[w]
      if not whole(word, NONE) then return nil end
      out.messages[i].words[w] = word
    end
  end
  return out
end

CLEAN[5] = function(raw)
  if not require("src.core.game5.Mail").valid(raw) then return nil end
  local out = { kind = raw.kind, author = raw.author, gender = raw.gender, trainer = raw.trainer, lines = {}, word = raw.word }
  for i, line in ipairs(raw.lines) do out.lines[i] = { line[1], line[2], line[3], line[4] } end
  return out
end

function DSLetter.is(gen, item)
  return require(("src.core.game%d.Mail"):format(gen)).is(tonumber(item))
end

-- The letter when it can be read and belongs to the item, or nil.
function DSLetter.clean(gen, raw, item)
  if type(raw) ~= "table" or not whole(raw.kind, 11) or not author(raw.author) then return nil end
  if not DSLetter.is(gen, item) or require(("src.core.game%d.Mail"):format(gen)).item(raw) ~= item then return nil end
  return CLEAN[gen](raw)
end

function DSLetter.held(gen, cart, mon)
  if not DSLetter.is(gen, mon.item) then return nil end
  local letter
  if gen == 4 then letter = require("src.core.game4.Mail").held(cart, mon)
  else letter = require("src.core.game5.Mail").held(mon) end
  return DSLetter.clean(gen, letter, mon.item)
end

-- Black's bank 159:106 and 111: in a box the letter goes to the PC.
function DSLetter.fits(gen, cart, p)
  local Mail = require(("src.core.game%d.Mail"):format(gen))
  return #(gen == 4 and Mail.box(cart, p) or p.mailbox or {}) < Mail.slots
end

function DSLetter.file(gen, cart, p, mon)
  local Mail = require(("src.core.game%d.Mail"):format(gen))
  if gen == 5 then return Mail.store(p, mon) end
  if not Mail.file(cart, p, Mail.held(cart, mon)) then return false end
  Mail.strip(mon)
  return true
end

return DSLetter
