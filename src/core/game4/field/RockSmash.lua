-- Native Rock Smash rolls from the version’s encounter archive and a/2/5/3
-- (src/field/rock_smash_item.c, src/field/encounter_check.c).
local Cart = require("src.import.gen4.Cart")
local Binary = require("src.import.gen5.Binary")
local Maps = require("src.core.game4.Maps")
local RockSmash = {}
local floor, min, max = math.floor, math.min, math.max

local WEATHER_SNOW = 5
local doubles = {[71]=true, [99]=true, [35]=true} -- Arena Trap, No Guard, Illuminate
local halves = {[73]=true, [95]=true, [1]=true}   -- White Smoke, Quick Feet, Stench
local raises = {[55]=true, [72]=true, [46]=true}  -- Hustle, Vital Spirit, Pressure
local scares = {[51]=true, [22]=true}             -- Keen Eye, Intimidate
local itemBoost = {[21]=true, [42]=true, [51]=true} -- Suction Cups, Magnet Pull, Keen Eye
local luckShift = {[32]=true, [105]=true}         -- Serene Grace, Super Luck
local itemThresholds = {25, 45, 55, 65, 75, 85, 95, 100}

-- HeartGold item tables from src/field/rock_smash_item.c (#ifdef HEARTGOLD),
-- indexed by ROCK_SMASH_TYPE_* (0 Default, 1 Ruins of Alph, 2 Cliff Cave).
-- Verified at OV1 0x23D04..0x23D34 in US HeartGold (IPKE).
RockSmash.items = {
  [0] = {39, 28, 93, 72, 73, 75, 74, 91},
  [1] = {72, 74, 101, 39, 73, 75, 103, 29},
  [2] = {39, 88, 89, 72, 74, 100, 100, 106},
}

-- SoulSilver item tables verified at OV1 0x23D04..0x23D34 in Europe v10
-- SoulSilver (IPGE): Dome Fossil (102) and Root Fossil (99) replace Helix/Claw.
RockSmash.ssItems = {
  [0] = {39, 28, 93, 72, 73, 75, 74, 91},
  [1] = {73, 75, 102, 39, 72, 74, 103, 29},
  [2] = {39, 88, 89, 73, 75, 99, 99, 106},
}

function RockSmash.itemsFor(cart)
  return (cart and cart.version == "soulsilver") and RockSmash.ssItems or RockSmash.items
end

local itemCache = setmetatable({}, {__mode="k"})
local encCache = setmetatable({}, {__mode="k"})

function RockSmash.itemParams(cart, mapId)
  if not cart or type(mapId) ~= "number" or mapId < 0 or mapId % 1 ~= 0 then return nil end
  local byCart = itemCache[cart]
  if not byCart then byCart = {}; itemCache[cart] = byCart end
  local cached = byCart[mapId]
  if cached ~= nil then return cached or nil end
  local ok, raw = pcall(cart.member, cart, "a/2/5/3", mapId)
  if not ok or not raw or #raw < 4 then byCart[mapId] = false; return nil end
  local r = Binary.reader(raw)
  local parsed = {odds = r.u16(0), kind = r.u16(2)}
  byCart[mapId] = parsed
  return parsed
end

function RockSmash.encounterTable(cart, bank)
  if not cart or type(bank) ~= "number" or bank < 0 or bank % 1 ~= 0 then return nil end
  local byCart = encCache[cart]
  if not byCart then byCart = {}; encCache[cart] = byCart end
  local cached = byCart[bank]
  if cached ~= nil then return cached or nil end
  local archive = Cart.encounterArchive(cart)
  local ok, raw = pcall(cart.member, cart, archive, bank)
  if not ok or not raw or #raw < 0x80 then byCart[bank] = false; return nil end
  local r = Binary.reader(raw)
  local parsed = {
    rate = r.u8(2),
    slots = {
      {minLevel = r.u8(0x78), maxLevel = r.u8(0x79), species = r.u16(0x7A)},
      {minLevel = r.u8(0x7C), maxLevel = r.u8(0x7D), species = r.u16(0x7E)},
    },
  }
  byCart[bank] = parsed
  return parsed
end

function RockSmash.lead(cart, player)
  local first = player and player.party and player.party[1]
  if not first or first.egg then return nil end
  local ability = first.ability
  if not ability or ability <= 0 then
    local data = cart:member("a/0/0/2", first.species)
    local a1, a2 = data:byte(23) or 0, data:byte(24) or 0
    ability = (first.pid and a2 ~= 0 and first.pid % 2 == 1) and a2 or a1
  end
  return {level = first.level or 1, ability = ability}
end

local function hasType(cart, species, kind)
  local data = cart:member("a/0/0/2", species)
  return data:byte(7) == kind or data:byte(8) == kind
end

local function attracted(cart, slots, ability, random)
  local kind = ability == 42 and 8 or ability == 9 and 13
  if not kind or random(2) ~= 1 then return nil end
  local found = {}
  for i = 1, 2 do
    local sp = slots[i] and slots[i].species or 0
    if sp > 0 and hasType(cart, sp, kind) then found[#found + 1] = i end
  end
  if #found > 0 and #found < 2 then return found[random(#found)] end
end

-- FieldSystem_PerformRockSmashEncounterCheck & FieldSystem_GenerateRegularEncounter
-- (ENCOUNTER_TYPE_ROCK_SMASH). Repel does not suppress Rock Smash encounters
-- (EncounterGenState_Init sets isRepel = FALSE).
function RockSmash.rollEncounter(cart, tbl, lead, weather, random)
  if not tbl or (tbl.rate or 0) <= 0 then return nil end
  random = random or math.random
  local ability = lead and lead.ability or 0
  local rate = tbl.rate
  if doubles[ability] then rate = rate * 2
  elseif ability == 81 and weather == WEATHER_SNOW then rate = floor(rate / 2)
  elseif halves[ability] then rate = floor(rate / 2) end
  rate = min(100, rate)
  if rate <= 0 or random(100) > rate then return nil end
  local slots = tbl.slots
  if not slots then return nil end
  local slot = attracted(cart, slots, ability, random)
  if not slot then
    slot = random(100) > 80 and 2 or 1
  end
  local entry = slots[slot]
  if not entry or (entry.species or 0) <= 0 then return nil end
  local lo = min(entry.minLevel, entry.maxLevel)
  local hi = max(entry.minLevel, entry.maxLevel)
  local level = lo + random(hi - lo + 1) - 1
  if raises[ability] and random(2) == 2 then level = hi end
  if scares[ability] and (lead.level or 0) > 5 and level <= lead.level - 5 and random(2) == 1 then
    return nil
  end
  return entry.species, level
end

-- CheckRockSmashItemDrop & Task_GetRockSmashItem (src/field/rock_smash_item.c).
function RockSmash.rollItem(params, followMonUsingHm, lead, random, itemsTable)
  if not params or (params.odds or 0) <= 0 then return nil end
  local list = (itemsTable or RockSmash.items)[params.kind]
  if not list then return nil end
  random = random or math.random
  local ability = lead and lead.ability or 0
  local odds = params.odds
  if itemBoost[ability] then odds = odds + 5 end
  if followMonUsingHm and followMonUsingHm ~= 0 then odds = odds + 5 end
  odds = min(100, odds)
  if random(100) > odds then return nil end
  local roll = random(100)
  local idx = 1
  while idx < 8 and roll > itemThresholds[idx] do idx = idx + 1 end
  if luckShift[ability] and idx < 8 then idx = idx + 1 end
  return list[idx]
end

-- Task_RockSmashItemCheck: encounter rolls first; an item can only drop when
-- no wild Pokémon appears.
function RockSmash.check(game, followMonUsingHm, random)
  if not game or not game.cart or not game.player then return false, 0 end
  local cart, p = game.cart, game.player
  local mapId = p.map
  local rng = random or (game.world and game.world.random) or math.random
  local lead = RockSmash.lead(cart, p)
  local map = Maps[mapId]
  local bank = map and map.land
  if type(bank) == "number" then
    local tbl = RockSmash.encounterTable(cart, bank)
    local weather = game.world and game.world.weather and game.world:weather(mapId)
      or (map and map.weather) or 0
    local species, level = RockSmash.rollEncounter(cart, tbl, lead, weather, rng)
    if species then return false, 0, species, level end
  end
  local params = RockSmash.itemParams(cart, mapId)
  local item = RockSmash.rollItem(params, followMonUsingHm, lead, rng, RockSmash.itemsFor(cart))
  if item then return true, item end
  return false, 0
end

return RockSmash
