-- #2643: Public mod.world:current() and mod.world:party() reads on HeartGold.
-- Reuses the #2595 real-Loader + heartgold_session fixture (no duplicate
-- harness, public HG mod targeting remains closed). Verifies API 2 & API 3
-- parity via the real skipped sandbox entry, x/y vs x/z + elevation, party
-- names/stats/moves/PP against native Roster.mon, detached copies, Game4:save
-- preservation, unsupported-method refusals, live transition + Title slot
-- switch, a Gen 1 Red legacy control, and (when HEARTGOLD_ROM is set) a real
-- cartridge cross-check including actual field movement and lift elevation.
package.path = "./?.lua;./?/init.lua;" .. package.path

local bit = require("bit")
local T = require("tests.harness").suite("HeartGold mod world reads")
local Session = require("tests.support.heartgold_session")

local API2_ID = "hg_world_api2"
local API3_ID = "hg_world_api3"

local function manifestJson(id, api)
  return ('{"id":"%s","name":"HG World API %d","version":"1.0.0",'
    .. '"api":%d,"games":["all"],"entry":"main.lua"}'):format(id, api, api)
end

local MOD_MAIN = [[
local mod = ...
local out = mod.exports
local world = mod.world

function out.game() return mod.game end
function out.current() return world:current() end
function out.party() return world:party() end
function out.call(name, ...) return world[name](world, ...) end
if mod.supports then
  function out.supports(surface, name) return mod:supports(surface, name) end
end
]]

local function copyTable(v, seen)
  if type(v) ~= "table" then return v end
  seen = seen or {}
  if seen[v] then return seen[v] end
  local out = {}
  seen[v] = out
  for k, val in pairs(v) do out[copyTable(k, seen)] = copyTable(val, seen) end
  return out
end

local function pcallMod(label, fn, ...)
  local res = { pcall(fn, ...) }
  if not res[1] then
    T.check(false, label .. " threw: " .. tostring(res[2]))
    return false, nil
  end
  return true, res
end

-- ------- Minimal ROM-free HeartGold MAT/personal/move fixture cart
local function u16le(n) return string.char(n % 256, math.floor(n / 256) % 256) end
local function u32le(n)
  local lo = n % 65536
  local hi = math.floor(n / 65536) % 65536
  return u16le(lo) .. u16le(hi)
end

local function glyphFor(ch)
  local b = ch:byte()
  if b >= 48 and b <= 57 then return 0x121 + (b - 48) end
  if b >= 65 and b <= 90 then return 0x12b + (b - 65) end
  if b >= 97 and b <= 122 then return 0x145 + (b - 97) end
  if ch == " " then return 0x1de end
  if ch == "'" then return 0x1b3 end
  if ch == "-" then return 0x1be end
  return 0x1de
end

