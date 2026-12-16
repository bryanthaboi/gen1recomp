local GameVersion = require("src.core.GameVersion")
local Runtime = require("src.mods.Runtime")

local Partner = {}

-- constants/pokemon_constants.asm:204
Partner.DEFAULT = "PIKACHU"

local function vanilla() return Partner.DEFAULT end

function Partner.species(save, game)
  if not Runtime.wantsHook("partner.species") or not GameVersion.isYellow() then
    return Partner.DEFAULT
  end
  local species = Runtime.call("partner.species", vanilla, { save = save, game = game })
  if type(species) ~= "string" or species == "" then return Partner.DEFAULT end
  return species
end

function Partner.is(species, save, game)
  return species ~= nil and species == Partner.species(save, game)
end

return Partner
