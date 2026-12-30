-- The names mods use on HeartGold and the numbers the cartridge uses. Species,
-- moves and items are spelled as in the other games, from the cartridge's own
-- text. Maps have no text that is unique, so they have a list.
local MapNames = require("src.mods.gen4.MapNames")
local Dialogue = require("src.core.game4.Dialogue")
local Ids = {}
Ids.__index = Ids

local banks = { species = { 237, 493 }, move = { 750, 467 }, item = { 222, 536 } }

local mapNumbers = {}
for number, name in pairs(MapNames) do mapNumbers[name] = number end

function Ids.map(number) return MapNames[number] end
function Ids.mapNumber(name) return mapNumbers[name] end

local spell = require("src.mods.UnifiedIds").spell

local function read(cart)
  local self = setmetatable({ names = {}, numbers = {} }, Ids)
  local text = Dialogue.new(cart)
  for kind, bank in pairs(banks) do
    local names, numbers = {}, {}
    for number = 1, bank[2] do
      local name = spell(text:message(bank[1], number) or "")
      -- The unused items have no name, so mods can't ask for them.
      if name then
        assert(not numbers[name], "two " .. kind .. " IDs are " .. name)
        names[number], numbers[name] = name, number
      end
    end
    self.names[kind], self.numbers[kind] = names, numbers
  end
  return self
end

local known = setmetatable({}, { __mode = "k" })
function Ids.of(cart)
  known[cart] = known[cart] or read(cart)
  return known[cart]
end

function Ids:name(kind, number) return self.names[kind][number] end
function Ids:id(kind, name) return self.numbers[kind][name] end
function Ids:set(kind, number, name)
  self.names[kind][number], self.numbers[kind][name] = name, number
end
function Ids:drop(kind, number)
  self.numbers[kind][self.names[kind][number]], self.names[kind][number] = nil, nil
end

return Ids
