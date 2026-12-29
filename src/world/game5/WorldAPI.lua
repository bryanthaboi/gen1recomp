local DSPictures = require("src.mods.DSPictures")
local DSSprites = require("src.mods.DSSprites")
local DSWorldAPI = require("src.mods.DSWorldAPI")
local Lifecycle = require("src.core.game5.Lifecycle")
local Gear = require("src.core.game5.battle.Gear")
local Records = require("src.world.game5.Records")
local Services = require("src.core.game5.Services")
local Inventory = require("src.core.game5.Inventory")
local Fishing = require("src.core.game5.field.Fishing")
local Rails = require("src.core.game5.field.Rails")
local Ride = require("src.core.game5.field.Ride")
local FieldMoves = require("src.core.game5.field.Moves")
local DSRecords = require("src.mods.DSRecords")
local N = {}

local offsets = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

local function probe(game, map, x, y)
  local at = {}
  for key, value in pairs(game.player) do at[key] = value end
  if map ~= at.map then at.vars, at.liftHeight = at.vars or {}, nil end
  at.map, at.x, at.y, at.rail, at.upper = map, x, y, nil, nil
  return at
end
local function open(kind) return kind == "floor" or kind == "grass" end

function N.block() return { tileSize = 16, cellSize = 16, coordinateBase = 0, kind = "tile" } end
N.map, N.name = Lifecycle.mapNumber, Lifecycle.mapId
function N.inside(game, map, x, y)
  local index, owner = game.field:gridCell(probe(game, map, x, y), x, y)
  return index ~= nil and game.field:mapName(owner) == map
end
function N.landing(game, map, x, y)
  local at = probe(game, map, x, y)
  return open((game.field:tile(at, x, y)))
end
function N.species(game, id) return Records.number(game, "species", id) end
function N.item(game, number) return Records.name(game, "item", number) end
function N.itemNumber(game, id) return Records.number(game, "item", id) end
function N.speciesNumber(game, id) return Records.number(game, "species", id) end
function N.speciesName(game, number) return Records.name(game, "species", number) end

function N.overworld(game) return game.field end
N.current, N.party = Lifecycle.current, Records.party
N.wording = { nature = { names = 24, first = 0, last = 24 },
  ability = { names = 182, text = 183, first = 1, last = 164 } }
function N.words(game, bank, id) return game.text:get(bank, id) end
function N.detail(game, mon)
  local species = game.battle.data:personal(mon.id, mon.form)
  return { gender = mon.gender, form = mon.form, nature = mon.nature or 0, ability = Gear.ability(game.battle, mon),
    friendship = mon.friendship or species.friendship, ivs = mon.ivs or mon.iv, evs = mon.evs,
    experience = mon.exp or species.exp[mon.level], curve = function(level) return species.exp[level] end }
end
function N.open(game)
  local p = Lifecycle.adventure(game)
  if not p then return nil, "no adventure is open" end
  return p
end
function N.idle(game)
  local p = Lifecycle.adventure(game)
  return p and p.stage >= 5 and game.background == "field" and game:quickSaveAllowed() and not game.cannonFlight
end
function N.swap(game, from, to)
  local ok, why = require("src.core.game5.Party").swap(game.player, from, to)
  if not ok then return nil, why end
  return true
end
function N.flag(game, id)
  if not DSWorldAPI.integer(id, 0, 0xFFF) then return nil end
  return game.player.flags[id] == true
end
function N.setFlag(game, id, on)
  if not N.idle(game) then return nil, "world is busy" end
  Lifecycle.setFlag(game, id, on)
  return true
end

local function event(game, after, fn, ...)
  game.afterEvent = after
  game:event(fn, ...)
end

function N.warp(game, map, x, y, facing, opts, done)
  if opts.keepMusic then game.keptMusic = { map = map, track = game.track } end
  event(game, done, require("src.core.game5.Story").warp,
    { map = map, x = x, y = y, dir = facing or game.player.dir, swift = opts.fade == false })
  return true
end

function N.flyer(game)
  local zone = game.field:zone(game.player.map)
  return Services.canUse(game.player, 19) and zone and zone.fly and 1 or nil
end
function N.fly(game, _, map)
  local id = game.field:zone(map).id
  for _, place in ipairs(Services.destinations(game)) do
    if place.zone == id then
      event(game, nil, Services.fly, id)
      return true
    end
  end
  return false
end

function N.wild(game, species, level, done)
  event(game, done, require("src.core.game5.Story").wild, { species = species, level = level })
