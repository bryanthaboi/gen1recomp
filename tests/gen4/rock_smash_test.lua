-- luajit tests/gen4/rock_smash_test.lua
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/rock_smash_test.lua
local T = require("tests.harness").suite("HeartGold Rock Smash")
local RockSmash = require("src.core.game4.field.RockSmash")
local Maps = require("src.core.game4.Maps")

local function u16(n)
  return string.char(n % 256, math.floor(n / 256))
end

local function seqRng(vals)
  local i = 0
  return function()
    i = i + 1
    return vals[i] or 1
  end
end

local function makeItemRecord(odds, kind)
  return u16(odds) .. u16(kind)
end

local function makeEncRecord(rate, slot0, slot1)
  local b = {}
  for i = 1, 0x80 do b[i] = 0 end
  b[3] = rate -- offset 0x02: encounterRate_rockSmash
  local function put(off, s)
    b[off + 1] = s[2]
    b[off + 2] = s[3]
    b[off + 3] = s[1] % 256
    b[off + 4] = math.floor(s[1] / 256)
  end
  put(0x78, slot0 or {0, 0, 0})
  put(0x7C, slot1 or {0, 0, 0})
  return string.char(unpack(b))
end

-- Synthetic personal data (types at byte 7/8, abilities at byte 23/24).
local fakePersonal = {
  [50]  = {4, 4, 8, 71},   -- Ground (Arena Trap slot 2)
  [74]  = {5, 4, 69, 5},   -- Rock/Ground
  [81]  = {13, 8, 42, 5},  -- Electric/Steel (Magnet Pull)
  [98]  = {11, 11, 52, 75},-- Water
  [179] = {13, 13, 9, 0},  -- Electric (Static)
  [206] = {0, 0, 32, 50},  -- Normal (Serene Grace)
  [213] = {6, 5, 5, 82},   -- Bug/Rock
}
local function personalBytes(sp)
  local p = fakePersonal[sp] or {0, 0, 0, 0}
  local b = {}
  for i = 1, 44 do b[i] = 0 end
  b[7], b[8], b[23], b[24] = p[1], p[2], p[3], p[4]
  return string.char(unpack(b))
end

local synthItems = {
  [73]  = makeItemRecord(50, 0),  -- Default
  [113] = makeItemRecord(30, 1),  -- Ruins of Alph
  [342] = makeItemRecord(25, 2),  -- Cliff Cave
  [36]  = makeItemRecord(0, 0),   -- Zero odds
  [998] = makeItemRecord(100, 3), -- Invalid type
  [999] = makeItemRecord(95, 0),  -- Clamp test
}
local synthEnc = {
  [5]  = makeEncRecord(0, {0, 0, 0}, {0, 0, 0}),
  [69] = makeEncRecord(50, {206, 4, 8}, {74, 8, 14}),
  [70] = makeEncRecord(30, {98, 15, 24}, {81, 20, 25}),
  [71] = makeEncRecord(30, {98, 15, 24}, {179, 10, 14}),
}
local synthCart = {
  member = function(_, path, id)
    if path == "a/0/0/2" then return personalBytes(id) end
    if path == "a/2/5/3" then return assert(synthItems[id], "missing item map " .. tostring(id)) end
    if path == "a/0/3/7" then return assert(synthEnc[id], "missing enc bank " .. tostring(id)) end
    error("unexpected path " .. tostring(path))
  end,
}

-- 1. Parsing and item table verification (HeartGold tables from rock_smash_item.c).
T.same(RockSmash.itemParams(synthCart, 73), {odds = 50, kind = 0}, "parse Default params")
T.same(RockSmash.itemParams(synthCart, 113), {odds = 30, kind = 1}, "parse Ruins of Alph params")
T.same(RockSmash.itemParams(synthCart, 342), {odds = 25, kind = 2}, "parse Cliff Cave params")
T.eq(RockSmash.itemParams(synthCart, 9999), nil, "missing a/2/5/3 record returns nil")
T.eq(RockSmash.itemParams(synthCart, -1), nil, "negative mapId returns nil")

