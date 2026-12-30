local activeSave = require("src.mods.ActiveSave")
local Calendar = require("src.mods.DSCalendar")
local DSDetails = require("src.mods.DSDetails")
local DSPictures = require("src.mods.DSPictures")
local DSHost = require("src.mods.DSHost")
local DSSprites = require("src.mods.DSSprites")
local DSWorld = require("src.mods.DSWorld")
local Runtime = require("src.mods.Runtime")
local UnifiedWorld = require("src.mods.UnifiedWorld")
local DSWorldAPI = {}

local dirs = { up = true, down = true, left = true, right = true }

local function integer(n, low, high)
  return type(n) == "number" and n % 1 == 0 and (not low or n >= low) and (not high or n <= high)
end
local function identifier(s) return type(s) == "string" and #s > 0 and #s <= 256 and not s:find("%c") end
local function reference(v) return identifier(v) or integer(v, 0) end
DSWorldAPI.integer, DSWorldAPI.identifier = integer, identifier

-- The callback runs at most once, and only while the same adventure and mod are live.
function DSWorldAPI.once(game, modId, what, callback)
  if not callback then return function() end end
  local loader, adopted, player = DSHost.active(game), game.adopted, game.player
  local hooks = Runtime.hooks
  local epoch = hooks and hooks.ownerEpoch and hooks:ownerEpoch(modId)
  local run = callback
  return function(...)
    local fn = run
    run = nil
    if not fn or game.adopted ~= adopted or game.player ~= player or DSHost.active(game) ~= loader
        or hooks and hooks.ownerEpoch and hooks:ownerEpoch(modId) ~= epoch then return end
    local previous = Runtime.currentMod
    Runtime.currentMod = modId
    local ok, why = pcall(fn, ...)
    Runtime.currentMod = previous
    if not ok then Runtime.reportError(modId, "world " .. what .. " callback failed: " .. tostring(why)) end
  end
end

local function place(N, game, id)
  if not identifier(id) then return nil, "invalid map id" end
  local map = N.map(game, id)
  if not map then return nil, "unknown map: " .. id end
  return map
end

