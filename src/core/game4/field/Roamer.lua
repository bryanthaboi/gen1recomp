-- Persistent roaming Pokémon: Raikou and Entei in Johto, Latias in Kanto. From
-- src/roamer.c, src/field_roamer.c, field/encounter_check.c and
-- field/field_move_cut_in_effects.c. Suicune stays on its own story scripts.
-- Latios (3) roams in SoulSilver. Here he only ever stands in Pewter City.
local DSHooks=require("src.mods.DSHooks")
local Runtime=require("src.mods.Runtime")
local Ids=require("src.mods.gen4.Ids")
local Identity = require("src.core.game4.Identity")
local Rules = require("src.core.game4.battle.Rules")
local Roamer = {}

-- first and last are the places they keep to, by number in ROUTES.
local SPECS = {
  [0] = { species = 243, level = 40, first = 1, last = 16 }, -- Raikou
  [1] = { species = 244, level = 40, first = 1, last = 16 }, -- Entei
  [2] = { species = 380, level = 35, first = 17, last = 41 }, -- Latias
  [3] = { species = 381, level = 35, first = 17, last = 41 }, -- Latios
}

-- sRoamerLocations: Johto Routes 29 to 39 and 42 to 46, then Kanto Routes 1 to
-- 22, 24, 26 and 28 (maps.h). Saves hold a place by its number here.
local ROUTES = {
  33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48,
  9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 91, 92, 93, 27, 28, 30, 32,
}
local JOHTO_MAPS = {}
for i = 1, 16 do JOHTO_MAPS[i] = ROUTES[i] end

-- sRoamerAdjacencyTable, by the names of the Routes. Not every row has its
-- way back: Route 28 leads to Route 9, for one.
local NEXT = {
  [29] = { 30, 46 }, [30] = { 29, 31 }, [31] = { 30, 32, 36 }, [32] = { 31, 33, 36 }, [33] = { 32, 34 },
  [34] = { 33, 35 }, [35] = { 34, 36 }, [36] = { 31, 32, 37 }, [37] = { 36, 38, 42 }, [38] = { 37, 39, 42 },
  [39] = { 38 }, [42] = { 37, 38, 43, 44 }, [43] = { 42, 44 }, [44] = { 42, 43, 46 }, [45] = { 44, 46 }, [46] = { 29, 45 },
  [1] = { 2, 22 }, [2] = { 1, 22, 3 }, [3] = { 2, 4 }, [4] = { 3, 5, 24 }, [5] = { 4, 6, 7, 8, 9, 24 },
  [6] = { 7, 8, 11 }, [7] = { 5, 6, 8, 16 }, [8] = { 5, 6, 7, 10, 12 }, [9] = { 4, 5, 10, 24 }, [10] = { 8, 9, 12 },
  [11] = { 6, 12 }, [12] = { 8, 10, 11, 13 }, [13] = { 12, 14 }, [14] = { 13, 15 }, [15] = { 14, 18, 19 },
  [16] = { 7, 22 }, [17] = { 16, 18 }, [18] = { 15, 17, 19 }, [19] = { 15, 18 }, [20] = { 19, 21 }, [21] = { 1, 19 },
  [22] = { 1, 2, 26, 28 }, [24] = { 4, 5, 9 }, [26] = { 22, 28 }, [28] = { 22, 26, 9 },
}
local NAMES = { 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 42, 43, 44, 45, 46,
  1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 24, 26, 28 }
local ADJACENT, place = {}, {}
for i, route in ipairs(NAMES) do place[route] = i end
for i, route in ipairs(NAMES) do
  ADJACENT[i] = {}
  for j, other in ipairs(NEXT[route]) do ADJACENT[i][j] = place[other] end
end

local VALID_STATUS = { sleep = true, poison = true, toxic = true, burn = true, freeze = true, paralyze = true }
local VAR_STATUS_BASE = 0x4045 -- VAR_ROAMER_RAIKOU_STATUS (vars.h)

local function intIn(x, lo, hi)
  return type(x) == "number" and x % 1 == 0 and x >= lo and x <= hi
end

local function historyOf(p)
  local h = p.roamers and p.roamers.history
  return type(h) == "table" and h or nil
end

local function pushHistory(p, mapId)
  if not intIn(mapId, 0, 65535) or not p.roamers then return end
  local h = type(p.roamers.history) == "table" and p.roamers.history or {}
  p.roamers.history = h
  if h[1] ~= mapId then
    h[2] = h[1]
    h[1] = mapId
  end