T.same(RockSmash.items[0], {39, 28, 93, 72, 73, 75, 74, 91}, "HG Default item table")
T.same(RockSmash.items[1], {72, 74, 101, 39, 73, 75, 103, 29}, "HG Ruins of Alph item table")
T.same(RockSmash.items[2], {39, 88, 89, 72, 74, 100, 100, 106}, "HG Cliff Cave item table")

-- 2. Item odds, ability bonuses, followMonUsingHm bonus, clamp, and invalid tables.
local p73 = RockSmash.itemParams(synthCart, 73)
T.eq(RockSmash.rollItem(RockSmash.itemParams(synthCart, 36), false, nil, seqRng({1, 1})), nil, "odds=0 never drops")
T.eq(RockSmash.rollItem(RockSmash.itemParams(synthCart, 998), false, nil, seqRng({1, 1})), nil, "kind>=3 never drops")
T.eq(RockSmash.rollItem(p73, false, nil, seqRng({50, 1})), 39, "odds=50 hits at roll 50")
T.eq(RockSmash.rollItem(p73, false, nil, seqRng({51, 1})), nil, "odds=50 misses at roll 51")

for _, ab in ipairs({21, 42, 51}) do -- Suction Cups, Magnet Pull, Keen Eye
  T.eq(RockSmash.rollItem(p73, false, {ability = ab}, seqRng({55, 1})), 39, "ability " .. ab .. " adds +5 odds")
  T.eq(RockSmash.rollItem(p73, false, {ability = ab}, seqRng({56, 1})), nil, "ability " .. ab .. " misses at 56")
end
T.eq(RockSmash.rollItem(p73, true, nil, seqRng({55, 1})), 39, "followMonUsingHm adds +5 odds")
T.eq(RockSmash.rollItem(p73, true, nil, seqRng({56, 1})), nil, "followMonUsingHm alone misses at 56")
T.eq(RockSmash.rollItem(p73, true, {ability = 51}, seqRng({60, 1})), 39, "Keen Eye + followMonUsingHm stack to +10")
T.eq(RockSmash.rollItem(p73, true, {ability = 51}, seqRng({61, 1})), nil, "stacked +10 misses at 61")
T.eq(RockSmash.rollItem(RockSmash.itemParams(synthCart, 999), true, {ability = 51}, seqRng({100, 1})), 39,
  "odds clamp at 100")

-- Egg lead produces nil from RockSmash.lead; slot-2 ability follows odd pid.
T.eq(RockSmash.lead(synthCart, {party = {{species = 206, level = 10, egg = true}}}), nil, "Egg lead has no ability")
T.same(RockSmash.lead(synthCart, {party = {{species = 50, level = 12, pid = 1}}}), {level = 12, ability = 71},
  "odd pid resolves slot-2 ability (Arena Trap)")
T.same(RockSmash.lead(synthCart, {party = {{species = 50, level = 12, pid = 2}}}), {level = 12, ability = 8},
  "even pid resolves slot-1 ability (Sand Veil)")

-- 3. DrawRockSmashIdx thresholds (25/20/10/10/10/10/10/5) and Serene Grace / Super Luck +1 shift.
for _, case in ipairs({
  {1, 39}, {25, 39},
  {26, 28}, {45, 28},
  {46, 93}, {55, 93},
  {56, 72}, {65, 72},
  {66, 73}, {75, 73},
  {76, 75}, {85, 75},
  {86, 74}, {95, 74},
  {96, 91}, {100, 91},
}) do
  T.eq(RockSmash.rollItem(p73, false, nil, seqRng({1, case[1]})), case[2],
    "Default bucket boundary roll=" .. case[1])
end
T.eq(RockSmash.rollItem(RockSmash.itemParams(synthCart, 113), false, nil, seqRng({1, 50})), 101,
  "Ruins of Alph idx 3 = Helix Fossil (101)")