local function encodeMatBank(count, entries)
  local headerSize = 4 + count * 8
  local tableParts = { u16le(count), u16le(0) } -- seed=0 -> tag/mask=0
  local dataParts = {}
  local cursor = headerSize
  for index = 0, count - 1 do
    local text = entries[index]
    if text then
      local len = #text + 1
      tableParts[#tableParts + 1] = u32le(cursor) .. u32le(len)
      local codes = {}
      for i = 0, #text - 1 do
        local g = glyphFor(text:sub(i + 1, i + 1))
        local key = ((index + 1) * 596947 + i * 18749) % 65536
        codes[#codes + 1] = u16le(bit.bxor(g, key))
      end
      local endKey = ((index + 1) * 596947 + #text * 18749) % 65536
      codes[#codes + 1] = u16le(bit.bxor(0xffff, endKey))
      dataParts[#dataParts + 1] = table.concat(codes)
      cursor = cursor + len * 2
    else
      tableParts[#tableParts + 1] = u32le(0) .. u32le(0)
    end
  end
  return table.concat(tableParts) .. table.concat(dataParts)
end

local function personalRecord(hp, atk, def, spe, spa, spd, t1, t2, genderRatio, growthRate)
  return string.char(
    hp, atk, def, spe, spa, spd, t1, t2, 45, 65,
    0, 0, 0, 0, 0, 0, genderRatio or 31, 70, 20, growthRate or 0,
    1, 1, 66, 0
  )
end

local function moveRecord(category, power, moveType, acc, maxPP)
  return string.char(0, 0, category, power, moveType, acc, maxPP, 0, 0, 0, 0, 0)
end

local function makeSyntheticCart()
  local banks = {
    [237] = encodeMatBank(495, {
      [152] = "Chikorita",
      [155] = "Cyndaquil",
      [175] = "Togepi",
      [494] = "Egg",
    }),
    [750] = encodeMatBank(468, {
      [33]  = "Tackle",
      [43]  = "Leer",
      [45]  = "Growl",
      [52]  = "Ember",
      [98]  = "Quick Attack",
      [108] = "Smokescreen",
    }),
    [222] = encodeMatBank(537, {
      [221] = "King's Rock",
      [249] = "Charcoal",
    }),
    [812] = encodeMatBank(495, {}),
  }
  local speciesData = {
    [152] = personalRecord(45, 49, 65, 45, 49, 65, 12, 12, 31, 0),
    [155] = personalRecord(39, 52, 43, 65, 60, 50, 10, 10, 31, 0),
    [175] = personalRecord(35, 20, 65, 20, 40, 65, 0,  0,  31, 0),
  }
  local movesData = {
    [33]  = moveRecord(0, 35, 0,  95, 35),
    [43]  = moveRecord(2, 0,  0, 100, 30),
    [45]  = moveRecord(2, 0,  0, 100, 40),
    [52]  = moveRecord(1, 40, 10, 100, 25),
    [98]  = moveRecord(0, 40, 0, 100, 30),
    [108] = moveRecord(2, 0,  0, 100, 20),
  }
  local learnsets = {
    [152] = u16le(1 * 512 + 33) .. u16le(1 * 512 + 45) .. u16le(0xffff),
    [155] = u16le(1 * 512 + 33) .. u16le(1 * 512 + 43) .. u16le(4 * 512 + 108)
      .. u16le(10 * 512 + 52) .. u16le(13 * 512 + 98) .. u16le(0xffff),
    [175] = u16le(1 * 512 + 45) .. u16le(0xffff),
  }
  local growthParts = {}
  for lvl = 0, 100 do growthParts[#growthParts + 1] = u32le(lvl * lvl * lvl) end
  local growthTable = table.concat(growthParts)

  local cart = { archive = true }
  function cart:member(archive, index)
    if archive == "a/0/2/7" then return assert(banks[index], "missing synthetic text bank " .. tostring(index)) end
    if archive == "a/0/0/2" then return assert(speciesData[index], "missing synthetic species " .. tostring(index)) end
    if archive == "a/0/0/3" then return growthTable end
    if archive == "a/0/1/1" then return assert(movesData[index], "missing synthetic move " .. tostring(index)) end
    if archive == "a/0/3/3" then return assert(learnsets[index], "missing synthetic learnset " .. tostring(index)) end
    if archive == "a/0/1/7" then return ("\0"):rep(16) end
    error("unexpected synthetic cart member: " .. tostring(archive) .. " #" .. tostring(index))
  end
  return cart
end

local function makeSlotSave(route33, sprite, starter, opts)
  local p = route33(sprite, starter)
  for k, v in pairs(opts or {}) do p[k] = v end
  return p
end

local function attachMods(loader, g, expectPublicGate)
  local ModTargets = require("src.mods.ModTargets")
  if expectPublicGate then
    T.eq(ModTargets.eligible("heartgold"), false, "public HeartGold mod targeting remains closed")
  end
  T.eq(loader:load({}), true, "HeartGold loader finishes without errors")
  T.eq(#loader.loaded, 0, "public HeartGold gate loads zero mods")
  T.eq(next(loader.exports), nil, "public HeartGold gate produces zero exports")

  local mod2 = assert(loader.mods[API2_ID], "Loader discovered API 2 world probe")
  local mod3 = assert(loader.mods[API3_ID], "Loader discovered API 3 world probe")
  T.eq(mod2.state, "wrong_generation", "API 2 probe skipped as wrong_generation by public gate")
  T.eq(mod3.state, "wrong_generation", "API 3 probe skipped as wrong_generation by public gate")

  local ok2, err2 = pcall(loader._loadMod, loader, mod2)
  local ok3, err3 = pcall(loader._loadMod, loader, mod3)
  T.check(ok2, "API 2 skipped sandbox entry loads in isolated test: " .. tostring(err2))
  T.check(ok3, "API 3 skipped sandbox entry loads in isolated test: " .. tostring(err3))
  g.mods = loader
  return loader.exports[API2_ID], loader.exports[API3_ID]
end

-- ------- Part A: ROM-free live Game4 session + real Loader + transitions + slot switch
do
  local c = Session.start({ initialFiles = {} })
  -- Load real Roster and Inventory before requiring Title/State/SaveCheck
  -- (heartgold_session stubs them for title-only isolation tests).
  package.loaded["src.core.game4.battle.Roster"] = nil
  package.loaded["src.core.game4.Inventory"] = nil
  package.loaded["src.core.game4.Identity"] = nil
  package.loaded["src.core.game4.SaveCheck"] = nil
  local Loader = require("src.mods.Loader")
  local Title = require("src.core.game4.Title")
  local Profile = require("src.core.game4.Profile")
  local Encoder = require("src.core.SaveSerializer")
  local UnifiedWorld = require("src.mods.UnifiedWorld")
  local route33 = require("tests.gen4.support.route33_save")
  local Roster = require("src.core.game4.battle.Roster")

  local cart = makeSyntheticCart()

  -- Seed two distinct HeartGold slots with known positions, elevations, and parties.
  local slot1 = assert(c.SaveData.createSlot("heartgold"))
  assert(c.SaveData.setActiveSlot("heartgold", slot1))
  local p1 = makeSlotSave(route33, 0, 155, {
    map = 37, x = 448, z = 470, y = 32, dir = "left",
  })
  p1.party[1].nickname = "ACE"
  p1.party[1].status = "paralyze"
  p1.party[1].item = 221
  p1.party[1].moves = { 43, 108, 52, 98 }
  p1.party[1].pp = { ["43"] = 30, ["108"] = 3 }
  p1.party[1].ppUps = { ["43"] = 2 }
  Profile.prepare(p1)
  Roster.prepare(cart, p1)
  T.eq(c.SaveData.save(p1), true, "seeded slot1 Route 33 save")

  local slot2 = assert(c.SaveData.createSlot("heartgold"))
  assert(c.SaveData.setActiveSlot("heartgold", slot2))
  local p2 = makeSlotSave(route33, 97, 152, {
    map = 76, x = 212, z = 304, y = 16, dir = "up",
  })
  p2.party = {
    { species = 152, isStarter = true, level = 14, nickname = "LEAF", moves = { 33, 45 }, pp = { ["33"] = 11 } },
  }
  Profile.prepare(p2)
  Roster.prepare(cart, p2)
  T.eq(c.SaveData.save(p2), true, "seeded slot2 Goldenrod save")

  assert(c.SaveData.setActiveSlot("heartgold", slot1))

  -- Add API 2 and API 3 "all"-game probe mods to the in-memory filesystem.
  c.files["mods/" .. API2_ID .. "/manifest.json"] = manifestJson(API2_ID, 2)
  c.files["mods/" .. API2_ID .. "/main.lua"] = MOD_MAIN
  c.files["mods/" .. API3_ID .. "/manifest.json"] = manifestJson(API3_ID, 3)
  c.files["mods/" .. API3_ID .. "/main.lua"] = MOD_MAIN

  local g = c.play("heartgold")
  T.eq(type(g.save), "function", "Game4:save remains callable (not a table surrogate)")
  T.eq(g.mods, nil, "ordinary HeartGold boot leaves g.mods nil")

  -- Wire synthetic cart and floor-aware scene:height onto the live Game4 instance,
  -- then reload real Dialogue/Ids/Records/Rules so mod.world reads our MAT banks
  -- while g.dialogue keeps the title-label stub constructed during boot.
  g.cart = cart
  g.world.height = function(_, _, _, _, y) return y or 0 end
  g.scene.height = function(_, map, x, z, y) return g.world:height(map, x, z, y) end
  for _, modName in ipairs({
    "src.core.game4.Dialogue", "src.core.game4.battle.Data", "src.core.game4.battle.Rules",
    "src.core.game4.battle.Roster", "src.mods.gen4.Ids",
    "src.mods.gen4.Records", "src.world.game4.WorldAPI",
  }) do
    package.loaded[modName] = nil
  end
  Roster = require("src.core.game4.battle.Roster")

  local loader = Loader.new({ fs = c.fs, generation = 4, version = "heartgold" })
  loader.game = g
  local api2, api3 = attachMods(loader, g, true)

  -- Re-open slot1 at title with internal loader mounted.
  local preview = g:openSlot()
  g.title = Title.new(g, preview)
  g.title.mode = "menu"

  local function both(label, fn2, fn3, ...)
    local ok2, r2 = pcallMod("API 2 " .. label, fn2, ...)
    local ok3, r3 = pcallMod("API 3 " .. label, fn3, ...)
    if ok2 and ok3 then
      T.same({ r2[2], r2[3] }, { r3[2], r3[3] }, label .. " matches across API 2 and API 3")
      return true, r2[2], r2[3]
    end
    return false, nil, nil
  end

  if api2 and api3 then
    T.eq(api2.game(), g, "API 2 mod.game resolves to live Game4")
    T.eq(api3.game(), g, "API 3 mod.game resolves to live Game4")

    -- 1. Title screen (no adventure open): current() and party() refuse cleanly.
    local okTC, curT, curTWhy = both("title current()", api2.current, api3.current)
    if okTC then
      T.eq(curT, nil, "title current() returns nil")
      T.eq(curTWhy, "no adventure is open", "title current() explains no adventure is open")
    end
    local okTP, parT, parTWhy = both("title party()", api2.party, api3.party)
    if okTP then
      T.eq(parT, nil, "title party() returns nil")
      T.eq(parTWhy, "no adventure is open", "title party() explains no adventure is open")
    end

    -- 2. Continue slot1 -> known Route 33 player & party reads.
    g.title.index = 1
    g.title:action(g, "z")
    T.eq(g.title, nil, "Continue left title screen")
    T.eq(type(g.save), "function", "Game4:save remains callable after Continue")

    local beforeBytes = Encoder.encode(g.player)

    local okCur, cur = both("Route 33 current()", api2.current, api3.current)
    if okCur and type(cur) == "table" then
      T.same(cur, {
        mapId = "ROUTE_33",
        x = 448,
        y = 470, -- native p.z, NOT p.y
        facing = "left",
        elevation = 32, -- native p.y height
        block = { tileSize = 16, cellSize = 16, coordinateBase = 0, kind = "tile" },
      }, "Route 33 current() maps x/y to p.x/p.z and puts height in elevation")
      T.neq(cur.y, g.player.y, "mod.world y is tile z (470), distinct from engine height y (32)")
    else
      T.check(false, "Route 33 current() returned a location table")
    end

    local okPar, party = both("Route 33 party()", api2.party, api3.party)
    if okPar and type(party) == "table" then
      T.eq(#party, 2, "Route 33 party has starter and Egg")
      local native0 = Roster.mon(cart, copyTable(g.player.party[1]))
      local mon = party[1]
      T.same({ mon.species, mon.name, mon.nickname, mon.level, mon.hp, mon.maxHp,
        mon.status, mon.item, mon.isEgg, mon.shiny },
        { "CYNDAQUIL", "ACE", "ACE", 18, native0.hp, native0.maxHp,
          "PAR", "KINGS_ROCK", false, false },
        "starter fields match native Roster.mon data")
      T.same(mon.stats, {
        hp = native0.maxHp, attack = native0.attack, defense = native0.defense,
        speed = native0.speed, special = native0.specialAttack,
        specialAttack = native0.specialAttack, specialDefense = native0.specialDefense,
      }, "starter stats match native Roster.mon calculations")
      local summary = {}
      for i, m in ipairs(mon.moves) do
        summary[i] = ("%s %d/%d %d"):format(m.id, m.pp, m.maxPp, m.ppUps)
      end
      T.eq(table.concat(summary, ", "),
        "LEER 30/42 2, SMOKESCREEN 3/20 0, EMBER 25/25 0, QUICK_ATTACK 30/30 0",
        "starter move names, current PP, maxPp with PP Ups match native data")

      local egg = party[2]
      T.same({ egg.species, egg.name, egg.nickname, egg.isEgg },
        { "TOGEPI", "Egg", nil, true },
        "Egg record reports species TOGEPI, name Egg, nil nickname, isEgg true")

      -- Detached copies: mutating returned tables changes zero bytes on live g.player.
      cur.x = 0
      cur.y = 0
      mon.level = 99
      mon.hp = 1
      mon.moves[1].pp = 0
      mon.native.level = 5
      T.eq(Encoder.encode(g.player), beforeBytes,
        "mutating current() and party() copies leaves ordinary player state byte-identical")
    else
      T.check(false, "Route 33 party() returned a party list")
    end

    -- 3. Advertised read capabilities vs unsupported method refusal (warpTo + any
    -- other method reporting unsupported; future supported methods like flags/reorder
    -- are allowed without breaking this read suite).
    local okSupC, supC = pcallMod("API 3 supports(current)", api3.supports, "world", "current")
    if okSupC then T.eq(supC[2], true, "API 3 mod:supports('world', 'current') is true") end
    local okSupP, supP = pcallMod("API 3 supports(party)", api3.supports, "world", "party")
    if okSupP then T.eq(supP[2], true, "API 3 mod:supports('world', 'party') is true") end
    local okSupW, supW = pcallMod("API 3 supports(warpTo)", api3.supports, "world", "warpTo")
    if okSupW then
      T.eq(supW[2], false, "API 3 mod:supports('world', 'warpTo') is false")
      local okWarpRef, wVal, wWhy = both("unsupported warpTo", api2.call, api3.call, "warpTo", "ROUTE_33", 1, 1)
      if okWarpRef then
        T.check(wVal == nil and wWhy == "warpTo is " .. tostring(supW[3]),
          "warpTo refuses with capability reason: " .. tostring(wWhy))
      end
    end
    for _, name in ipairs(UnifiedWorld.METHODS) do
      local okSup, supRes = pcallMod("API 3 supports(" .. name .. ")", api3.supports, "world", name)
      if okSup and supRes[2] == false then
        local okRef, val, why = both("unsupported " .. name, api2.call, api3.call, name, "ROUTE_33", 1, 1)
        if okRef then
          T.check(val == nil and why == name .. " is " .. tostring(supRes[3]),
            name .. " refuses with reason: " .. tostring(why))
        end
      end
    end

    -- 4. Live in-session map transition (Game4:place) updates the same captured mod.world handle.
    g.player.map, g.player.x, g.player.z, g.player.y, g.player.dir = 135, 15, 20, 464, "down"
    g:place()
    local okWarp, warped = both("after transition current()", api2.current, api3.current)
    if okWarp and type(warped) == "table" then
      T.same({ warped.mapId, warped.x, warped.y, warped.facing, warped.elevation },
        { "VIOLET_GYM", 15, 20, "down", 464 },
        "captured mod.world reflects map/tile/facing/elevation immediately after transition")
    else
      T.check(false, "current() reflects map transition")
    end

    -- Restore Route 33 position and confirm real Game4:save still works cleanly.
    g.player.map, g.player.x, g.player.z, g.player.y, g.player.dir = 37, 448, 470, 32, "left"
    g:place()
    T.eq(type(g.save), "function", "Game4:save stays callable after world reads and transition")
    T.eq(g:save(), true, "real Game4:save succeeds after world reads")

    -- 5. Return to title -> real Title CHANGE SAVE SLOT to slot2 -> Continue -> back to slot1.
    g.title = Title.new(g, g:openSlot())
    g.title.mode = "menu"
    local okBackT, backVal, backWhy = both("returned-to-title current()", api2.current, api3.current)
    if okBackT then
      T.check(backVal == nil and backWhy == "no adventure is open",
        "returning to title stops reads until another slot is continued")
    end

    T.eq(g.nextSlot, slot2, "Title offers slot2 via CHANGE SAVE SLOT")
    g.title.index = 5 -- under MYSTERY GIFT
    g.title:action(g, "z")
    T.eq(c.SaveData.activeSlot("heartgold"), slot2, "CHANGE SAVE SLOT switched to slot2")
    g.title.index = 1
    g.title:action(g, "z")
    T.eq(g.title, nil, "Continued slot2")

    local okS2C, cur2 = both("slot2 current()", api2.current, api3.current)
    if okS2C and type(cur2) == "table" then
      T.same({ cur2.mapId, cur2.x, cur2.y, cur2.facing, cur2.elevation },
        { "GOLDENROD", 212, 304, "up", 16 },
        "same captured mod.world reflects slot2 Goldenrod position after slot switch")
    else
      T.check(false, "slot2 current() returned location")
    end
    local okS2P, party2 = both("slot2 party()", api2.party, api3.party)
    if okS2P and type(party2) == "table" then
      T.eq(#party2, 1, "slot2 party has 1 Pokemon")
      T.same({ party2[1].species, party2[1].name, party2[1].level,
        party2[1].moves[1].id, party2[1].moves[1].pp, party2[1].moves[1].maxPp },
        { "CHIKORITA", "LEAF", 14, "TACKLE", 11, 35 },
        "same captured mod.world reflects slot2 Chikorita and PP after slot switch")
    else
      T.check(false, "slot2 party() returned party")
    end

    -- Switch back to slot1 via Title CHANGE SAVE SLOT -> original Route 33 data returns.
    g.title = Title.new(g, g:openSlot())
    g.title.mode = "menu"
    g.title.index = 5
    g.title:action(g, "z")
    T.eq(c.SaveData.activeSlot("heartgold"), slot1, "CHANGE SAVE SLOT switched back to slot1")
    g.title.index = 1
    g.title:action(g, "z")
    local okBack1C, back1C = both("slot1 current() after roundtrip", api2.current, api3.current)
    local okBack1P, back1P = both("slot1 party() after roundtrip", api2.party, api3.party)
    if okBack1C and type(back1C) == "table" then
      T.same({ back1C.mapId, back1C.x, back1C.y }, { "ROUTE_33", 448, 470 },
        "slot1 Route 33 coordinates return after slot switch roundtrip")
    end
    if okBack1P and type(back1P) == "table" then
      T.same({ back1P[1].species, back1P[1].name, back1P[1].moves[2].pp },
        { "CYNDAQUIL", "ACE", 3 },
        "slot1 Cyndaquil and modified Smokescreen PP return after slot switch roundtrip")
    end
  end
end

-- ------- Part B: Legacy Gen 1 Red control (real Loader + API 2 & API 3 mod.world reads)
do
  local c = Session.start({ initialFiles = {} })
  local Loader = require("src.mods.Loader")
  c.GameVersion.set("red")
  c.files["mods/" .. API2_ID .. "/manifest.json"] = manifestJson(API2_ID, 2)
  c.files["mods/" .. API2_ID .. "/main.lua"] = MOD_MAIN
  c.files["mods/" .. API3_ID .. "/manifest.json"] = manifestJson(API3_ID, 3)
  c.files["mods/" .. API3_ID .. "/main.lua"] = MOD_MAIN

  local ow = {
    isOverworld = true,
    map = { id = "PALLET_TOWN" },
    player = { cellX = 4, cellY = 7, facing = "right" },
  }
  local redGame = {
    overworld = ow,
    stack = { states = { ow }, top = function(self) return self.states[#self.states] end },
    save = {
      version = "red",
      party = {
        {
          species = "CHARMANDER", nickname = "BLAZE", level = 12,
          hp = 31, maxHp = 35, status = nil,
          stats = { hp = 35, attack = 20, defense = 18, speed = 22, special = 21 },
          moves = { { id = "EMBER", pp = 19, maxPp = 25, ppUps = 0 } },
        },
      },
    },
    data = {
      pokemon = { CHARMANDER = { id = "CHARMANDER", name = "CHARMANDER" } },
      moves = { EMBER = { id = "EMBER", name = "EMBER", pp = 25 } },
      maps = { PALLET_TOWN = { id = "PALLET_TOWN", width = 10, height = 9 } },
    },
  }
  local loader = Loader.new({ fs = c.fs, generation = 1, version = "red" })
  loader.game = redGame
  T.eq(loader:load({}), true, "legacy Red Loader loads API 2 & API 3 all-game probes cleanly")
  local red2 = assert(loader.exports[API2_ID], "Red API 2 probe loaded")
  local red3 = assert(loader.exports[API3_ID], "Red API 3 probe loaded")

  local r2Cur = red2.current()
  local r3Cur = red3.current()
  T.same({ r2Cur.mapId, r2Cur.x, r2Cur.y, r2Cur.facing }, { "PALLET_TOWN", 4, 7, "right" },
    "legacy Red API 2 mod.world:current() works")
  T.same({ r3Cur.mapId, r3Cur.x, r3Cur.y, r3Cur.facing }, { "PALLET_TOWN", 4, 7, "right" },
    "legacy Red API 3 mod.world:current() works")

  local r3Party = red3.party()
  T.eq(#r3Party, 1, "legacy Red API 3 mod.world:party() returns 1 mon")
  T.same({ r3Party[1].species, r3Party[1].name, r3Party[1].moves[1].id, r3Party[1].moves[1].pp },
    { "CHARMANDER", "BLAZE", "EMBER", 19 },
    "legacy Red API 3 mod.world:party() reads species, name, and PP intact")

  -- Move Red player -> captured handle reflects updated coordinates.
  ow.player.cellX, ow.player.cellY, ow.player.facing = 5, 8, "down"
  T.same({ red3.current().x, red3.current().y, red3.current().facing }, { 5, 8, "down" },
    "legacy Red mod.world:current() tracks live movement")
end

Session.restore()

-- ------- Part C: Optional real-ROM cross-check (real Cart + real field walk + Violet Gym lift)
local rom = os.getenv("HEARTGOLD_ROM")
if rom and rom ~= "" then
  love = love or require("tests.love_stub")
  local file = assert(io.open(rom, "rb"))
  local cart = require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()

  local Run = require("tests.gen4.support.field_run")
  local Scene = require("src.core.game4.Scene")
  local Loader = require("src.mods.Loader")
  local Sdk = require("tests.modkit.sdk")
  local Encoder = require("src.core.SaveSerializer")
  local route33 = require("tests.gen4.support.route33_save")

  local p = route33(97, 155)
  p.party[1].nickname, p.party[1].status, p.party[1].item = "ACE", "paralyze", 221
  p.party[1].pp = { ["43"] = 30, ["108"] = 3 }
  p.party[1].ppUps = { ["43"] = 2 }
  local run = Run.new(cart, p)
  local game = run.game
  game.scene.world, game.scene.height = run.w, Scene.height

  local fs = Sdk.memfs({
    ["mods/" .. API2_ID .. "/manifest.json"] = manifestJson(API2_ID, 2),
    ["mods/" .. API2_ID .. "/main.lua"] = MOD_MAIN,
    ["mods/" .. API3_ID .. "/manifest.json"] = manifestJson(API3_ID, 3),
    ["mods/" .. API3_ID .. "/main.lua"] = MOD_MAIN,
  })
  Sdk.captureRuntime()
  local loader = Loader.new({ fs = fs, generation = 4, version = "heartgold" })
  loader.game = game
  local api2, api3 = attachMods(loader, game, true)

  if api2 and api3 then
    T.eq(type(game.save), "function", "ROM Game4:save remains callable")
    local before = Encoder.encode(p)
    local c2, c3 = api2.current(), api3.current()
    T.same(c2, c3, "ROM API 2 and API 3 current() match")
    T.same({ c2.mapId, c2.x, c2.y, c2.facing, c2.elevation },
      { "ROUTE_33", 448, 470, "left", run.w:height(37, 448, 470) },
      "ROM Route 33 current() matches real cartridge map and elevation")

    local p2, p3 = api2.party(), api3.party()
    T.same(p2, p3, "ROM API 2 and API 3 party() match")
    local moves = {}
    for i, m in ipairs(p2[1].moves) do
      moves[i] = ("%s %d/%d %d"):format(m.id, m.pp, m.maxPp, m.ppUps)
    end
    T.eq(table.concat(moves, ", "),
      "LEER 30/42 2, SMOKESCREEN 3/20 0, EMBER 25/25 0, QUICK_ATTACK 30/30 0",
      "ROM party moves and PP match real HeartGold cartridge tables")
    T.eq(Encoder.encode(p), before, "ROM reads leave real player save byte-identical")

    -- Actual field walk step on Route 33 crosses into Azalea Town and updates x/y immediately.
    local Ids = require("src.mods.gen4.Ids")
    T.eq(run:press("left"), true, "ROM player walks 1 tile left on Route 33")
    local moved = api3.current()
    T.same({ moved.mapId, moved.x, moved.y, moved.facing },
      { Ids.map(p.map), p.x, p.z, p.dir },
      "ROM captured mod.world tracks real walk step (mapId, x/y == p.x/p.z, facing)")
    T.eq(moved.mapId, "AZALEA", "ROM walk crossed Route 33 into Azalea Town")
    T.eq(moved.x, 447, "ROM walk moved x from 448 to 447")

    -- Actual map transition to Violet Gym + moving lift floor elevation.
    run:go(135, 15, 20, "up")
    game.scene.world = run.w
    p.liftUp = false
    local low = api3.current()
    p.liftUp = true
    local high = api2.current()
    T.same({ low.mapId, low.x, low.y }, { "VIOLET_GYM", 15, 20 },
      "ROM transition to Violet Gym updates mapId and x/y")
    T.eq(high.elevation - low.elevation, 464,
      "ROM Violet Gym lift changes elevation by 464 while keeping x/y constant")
  end
  Loader.endSession()
  Sdk.restoreRuntime()
end

T.finish()