end

function N.npcs(game)
  game.field.extras = game.field.extras or {}
  return game.field.extras
end
function N.object(game, map, id)
  local field, p = game.field, game.player
  if map == p.map then
    for _, actor in ipairs(field:actors(p)) do
      if actor.id == id and actor.kind ~= "sign" then return actor end
    end
  end
  for _, actor in ipairs(field.extras and field.extras[map] or {}) do
    if actor.id == id then return actor end
  end
  local zone = field:zone(map)
  return zone and zone.actors[id]
end
local function record(game, map, id, make)
  local objects = game.player.services.objects
  if make then
    objects[map] = objects[map] or {}
    objects[map][id] = objects[map][id] or {}
  end
  return objects[map] and objects[map][id]
end
function N.show(game, map, object, visible)
  if object.rail then return nil, "path actors can't be hidden" end
  if object.flag ~= 0 then Lifecycle.setFlag(game, object.flag, not visible) end
  local change = record(game, map, object.id, not visible and object.flag == 0)
  if change then
    change.cut = not visible and object.flag == 0 or nil
    if not change.cut and not change.x then game.player.services.objects[map][object.id] = nil end
  end
  return true
end

function N.sprite(game, number) return (game.field.models[number] or 0) > 0 end
function N.spawn(game, _, def)
  return { id = def.id, look = def.look, kind = "actor", model = def.sprite, texture = game.field.models[def.sprite], lift = 0,
    movement = 0, sight = 0, trainer = 0, flag = 0, script = 0, dir = def.dir, x = def.x, y = def.y }
end
function N.rebuild() end

function N.y(object) return object.y end
function N.position(game, object) return Rails.spot(game.field, game.player, object.x, object.y, object.rail) end
function N.place(game, object, x, y, dir)
  local map = game.player.map
  if game.field.strides and game.field.strides[map] then game.field.strides[map][object.id] = nil end
  if object.runtime then object.x, object.y, object.dir = x, y, dir return end
  local change = record(game, map, object.id, true)
  change.x, change.y, change.dir, change.rail = x, y, dir, object.rail
end
function N.move(game, object, dir, tiles, done)
  local command = tiles == 0 and { id = object.id, turn = true, dir = dir, frames = 16 }
    or { id = object.id, walk = tiles, dir = dir }
  event(game, done, function(g)
    require("src.core.game5.Scenes").field(g, { script = true, commands = { command } })
    g.field:clearAnimation()
    local d = offsets[dir]
    N.place(g, object, object.x + d[1] * tiles, object.y + d[2] * tiles, dir)
  end)
end
function N.step(game, object, dir)
  local d, field, map = offsets[dir], game.field, game.player.map
  N.place(game, object, object.x + d[1], object.y + d[2], dir)
  field.strides = field.strides or {}
  field.strides[map] = field.strides[map] or {}
  field.strides[map][object.id] = { dir = dir, since = game.time }
end
function N.moving(object, game) return game.field:striding(game.player, object.id, game.time) ~= nil end
function N.stepFrom(game, map, x, y, dir, from)
  local p, field = game.player, game.field
  local at = probe(game, map, x, y)
  local px, py = Rails.spot(field, p, p.x, p.y, p.rail)
  if from.rail then
    at.rail, at.x, at.y = from.rail.line, from.rail.distance, from.rail.lane
  elseif from.upper == nil and map == p.map and x == px and y == py then
    at.rail, at.x, at.y, at.upper = p.rail, p.x, p.y, p.upper
  else
    at.upper = from.upper or nil
    if not field:walkable(at, x, y) and not field:water(at, x, y) then
      local plan = field:supportsRail(map) and Rails.plan(field, at)
      local spot = plan and plan.spots[x .. ":" .. y]
      if not spot then return nil, "blocked" end
      at.rail, at.x, at.y = spot.rail, spot.x, spot.y
    end
  end
  at.dir = dir
  local kind, tx, ty, rail, _, upper, travel = field:step(at, dir)
  local jump = travel == true
  if kind == "wall" and not at.rail and map ~= "zone:121" and not Rails.isMixed(map) and tx then
    local landing, lx, ly = field:ledge(at, tx, ty)
    if landing then kind, tx, ty, upper, jump = landing, lx, ly, nil, true end
  end
  local warp = type(kind) == "table" and kind or nil
  if not warp and not open(kind) then
    return nil, (kind == "wall" or kind == "sign" or kind == "stone" or kind == "end") and "blocked" or "person"
  end
  local target = map
  if warp then target, tx, ty, rail, upper = warp.map, warp.x, warp.y, warp.rail, warp.upper end
  local spotX, spotY = Rails.spot(field, probe(game, target, tx, ty), tx, ty, rail)
  if not spotX then return nil, "blocked" end
  return { map = target, x = spotX, y = spotY, facing = warp and warp.dir or dir,
    rail = rail and { line = rail, distance = tx, lane = ty } or nil, upper = upper or false,
    jump = jump or type(travel) == "table" and travel.victory == "ledge", warp = warp ~= nil and not warp.seamless }