T.eq(RockSmash.rollItem(RockSmash.itemParams(synthCart, 113), false, nil, seqRng({1, 96})), 29,
  "Ruins of Alph idx 8 = Max Revive (29)")
T.eq(RockSmash.rollItem(RockSmash.itemParams(synthCart, 342), false, nil, seqRng({1, 80})), 100,
  "Cliff Cave idx 6 = Claw Fossil (100)")
T.eq(RockSmash.rollItem(RockSmash.itemParams(synthCart, 342), false, nil, seqRng({1, 100})), 106,
  "Cliff Cave idx 8 = Rare Bone (106)")

for _, luck in ipairs({32, 105}) do -- Serene Grace, Super Luck
  T.eq(RockSmash.rollItem(p73, false, {ability = luck}, seqRng({1, 1})), 28,
    "ability " .. luck .. " shifts idx 1 -> idx 2 (Revive)")
  T.eq(RockSmash.rollItem(p73, false, {ability = luck}, seqRng({1, 95})), 91,
    "ability " .. luck .. " shifts idx 7 -> idx 8 (Star Piece)")
  T.eq(RockSmash.rollItem(p73, false, {ability = luck}, seqRng({1, 100})), 91,
    "ability " .. luck .. " caps at idx 8 (Star Piece)")
end

-- 4. Rock Smash encounter parsing, rate modifiers, 80/20 slots, abilities, and no Repel.
local e5 = RockSmash.encounterTable(synthCart, 5)
local e69 = RockSmash.encounterTable(synthCart, 69)
T.eq(e5.rate, 0, "bank 5 has rsRate 0")
T.eq(e69.rate, 50, "bank 69 has rsRate 50")
T.same(e69.slots[1], {minLevel = 4, maxLevel = 8, species = 206}, "bank 69 slot 1")
T.same(e69.slots[2], {minLevel = 8, maxLevel = 14, species = 74}, "bank 69 slot 2")
T.eq(RockSmash.rollEncounter(synthCart, e5, nil, 0, seqRng({1, 1, 1})), nil, "rate=0 never encounters")

-- Rate boundary and ability multipliers.
local e70 = RockSmash.encounterTable(synthCart, 70)
T.same({RockSmash.rollEncounter(synthCart, e70, nil, 0, seqRng({30, 1, 1}))}, {98, 15}, "rate=30 hits at 30")
T.eq(RockSmash.rollEncounter(synthCart, e70, nil, 0, seqRng({31, 1, 1})), nil, "rate=30 misses at 31")
for _, ab in ipairs({71, 99, 35}) do -- Arena Trap, No Guard, Illuminate
  T.same({RockSmash.rollEncounter(synthCart, e70, {ability = ab}, 0, seqRng({60, 1, 1}))}, {98, 15},
    "ability " .. ab .. " doubles encounter rate 30 -> 60")
  T.eq(RockSmash.rollEncounter(synthCart, e70, {ability = ab}, 0, seqRng({61, 1, 1})), nil,
    "ability " .. ab .. " misses at 61")
end
for _, ab in ipairs({73, 95, 1}) do -- White Smoke, Quick Feet, Stench
  T.same({RockSmash.rollEncounter(synthCart, e70, {ability = ab}, 0, seqRng({15, 1, 1}))}, {98, 15},
    "ability " .. ab .. " halves encounter rate 30 -> 15")
  T.eq(RockSmash.rollEncounter(synthCart, e70, {ability = ab}, 0, seqRng({16, 1, 1})), nil,
    "ability " .. ab .. " misses at 16")
end
T.eq(RockSmash.rollEncounter(synthCart, e70, {ability = 81}, 5, seqRng({16, 1, 1})), nil,
  "Snow Cloak halves encounter rate in snow (weather=5)")
T.same({RockSmash.rollEncounter(synthCart, e70, {ability = 81}, 0, seqRng({30, 1, 1}))}, {98, 15},
  "Snow Cloak does not reduce rate in clear weather")

