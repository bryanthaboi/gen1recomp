-- luajit tests/gen4/headbutt_test.lua
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/headbutt_test.lua
local T = require("tests.harness").suite("HeartGold Headbutt")
local Headbutt = require("src.core.game4.field.Headbutt")

local function u16(n)
  n = n < 0 and n + 65536 or n
  return string.char(n % 256, math.floor(n / 256))
end

local function makeHeadbuttRecord(reg, sec, common, rare, secret, coords)
  local parts = {u16(reg), u16(sec)}
  local function addPool(pool)
    for i = 1, 6 do
      local e = pool and pool[i] or {0, 0, 0}
      parts[#parts + 1] = u16(e[1]) .. string.char(e[2], e[3])
    end
  end
  addPool(common)
  addPool(rare)
  addPool(secret)
  local total = (reg + sec) * 6
  for i = 1, total do
    local c = coords[i] or {-1, -1}
    parts[#parts + 1] = u16(c[1]) .. u16(c[2])
  end
  return table.concat(parts)
end

-- Synthetic cart with personal types/abilities and synthetic Headbutt records.
local fakePersonal = {
  [10]  = {6, 6, 19, 0},   -- Bug (Caterpie)
  [21]  = {0, 2, 51, 0},   -- Normal/Flying (Keen Eye)
  [81]  = {13, 8, 42, 5},  -- Electric/Steel (Magnet Pull)
  [102] = {12, 14, 34, 0}, -- Grass/Psychic
  [163] = {0, 2, 15, 51},  -- Normal/Flying (Insomnia / Keen Eye)
  [179] = {13, 13, 9, 0},  -- Electric (Static)
  [190] = {0, 0, 50, 53},  -- Normal
  [204] = {6, 6, 5, 0},    -- Bug
  [214] = {6, 1, 68, 62},  -- Bug/Fighting
  [276] = {0, 2, 62, 0},   -- Normal/Flying
}
local function personalBytes(sp)
  local p = fakePersonal[sp] or {0, 0, 0, 0}
  local b = {}
  for i = 1, 44 do b[i] = 0 end
  b[7], b[8], b[23], b[24] = p[1], p[2], p[3], p[4]
  return string.char(unpack(b))
end

-- Build 5 maps exercising LUT sizes 1, 2, 3, 4, 5+ and secret trees.
local commonPool = {{163, 2, 3}, {204, 4, 6}, {102, 5, 5}, {81, 6, 8}, {179, 7, 9}, {214, 10, 12}}
local rarePool   = {{190, 4, 5}, {190, 4, 5}, {190, 4, 5}, {190, 4, 5}, {190, 4, 5}, {214, 6, 8}}
local secretPool = {{276, 18, 20}, {276, 18, 20}, {276, 18, 20}, {276, 18, 20}, {276, 18, 20}, {276, 21, 25}}

local function synthCart()
  local records = {}
  for count = 1, 5 do
    local coords = {}
    for t = 0, count - 1 do
      coords[t * 6 + 1] = {10 + t, 20}
      coords[t * 6 + 2] = {10 + t, 21}
    end
    local sec = count == 5 and 1 or 0
    if sec == 1 then
      coords[count * 6 + 1] = {50, 60}
    end
    records[count] = makeHeadbuttRecord(count, sec, commonPool, rarePool, secretPool, coords)
  end
  records[99] = u16(0) .. u16(0)
  return {
    member = function(_, path, id)
      if path == "a/0/0/2" then return personalBytes(id) end
      if path == "a/2/5/2" then return assert(records[id], "missing map " .. tostring(id)) end
      error("unexpected path " .. tostring(path))
    end,
  }
end

local cart = synthCart()
T.eq(Headbutt.table(cart, 99), nil, "empty map record returns nil")
T.eq(Headbutt.table(cart, 999), nil, "missing map record returns nil")

-- Verify LUT1..LUT5Plus against src/field/headbutt.c for key trainerId % 10 digits.
local d1 = assert(Headbutt.table(cart, 1))
T.eq(Headbutt.treeType(d1, 10, 10, 20), "common", "LUT1 digit 0 -> common")
T.eq(Headbutt.treeType(d1, 11, 10, 21), "rare", "LUT1 digit 1 -> rare (second tree tile)")
T.eq(Headbutt.treeType(d1, 10, 99, 99), nil, "coord outside table -> nil")
T.eq(Headbutt.treeType(d1, 10, -1, -1), nil, "padding (-1,-1) never matches")

local d2 = assert(Headbutt.table(cart, 2))
T.same({Headbutt.treeType(d2, 0, 10, 20), Headbutt.treeType(d2, 0, 11, 20)}, {"common", "rare"}, "LUT2 digit 0")
T.same({Headbutt.treeType(d2, 1, 10, 20), Headbutt.treeType(d2, 1, 11, 20)}, {"rare", "common"}, "LUT2 digit 1")

local d3 = assert(Headbutt.table(cart, 3))
T.same({Headbutt.treeType(d3, 0, 10, 20), Headbutt.treeType(d3, 0, 11, 20), Headbutt.treeType(d3, 0, 12, 20)},
  {"common", "rare", nil}, "LUT3 digit 0 has empty third tree")
T.same({Headbutt.treeType(d3, 4, 10, 20), Headbutt.treeType(d3, 4, 11, 20), Headbutt.treeType(d3, 4, 12, 20)},
  {nil, "common", "rare"}, "LUT3 digit 4 has empty first tree")

local d4 = assert(Headbutt.table(cart, 4))
T.same({Headbutt.treeType(d4, 0, 10, 20), Headbutt.treeType(d4, 0, 11, 20),
        Headbutt.treeType(d4, 0, 12, 20), Headbutt.treeType(d4, 0, 13, 20)},
  {nil, "common", "common", "rare"}, "LUT4 digit 0")
T.same({Headbutt.treeType(d4, 4, 10, 20), Headbutt.treeType(d4, 4, 11, 20),
        Headbutt.treeType(d4, 4, 12, 20), Headbutt.treeType(d4, 4, 13, 20)},
  {"common", "common", "rare", "rare"}, "LUT4 digit 4 (no empty trees)")

local d5 = assert(Headbutt.table(cart, 5))
T.same({Headbutt.treeType(d5, 0, 10, 20), Headbutt.treeType(d5, 0, 11, 20),
        Headbutt.treeType(d5, 0, 12, 20), Headbutt.treeType(d5, 0, 13, 20),
        Headbutt.treeType(d5, 0, 14, 20)},
  {nil, "common", "common", "rare", "rare"}, "LUT5Plus digit 0")
T.eq(Headbutt.treeType(d5, 0, 50, 60), "secret", "secret tree returns secret pool regardless of trainerId")

-- Slot probability thresholds: 50/15/15/10/5/5.
local function seqRng(vals)
  local i = 0
  return function() i = i + 1; return vals[i] or 1 end
end
for _, case in ipairs({
  {1, 163, 2}, {50, 163, 2},
  {51, 204, 4}, {65, 204, 4},
  {66, 102, 5}, {80, 102, 5},
  {81, 81, 6}, {90, 81, 6},
  {91, 179, 7}, {95, 179, 7},
  {96, 214, 10}, {100, 214, 10},
}) do
  local sp, lv = Headbutt.roll(cart, d5.common, nil, seqRng({case[1], 1}))
  T.same({sp, lv}, {case[2], case[3]}, "slot threshold roll=" .. case[1])
end

-- Level range max roll + Hustle/Vital Spirit/Pressure max level boost.
local spMax, lvMax = Headbutt.roll(cart, d5.common, nil, seqRng({96, 3}))
T.same({spMax, lvMax}, {214, 12}, "max level within slot range")
local spBoost, lvBoost = Headbutt.roll(cart, d5.common, {level = 10, ability = 55}, seqRng({96, 1, 2}))
T.same({spBoost, lvBoost}, {214, 12}, "Hustle raises Headbutt level to maxLevel on coin flip")

-- Magnet Pull (42) attracts Steel slot (81); Static (9) attracts Electric slots (81, 179).
local spSteel = Headbutt.roll(cart, d5.common, {level = 10, ability = 42}, seqRng({1, 1, 1}))
T.eq(spSteel, 81, "Magnet Pull coerces Steel slot")
local spElec = Headbutt.roll(cart, d5.common, {level = 10, ability = 9}, seqRng({1, 2, 1}))
T.eq(spElec, 179, "Static coerces Electric slot")

-- Keen Eye (51) / Intimidate (22) suppresses encounters <= lead.level - 5 half the time.
local spSup = Headbutt.roll(cart, d5.common, {level = 20, ability = 51}, seqRng({1, 1, 1}))
T.eq(spSup, nil, "Keen Eye suppresses low-level Headbutt encounter on roll 1")
local spKeep = Headbutt.roll(cart, d5.common, {level = 20, ability = 22}, seqRng({1, 1, 2}))
T.eq(spKeep, 163, "Intimidate allows Headbutt encounter on roll 2")

-- Target coordinate + follower step-past + Repel does NOT suppress Headbutt.
local game = {
  cart = cart,
  world = {headbuttTree = function(_, m, x, z) return m == 5 and x == 11 and z == 20 end},
  player = {map = 5, x = 11, z = 21, dir = "up", trainerId = 0, repel = 100,
    party = {{species = 21, level = 50, egg = true}}}, -- Egg lead ignores Keen Eye
}
T.check(Headbutt.facing(game), "Headbutt.facing detects Headbutt tile in front")
local repSp, repLv = Headbutt.encounter(game, seqRng({1, 1}))
T.same({repSp, repLv}, {163, 2}, "Repel and Egg lead do not suppress Headbutt encounter")

game.player.x, game.player.z = 11, 22
game.follower = {x = 11, z = 21, dir = "up"}
local fx, fz = Headbutt.target(game)
T.same({fx, fz}, {11, 20}, "Headbutt.target steps past follower standing in front")

-- Empty tree returns nil through Headbutt.encounter.
game.follower = nil
game.player.x, game.player.z = 10, 21 -- facing (10,20), which is TREETYPE_NONE for trainerId%10==0
T.eq(Headbutt.encounter(game, seqRng({1, 1})), nil, "TREETYPE_NONE tree yields no encounter")

-- Secret tree yields secret pool through Headbutt.encounter.
game.player.x, game.player.z = 50, 61 -- facing (50,60) secret tree
local secSp, secLv = Headbutt.encounter(game, seqRng({96, 5}))
T.same({secSp, secLv}, {276, 25}, "secret tree yields Taillow Lv25 from secret pool")

local path = os.getenv("HEARTGOLD_ROM")
if path and path ~= "" then
  local file = assert(io.open(path, "rb"))
  local rom = require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  local Maps = require("src.core.game4.Maps")
  local World = require("src.core.game4.World")
  local Game = require("src.core.Game4")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local Dialogue = require("src.core.game4.Dialogue")
  local SaveSerializer = require("src.core.SaveSerializer")
  local world = World.new(rom)

  local first = require("tests.gen4.support.regions").first

  -- 1. Validate every open map with Headbutt trees in IPKE a/2/5/2.
  local expectedMaps = {33, 34, 35, 36, 37, 38, 39, 40, 41, 60, 67, 73, 74, 78, 96, 117}
  local foundMaps = {}
  -- The numbers are those of the first maps. Opening more changes nothing here.
  local validCoords, mismatched = 0, 0
  for id in pairs(Maps) do
    if type(id) == "number" then
      local tbl = Headbutt.table(rom, id)
      if tbl then
        if first(id) then foundMaps[#foundMaps + 1] = id end
        for _, c in ipairs(tbl.coords) do
          if c.x >= 0 and c.z >= 0 then
            if first(id) then
              validCoords = validCoords + 1
              if not world:headbuttTree(id, c.x, c.z) then mismatched = mismatched + 1 end
            end
          end
        end
        for _, poolName in ipairs({"common", "rare"}) do
          for i = 1, 6 do
            local e = tbl[poolName][i]
            T.check(e.species > 0 and e.minLevel > 0 and e.maxLevel >= e.minLevel,
              ("map %d %s slot %d valid"):format(id, poolName, i))
          end
        end
      end
    end
  end
  table.sort(foundMaps)
  T.same(foundMaps, expectedMaps, "the 16 first maps with Headbutt trees found in a/2/5/2")
  T.eq(validCoords, 851, "851 valid Headbutt tree tiles across these 16 maps")
  -- Route 35's table names two tiles of plain grass as well, (378,266) and (379,266).
  T.eq(mismatched, 2, "every other a/2/5/2 tree tile matches World:headbuttTree")
  for _, noTreeMap in ipairs({7, 76, 99, 177, 180, 217}) do
    T.eq(Headbutt.table(rom, noTreeMap), nil, "map " .. noTreeMap .. " has no Headbutt table")
  end

  -- Helper: find a standable tile adjacent to a tree of desired kind ("common", "rare", "secret", or false for none).
  local dirs = {{0, 1, "up"}, {0, -1, "down"}, {1, 0, "left"}, {-1, 0, "right"}}
  local function findStandTile(mapId, trainerId, wantKind)
    local tbl = assert(Headbutt.table(rom, mapId))
    for _, c in ipairs(tbl.coords) do
      if c.x >= 0 and c.z >= 0 and world:headbuttTree(mapId, c.x, c.z) then
        local k = Headbutt.treeType(tbl, trainerId, c.x, c.z)
        if (wantKind == false and k == nil) or k == wantKind then
          for _, d in ipairs(dirs) do
            local px, pz = c.x + d[1], c.z + d[2]
            if world:canStand(mapId, px, pz) then
              return px, pz, d[3], c.x, c.z
            end
          end
        end
      end
    end
  end

  -- 2. Headless Game4 + Events harness exercising tutor -> tree -> battle -> save/reload.
  local Font = require("src.core.game4.Font")
  local Hud = require("src.core.game4.Hud")
  local function makeGame(mapId, x, z, dir, trainerId, party)
    local g = Game.new()
    local log = {}
    g.cart, g.world = rom, World.new(rom)
    g.dialogue = Dialogue.new(rom)
    g.font = Font.new(rom)
    g.hud = Hud.new(rom, g.font)
    g.scene = {lifting = function() end, update = function() end}
    g.audio = {
      effect = function(_, id) log[#log + 1] = {"se", id} end,
      play = function(_, id) log[#log + 1] = {"bgm", id} end,
      fanfare = function(_, id) log[#log + 1] = {"fanfare", id} end,
      fanfarePlaying = function() return false end,
      effectPlaying = function() return false end,
      cry = function(_, id) log[#log + 1] = {"cry", id} end,
      cryPlaying = function() return false end,
      ambient = function() end,
      stopMusic = function() end,
      fadeMusic = function() return false end,
    }
    local p = Profile.new(0, "Ethan")
    Profile.prepare(p)
    p.trainerId = trainerId
    p.map, p.x, p.z, p.dir = mapId, x, z, dir
    p.starter = 158
    p.party = party
    Roster.prepare(rom, p)
    g.player = p
    g.world:setPlayer(p)
    g:place()
    g.events:update(0)
    g.events.thread = nil
    g.dialog, g.pages, g.prompt, g.fade = nil, {}, nil, nil
    return g, log
  end

  local function driveEvent(g, choices, partyChoices, listChoices)
    local ci, pi = 0, 0
    local dialogs = {}
    for _ = 1, 1200 do
      g.fade = nil
      if g.battle then return dialogs end
      if g.dialog then
        dialogs[#dialogs + 1] = g.dialog
        g.textTime = 1e7
        local no = false
        if g.prompt and not g.pages[1] then
          ci = ci + 1
          no = choices and choices[ci] == false
        end
        g:advance(no and "x" or "z")
      elseif g.menu and g.menu.thread then
        require("tests.gen4.support.move_screens")(g.menu, listChoices)
      elseif g.menu then
        pi = pi + 1
        local pick = partyChoices and partyChoices[pi]
        local menu = g.menu
        if pick then menu.onTarget(pick) else menu.onClose() end
      else
        g.events:update(1)
      end
      if not g.events.thread and not g.dialog and not g.menu then
        return dialogs
      end
    end
    error("event script did not finish")
  end

  -- 2a. Ilex Forest Headbutt Move Tutor (actor 1 at 36,37, script 3).
  do
    -- Eligible Pokémon (Totodile with 2 moves) learns Headbutt (29); Caterpie (10) & Egg refused!
    local g = makeGame(117, 36, 38, "up", 10, {
      {species = 158, level = 15, moves = {10, 55}, isStarter = true},
      {species = 10,  level = 5,  moves = {33, 81}}, -- Caterpie cannot learn Headbutt
      {species = 175, level = 1,  egg = true},       -- Egg cannot learn Headbutt
    })
    -- Decline tutor first -> party unchanged.
    local tutor
    for _, o in ipairs(g.world:objects(117)) do if o.id == 1 then tutor = o end end
    T.check(tutor ~= nil, "Ilex Forest Headbutt tutor actor present")
    g.events:begin(tutor.script, tutor)
    driveEvent(g, {false})
    T.same(g.player.party[1].moves, {10, 55}, "declining Headbutt tutor leaves moves unchanged")

    -- Try Egg (slot 3), then Caterpie (slot 2), then cancel (nil) -> neither learns Headbutt.
    g.events:begin(tutor.script, tutor)
    driveEvent(g, {true}, {3, 2, nil})
    T.same(g.player.party[2].moves, {33, 81}, "incompatible Caterpie refused by Headbutt tutor")
    T.check(not (g.player.party[3].moves and g.player.party[3].moves[1] == 29), "Egg refused by Headbutt tutor")

    -- Teach Totodile (slot 1) -> learns move 29 (Headbutt) with 15 PP!
    g.events:begin(tutor.script, tutor)
    driveEvent(g, {true}, {1})
    T.same(g.player.party[1].moves, {10, 55, 29}, "Totodile learns Headbutt (29) from Ilex tutor")
    T.eq(g.player.party[1].pp["29"], 15, "Headbutt starts with full 15 PP")

    -- Teaching a 4-move Pokémon forgets a non-HM move and preserves Cut (15).
    local g4 = makeGame(117, 36, 38, "up", 10, {
      {species = 158, level = 15, moves = {15, 10, 43, 55}, isStarter = true},
    })
    g4.events:begin(tutor.script, tutor)
    driveEvent(g4, {true, true, true}, {1}, {"z", "down", "z", "z"}) -- Cut (15) is refused, then Scratch (10) goes
    T.same(g4.player.party[1].moves, {15, 29, 43, 55}, "4-move tutor replaces first non-HM move and keeps Cut (15)")

    -- 2b. Negative tree cases: no Headbutt user, Egg-only Headbutt, decline, incompatible tile, empty tree.
    local sx, sz, sdir = findStandTile(74, 10, "common")
    T.check(sx ~= nil, "Azalea Town has a reachable common Headbutt tree")

    -- Party without Headbutt user: message shown, no shake, no battle.
    local gNo, logNo = makeGame(74, sx, sz, sdir, 10, {{species = 158, level = 15, moves = {10, 55}, isStarter = true}})
    gNo.events:talk()
    T.eq(gNo.events.id, 10014, "facing Headbutt tree opens std_field_headbutt (10014)")
    local noMsgs = driveEvent(gNo)
    T.check(#noMsgs >= 1 and gNo.battle == nil, "no Headbutt user shows notice and starts no battle")
    local shook = false
    for _, ev in ipairs(logNo) do if ev[1] == "se" and ev[2] == 2302 then shook = true end end
    T.check(not shook, "tree does not shake without a Headbutt user")

    -- Only an Egg has move 29 -> rejected by op 141 member() check, no battle.
    local gEgg = makeGame(74, sx, sz, sdir, 10, {
      {species = 158, level = 15, moves = {10, 55}, isStarter = true},
      {species = 175, level = 1, moves = {29}, egg = true},
    })
    gEgg.events:talk()
    driveEvent(gEgg)
    T.eq(gEgg.battle, nil, "Egg knowing Headbutt cannot shake a tree")

    -- Decline prompt ("No") -> no battle, returns cleanly.
    local gDec = makeGame(74, sx, sz, sdir, 10, {{species = 158, level = 15, moves = {10, 55, 29}, isStarter = true}})
    gDec.events:talk()
    driveEvent(gDec, {false})
    T.eq(gDec.battle, nil, "declining Headbutt prompt starts no battle")

    -- Non-Headbutt tile (ordinary street in Azalea facing open ground) -> no script triggered.
    local gPlain = makeGame(74, sx, sz, sdir == "up" and "down" or "up", 10,
      {{species = 158, level = 15, moves = {10, 55, 29}, isStarter = true}})
    if not Headbutt.facing(gPlain) then
      gPlain.events:talk()
      T.eq(gPlain.events.thread, nil, "non-Headbutt tile does not trigger std_field_headbutt")
    end

    -- Empty tree (TREETYPE_NONE for trainerId 10) -> shakes (SE 2302), returns cleanly with no battle!
    local ex, ez, edir = findStandTile(74, 10, false)
    T.check(ex ~= nil, "Azalea Town has a reachable empty (TREETYPE_NONE) Headbutt tree")
    local gEmpty, logEmpty = makeGame(74, ex, ez, edir, 10, {{species = 158, level = 15, moves = {29}, isStarter = true}})
    gEmpty.events:talk()
    driveEvent(gEmpty, {true})
    T.eq(gEmpty.battle, nil, "empty Headbutt tree returns to field with no battle")
    local emptyShook = false
    for _, ev in ipairs(logEmpty) do if ev[1] == "se" and ev[2] == 2302 then emptyShook = true end end
    T.check(emptyShook, "empty Headbutt tree still plays shake effect (SE 2302)")

    -- 2c. Positive Headbutt encounters across Azalea (Heracross/Aipom/Spearow), Ilex (Pineco/Noctowl),
    -- and Cherrygrove Secret Tree (Taillow!) — proving real a/2/5/2 pools, NOT land encounters!
    local gAz = makeGame(74, sx, sz, sdir, 10, {
      {species = 158, level = 15, moves = {10, 55, 29}, isStarter = true},
    })
    gAz.player.inventory = {["4"] = 5}
    -- Roll 55 -> slot 2 on Azalea common pool = Heracross (214, Lv 3..5)!
    gAz.world.random = seqRng({55, 3})
    gAz.events:talk()
    driveEvent(gAz, {true})
    T.check(gAz.battle ~= nil, "Azalea Headbutt tree starts wild battle")
    T.eq(gAz.battle.foe.species, 214, "Azalea common slot 2 spawns Heracross (214), not generic land")
    T.eq(gAz.battle.foe.level, 5, "Heracross level matches Headbutt slot max (5)")
    -- Catch Heracross and return to field!
    gAz.battle.transition = nil
    gAz.battle.anim = nil
    gAz.battle.printer = nil
    gAz.battle.phase = "choose"
    gAz.battle.random = function() return 1 end
    T.check(gAz.battle:useItem(4), "throw Poké Ball at Headbutt Heracross")
    for _ = 1, 200 do
      if not gAz.battle then break end
      gAz.battle:update(1)
    end
    -- Finish capture flow (Dex/nickname skipped in headless Game4 without UI) or verify caught party entry.
    T.eq(gAz.player.party[2] and gAz.player.party[2].species, 214, "caught Headbutt Heracross joins party")

    -- Save & reload via SaveSerializer -> learned Headbutt + caught Heracross persist and work post-reload!
    local encoded = assert(SaveSerializer.encode(gAz.player))
    local reloaded = assert(SaveSerializer.decode(encoded))
    Profile.prepare(reloaded)
    Roster.prepare(rom, reloaded)
    T.same(reloaded.party[1].moves, {10, 55, 29}, "Headbutt move survives save/reload")
    T.eq(reloaded.party[2].species, 214, "caught Headbutt Heracross survives save/reload")

    -- After reload, use Headbutt on Cherrygrove Secret Tree -> spawns Taillow (276)!
    local cx, cz, cdir = findStandTile(67, reloaded.trainerId, "secret")
    T.check(cx ~= nil, "Cherrygrove has a reachable secret Headbutt tree")
    local gSec = makeGame(67, cx, cz, cdir, reloaded.trainerId, reloaded.party)
    gSec.world.random = seqRng({96, 5}) -- slot 6 secret = Taillow Lv 21..25
    gSec.events:talk()
    driveEvent(gSec, {true})
    T.check(gSec.battle ~= nil, "secret tree starts wild battle after reload")
    T.eq(gSec.battle.foe.species, 276, "Cherrygrove secret tree spawns Taillow (276)")
    T.eq(gSec.battle.foe.level, 25, "Cherrygrove secret Taillow level 25")
    -- Flee battle and confirm clean return to field!
    gSec.battle.onEnd("fled")
    T.eq(gSec.battle, nil, "fleeing Headbutt battle returns cleanly to field")

    -- Ilex Forest rare tree -> spawns Pineco (204) from Ilex rare pool, win battle and return to field!
    local ix, iz, idir = findStandTile(117, 10, "rare")
    T.check(ix ~= nil, "Ilex Forest has a reachable rare Headbutt tree")
    local gIlex, logIlex = makeGame(117, ix, iz, idir, 10, reloaded.party)
    gIlex.world.random = seqRng({55, 2}) -- slot 2 rare Ilex = Pineco (204, Lv 6..8)
    gIlex.events:talk()
    driveEvent(gIlex, {true})
    T.check(gIlex.battle ~= nil, "Ilex Forest rare Headbutt tree starts wild battle")
    T.eq(gIlex.battle.foe.species, 204, "Ilex rare slot 2 spawns Pineco (204)")
    T.eq(gIlex.battle.foe.level, 7, "Ilex rare Pineco level 7")
    local winsBefore = gIlex.player.wins
    local Rules = require("src.core.game4.battle.Rules")
    gIlex.battle.transition, gIlex.battle.anim, gIlex.battle.printer = nil, nil, nil
    gIlex.battle.phase = "choose"
    gIlex.battle.foe.hp = 1
    gIlex.battle.foe.moves = {Rules.move(rom, 33, gIlex.battle.foe.pp)}
    gIlex.battle.random = function(n) return math.ceil(n / 2) end
    gIlex.battle:keypressed("z"); gIlex.battle:keypressed("z"); gIlex.battle:keypressed("z")
    for _ = 1, 200 do
      if not gIlex.battle then break end
      gIlex.battle:update(1)
    end
    T.eq(gIlex.battle, nil, "winning Headbutt battle returns cleanly to field")
    T.eq(gIlex.player.wins, winsBefore + 1, "winning Headbutt battle increments wins")
    local restoredBgm = false
    for _, ev in ipairs(logIlex) do if ev[1] == "bgm" and ev[2] == 117 then restoredBgm = true end end
    T.check(restoredBgm, "map music restored after winning Headbutt battle")

    -- Route 33 (4 trees -> LUT4) and Route 34 (15 trees -> LUT5+) also yield real Headbutt pools.
    local r33x, r33z, r33d = findStandTile(37, 10, "common")
    T.check(r33x ~= nil, "Route 33 has a reachable common Headbutt tree (LUT4)")
    local g33 = makeGame(37, r33x, r33z, r33d, 10, reloaded.party)
    g33.world.random = seqRng({70, 1}) -- slot 3 Route 33 common = Heracross (214, Lv 3..5)
    g33.events:talk()
    driveEvent(g33, {true})
    T.eq(g33.battle and g33.battle.foe.species, 214, "Route 33 Headbutt spawns Heracross (214)")

    local r34x, r34z, r34d = findStandTile(38, 10, "rare")
    T.check(r34x ~= nil, "Route 34 has a reachable rare Headbutt tree (LUT5+)")
    local g34 = makeGame(38, r34x, r34z, r34d, 10, reloaded.party)
    g34.world.random = seqRng({85, 1}) -- slot 4 Route 34 rare = Exeggcute (102, Lv 11..12)
    g34.events:talk()
    driveEvent(g34, {true})
    T.eq(g34.battle and g34.battle.foe.species, 102, "Route 34 Headbutt spawns Exeggcute (102)")

    -- Newly opened Goldenrod -> Ecruteak maps: Route 35 (39), National Park (96, common + secret Cherubi),
    -- Route 36 (40), Route 37 (41), and Ecruteak City (78).
    for _, case in ipairs({
      {39, "common", {60, 1}, 204, 10, "Route 35 common tree spawns Pineco (204)"},
      {96, "secret", {96, 5}, 420, 25, "National Park secret tree spawns Cherubi (420) Lv 25"},
      {40, "rare",   {60, 1}, 167, 6,  "Route 36 rare tree spawns Spinarak (167)"},
      {41, "common", {60, 1}, 204, 12, "Route 37 common tree spawns Pineco (204)"},
      {78, "rare",   {60, 1}, 167, 15, "Ecruteak City rare tree spawns Spinarak (167)"},
    }) do
      local mid, kind, rng, wantSp, wantLv, label = unpack(case)
      local tx, tz, tdir = findStandTile(mid, 10, kind)
      T.check(tx ~= nil, "map " .. mid .. " has a reachable " .. kind .. " Headbutt tree")
      local gNew = makeGame(mid, tx, tz, tdir, 10, reloaded.party)
      gNew.world.random = seqRng(rng)
      gNew.events:talk()
      driveEvent(gNew, {true})
      T.eq(gNew.battle and gNew.battle.foe.species, wantSp, label)
      T.eq(gNew.battle and gNew.battle.foe.level, wantLv, label .. " level")
    end

    -- Incompatible trees: Ilex Cut tree (16,62) triggers Cut (10000), never Headbutt (10014);
    -- Azalea Apricorn tree triggers its Apricorn object script, never Headbutt (10014).
    local gCut = makeGame(117, 16, 63, "up", 10, reloaded.party)
    gCut.events:talk()
    T.eq(gCut.events.id, 10000, "Cut tree triggers Cut (10000), not Headbutt (10014)")

    local apri
    for _, o in ipairs(world:objects(74)) do
      if o.script == 2800 then apri = o; break end
    end
    T.check(apri ~= nil, "Azalea Apricorn tree object present")
    if apri then
      local gApri = makeGame(74, apri.x, apri.z + 1, "up", 10, reloaded.party)
      gApri.events:talk()
      T.eq(gApri.events.id, 2800, "Apricorn tree triggers Apricorn script (2800), not Headbutt (10014)")
    end

    -- Non-table Headbutt tile (solid forest model 208 or tree outside a/2/5/2) shakes cleanly with no encounter.
    local gOob = makeGame(74, 426, 466, "up", 10, reloaded.party)
    gOob.player.x, gOob.player.z, gOob.player.dir = 400, 450, "up"
    T.eq(Headbutt.encounter(gOob, seqRng({1, 1})), nil, "tree outside a/2/5/2 coords yields no encounter")
  end
end

T.finish()