end
function N.canStep(game, object, dir)
  local d, p = offsets[dir], game.player
  local x, y = object.x + d[1], object.y + d[2]
  if object.rail or x == p.x and y == p.y and not p.rail then return false end
  return open((game.field:tile(probe(game, p.map, object.x, object.y), x, y)))
end
local function trait(game, object)
  if object.runtime then return object end
  local field, map = game.field, game.player.map
  field.traits = field.traits or {}
  field.traits[map] = field.traits[map] or {}
  field.traits[map][object.id] = field.traits[map][object.id] or {}
  return field.traits[map][object.id]
end
function N.passable(game, object, passable) trait(game, object).passable = passable or nil end
N.PERSON = 6
function N.appearance(game, object, model, look)
  local row = trait(game, object)
  row.model, row.texture, row.look = model, game.field.models[model], look
end

function N.scripts() return require("src.world.game5.Scripts") end

local seasons = { SPRING = 1, SUMMER = 2, AUTUMN = 3, WINTER = 4 }
function N.encounterOption(key, value) return key == "season" and seasons[value] ~= nil end
function N.encounters(game, map, water, opts)
  local zone = game.field:zone(map)
  if not zone.encounter then return 0, {} end
  local rate, out = game.battle.data:wildSpecies(zone.encounter, water and 4 or 1,
    seasons[opts.season] or game.player.season)
  return math.min(100, rate) / 100, out
end

local moves = { [15] = "cut", [57] = "surf", [70] = "strength", [127] = "waterfall", [291] = "dive" }
local healing = { [135] = "softboiled", [208] = "milk_drink" }
local function ashore(game)
  local p, field = game.player, game.field
  if p.rail or p.services.surf ~= p.map then return false end
  local d = offsets[p.dir]
  local x, y = p.x + d[1], p.y + d[2]
  if field:objectAt(p, x, y) then return false end
  local attr = field:attribute(p, x, y)
  if attr == 65 or attr == 68 then x, y = x + d[1], y + d[2] end
  return not field:objectAt(p, x, y) and not field:water(p, x, y) and open((field:tile(p, x, y)))
end

local function share(game, list, opts)
  for _, source in ipairs(list) do
    for _, target in ipairs(source.slot == opts.sourceSlot and source.targets or {}) do
      if target.slot == opts.targetSlot then
        local party = game.player.party
        local from, to = party[source.slot], party[target.slot]
        local amount = math.min(source.cost, to.maxHp - to.hp)
        from.hp, to.hp = from.hp - amount, to.hp + amount
        game.audio:effect(0x56f)
        return true
      end
    end
  end
  return nil, "softboiled target unavailable"
end

function N.pictured(_, mon)
  return { species = mon.id, form = mon.form or 0, gender = mon.gender, shiny = mon.shiny == true, egg = mon.egg == true, native = mon }
end
function N.portrait(game, mon, back)
  game.modArt = game.modArt or require("src.core.game5.battle.Art").new(game.cart)
  local atlas, quad = game.modArt:pose({ id = mon.species, form = mon.form, gender = mon.gender, shiny = mon.shiny }, 0, back)
  return { image = atlas.image, quad = quad, width = atlas.width, height = atlas.height }
end
function N.icon(game, mon)
  local id = mon.egg and 650 or mon.species
  return require("src.core.game4.UiArt").tiles(game.cart, "a/0/0/7", id * 2 + 7, 0, 4, 4, {
    palette = mon.egg and 1 or game.cart:member("menu_tables", 0):byte(id + 1) % 16,
    ramp = not mon.egg and DSSprites.monRamp(id) or nil })
end
function N.itemIcon(game, id)
  local tile, palette = Inventory.icon(game.cart, id)
  return require("src.core.game4.UiArt").tiles(game.cart, "a/0/2/5", tile, palette, 4, 4)