-- 80/20 slot split.
T.same({RockSmash.rollEncounter(synthCart, e69, nil, 0, seqRng({1, 80, 1}))}, {206, 4}, "slot roll 80 -> slot 1")
T.same({RockSmash.rollEncounter(synthCart, e69, nil, 0, seqRng({1, 81, 1}))}, {74, 8}, "slot roll 81 -> slot 2")
T.same({RockSmash.rollEncounter(synthCart, e69, nil, 0, seqRng({1, 81, 7}))}, {74, 14}, "slot 2 max level")

-- Magnet Pull (Steel) and Static (Electric) slot coercion.
T.same({RockSmash.rollEncounter(synthCart, e70, {ability = 42}, 0, seqRng({1, 1, 1, 1}))}, {81, 20},
  "Magnet Pull coerces Steel slot 2")
local e71 = RockSmash.encounterTable(synthCart, 71)
T.same({RockSmash.rollEncounter(synthCart, e71, {ability = 9}, 0, seqRng({1, 1, 1, 1}))}, {179, 10},
  "Static coerces Electric slot 2")

-- Hustle/Vital Spirit/Pressure max level + Keen Eye/Intimidate suppression.
T.same({RockSmash.rollEncounter(synthCart, e69, {ability = 55, level = 10}, 0, seqRng({1, 1, 1, 2}))}, {206, 8},
  "Hustle raises Rock Smash level to maxLevel on coin flip")
T.eq(RockSmash.rollEncounter(synthCart, e69, {ability = 51, level = 20}, 0, seqRng({1, 1, 1, 1})), nil,
  "Keen Eye suppresses low-level Rock Smash encounter on roll 1")
T.same({RockSmash.rollEncounter(synthCart, e69, {ability = 22, level = 20}, 0, seqRng({1, 1, 1, 2}))}, {206, 4},
  "Intimidate allows Rock Smash encounter on roll 2")
T.same({RockSmash.rollEncounter(synthCart, e69, {ability = 51, level = 5}, 0, seqRng({1, 1, 1, 1}))}, {206, 4},
  "Keen Eye never suppresses when lead level <= 5")

-- 5. Priority: RockSmash.check runs encounter FIRST, item SECOND; Repel does not block encounters.
local savedLand73 = Maps[73].land
local okPrio, errPrio = pcall(function()
  Maps[73].land = 69
  local g = {
    cart = synthCart,
    world = {weather = function() return 0 end},
    player = {map = 73, repel = 250, party = {{species = 206, level = 50, ability = 50}}},
  }
  -- Encounter triggers (roll 1 <= 50) -> returns found=false, item=0, species=206, level=4 (no item, Repel ignored).
  local found, item, sp, lv = RockSmash.check(g, false, seqRng({1, 1, 1}))
  T.same({found, item, sp, lv}, {false, 0, 206, 4}, "encounter wins over item drop and ignores Repel")
  -- Encounter misses (roll 51 > 50) -> falls through to Violet City item drop (roll 1 <= 50, bucket 1 -> Max Ether).
  found, item, sp, lv = RockSmash.check(g, false, seqRng({51, 1, 1}))
  T.same({found, item, sp, lv}, {true, 39, nil, nil}, "encounter miss falls through to a/2/5/3 item drop")
  -- Both miss (roll 51 > 50, roll 51 > 50) -> nothing found, no battle.
  found, item, sp, lv = RockSmash.check(g, false, seqRng({51, 51}))
  T.same({found, item, sp, lv}, {false, 0, nil, nil}, "both miss returns false, 0, nil, nil")
end)
Maps[73].land = savedLand73
assert(okPrio, errPrio)

