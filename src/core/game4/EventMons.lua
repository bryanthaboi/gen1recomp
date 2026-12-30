-- Pokémon of special events: which of them the scenes ask for, and how one
-- that the cartridge or a Wonder Card gives away is made.
-- Reference: pokeheartgold's trainer_memo.c (MonMetadataMatchesEvent),
-- scrcmd_c.c (698) and scrcmd_pokemon_misc.c (778).
local bit = require("bit")
local Identity = require("src.core.game4.Identity")
local Maps = require("src.core.game4.Maps")
local Memo = require("src.core.game4.summary.Memo")
local Roster = require("src.core.game4.battle.Roster")
local Seen = require("src.core.game4.dex.Seen")
local Shiny = require("src.core.game4.battle.Shiny")
local DSHooks = require("src.mods.DSHooks")
local EventMons = {}

local PICHU, PIKACHU, RAICHU, CELEBI, ARCEUS = 172, 25, 26, 251, 493
-- The Hall of Origin on Mt. Coronet, in the numbers of the landmarks, and the
-- games it is in: Diamond, Pearl and Platinum.
local origin, sinnoh = 86, {[10]=true, [11]=true, [12]=true}
EventMons.origin = origin

-- A Pokémon of an event says so itself, unless it came as an Egg.
local function fateful(mon) return mon.fateful == true and (mon.eggLocation or 0) == 0 end

-- What the events ask, by their number in the scripts.
local events = {
  [0]=function(p, mon)
    local kind = mon.species
    return (kind == PICHU or kind == PIKACHU or kind == RAICHU) and fateful(mon) and Shiny.of(p,mon)
  end,
  -- The one that someone else caught where it lives.
  function(p, mon)
    return mon.species == ARCEUS and not mon.fateful and (mon.eggLocation or 0) == 0
      and mon.metLocation == origin and sinnoh[mon.metGame] == true
      and mon.otId ~= nil and mon.otId ~= p.trainerId
  end,
  function(_, mon) return mon.species == ARCEUS and fateful(mon) end,
  function(_, mon) return mon.species == CELEBI and fateful(mon) end,
}

-- slot counts from zero.
function EventMons.trigger(p, event, slot)
  local mon, asks = p.party[slot+1], events[event]
  return mon ~= nil and not mon.egg and asks ~= nil and asks(p,mon) or false
end

-- ChangePersonalityToNatureGenderAndAbility without its other mode: a number
-- that follows from the whole trainer number, and never makes it shiny. ratio
-- is byte 16 of the personal data, and gender 0 or 1.
function EventMons.personality(trainer, ratio, nature, gender, ability)
  local mixed = bit.bxor(math.floor(trainer/65536), trainer%65536)
  local pid = bit.bxor(0xFF00, bit.band(mixed,0xFF00))*65536
  pid = pid+nature-pid%25
  if ratio == 0 or ratio == 254 or ratio == 255 then return pid end
  local low = pid%256
  if gender == 0 and ratio > low then
    pid = pid+25*(math.floor((ratio-low)/25)+1)
    if pid%2 ~= ability then pid = pid+25 end
  elseif gender == 1 and ratio < low then
    pid = pid-25*(math.floor((low-ratio)/25)+1)
    if pid%2 ~= ability then pid = pid-25 end
  end
  return pid
end

-- Puts a finished record in the party.
function EventMons.join(cart, p, mon)
  p.party[#p.party+1] = mon
  Roster.prepare(cart,p)
  Seen.catch(p,mon)
  return mon
end

-- src/choose_starter.c:60
-- A mod can hand over another one. p.starter stays the ball that was picked.
function EventMons.starter(cart, p, species)
  local given = DSHooks.gift(DSHooks.owner(p), {species=species, level=5})
  species = given.species
  local mon = Identity.new(cart,species)
  mon.species, mon.level, mon.isStarter, mon.nickname = species, given.level, true, given.nickname
  Memo.met(p,mon)
  mon.metTerrain = 12
  return mon
end

local HELPING_HAND, VOLT_TACKLE, SWAGGER, PAIN_SPLIT = 270, 344, 207, 220
local zapPlate, pokeBall, naughty = 300, 4, 4

-- Nothing happens without room for it.
function EventMons.spikyEared(cart, p, random)
  if #p.party >= 6 then return end
  random = random or math.random
  local mon = Identity.new(cart,PICHU,random)
  mon.pid = EventMons.personality((p.secretId or 0)*65536+p.trainerId, cart:member("a/0/0/2",PICHU):byte(17), naughty, 1, 0)
  mon.gender, mon.form, mon.species, mon.level = 1, 1, PICHU, 30
  mon.moves, mon.item, mon.ball = {HELPING_HAND,VOLT_TACKLE,SWAGGER,PAIN_SPLIT}, zapPlate, pokeBall
  Memo.met(p,mon)
  mon.metLocation = Maps[p.map].section
  mon.metTerrain = 24 -- src/field/scrcmd_pokemon_misc.c:1137
  return EventMons.join(cart,p,mon)
end

return EventMons
