-- Native Headbutt tree lookup and encounter rolls from a/2/5/2
-- (src/field/headbutt.c, include/field/headbutt.h, field/encounter_check.c).
local Binary = require("src.import.gen5.Binary")
local Headbutt = {}
local floor, min, max = math.floor, math.min, math.max

local steps = {up={0,-1}, down={0,1}, left={-1,0}, right={1,0}}
local thresholds = {50, 65, 80, 90, 95, 100}
local raises = {[55]=true, [72]=true, [46]=true} -- Hustle, Vital Spirit, Pressure
local scares = {[51]=true, [22]=true}            -- Keen Eye, Intimidate
local cache = setmetatable({}, {__mode="k"})

-- sRareTreeLUT_1 .. sRareTreeLUT_5Plus (src/field/headbutt.c), indexed by
-- trainerId % 10 (0..9) and tree group index (0-based, mod 5 for >= 5 trees).
local C, R = "common", "rare"
local lut1 = {[0]=C, R, C, R, C, R, C, R, C, R}
local lut2 = {[0]={C,R}, {R,C}, {C,R}, {R,C}, {C,R}, {R,C}, {C,R}, {R,C}, {C,R}, {R,C}}
local lut3 = {
  [0]={C,R,false}, {C,false,R}, {R,C,false}, {R,false,C}, {false,C,R},
  {false,R,C}, {C,R,false}, {C,false,R}, {R,C,false}, {R,false,C},
}
local lut4 = {
  [0]={false,C,C,R}, {R,false,C,C}, {R,R,false,C}, {C,R,R,false}, {C,C,R,R},
  {false,C,R,C}, {R,false,C,R}, {C,R,false,C}, {R,C,R,false}, {C,R,C,R},
}
local lut5 = {
  [0]={false,C,C,R,R}, {R,false,C,C,R}, {R,R,false,C,C}, {C,R,R,false,C}, {C,C,R,R,false},
  {false,C,R,C,R}, {R,false,C,R,C}, {C,R,false,C,R}, {R,C,R,false,C}, {C,R,C,R,false},
}

local function s16(r, offset)
  local v = r.u16(offset)
  return v >= 32768 and v - 65536 or v
end

local function readSlots(r, offset)
  local list = {}
  for i = 0, 5 do
    local at = offset + i * 4
    list[i + 1] = {
      species = r.u16(at),
      minLevel = r.u8(at + 2),
      maxLevel = r.u8(at + 3),
    }
  end
  return list
end

-- GetCoordsOfFacingTree (src/field/headbutt.c): step in front of the player,
-- or past the partner if the follower currently occupies that tile.
function Headbutt.target(game)
  local p = game and game.player
  if not p then return nil end
  local d = steps[p.dir] or steps.down
  local x, z = p.x + d[1], p.z + d[2]
  local f = game.follower
  if f and not f.hidden and f.x == x and f.z == z then
    local fd = steps[f.dir or p.dir] or d
    x, z = f.x + fd[1], f.z + fd[2]
  end
  return x, z, p.map
end

function Headbutt.facing(game)
  local x, z, map = Headbutt.target(game)
  if not map or not game.world or not game.world.headbuttTree then return false end
  return game.world:headbuttTree(map, x, z)
end

function Headbutt.table(cart, mapId)
  if not cart or type(mapId) ~= "number" then return nil end
  local byCart = cache[cart]
  if not byCart then byCart = {}; cache[cart] = byCart end
  local cached = byCart[mapId]
  if cached ~= nil then return cached or nil end
  local ok, raw = pcall(cart.member, cart, "a/2/5/2", mapId)
  if not ok or not raw or #raw < 4 then byCart[mapId] = false; return nil end
  local r = Binary.reader(raw)
  local regular, secret = r.u16(0), r.u16(2)
  if regular == 0 and secret == 0 then byCart[mapId] = false; return nil end
  local totalCoords = (regular + secret) * 6
  r.bounds(76, totalCoords * 4)
  local coords = {}
  for i = 0, totalCoords - 1 do
    local at = 76 + i * 4
    coords[i + 1] = {x = s16(r, at), z = s16(r, at + 2)}
  end
  local parsed = {
    regular = regular,
    secret = secret,
    common = readSlots(r, 4),
    rare = readSlots(r, 28),
    secretSlots = readSlots(r, 52),
    coords = coords,
  }
  byCart[mapId] = parsed
  return parsed