-- 6. ROM-backed end-to-end checks on real maps, scripts, Bag, save/Continue, re-entry, and wild battle.
local romPath = os.getenv("HEARTGOLD_ROM")
if romPath and romPath ~= "" then
  local f = assert(io.open(romPath, "rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local Inventory = require("src.core.game4.Inventory")
  local Roster = require("src.core.game4.battle.Roster")
  local Profile = require("src.core.game4.Profile")
  local Run = require("tests.gen4.support.field_run")

  -- Verify real ROM a/2/5/3 and a/0/3/7 tables for open rocks and real encounter banks.
  T.same(RockSmash.itemParams(cart, 73), {odds = 50, kind = 0}, "ROM Violet City a/2/5/3")
  T.same(RockSmash.itemParams(cart, 36), {odds = 0, kind = 0}, "ROM Route 32 a/2/5/3")
  T.same(RockSmash.itemParams(cart, 7), {odds = 0, kind = 0}, "ROM Burned Tower 1F a/2/5/3")
  T.same(RockSmash.itemParams(cart, 217), {odds = 0, kind = 0}, "ROM Burned Tower B1F a/2/5/3")
  T.same(RockSmash.itemParams(cart, 113), {odds = 30, kind = 1}, "ROM Ruins of Alph a/2/5/3")
  T.same(RockSmash.itemParams(cart, 342), {odds = 25, kind = 2}, "ROM Cliff Cave a/2/5/3")

  local romBank69 = RockSmash.encounterTable(cart, 69)
  T.eq(romBank69.rate, 50, "ROM bank 69 (Dark Cave) rsRate=50")
  T.same(romBank69.slots[1], {minLevel = 4, maxLevel = 8, species = 206}, "ROM bank 69 slot 1 Dunsparce 4-8")
  T.same(romBank69.slots[2], {minLevel = 8, maxLevel = 14, species = 74}, "ROM bank 69 slot 2 Geodude 8-14")
  local romBank51 = RockSmash.encounterTable(cart, 51)
  T.eq(romBank51.rate, 30, "ROM bank 51 (Cianwood) rsRate=30")
  T.same(romBank51.slots[1], {minLevel = 15, maxLevel = 24, species = 98}, "ROM bank 51 slot 1 Krabby 15-24")
  T.same(romBank51.slots[2], {minLevel = 23, maxLevel = 28, species = 213}, "ROM bank 51 slot 2 Shuckle 23-28")

  -- All 15 Rock Smash items + HM06 have pockets, names, and Bag icons.
  local prevLove = love
  local function noop() end
  love = {
    image = {newImageData = function() return {setPixel = noop, release = noop} end},
    graphics = {newImage = function() return {setFilter = noop, setWrap = noop} end},
  }
  for _, id in ipairs({39, 28, 93, 72, 73, 75, 74, 91, 101, 103, 29, 88, 89, 100, 106, 425}) do
    T.check(Inventory.pocket(id) ~= nil, "item " .. id .. " has valid pocket")
    T.check(Inventory.name(cart, id) ~= nil, "item " .. id .. " has name")
    T.check(Inventory.icon(cart, id) ~= nil, "item " .. id .. " has Bag icon")
  end
  love = prevLove

  -- HM06 (425 -> move 249) teaching compatibility, reuse, and HM move lock.
  T.check(not Inventory.canTeach(cart, 425, {species = 155, moves = {33}}), "Cyndaquil cannot learn HM06")
  T.check(Inventory.canTeach(cart, 425, {species = 156, moves = {33}}), "Quilava can learn HM06")
  T.check(Inventory.canTeach(cart, 425, {species = 95, moves = {33}}), "Onix can learn HM06")
  T.check(Inventory.locked(249), "Rock Smash (249) is HM-locked")

  local save = require("tests.gen4.support.route33_save")
  local function freshPlayer(opts)
    opts = opts or {}
    local p = save(0, 155)
    p.map, p.x, p.z, p.dir = opts.map or 73, opts.x or 503, opts.z or 262, opts.dir or "up"
    p.party = {{
      species = opts.species or 156, level = opts.level or 20,
      moves = opts.moves or {33}, pp = {}, pid = 0, isStarter = true,
    }}
    if opts.badge == false then p.badges, p.badgeSet = 0, {} end
    Profile.prepare(p)
    Roster.prepare(cart, p)
    if opts.hm06 ~= false then Inventory.add(p, 425, 1) end
    return p
  end

  -- Teach HM06 via Bag UI (pocket 4 -> Use -> Yes -> pick Quilava): stays in Bag and cannot be forgotten.
  local Bag = require("src.core.game4.Bag")
  local prevLoveBag = love
  local function dummyObj()
    return {setFilter = noop, setWrap = noop, setPixel = noop, release = noop,
      setTexture = noop, send = noop}
  end
  love = {
    image = {newImageData = dummyObj},
    graphics = {
      newShader = dummyObj, newImage = dummyObj, newMesh = dummyObj, newQuad = dummyObj,
      push = noop, pop = noop, draw = noop, setColor = noop, clear = noop,
      setDepthMode = noop, setShader = noop, getColor = function() return 1, 1, 1, 1 end,
    },
  }
  local tp = freshPlayer({moves = {33, 43, 52}})
  local bag = Bag.new(cart, tp, noop)
  require("src.core.Input"):init()
  bag.game = {cart=cart, player=tp, audio={}}
  tp.settings = {2}
  bag:select(4)
  for idx, itemId in ipairs(bag.items) do
    if itemId == 425 then bag.selection = idx; break end
  end
  T.eq(bag.items[bag.selection], 425, "HM06 is listed in Bag pocket 4")
  -- The machine starts, says what it holds and asks. Then the first in the party learns it.
  for _, key in ipairs({"z", "z", "z", "z", "z", "z"}) do bag:keypressed(key) end
  for _ = 1, 400 do
    if bag.party then
      if bag.party.errand and bag.party.errand.tick % 20 == 0 then bag:keypressed("z") end
      bag:update(1/60)
    end
  end
  love = prevLoveBag
  T.eq(Inventory.count(tp, 425), 1, "HM06 is not consumed when taught via Bag")
  T.eq(tp.party[1].moves[4], 249, "Quilava learned move 249 (Rock Smash) via Bag")
  T.check(not Roster.replace(cart, tp.party[1], 4, 98), "Rock Smash cannot be forgotten")

  -- Gate 1: No Rock Smash move -> refused (211/4), rock stays intact.
  local rNoMove = Run.new(cart, freshPlayer({moves = {33}}), {random = seqRng({1, 1})})
  rNoMove:talk("up")
  T.check(rNoMove.messages["211/4"] ~= nil, "without move 249, rock shows 211/4")
  T.eq(rNoMove.p.flags["16"], nil, "without move 249, rock flag 16 stays unset")
  T.check(not rNoMove.w:canStand(73, 503, 261), "unbroken rock still blocks tile (503,261)")

  -- Gate 2: Has Rock Smash move, no Zephyr Badge -> refused (211/4), rock stays intact.
  local rNoBadge = Run.new(cart, freshPlayer({moves = {33, 249}, badge = false}), {random = seqRng({1, 1})})
  rNoBadge:talk("up")
  T.check(rNoBadge.messages["211/4"] ~= nil, "without Zephyr Badge, rock shows 211/4")
  T.eq(rNoBadge.p.flags["16"], nil, "without Zephyr Badge, rock flag 16 stays unset")

  -- Gate 3: Has move + badge, chooses No -> rock stays intact, no item.
  local rDecline = Run.new(cart, freshPlayer({moves = {33, 249}}), {random = seqRng({1, 1})})
  rDecline.refuse[10001] = true
  rDecline:talk("up")
  T.check(rDecline.messages["211/3"] ~= nil, "prompt 211/3 shown")
  T.eq(rDecline.messages["211/5"], nil, "declining skips Rock Smash use")
  T.eq(rDecline.p.flags["16"], nil, "declining leaves rock intact")
  T.eq(Inventory.count(rDecline.p, 39), 0, "declining gives no item")

  -- Real Violet City rock (map 73, obj 9 at (503,261)): reward drop succeeds (Max Ether).
  local rItem = Run.new(cart, freshPlayer({moves = {33, 249}}), {random = seqRng({1, 1})})
  rItem:talk("up")
  T.check(rItem.messages["211/3"] ~= nil, "Violet rock prompt 211/3")
  T.check(rItem.messages["211/5"] ~= nil, "Violet rock used message 211/5")
  T.check(rItem.messages["211/6"] ~= nil, "Violet rock found item message 211/6")
  T.check(rItem.sounds[1609], "Rock Smash sound effect 1609 played")
  T.eq(rItem.p.flags["16"], true, "Violet rock flag 16 set")
  T.check(rItem.w:object(73, 9).hidden, "Violet rock object hidden")
  T.check(rItem.w:canStand(73, 503, 261), "broken rock tile (503,261) becomes walkable")
  T.eq(Inventory.count(rItem.p, 39), 1, "Violet rock drop added Max Ether (39) to Bag")
  T.eq(rItem.ev.wild, nil, "no wild battle queued on item drop")

  -- Real Violet City rock: valid no-reward roll (miss 50% odds at 51).
  local rMiss = Run.new(cart, freshPlayer({moves = {33, 249}}), {random = seqRng({51})})
  rMiss:talk("up")
  T.check(rMiss.messages["211/5"] ~= nil, "miss still uses Rock Smash")
  T.eq(rMiss.messages["211/6"], nil, "miss shows no item message")
  T.eq(rMiss.p.flags["16"], true, "miss still breaks rock")
  for _, id in ipairs(RockSmash.items[0]) do
    T.eq(Inventory.count(rMiss.p, id), 0, "miss adds no item " .. id)
  end

  -- Real Violet City rock: full Bag (999 of rolled item) runs std_bag_is_full (40/27), rock stays broken.
  local fullP = freshPlayer({moves = {33, 249}})
  Inventory.add(fullP, 39, 999)
  local rFull = Run.new(cart, fullP, {random = seqRng({1, 1})})
  rFull:talk("up")
  T.check(rFull.messages["211/6"] ~= nil, "full Bag still announces found item (211/6)")
  T.check(rFull.messages["40/27"] ~= nil, "full Bag shows std_bag_is_full (40/27)")
  T.eq(Inventory.count(rFull.p, 39), 999, "full Bag count stays capped at 999")
  T.eq(rFull.p.flags["16"], true, "full Bag leaves rock broken")

  -- Real Violet City rock: Save & Continue keeps rock broken and reward intact; map re-entry respawns rock.
  local rReload = Run.new(cart, freshPlayer({moves = {33, 249}}), {random = seqRng({50, 96})})
  rReload:talk("up")
  T.eq(Inventory.count(rReload.p, 91), 1, "boundary roll 50/96 grants Star Piece (91)")
  T.eq(rReload.p.flags["16"], true, "rock broken before save")
  local saved = rReload:save()
  T.check(rReload:continue(saved), "Save & Continue round-trip passes cleanly")
  T.eq(Inventory.count(rReload.p, 91), 1, "Star Piece persists after Continue")
  T.eq(Inventory.count(rReload.p, 425), 1, "HM06 persists after Continue")
  T.eq(rReload.p.flags["16"], true, "broken rock flag 16 persists across Continue")
  T.check(rReload.w:object(73, 9).hidden, "broken rock stays hidden across Continue")

  -- Leave Violet City into Violet Pokemon Center (158) and re-enter Violet City (73) -> rock respawns.
  rReload:walk(158, 8, 13) -- enter Violet Pokemon Center -> map 158
  T.eq(rReload.p.map, 158, "entered Violet Pokemon Center (map 158)")
  rReload:walk(73, 503, 262) -- walk back out to Violet City rock
  T.eq(rReload.p.map, 73, "re-entered Violet City (map 73)")
  T.eq(rReload.p.flags["16"], nil, "temp flag 16 cleared on map re-entry")
  T.check(not rReload.w:object(73, 9).hidden, "Violet rock respawned after map re-entry")
  T.check(not rReload.w:canStand(73, 503, 261), "respawned rock blocks tile again")
  -- Smash respawned rock for a second reward.
  rReload.w.random = seqRng({1, 26}) -- Revive (28)
  rReload:talk("up")
  T.eq(Inventory.count(rReload.p, 28), 1, "respawned Violet rock can be smashed again for Revive (28)")

  -- Real open maps with odds=0: Route 32 (36) and Burned Tower 1F (7) break cleanly with no item.
  local r32 = Run.new(cart, freshPlayer({map = 36, x = 470, z = 439, dir = "right", moves = {33, 249}}),
    {random = seqRng({1, 1})})
  r32:talk("right")
  T.eq(r32.p.flags["16"], true, "Route 32 rock breaks")
  T.eq(r32.messages["211/6"], nil, "Route 32 (odds=0) drops no item")

  local rBT = Run.new(cart, freshPlayer({map = 7, x = 6, z = 22, dir = "left", moves = {33, 249}}),
    {random = seqRng({1, 1})})
  rBT:talk("left")
  T.eq(rBT.p.flags["16"], true, "Burned Tower 1F rock breaks")
  T.eq(rBT.messages["211/6"], nil, "Burned Tower 1F (odds=0) drops no item")

  -- Real Rock Smash encounter end-to-end through op 753 -> Events:update -> Game4:startBattle
  -- using real ROM bank 69 (Dark Cave: Dunsparce 4-8 / Geodude 8-14, rate=50) on Violet City's real rock.
  -- (No currently-open map in Maps.lua has a/0/3/7 rsRate > 0.)
  local origLand = Maps[73].land
  local okEnc, errEnc = pcall(function()
    Maps[73].land = 69
    local ep = freshPlayer({moves = {33, 249}})
    ep.repel = 200 -- Repel must NOT suppress Rock Smash encounters
    local rEnc = Run.new(cart, ep, {random = seqRng({1, 1, 1})})
    local started, battleResult
    function rEnc.game.startBattle(_, species, level)
      started = {species, level}
      -- Run an actual wild Encounter battle instance with the rolled species/level through KO to field return.
      local Battle = require("src.core.game4.battle.Encounter")
      local battle = Battle.new(cart, ep, species, level)
      battle.random = seqRng({1, 1, 1, 1})
      T.eq(battle.foe.species, species, "wild battle foe species matches Rock Smash roll")
      T.eq(battle.foe.level, level, "wild battle foe level matches Rock Smash roll")
      T.check(not battle.trainer, "Rock Smash starts a wild battle")
      battle:_act(battle.ally.moves[1]) -- Lv 20 Quilava Tackle vs Lv 4 Dunsparce
      for _ = 1, 80 do
        if battle.phase == "done" then break end
        battle:_advance()
      end
      battleResult = battle.result
      T.eq(battle.result, "won", "wild Rock Smash encounter resolves cleanly to win")
    end
    rEnc:talk("up")
    T.same(started, {206, 4}, "op 753 starts real wild Rock Smash encounter (Dunsparce Lv 4) despite Repel")
    T.eq(battleResult, "won", "wild Rock Smash encounter battle completes and returns to field")
    T.eq(rEnc.messages["211/6"], nil, "encounter suppresses item drop on Violet City")
    T.eq(Inventory.count(rEnc.p, 39), 0, "no item added when encounter triggers")
    T.eq(rEnc.p.flags["16"], true, "rock stays broken after encounter")

    -- Encounter miss on the same rock falls through to Violet City's real a/2/5/3 item drop.
    local rFall = Run.new(cart, freshPlayer({moves = {33, 249}}), {random = seqRng({51, 1, 46})})
    local fallBattle
    function rFall.game.startBattle(_, species, level) fallBattle = {species, level} end
    rFall:talk("up")
    T.eq(fallBattle, nil, "encounter miss starts no wild battle")
    T.eq(Inventory.count(rFall.p, 93), 1, "encounter miss falls through to Heart Scale (93)")
  end)
  Maps[73].land = origLand
  assert(okEnc, errEnc)
end

T.finish()