local function find(N, game, id, map, ref)
  local object = N.object(game, map, ref)
  if object or type(ref) ~= "string" or ref:sub(1, #id + 5) ~= id .. "_obj_" then return object end
  return N.object(game, map, tonumber(ref:sub(#id + 6)))
end

DSWorldAPI.find = find

function DSWorldAPI.writeFlag(game, modId, key, value)
  return UnifiedWorld.modFlag(game.player, modId, key, value,
    DSHost.active(game) and Runtime.wants("flag.changed") and Runtime.emit)
end

local options = { arrive = true, onDone = true, keepMusic = true, fade = true }
function DSWorldAPI.warpArgs(N, game, id, x, y, facing, opts)
  local map, why = place(N, game, id)
  if not map then return nil, why end
  if not integer(x, 0) or not integer(y, 0) then return nil, "invalid coordinates" end
  if not N.inside(game, map, x, y) then return nil, "coordinates out of bounds" end
  if facing ~= nil and not dirs[facing] then return nil, "invalid facing" end
  if opts ~= nil and type(opts) ~= "table" then return nil, "invalid options" end
  for key, value in pairs(opts or {}) do
    if not options[key] then return nil, "unknown warp option: " .. tostring(key) end
    if key == "arrive" and value ~= "fly" and value ~= "teleport" then return nil, "invalid arrival" end
    if key == "onDone" and type(value) ~= "function" then return nil, "invalid callback" end
    if (key == "keepMusic" or key == "fade") and type(value) ~= "boolean" then return nil, "invalid options" end
  end
  return map
end

function DSWorldAPI.wildArgs(N, game, species, level, onDone)
  if not identifier(species) then return nil, "invalid species id" end
  if not integer(level, 1, 100) then return nil, "level must be a whole number 1..100" end
  if onDone ~= nil and type(onDone) ~= "function" then return nil, "invalid callback" end
  local number = N.species(game, species)
  if not number then return nil, "unknown species: " .. species end
  for _, mon in ipairs(game.player.party) do
    if (mon.hp or 0) > 0 and not (mon.egg or mon.isEgg) then return number end
  end
  return nil, "no healthy party"
end

local ranges = { ANY_DIR = "any", UP_DOWN = "vertical", LEFT_RIGHT = "horizontal" }

local M = {}

function M.overworld(N, game) return N.overworld(game) end
function M.current(N, game) return N.current(game) end
function M.party(N, game)
  local rows, why = N.party(game)
  if not rows then return nil, why end
  for slot, row in ipairs(rows) do
    local native = game.player.party[slot]
    DSDetails.add(N, game, row, native)
    if row.isEgg then row.eggCycles, row.eggSteps = N.egg(game, native) end
  end
  return rows
end

function M.canStep(N, game, _, x, y, dir, from)
  if not integer(x) or not integer(y) then return nil, "invalid position" end
  if not dirs[dir] then return nil, "invalid direction" end
  if from ~= nil and type(from) ~= "table" then return nil, "invalid starting place" end
  from = from or {}
  local rail = from.rail
  if rail ~= nil and not (type(rail) == "table" and integer(rail.line, 0) and integer(rail.distance) and integer(rail.lane))
    or from.elevation ~= nil and type(from.elevation) ~= "number" then return nil, "invalid starting place" end
  local map = game.player.map
  if from.mapId ~= nil and from.mapId ~= N.name(game, map) then map = N.map(game, from.mapId) end
  if not map then return nil, "unknown map: " .. tostring(from.mapId) end
  local to, why = N.stepFrom(game, map, x, y, dir, from)
  if not to then return nil, why end
  to.mapId, to.map = N.name(game, to.map), nil
  return to
end

function M.dayCare(N, game)
  local care = N.dayCare(game)
  local out = { boarders = {}, compatibility = care.compatibility, eggWaiting = care.egg,
    stepsToCheck = care.steps, chance = care.chance }
  for i, boarder in ipairs(care.boarders) do
    local row = boarder.row
    DSDetails.add(N, game, row, boarder.mon)
    out.boarders[i] = { species = row.species, form = row.form, nickname = row.nickname, gender = row.gender,
      shiny = row.shiny, item = row.item, level = boarder.level, levelNow = boarder.now, fee = boarder.fee, moves = row.moves }
  end
  return out
end
function M.describe(N, game, _, kind, id) return DSDetails.describe(N, game, kind, id) end
function M.picture(N, game, _, kind, id, opts) return DSPictures.get(N, game, kind, id, opts) end
function M.canReorderParty(N, game) return #game.player.party > 1 and N.idle(game) and true or false end

function M.reorderParty(N, game, _, from, to)
  if not N.idle(game) then return nil, "world is busy" end
  local party = game.player.party
  if not integer(from, 1) or not integer(to, 1) or not party[from] or not party[to] then
    return nil, "invalid party slot"
  end
  if from == to then return true end
  return N.swap(game, from, to)
end

function M.getFlag(N, game, modId, name)
  local key, problem = UnifiedWorld.modFlagKey(name, modId)
  if problem then return nil, problem end
  if key then return UnifiedWorld.modFlag(game.player, modId, key) end
  local on = N.flag(game, name)
  if on == nil then return nil, "invalid or unknown flag" end
  return on
end

function M.setFlag(N, game, modId, name, value)
  if type(value) ~= "boolean" then return nil, "flag value must be boolean" end
  local key, problem = UnifiedWorld.modFlagKey(name, modId)
  if problem then return nil, problem end
  if key then
    local open, why = N.open(game)
    if not open then return nil, why end
    return DSWorldAPI.writeFlag(game, modId, key, value)
  end
  if N.flag(game, name) == nil then return nil, "invalid or unknown flag" end
  return N.setFlag(game, name, value)
end

function M.warpTo(N, game, modId, id, x, y, facing, opts)
  if not N.idle(game) then return nil, "world is busy" end
  local map, why = DSWorldAPI.warpArgs(N, game, id, x, y, facing, opts)
  if not map then return nil, why end
  if N.landing and not N.landing(game, map, x, y) then return nil, "destination is blocked" end
  opts = opts or {}
  local done = DSWorldAPI.once(game, modId, "warp", opts.onDone)
  return N.warp(game, map, x, y, facing, { arrive = opts.arrive, keepMusic = opts.keepMusic,
    fade = opts.fade }, function() if game.player.map == map then done() end end)
end

function M.canFly(N, game) return N.idle(game) and N.flyer(game) ~= nil end

function M.flyTo(N, game, _, id)
  if not N.idle(game) then return nil, "world is busy" end
  if not identifier(id) then return nil, "invalid map id" end
  local slot = N.flyer(game)
  if not slot then return nil, "fly unavailable" end
  local map = N.map(game, id)
  if not map then return nil, "unknown map: " .. id end
  if not N.fly(game, slot, map) then return nil, "destination unavailable" end
  return true
end

function M.startWildBattle(N, game, modId, species, level, onDone)
  if not N.idle(game) then return nil, "world is busy" end
  local number, why = DSWorldAPI.wildArgs(N, game, species, level, onDone)
  if not number then return nil, why end
  N.wild(game, number, level, DSWorldAPI.once(game, modId, "battle", onDone))
  return true
end

function M.toggleObject(N, game, _, id, ref, visible)
  if not N.idle(game) then return nil, "world is busy" end
  if not identifier(id) or not reference(ref) or type(visible) ~= "boolean" then
    return nil, "invalid object toggle"
  end
  local map, why = place(N, game, id)
  if not map then return nil, why end
  local object = find(N, game, id, map, ref)
  if not object then return nil, "no such object: " .. tostring(ref) end
  if object.runtime then return nil, "runtime NPCs are removed, not hidden" end
  local ok
  ok, why = N.show(game, map, object, visible)
  if not ok then return nil, why end
  DSWorld.toggled(game, id, ref, visible)
  return true
end

local plain = { facing = "string", movement = "string", range = "string",
  radius = "table", x = "number", y = "number" }
local function appearance(N, game, sprite, least)
  local number = tonumber(sprite)
  if number then return integer(number, least, 65535) and N.sprite(game, number) and number or nil end
  if type(sprite) == "string" and DSSprites.record(game, sprite) then return N.PERSON, sprite end
end

function M.spawnNpc(N, game, modId, id, def)
  if not N.idle(game) then return nil, "world is busy" end
  if not identifier(id) or type(def) ~= "table" then return nil, "invalid NPC definition" end
  local map, why = place(N, game, id)
  if not map then return nil, why end
  if not integer(def.x, 0) or not integer(def.y, 0) then return nil, "invalid NPC coordinates" end
  if not N.inside(game, map, def.x, def.y) then return nil, "coordinates out of bounds" end
  for key, kind in pairs(plain) do
    if def[key] ~= nil and type(def[key]) ~= kind then return nil, "invalid NPC " .. key end
  end
  local facing = (def.facing or "down"):lower()
  if not dirs[facing] then return nil, "invalid NPC facing" end
  if def.movement and def.movement ~= "WALK" and def.movement ~= "STAY" then return nil, "invalid NPC movement" end
  if def.range and not ranges[def.range] then return nil, "invalid NPC range" end
  local radius = def.radius
  if radius and not (integer(radius.x, 0, 255) and integer(radius.y, 0, 255)) then return nil, "invalid NPC radius" end
  local sprite, look = appearance(N, game, def.sprite, 0)
  if not sprite then return nil, "invalid NPC sprite" end
  local extras = N.npcs(game)
  extras.next = (extras.next or 1000) + 1
  local npc = N.spawn(game, map, { id = id .. "_obj_" .. extras.next, x = def.x, y = def.y, dir = facing,
    sprite = sprite, look = look, walks = def.movement == "WALK" and (ranges[def.range] or "any") or nil, radius = radius })
  npc.runtime, npc.owner = true, modId
  extras[map] = extras[map] or {}
  table.insert(extras[map], npc)
  N.rebuild(game, map)
  if game.player.map == map then DSWorld.spawned(game, { npc }) end
  return npc.id
end

function M.removeNpc(N, game, modId, ref)
  if not N.idle(game) then return nil, "world is busy" end
  if not reference(ref) then return nil, "invalid NPC id" end
  for map, list in pairs(N.npcs(game)) do
    for i, npc in ipairs(type(list) == "table" and list or {}) do
      if npc.id == ref then
        if npc.owner ~= modId then return nil, "NPC belongs to another mod" end
        table.remove(list, i)
        N.rebuild(game, map)
        return true
      end
    end
  end
  return nil, "no such runtime NPC: " .. tostring(ref)
end

local operations = {}
function operations.scriptMove(N, game, object, once, dir, tiles, onDone)
  if not dirs[dir] then return nil, "invalid direction" end
  if tiles ~= nil and not integer(tiles, 1, 1024) or onDone ~= nil and type(onDone) ~= "function" then
    return nil, "invalid movement"
  end
  N.move(game, object, dir, tiles or 1, once(onDone))
  return true
end
function operations.marchInPlace(N, game, object, once, onDone)
  if onDone ~= nil and type(onDone) ~= "function" then return nil, "invalid callback" end
  N.move(game, object, object.dir, 0, once(onDone))
  return true
end
function operations.stepNow(N, game, object, _, dir)
  if not dirs[dir] then return nil, "invalid direction" end
  if N.moving(object, game) then return nil, "already moving" end
  N.step(game, object, dir)
  return true
end
function operations.face(N, game, object, _, dir)
  if not dirs[dir] then return nil, "invalid direction" end
  N.place(game, object, object.x, N.y(object), dir)
  return true
end
function operations.placeAt(N, game, object, _, x, y, facing)
  if not integer(x, 0) or not integer(y, 0) or facing ~= nil and not dirs[facing]
      or not N.inside(game, game.player.map, x, y) then return nil, "invalid coordinates" end
  N.place(game, object, x, y, facing or object.dir)
  return true
end
function operations.setPassable(N, game, object, _, passable)
  if type(passable) ~= "boolean" then return nil, "invalid passability" end
  N.passable(game, object, passable)
  return true
end
function operations.setAppearance(N, game, object, _, sprite)
  local number, look = appearance(N, game, sprite, 1)
  if not number then return nil, "invalid sprite id" end
  N.appearance(game, object, number, look)
  return true
end
local reads = {}
function reads.position(N, game, object)
  if N.position then return N.position(game, object) end
  return object.x, N.y(object)
end
function reads.isMoving(N, game, object) return N.moving(object, game) and true or false end
function reads.canStep(N, game, object, dir)
  if not dirs[dir] then return nil, "invalid direction" end
  return N.canStep(game, object, dir) and true or false
end

function M.npc(N, game, modId, id, ref)
  if not identifier(id) or not reference(ref) then return nil, "invalid NPC reference" end
  local map, why = place(N, game, id)
  if not map then return nil, why end
  local function resolve()
    if game.player.map ~= map then return nil, "map is not live" end
    local object = find(N, game, id, map, ref)
    if not object then return nil, "no such object: " .. tostring(ref) end
    return object
  end
  local object
  object, why = resolve()
  if not object then return nil, why end
  local handle = { id = object.runtime and object.id or id .. "_obj_" .. tostring(object.id) }
  local adopted = game.adopted
  local function bind(set, mutates)
    for name, run in pairs(set) do
      handle[name] = function(_, ...)
        if game.adopted ~= adopted or not activeSave(game) then return nil, "no adventure is open" end
        local live, gone = resolve()
        if not live then return nil, gone end
        if mutates and not N.idle(game) then return nil, "world is busy" end
        if mutates then
          return run(N, game, live, function(fn) return DSWorldAPI.once(game, modId, "movement", fn) end, ...)
        end
        return run(N, game, live, ...)
      end
    end
  end
  bind(operations, true)
  bind(reads, false)
  return handle
end

function M.effectiveEncounters(N, game, _, id, terrain, opts)
  if not identifier(id) then return nil, "invalid map id" end
  if terrain ~= "grass" and terrain ~= "water" and terrain ~= "indoor" then return nil, "invalid terrain" end
  if opts ~= nil and type(opts) ~= "table" then return nil, "invalid encounter options" end
  for key, value in pairs(opts or {}) do
    if not N.encounterOption(key, value) then return nil, "invalid encounter option" end
  end
  local map, why = place(N, game, id)
  if not map then return nil, why end
  local chance, weights = N.encounters(game, map, terrain == "water", opts or {})
  local dist = {}
  for species, weight in pairs(weights) do
    local name = N.speciesName(game, species)
    if name then dist[name] = (dist[name] or 0) + weight end
  end
  return { chance = chance, dist = DSWorld.encounterTable(game, dist, id, terrain, opts) }
end

local labels = { rock_smash = "ROCK SMASH", rock_climb = "ROCK CLIMB", sweet_scent = "SWEET SCENT",
  milk_drink = "MILK DRINK" }
function DSWorldAPI.moveLabel(id) return labels[id] or id:upper() end

function DSWorldAPI.healers(party)
  local out = {}
  for slot, mon in ipairs(party) do
    local cost = math.floor(mon.maxHp / 5)
    if not mon.isEgg and mon.hp > cost then
      local targets = {}
      for other, target in ipairs(party) do
        if other ~= slot and not target.isEgg and target.hp > 0 and target.hp < target.maxHp then
          targets[#targets + 1] = { slot = other, species = target.species, name = target.nickname or target.name,
            hp = target.hp, maxHp = target.maxHp }
        end
      end
      out[slot] = targets[1] and { slot = slot, species = mon.species, name = mon.nickname or mon.name,
        hp = mon.hp, maxHp = mon.maxHp, cost = cost, targets = targets } or nil
    end
  end
  return out
end

function M.availableFieldActions(N, game)
  if not N.idle(game) then return nil, "world is busy" end
  local out = {}
  for i, action in ipairs(N.actions(game)) do
    out[i] = { id = action.id, label = action.label, rods = action.rods, sources = action.sources }
  end
  return out
end

function M.useFieldAction(N, game, _, id, opts)
  if not N.idle(game) then return nil, "world is busy" end
  if not identifier(id) or opts ~= nil and type(opts) ~= "table" then return nil, "invalid field action" end
  for key, value in pairs(opts or {}) do
    if key == "rod" then
      if not identifier(value) then return nil, "invalid fishing rod" end
    elseif key == "sourceSlot" or key == "targetSlot" then
      if not integer(value, 1, #game.player.party) then return nil, "invalid party slot" end
    else return nil, "unknown field action option" end
  end
  for _, action in ipairs(N.actions(game)) do
    if action.id == id then
      local ok, why = action.use(opts or {})
      if ok == nil or ok == false then return nil, why or "field action unavailable" end
      return true
    end
  end
  return nil, "field action unavailable"
end

function M.bag(N, game)
  local out = {}
  for pocket, id in ipairs(N.pockets) do
    local items = {}
    for i, row in ipairs(N.bag(game, pocket)) do
      items[i] = { id = N.item(game, row.number), name = row.name, count = row.count, usable = N.usable(game, row.number) }
    end
    out[pocket] = { id = id, name = N.pocketName(game, pocket), items = items }
  end
  return out
end

function M.useItem(N, game, _, id, opts)
  if not N.idle(game) then return nil, "world is busy" end
  if not identifier(id) or opts ~= nil and type(opts) ~= "table" then return nil, "invalid item" end
  for key in pairs(opts or {}) do if key ~= "slot" then return nil, "unknown item option" end end
  local slot, party = opts and opts.slot, game.player.party
  if slot ~= nil and not integer(slot, 1, #party) then return nil, "invalid party slot" end
  if slot and (party[slot].egg or party[slot].isEgg) then return nil, "an Egg can't use items" end
  local number = N.itemNumber(game, id)
  if not number then return nil, "unknown item: " .. id end
  local owned = false
  for pocket in ipairs(N.pockets) do
    for _, row in ipairs(N.bag(game, pocket)) do owned = owned or row.number == number end
  end
  if not owned then return nil, "not in the Bag" end
  if not N.usable(game, number) then return nil, "that item does nothing in the field" end
  N.use(game, number, slot)
  return true
end

function M.mapOverview(N, game, _, id, opts)
  local map = game.player.map
  if id ~= nil and id ~= N.name(game, map) then map = N.map(game, id) end
  if not map then return nil, "unknown map: " .. tostring(id) end
  if opts ~= nil and type(opts) ~= "table" then return nil, "invalid overview options" end
  local view, markers = N.overview(game, map, opts and opts.taken == true)
  if not view then return nil, "that map has no tiles" end
  local fromX, fromY = math.min(0, view.left), math.min(0, view.top)
  local width, height = view.left + view.width - fromX, view.top + view.height - fromY
  local margin, blank = (" "):rep(view.left - fromX), (" "):rep(width)
  local function draw(detail)
    local rows = {}
    for y = fromY, fromY + height - 1 do
      if y < view.top then rows[y - fromY + 1] = blank
      else
        local row = {}
        for x = view.left, fromX + width - 1 do row[#row + 1] = view.at(x, y, detail) end
        rows[y - fromY + 1] = margin .. table.concat(row)
      end
    end
    return rows
  end
  return { mapId = N.name(game, map), width = width, height = height, rows = draw(),
    detailRows = opts and opts.detail == true and draw(true) or nil,
    markers = markers, x0 = view.left, y0 = view.top, originX = fromX, originY = fromY, block = N.block() }
end

function M.townMap(N, game) return N.townMap(game) end

function M.clock(N, game)
  local now = N.clock(game)
  now.period, now.season = Calendar.periods[now.period], Calendar.seasons[now.season]
  return now
end

function M.weeklyEvents(N, game)
  local now, out = N.clock(game), {}
  for i, row in ipairs(N.weekly(game)) do
    local seasons
    for _, season in ipairs(row.seasons or {}) do
      seasons = seasons or {}
      seasons[#seasons + 1] = Calendar.seasons[season]
    end
    out[i] = { id = row.id, kind = row.kind, mapId = N.name(game, row.map), place = N.placeName(game, row.map),
      days = row.days or { 0, 1, 2, 3, 4, 5, 6 }, hours = row.from and { from = row.from, to = row.to } or nil,
      seasons = seasons, item = row.item and N.item(game, row.item) or nil,
      species = row.species and N.speciesName(game, row.species) or nil, state = Calendar.state(row, now) }
  end
  return out
end

function M.gear(N, game) return N.gear(game) end
function M.openGear(N, game, _, card, contact)
  if not N.idle(game) then return nil, "world is busy" end
  return N.openGear(game, card, contact)
end
function M.tuneRadio(N, game, _, id)
  if not N.idle(game) then return nil, "world is busy" end
  return N.tuneRadio(game, id)
end

function M.isBusy(N, game)
  local why = N.busy(game)
  return why ~= nil, why
end

function M.liveMaps(N, game) return N.liveMaps(game) end

function M.invalidateMap(N, game, _, id)
  if not N.idle(game) then return nil, "world is busy" end
  local map = identifier(id) and N.map(game, id)
  if not map then return nil, "unknown map" end
  N.invalidate(game, map)
  DSWorld.reloaded(game, id)
  return true
end

function M.queueScript(N, game, modId, rows, extra)
  return require("src.mods.DSScripts").queue(N, game, modId, rows, extra)
end

DSWorldAPI.methods = M

function DSWorldAPI.new(N, supports)
  local API = { supports = supports, world = N }
  function API.new(source, modId)
    local facade = {}
    for _, name in ipairs(UnifiedWorld.ALL) do
      facade[name] = function(_, ...)
        local supported, reason = supports(name)
        if not supported then return nil, name .. " is " .. reason end
        local game = source
        if type(source) == "function" then game = source() end
        if not game then return nil, "no game" end
        if not activeSave(game) then
          if name == "canReorderParty" or name == "canFly" then return false end
          return nil, "no adventure is open"
        end
        local caller = Runtime.currentMod
        Runtime.currentMod = nil
        local ok, result, why = pcall(M[name], N, game, modId, ...)
        Runtime.currentMod = caller
        if not ok then return nil, "world operation failed: " .. tostring(result) end
        return result, why
      end
    end
    return facade
  end
  return API
end

return DSWorldAPI