end

local function regularType(whichTree, numTrees, trainerId)
  local digit = (trainerId or 0) % 10
  local kind
  if numTrees >= 5 then kind = lut5[digit][whichTree % 5 + 1]
  elseif numTrees == 4 then kind = lut4[digit][whichTree + 1]
  elseif numTrees == 3 then kind = lut3[digit][whichTree + 1]
  elseif numTrees == 2 then kind = lut2[digit][whichTree + 1]
  elseif numTrees == 1 then kind = lut1[digit]
  end
  return kind or nil
end

function Headbutt.treeType(data, trainerId, x, z)
  if not data or not x or not z or x < 0 or z < 0 then return nil end
  local regCoords = data.regular * 6
  for i = 1, regCoords do
    local c = data.coords[i]
    if c.x == x and c.z == z then
      return regularType(floor((i - 1) / 6), data.regular, trainerId)
    end
  end
  for i = regCoords + 1, regCoords + data.secret * 6 do
    local c = data.coords[i]
    if c.x == x and c.z == z then return "secret" end
  end
  return nil
end

local function hasType(cart, species, kind)
  local data = cart:member("a/0/0/2", species)
  return data:byte(7) == kind or data:byte(8) == kind
end

local function attracted(cart, slots, ability, random)
  local kind = ability == 42 and 8 or ability == 9 and 13
  if not kind or random(2) ~= 1 then return nil end
  local found = {}
  for i = 1, 6 do
    local sp = slots[i] and slots[i].species or 0
    if sp > 0 and hasType(cart, sp, kind) then found[#found + 1] = i end
  end
  if #found > 0 and #found < 6 then return found[random(#found)] end
end

local function leadInfo(cart, player)
  local first = player and player.party and player.party[1]
  if not first or first.egg then return nil end
  local ability = first.ability
  if not ability or ability <= 0 then
    local data = cart:member("a/0/0/2", first.species)
    local a1 = data:byte(23) or 0
    local a2 = data:byte(24) or 0
    ability = (first.pid and a2 ~= 0 and first.pid % 2 == 1) and a2 or a1
  end
  return {level = first.level or 1, ability = ability}
end

-- FieldSystem_GenerateRegularEncounter(..., ENCOUNTER_TYPE_HEADBUTT).
-- Repel does not suppress Headbutt encounters (EncounterGenState_Init sets
-- isRepel = FALSE).
function Headbutt.roll(cart, slots, lead, random)
  if not slots then return nil end
  random = random or math.random
  local ability = lead and lead.ability or 0
  local slot = attracted(cart, slots, ability, random)
  if not slot then
    local r = random(100)
    slot = 1
    while slot < 6 and r > thresholds[slot] do slot = slot + 1 end
  end
  local entry = slots[slot]
  if not entry or entry.species == 0 then return nil end
  local lo = min(entry.minLevel, entry.maxLevel)
  local hi = max(entry.minLevel, entry.maxLevel)
  local level = lo + random(hi - lo + 1) - 1
  if raises[ability] and random(2) == 2 then level = hi end
  if scares[ability] and (lead.level or 0) > 5 and level <= lead.level - 5 and random(2) == 1 then
    return nil
  end
  return entry.species, level
end

function Headbutt.encounter(game, random)
  if not game or not game.cart or not game.player then return nil end
  local x, z, map = Headbutt.target(game)
  local data = Headbutt.table(game.cart, map)
  if not data then return nil end
  local kind = Headbutt.treeType(data, game.player.trainerId or 0, x, z)
  if not kind then return nil end
  local slots = kind == "secret" and data.secretSlots or data[kind]
  local lead = leadInfo(game.cart, game.player)
  return Headbutt.roll(game.cart, slots, lead, random or (game.world and game.world.random) or math.random)
end

return Headbutt