end

local function moved(p, id, rec, from, reason)
  if rec.map == from or not (DSHooks.live(DSHooks.owner(p)) and Runtime.wants("roamer.moved")) then return end
  Runtime.emit("roamer.moved", { index = id + 1, slot = rec, species = rec.species,
    from = from and Ids.map(from), to = Ids.map(rec.map), reason = reason })
end

-- Neither where it is nor where the player was last.
local function setRandom(spec, rec, lastMap, random)
  local curMap = rec.map
  local choices = {}
  for loc = spec.first, spec.last do
    if ROUTES[loc] ~= lastMap and ROUTES[loc] ~= curMap then choices[#choices + 1] = loc end
  end
  rec.loc = choices[random(#choices)]
  rec.map = ROUTES[rec.loc]
end

local function stepNext(spec, rec, lastMap, random)
  if not intIn(rec.loc, spec.first, spec.last) then return setRandom(spec, rec, lastMap, random) end
  local choices = {}
  for _, loc in ipairs(ADJACENT[rec.loc]) do
    if ROUTES[loc] ~= lastMap then choices[#choices + 1] = loc end
  end
  -- Route 39 is a dead end, and the player just came from the way in.
  if #choices == 0 then return setRandom(spec, rec, lastMap, random) end
  rec.loc = #ADJACENT[rec.loc] == 1 and choices[1] or choices[random(#choices)]
  rec.map = ROUTES[rec.loc]
end

local function relocateFromMap(p, mapId, random)
  if type(p.roamers) ~= "table" then return end
  local h = historyOf(p)
  local lastMap = h and h[2] or nil
  for id = 0, 3 do
    local spec = SPECS[id]
    local rec = p.roamers[tostring(id)]
    if type(rec) == "table" and rec.active and rec.map == mapId then
      setRandom(spec, rec, lastMap, random)
      moved(p, id, rec, mapId, "jump")
    end
  end
end

function Roamer.active(p)
  local list = p and p.roamers
  if type(list) ~= "table" then return false end
  for id = 0, 3 do
    local rec = list[tostring(id)]
    if type(rec) == "table" and rec.active then return true end
  end
  return false
end

-- Opcode 464 (ScrCmd_CreateRoamer): creates Raikou (0), Entei (1), Latias (2)
-- or Latios (3) if not already active. No return value.
function Roamer.create(game, id)
  local p = game and game.player
  local spec = SPECS[id]
  if not p or not spec or not game.cart then return end
  if type(p.roamers) ~= "table" then p.roamers = {} end
  local key = tostring(id)
  local existing = p.roamers[key]
  if type(existing) == "table" and existing.active then return end
  local rng = (game.world and game.world.random) or math.random
  local ident = Identity.new(game.cart, spec.species, rng)
  local mon = Rules.mon(game.cart, spec.species, spec.level, nil, nil, ident.ivs)
  local rec = {
    species = spec.species,
    level = spec.level,
    pid = ident.pid,
    ivs = ident.ivs,
    gender = ident.gender,
    hp = mon.maxHp,
    maxHp = mon.maxHp,
    active = true,
  }
  local h = historyOf(p)
  setRandom(spec, rec, h and h[2] or nil, rng)
  p.roamers[key] = rec
  if intIn(p.map, 0, 65535) and not historyOf(p) then
    p.roamers.history = { p.map }
  end
end

-- Normalizes an existing p.roamers table on Continue without regenerating
-- active roamers. Leaves saves without p.roamers untouched.
function Roamer.prepare(cart, p)
  if p.roamers == nil then return end
  if type(p.roamers) ~= "table" then p.roamers = nil; return end
  for id = 0, 3 do
    local key = tostring(id)
    local rec = p.roamers[key]
    if rec ~= nil then
      local spec = SPECS[id]
      if type(rec) ~= "table" or not rec.active then
        p.roamers[key] = nil
      else
        rec.species = spec.species
        rec.level = spec.level
        Identity.prepare(cart, rec)
        local mon = Rules.mon(cart, rec.species, rec.level, nil, nil, rec.ivs)
        rec.maxHp = mon.maxHp
        if not intIn(rec.hp, 1, mon.maxHp) then rec.hp = mon.maxHp end
        if not VALID_STATUS[rec.status] then rec.status = nil end
        if rec.status == "sleep" then
          if not intIn(rec.sleep, 0, 7) then rec.sleep = 1 end
        else
          rec.sleep = nil
        end
        if intIn(rec.loc, spec.first, spec.last) then
          rec.map = ROUTES[rec.loc]
        else
          rec.loc = nil
          for loc = spec.first, spec.last do
            if ROUTES[loc] == rec.map then rec.loc = loc end
          end
          if not rec.loc then setRandom(spec, rec, nil, math.random) end
        end
      end
    end
  end
  local h = p.roamers.history
  if h ~= nil then
    if type(h) ~= "table" then
      p.roamers.history = nil
    else
      local cleaned = {}
      if intIn(h[1], 0, 65535) then cleaned[1] = h[1] end
      if intIn(h[2], 0, 65535) then cleaned[2] = h[2] end
      p.roamers.history = #cleaned > 0 and cleaned or nil
    end
  end
end

-- Updates location history and moves active roamers on map transitions:
--   "step" -> FieldSystem_ResetStateOnMapConnection (push + 1/16 random, 15/16 adjacent)
--   "warp" -> FieldSystem_ResetStateOnWarp (push history only)
--   "fly"  -> FieldSystem_ResetStateOnFlyWarp / whiteout (push + randomize all)
function Roamer.move(p, mapId, kind, random)
  if not Roamer.active(p) then return end
  random = random or math.random
  pushHistory(p, mapId)
  local h = historyOf(p)
  local lastMap = h and h[2] or nil
  if kind == "step" then
    for id = 0, 3 do
      local spec = SPECS[id]
      local rec = p.roamers[tostring(id)]
      if type(rec) == "table" and rec.active then
        local from = rec.map
        if random(16) == 1 then setRandom(spec, rec, lastMap, random)
        else stepNext(spec, rec, lastMap, random) end
        moved(p, id, rec, from, "connection")
      end
    end
  elseif kind == "fly" then
    for id = 0, 3 do
      local spec = SPECS[id]
      local rec = p.roamers[tostring(id)]
      if type(rec) == "table" and rec.active then
        local from = rec.map
        setRandom(spec, rec, lastMap, random)
        moved(p, id, rec, from, "jump")
      end
    end
  end
end

-- Returns active roamers currently on mapId, in deterministic ID order, or nil.
function Roamer.atMap(p, mapId)
  local list = p and p.roamers
  if type(list) ~= "table" or not intIn(mapId, 0, 65535) then return nil end
  local found
  for id = 0, 3 do
    local key = tostring(id)
    local rec = list[key]
    if type(rec) == "table" and rec.active and rec.map == mapId then
      found = found or {}
      found[#found + 1] = { id = id, key = key, record = rec }
    end
  end
  return found
end

-- Roamers_UpdateAfterBattle (field_move_cut_in_effects.c:1030-1054). After a
-- loss the player blacks out first, so the wounds of that battle don't last,
-- and Roamer.move sends everybody somewhere else.
function Roamer.afterBattle(p, mapId, battle, result, random)
  if not Roamer.active(p) or result == "lost" then return end
  random = random or math.random
  if battle and battle.roamerId ~= nil then
    local id = battle.roamerId
    local key = tostring(id)
    local rec = p.roamers and p.roamers[key]
    if type(rec) == "table" and rec.active then
      if result == "won" and battle.foe and battle.foe.hp == 0 then
        p.roamers[key] = nil
        p.vars = p.vars or {}
        p.vars[tostring(VAR_STATUS_BASE + id)] = 2
      elseif result == "caught" then
        p.roamers[key] = nil
        p.vars = p.vars or {}
        p.vars[tostring(VAR_STATUS_BASE + id)] = 1
      else
        local foe = battle.foe
        if foe then
          rec.hp = math.max(1, math.min(rec.maxHp or foe.maxHp, foe.hp))
          rec.status = VALID_STATUS[foe.status] and foe.status or nil
          rec.sleep = rec.status == "sleep" and foe.sleep or nil
        end
      end
    end
    relocateFromMap(p, mapId, random)
  elseif random(100) <= 30 then
    relocateFromMap(p, mapId, random)
  end
end

Roamer.JOHTO_MAPS = JOHTO_MAPS
Roamer.ROUTES = ROUTES
Roamer.ADJACENT = ADJACENT
Roamer.SPECS = SPECS
Roamer.VAR_STATUS_BASE = VAR_STATUS_BASE

return Roamer