end
local function hero(game) return game.player.gender == "girl" and 9 or 6 end
function N.playerSprite(game) return DSSprites.look(hero(game)) end
function N.person(game, number, facing, player)
  local texture = player and hero(game) or game.field.models[number]
  local image, mirror = game.field:view():sprite(texture, facing, 0)
  return DSPictures.whole(image, { mirror = mirror and true or false })
end

N.pockets = { "ITEMS", "MEDICINE", "TMS_HMS", "BERRIES", "KEY_ITEMS" }
function N.pocketName(game, pocket) return game.text:get(55, pocket - 1) end
function N.bag(game, pocket)
  local out = {}
  for _, id in ipairs(Inventory.list(game.cart, game.player)) do
    if Inventory.info(game.cart, id).pocket == pocket - 1 then
      out[#out + 1] = { number = id, name = game.text:get(54, id), count = Inventory.count(game.player, id) }
    end
  end
  return out
end
function N.usable(game, id) return Inventory.usable(game.cart, id) and true or false end
function N.use(game, id, slot) game:useItem(id, slot) end

function N.actions(game)
  local p, out = game.player, {}
  local function add(id, label, use)
    out[#out + 1] = { id = id, label = label, use = use }
    return out[#out]
  end
  if Inventory.count(p, Ride.item) > 0 and Ride.usable(game) then
    add("bicycle", p.cycling and "BIKE OFF" or "BICYCLE", function() return Ride.toggle(game) end)
  end
  if Inventory.count(p, Fishing.item) > 0 and Fishing.spot(game) then
    local rod = Records.name(game, "item", Fishing.item)
    add("fish", "FISH", function(opts)
      if opts.rod and opts.rod ~= rod then return nil, "fishing rod unavailable" end
      game:event(Fishing.use)
      return true
    end).rods = { { id = rod, label = game.text:get(54, Fishing.item) } }
  end
  local function move(number, id)
    local mon = Services.user(p, number)
    if not mon then return end
    add(id, DSWorldAPI.moveLabel(id), function()
      game:event(FieldMoves.use, number, mon)
      return true
    end)
  end
  local faced = Services.faces(game)
  if moves[faced] then move(faced, moves[faced])
  elseif ashore(game) then
    add("surf", "LEAVE WATER", function()
      game:interact()
      return true
    end)
  end
  if Services.exit(game) then move(91, "dig") end
  if game.field:zone(p.map).fly then move(100, "teleport") end
  if FieldMoves.open(game) then move(230, "sweet_scent") end
  local built, healers, seen = {}, nil, {}
  for slot, mon in ipairs(p.party) do built[slot] = DSRecords.mon(mon, 5, game.data) end
  for slot, mon in ipairs(p.party) do
    for _, row in ipairs(mon.moves) do
      local id = healing[row.id]
      if id then
        healers = healers or DSWorldAPI.healers(built)
        if healers[slot] then
          if not seen[id] then
            local list = {}
            seen[id] = list
            add(id, DSWorldAPI.moveLabel(id), function(opts) return share(game, list, opts) end).sources = list
          end
          table.insert(seen[id], healers[slot])
        end
      end
    end
  end
  return out
end

function N.townMap(game)
  local TownMap = require("src.core.game5.menu.TownMap")
  local rows = TownMap.rows(game)
  game.cart:archive(TownMap.art)
  local map = { width = 256, height = 192, places = {},
    draw = function(x, y, scale) TownMap.picture(game, x, y, scale) end }
  for i, row in ipairs(rows) do
    if row.current then map.x, map.y = row.x, row.y end
    map.places[i] = { mapId = Lifecycle.mapId(game, row.map), name = row.name, region = "UNOVA",
      x = row.x, y = row.y, width = row.width, height = row.height, visited = row.visited, fly = row.fly and true or false, current = row.current }
  end
  return map
end

function N.busy(game)
  if game.adopted and game.adopted.battle then return "battle" end
  if game.mode == "dialogue" then return "dialog" end
  if game.mode ~= "field" then return "menu" end
  if game.script or game.pending then return "script" end
  if game.motion or game.route then return "moving" end
  return not N.idle(game) and "script" or nil
end

local drops = { ["zone:223"] = true, ["zone:160"] = true, ["zone:161"] = true }
local letters = { [4] = "g", [6] = "g", [114] = ">", [115] = "<", [117] = "v", [212] = "C" }
function N.overview(game, map, all)
  local field = game.field
  local p = map == game.player.map and game.player or probe(game, map, 0, 0)
  local zone = field:zone(p.map)
  local left, top, right, bottom = 0, 0, 0, 0
  if zone.matrix.owners then
    left, top = math.huge, math.huge
    for cy = 0, zone.matrix.height - 1 do
      for cx = 0, zone.matrix.width - 1 do
        local _, owner = field:cell(p, cx, cy)
        if owner == zone.id then
          left, right = math.min(left, cx * 32), math.max(right, (cx + 1) * 32)
          top, bottom = math.min(top, cy * 32), math.max(bottom, (cy + 1) * 32)
        end
      end
    end
    if right == 0 then return end
  else
    local room = field:room(p)
    local block = room and field:block(room)
    right = block and block.width or zone.matrix.width * 32
    bottom = block and block.height or zone.matrix.height * 32
  end
  local plan = field:supportsRail(p.map) and Rails.plan(field, p)
  if plan then
    left, top = math.min(left, plan.left), math.min(top, plan.top)
    right, bottom = math.max(right, plan.right), math.max(bottom, plan.bottom)
  end
  local function spot(row, x, y) return Rails.spot(field, p, x or row.x, y or row.y, row.rail) end
  local warps, markers = {}, {}
  for i = 0, zone.warpCount - 1 do
    local warp = zone.warps[i]
    if warp.rail then
      local x, y = spot(warp, warp.x + math.floor(warp.width / 2), warp.y + math.floor(warp.height / 2))
      if not x then
        local target = Rails.landing(field, p, p.map, warp)
        if target then x, y = spot(target) end
      end
      if x then
        markers[#markers + 1], warps[x .. ":" .. y] = { kind = "warp", x = x, y = y }, true
        left, right = math.min(left, x), math.max(right, x + 1)
        top, bottom = math.min(top, y), math.max(bottom, y + 1)
      end
    else
      markers[#markers + 1] = { kind = "warp", x = warp.x, y = warp.y }
      for y = warp.y, warp.y + math.max(1, warp.height) - 1 do
        for x = warp.x, warp.x + math.max(1, warp.width) - 1 do warps[x .. ":" .. y] = true end
      end
    end
  end
  local name = Lifecycle.mapId(game, map)
  local Rewards = require("src.core.game5.script.Rewards")
  for _, actor in ipairs(field:actors(p)) do
    local x, y = spot(actor)
    local number = x and require("src.core.game5.script.Trainers").number(actor)
    if number then
      markers[#markers + 1] = { kind = "trainer", x = x, y = y, facing = actor.dir,
        id = name .. "_obj_" .. tostring(actor.id), trainerId = number, name = N.words(game, 190, number),
        sprite = actor.look or N.sprite(game, actor.model) and actor.model or nil,
        defeated = p.defeatedTrainers and p.defeatedTrainers[number] and true or false }
    end
  end
  local function pickup(kind, row, script, id, taken)
    local x, y = spot(row)
    if not x or taken and not all then return end
    local item, count = Rewards.holds(game.cart, script)
    markers[#markers + 1] = { kind = kind, x = x, y = y, id = name .. id, taken = taken,
      item = Records.name(game, "item", item), count = count }
  end
  local shown = {}
  for _, actor in ipairs(field:actors(p)) do shown[actor.id] = actor end
  for _, actor in ipairs(zone.list) do
    if actor.script and actor.script >= 7000 and actor.script <= 7305 then
      local taken = actor.flag ~= 0 and p.flags[actor.flag] and true or false
      if shown[actor.id] or taken then
        pickup("item", shown[actor.id] or actor, actor.script, "_obj_" .. tostring(actor.id), taken)
      end
    end
  end
  for _, sign in ipairs(zone.signs) do
    if sign.script >= 8000 and sign.script <= 8176 then
      pickup("hidden", sign, sign.script, "_hidden_" .. sign.id,
        p.flags[Rewards.hiddenFlag(game.cart, sign.script)] and true or false)
    end
  end
  local at = probe(game, p.map, p.x, p.y)
  return { left = left, top = top, width = right - left, height = bottom - top, at = function(x, y, detail)
    if warps[x .. ":" .. y] then return "+" end
    if plan and plan.cells[x .. ":" .. y] then return "." end
    local _, owner = field:gridCell(at, x, y)
    if field:mapName(owner) ~= p.map then return " " end
    local attr, open = field:attribute(at, x, y), field:walkable(at, x, y)
    if attr == 63 then return "~" end
    local letter = detail and letters[attr]
    if letter and (letter ~= "v" or drops[p.map]) and (letter ~= "g" or open) then return letter end
    return open and "." or " "
  end }, markers
end

function N.liveMaps(game)
  local p, field = game.player, game.field
  local out = { { mapId = Lifecycle.mapId(game), ox = 0, oy = 0, active = true } }
  if not field:zone(p.map).matrix.owners or p.rail then return out end
  local seen, near = { [p.map] = true }, {}
  local cx, cy = math.floor(p.x / 32), math.floor(p.y / 32)
  for y = cy - 1, cy + 1 do
    for x = cx - 1, cx + 1 do
      local _, owner = field:cell(p, x, y)
      local map = owner and field:mapName(owner)
      if map and not seen[map] and field:zone(map) then
        seen[map] = true
        near[#near + 1] = Lifecycle.mapId(game, map)
      end
    end
  end
  table.sort(near)
  for _, id in ipairs(near) do out[#out + 1] = { mapId = id, ox = 0, oy = 0, active = false } end
  return out
end

function N.invalidate(game, map)
  game.field.zones[map] = nil
  game.battle.data.areas = {}
end

function N.clock(game)
  local Clock = require("src.core.game5.Clock")
  local date = Clock.date(game.player)
  return { weekday = date.wday - 1, hour = date.hour, minute = date.min, period = Clock.period(game), season = Clock.season(game) }
end

function N.weekly(game)
  local p, out = game.player, {}
  local limits = require("src.core.game5.Clock").limits[N.clock(game).season]
  local function add(row)
    row.map = game.field:mapName(row.map)
    if row.map then out[#out + 1] = row end
  end
  local clear = p.flags[0x960] == true
  local function done(id) return p.flags[id] == true end
  -- a/0/5/7 52 +0x53
  add({ id = "CAFE_WAREHOUSE", kind = "gift", map = 26, days = { 3 }, item = 31, done = done(0xAB0) })
  -- a/0/5/7 66 +0x46
  add({ id = "CASTELIACONE", kind = "shop", map = 33, days = { 2 }, seasons = { 1, 2, 3 }, item = 591 })
  -- a/0/5/7 78 +0x25a
  add({ id = "ROYAL_UNOVA", kind = "cruise", map = 39, from = limits[3], to = limits[4], done = done(0xAC2), locked = not clear })
  -- a/0/5/7 306 +0x10
  add({ id = "MUSHARNA", kind = "pokemon", map = 153, days = { 5 }, species = 518, done = done(0xABC), locked = not clear })
  -- a/0/5/7 508 +0x87
  add({ id = "BLACK_EMPIRE", kind = "battle", map = 254, days = { 5 }, from = limits[3], to = 24,
    locked = (p.vars and p.vars[0x40a4] or 0) == 0 })
  -- a/0/5/7 836 +0x6d
  add({ id = "ANVILLE_TRADERS", kind = "trade", map = 418, days = { 0, 6 } })
  local today = require("src.core.game5.field.Outbreak").current(game.cart, p)
  if today then add({ id = "OUTBREAK", kind = "outbreak", map = today.zone, species = today.species }) end
  return out
end
function N.placeName(game, map) return game.text:get(89, game.field:zone(map).place) end

function N.egg(game, mon)
  return mon.friendship, require("src.core.game5.Breeding").left(game, mon)
end

function N.dayCare(game)
  local p = game.player
  local s = p.services or {}
  local care, boarders = s.care or {}, {}
  for i, entry in ipairs(care) do
    boarders[i] = { mon = entry.mon, row = Records.read(game, entry.mon), level = entry.level, now = entry.mon.level,
      fee = 100 * (1 + entry.mon.level - entry.level) }
  end
  local two = care[2] and care[2].mon
  local chance = two and require("src.core.game5.Breeding").native(game.battle.data, p, care[1].mon, two) or 0
  return { boarders = boarders, compatibility = chance, egg = s.eggWaiting == true,
    steps = two and not s.eggWaiting and 17 - (s.eggSteps or 0) or nil, chance = chance / 1600 }
end

local unsupported = { activeBlockAt = true, replaceBlock = true }
return DSWorldAPI.new(N, function(name)
  if name == "gear" or name == "openGear" or name == "tuneRadio" then return false, "not on Black or White: they have no Pokégear" end
  if DSWorldAPI.methods[name] then return true end
  return false, unsupported[name] and "not on Black or White: their maps are 3D models, not blocks" or "not available on Black or White"
end)
