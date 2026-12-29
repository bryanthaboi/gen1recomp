local DSPictures = require("src.mods.DSPictures")
local DSSprites = require("src.mods.DSSprites")
local DSWorldAPI = require("src.mods.DSWorldAPI")
local Cart = require("src.import.gen4.Cart")
local State = require("src.core.game4.State")
local Ids = require("src.mods.gen4.Ids")
local Records = require("src.mods.gen4.Records")
local Actors = require("src.core.game4.Actors")
local Maps = require("src.core.game4.Maps")
local Identity = require("src.core.game4.Identity")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Merge = require("src.mods.Merge")
local N = {}

local function field(name) return require("src.core.game4.field." .. name) end

function N.block() return { tileSize = 16, cellSize = 16, coordinateBase = 0, kind = "tile" } end
function N.map(_, id)
  local map = Ids.mapNumber(id)
  return map and Maps[map] and map
end
function N.name(_, map) return Ids.map(map) end
function N.inside(game, map, x, y)
  local cell = game.world:cell(map, x, y)
  return cell ~= nil and cell.map == map
end
function N.landing(game, map, x, z)
  return game.world:canStand(map, x, z, nil, nil, true)
end
function N.species(game, id) return Records.number(game, "species", id) end
function N.item(game, number) return Records.name(game, "item", number) end
function N.itemNumber(game, id) return Records.number(game, "item", id) end
function N.speciesNumber(game, id) return Records.number(game, "species", id) end
function N.speciesName(game, number) return Records.name(game, "species", number) end

function N.overworld(game) return game.world end
function N.current(game)
  local p = game.player
  return { mapId = Ids.map(p.map), x = p.x, y = p.z, facing = p.dir,
    elevation = game.scene:height(p.map, p.x, p.z, p.y), block = N.block() }
end
function N.party(game)
  local out = {}
  for slot, record in ipairs(game.player.party) do out[slot] = Records.mon(game.cart, record, game.player) end
  return out
end
N.wording = { nature = { names = 34, first = 0, last = 24 },
  ability = { names = 720, text = 722, first = 1, last = 123 } }
function N.words(game, bank, id) return Rules.message(game.cart, bank, id) end
function N.detail(game, record)
  local mon = Roster.mon(game.cart, Merge.deepCopy(record))
  return { gender = mon.gender, form = mon.form, nature = Identity.nature(record), ability = mon.ability,
    friendship = mon.friendship, ivs = record.ivs or record.iv, evs = record.evs, experience = mon.experience,
    curve = function(level) return mon.growth.u32(level * 4) end }
end

function N.idle(game)
  return State.open(game) and game:roaming() and not game.motion and not game.saving
end
N.open = State.open
function N.swap(game, from, to)
  local ok, why = State.swapParty(game, from, to)
  if ok then game:effect(1695) end
  return ok, why
end
function N.flag(game, id) return (State.flag(game.player, id)) end
N.setFlag = State.setFlag

function N.warp(game, map, x, z, facing, opts, done)
  local dir = facing or game.player.dir
  if opts.keepMusic then game.keepSong = game.audio.id end
  if opts.arrive == "fly" then field("Fly").warp(game, map, x, z)
  elseif opts.arrive == "teleport" then field("Escape").warp(game, { map = map, x = x, z = z, dir = dir })
  else
    field("Show").start(game, function(show)
      if opts.fade ~= false then
        show:leave(map)
        show:fadeOut(false)
        repeat show:wait(1) until show:faded()
      end
      if not show:warp({ map = map, x = x, z = z, dir = dir }) or opts.fade == false then return end
      show:fadeIn(false)
      repeat show:wait(1) until show:faded()
    end)
  end
  game.motion.after = function()
    if facing then game.player.dir = facing end
    done()
  end
  return true
end

local flight = 19
local function fieldMove(game, slot, number)
  local MenuMoves = field("MenuMoves")
  for _, row in ipairs(MenuMoves.of(game.player.party[slot])) do
    if row.move == number then return row end
  end
end
function N.flyer(game)
  for slot in ipairs(game.player.party) do
    local row = fieldMove(game, slot, flight)
    if row then return not field("MenuMoves").refusal(game, row) and slot or nil end
  end
end
function N.fly(game, slot, map)
  local Spawns = field("Spawns")
  local town = Spawns.town(map)
  if not town or not game.player.flags[tostring(Spawns[town].flag)] then return false end
  if not require("src.core.game4.FlyMap").reaches(game, map) then return false end
  field("Fly").start(game, slot, map)
  return true
end

function N.wild(game, species, level, done)
  game:startBattle(species, level, function(result)
    if result == "lost" then game:whiteOut() end
    done()
  end)
end

function N.object(game, map, id) return game.world:object(map, id) end
function N.show(game, map, object, visible, set)
  local p = game.player
  if object.item then
    p.taken = p.taken or {}
    p.taken[map .. ":" .. object.id] = not visible or nil
  elseif object.flag ~= 0 then
    local ok, why = (set or State.setFlag)(game, object.flag, not visible)
    if not (set or ok) then return nil, why end
  elseif p.map ~= map then return nil, "object has no saved visibility" end
  object.hidden = not visible
  return true
end

function N.sprite(_, number) return Actors.known(number) end
function N.npcs(game)
  game.world.extras = game.world.extras or {}
  return game.world.extras
end
local strolls = { any = 3, vertical = 4, horizontal = 5 }
function N.spawn(game, map, def)
  local radius = def.radius
  return { id = def.id, look = def.look, sprite = def.sprite, movement = strolls[def.walks] or 0, type = 0, flag = 0, script = 0,
    dir = def.dir, range = 0, param0 = 0, param1 = 0, param2 = 0, x = def.x, z = def.y, hidden = false,
    floor = game.world:height(map, def.x, def.y),
    home = { x = def.x, z = def.y, dir = def.dir, rangeX = radius and radius.x or -1, rangeZ = radius and radius.y or -1 } }
end
function N.rebuild(game, map)
  local world = game.world
  if game.player.map ~= map then return world:resetObjects(map) end
  local state = world:snapshot(map)
  world:resetObjects(map)
  world:restore(map, state)
end

local directions = { up = 0, down = 1, left = 2, right = 3 }
function N.y(object) return object.z end
function N.move(game, object, dir, tiles, done)
  field("Wander").settle(object)
  local walk = tiles == 0 and 32 or 12
  field("Show").start(game, function(show) show:play({ object }, { { walk + directions[dir], math.max(1, tiles) } }) end)
  game.motion.after = function()
    object.floor = game.world:height(game.player.map, object.x, object.z, object.floor)
    done()
  end
end
function N.step(game, object, dir) field("Wander").step(game, object, dir) end
function N.moving(object) return field("Wander").moving(object) end
function N.place(game, object, x, z, dir)
  field("Wander").settle(object)
  object.x, object.z, object.dir = x, z, dir
  object.floor = game.world:height(game.player.map, x, z, object.floor)
end
function N.passable(_, object, passable) object.passable = passable or nil end
N.PERSON = 1
function N.appearance(_, object, sprite, look) object.sprite, object.look = sprite, look end
function N.stepFrom(game, map, x, z, dir, from)
  local p, world = game.player, game.world
  local here = map == p.map and x == p.x and z == p.z
  local tile = world:tile(map, x, z)
  if not tile or tile >= 0x8000 then return nil, "blocked" end
  local travel, lift = p.travel, p.liftUp
  if from.travel ~= nil then travel = from.travel or nil end
  if from.lift ~= nil then lift = from.lift end
  local dest, why = world:step(map, x, z, dir, p.starter, lift,
    { y = from.elevation or here and p.y or world:height(map, x, z), travel = travel })
  if not dest or not dest.x or not dest.z then
    return nil, why == "object" and "person" or why == "boundary" and "boundary" or "blocked"
  end
  if dest.land then travel = nil end
  return { map = dest.map, x = dest.x, y = dest.z, facing = dest.dir, elevation = dest.y,
    jump = dest.jump == true, warp = dest.warp == true, travel = travel or false, lift = dest.liftUp }
end
function N.canStep(game, object, dir) return field("Wander").free(game, object, dir) end

function N.scripts() return require("src.world.game4.Scripts") end

local hours = { MORN = 6, DAY = 12, NITE = 22 }
function N.encounterOption(key, value) return key == "daytime" and hours[value] ~= nil end
function N.encounters(game, map, water, opts)
  local bank, out = Maps[map].land, {}
  if not bank then return 0, out end
  local Wild = require("src.core.game4.battle.Wild")
  local table = field("Swarm").table(game.cart, game.player, map, Wild.table(game.cart, bank))
  local rate = Wild.slots(table, water, hours[opts.daytime] or os.date("*t").hour, out)
  return (water and 0.4 or 0.2) * math.min(100, rate) / 100, out
end

local label = DSWorldAPI.moveLabel

local function sources(game)
  local built = {}
  for slot, record in ipairs(game.player.party) do built[slot] = Records.mon(game.cart, record, game.player) end
  return DSWorldAPI.healers(built)
end

local function share(game, list, opts)
  for _, source in ipairs(list) do
    for _, target in ipairs(source.slot == opts.sourceSlot and source.targets or {}) do
      if target.slot == opts.targetSlot then
        local amount = math.min(source.cost, target.maxHp - target.hp)
        local ok, why = State.change(game, function(p)
          p.party[source.slot].hp = source.hp - amount
          p.party[target.slot].hp = target.hp + amount
        end)
        if ok then game:effect(1516) end
        return ok, why
      end
    end
  end
  return nil, "softboiled target unavailable"
end

local function graphic(name) return require("src.core.game4." .. name) end
function N.pictured(game, record)
  local mon = Roster.mon(game.cart, Merge.deepCopy(record))
  return { species = record.species, form = mon.form, gender = mon.gender, shiny = mon.shiny == true, pid = record.pid,
    egg = record.egg and true or false, native = record }
end
function N.portrait(game, mon, back)
  local look = graphic("Forms").look(mon.species, mon.form, mon.pid)
  return DSPictures.whole(graphic("battle.Portrait").get(game.cart, look, back, 1, mon.gender == 1, mon.shiny))
end
function N.icon(game, mon)
  local member, palette = graphic("Mail").icon(game.cart, mon)
  return graphic("UiArt").tiles(game.cart, "a/0/2/0", member, 0, 4, 4,
    { palette = palette, ramp = not mon.egg and DSSprites.monRamp(mon.species) or nil })
end
function N.itemIcon(game, id) return graphic("Inventory").icon(game.cart, id) end
function N.playerSprite(game) return game.player.sprite or 0 end
function N.person(game, number, facing)
  local pose = game.scene.actors:image(number, facing, 0)
  return DSPictures.whole(pose and pose.image, { mirror = false })
end

N.pockets = { "ITEMS", "MEDICINE", "BALLS", "TMS_HMS", "BERRIES", "MAIL", "BATTLE_ITEMS", "KEY_ITEMS" }
function N.pocketName(game, pocket) return (Rules.message(game.cart, 10, 119 + pocket):match("^(.-) Pocket")) end
function N.bag(game, pocket)
  local Inventory, out = require("src.core.game4.Inventory"), {}
  for i, id in ipairs(Inventory.list(game.player, pocket)) do
    out[i] = { number = id, name = Inventory.name(game.cart, id), count = Inventory.count(game.player, id) }
  end
  return out
end
function N.usable(game, id) return require("src.core.game4.Bag").usable(game.cart, id) end
function N.use(game, id, slot) require("src.core.game4.Bag").useOne(game, id, slot) end

local rods = { 445, 446, 447 }
function N.actions(game)
  local p, out = game.player, {}
  local Inventory, Travel, Fishing = require("src.core.game4.Inventory"), field("Travel"), field("Fishing")
  local MenuMoves = field("MenuMoves")
  if Inventory.count(p, Travel.item) > 0 and not Travel.refusal(game) then
    out[#out + 1] = { id = "bicycle", label = Travel.riding(p) and "BIKE OFF" or "BICYCLE", use = function()
      Travel.set(game, not Travel.riding(p) and "bike" or nil)
      return true
    end }
  end
  local own = {}
  for _, rod in ipairs(rods) do
    if Inventory.count(p, rod) > 0 then
      own[#own + 1] = { id = Records.name(game, "item", rod), label = Inventory.name(game.cart, rod), number = rod }
    end
  end
  if own[1] and not Fishing.refusal(game) then
    local shown = {}
    for i, rod in ipairs(own) do shown[i] = { id = rod.id, label = rod.label } end
    out[#out + 1] = { id = "fish", label = "FISH", rods = shown, use = function(opts)
      for _, rod in ipairs(own) do
        if rod.id == opts.rod or not opts.rod and not own[2] then
          Fishing.start(game, rod.number)
          return true
        end
      end
      return nil, "fishing rod unavailable"
    end }
  end
  local seen, healers = {}, nil
  for slot, record in ipairs(p.party) do
    for _, row in ipairs(MenuMoves.of(record)) do
      local id = Records.name(game, "move", row.move):lower()
      if row.heals then
        healers = healers or sources(game)
        if healers[slot] then
          if not seen[id] then
            local list = {}
            seen[id] = list
            out[#out + 1] = { id = id, label = label(id), sources = list,
              use = function(opts) return share(game, list, opts) end }
          end
          table.insert(seen[id], healers[slot])
        end
      elseif row.move ~= flight and not seen[id] and not MenuMoves.refusal(game, row) then
        seen[id] = true
        out[#out + 1] = { id = id, label = label(id), use = function()
          MenuMoves.use(game, row, slot)
          return true
        end }
      end
    end
  end
  return out
end

function N.townMap(game)
  local FlyMap = require("src.core.game4.FlyMap")
  local rows, map = FlyMap.rows(game)
  local image, quad = FlyMap.picture(game)
  function map.draw(x, y, scale) love.graphics.draw(image, quad, x or 0, y or 0, 0, scale or 1) end
  map.places = {}
  for i, row in ipairs(rows) do
    map.places[i] = { mapId = Ids.map(row.map), name = N.words(game, 279, Maps.all[row.section].section), region = row.region:upper(),
      x = row.x, y = row.y, width = row.width, height = row.height, visited = row.visited, fly = row.fly, current = row.current }
  end
  return map
end

function N.busy(game)
  if game.battle then return "battle" end
  if game.dialog or game.choice then return "dialog" end
  if game.menu or game.pc or game.list or game.namingScreen or game.saving then return "menu" end
  if game.motion then return "moving" end
  return not N.idle(game) and "script" or nil
end

-- src/metatile_behavior.c:8
local letters = { [2] = "g", [3] = "G", [56] = ">", [57] = "<", [58] = "^", [59] = "v",
  [60] = "S", [61] = "S", [62] = "S", [94] = "S", [95] = "S", [105] = "D", [106] = "S", [107] = "S", [128] = "C" }
function N.overview(game, map, all)
  local p, world = game.player, game.world
  local left, top, right, bottom = world:bounds(map)
  if not left then return end
  local warps, markers = {}, {}
  for _, warp in ipairs(world:warps(map)) do
    warps[warp.x .. ":" .. warp.z] = true
    markers[#markers + 1] = { kind = "warp", x = warp.x, y = warp.z }
  end
  for _, object in ipairs(world:objects(map)) do
    if object.trainer then
      markers[#markers + 1] = { kind = "trainer", x = object.x, y = object.z, facing = object.dir,
        id = Ids.map(map) .. "_obj_" .. tostring(object.id), trainerId = object.trainer, name = N.words(game, 729, object.trainer),
        sprite = object.look or Actors.sprite(p, object.sprite),
        defeated = p.trainers[tostring(object.trainer)] and true or false }
    end
  end
  local shown = {}
  for _, object in ipairs(world:objects(map)) do shown[object] = true end
  for _, object in ipairs(world:allObjects(map)) do
    local taken = object.item and (type(p.taken) == "table" and p.taken[map .. ":" .. object.id]
      or object.flag ~= 0 and p.flags[tostring(object.flag)]) and true or false
    if object.item and (shown[object] or taken and all) then
      markers[#markers + 1] = { kind = "item", x = object.x, y = object.z, taken = taken,
        id = Ids.map(map) .. "_obj_" .. tostring(object.id), item = N.item(game, object.item), count = object.quantity }
    end
  end
  for _, spot in ipairs(game.events:mapData(map).background) do
    local taken = spot.kind == 2 and p.flags[tostring(spot.id - 7200)] and true or false
    if spot.kind == 2 and (all or not taken) then
      markers[#markers + 1] = { kind = "hidden", x = spot.x, y = spot.z, taken = taken,
        id = Ids.map(map) .. "_hidden_" .. spot.id, item = N.item(game, field("HiddenItems")[spot.id]), count = 1 }
    end
  end
  return { left = left, top = top, width = right - left, height = bottom - top, at = function(x, z, detail)
    local cell, tile = world:cell(map, x, z), world:tile(map, x, z)
    local inside = cell and cell.map == map and tile
    local letter = detail and inside and letters[tile % 256]
    if warps[x .. ":" .. z] then return (letter == "D" or letter == "S") and letter or "+" end
    if not inside then return " " end
    if letter and (letter ~= "g" and letter ~= "G" or tile < 0x8000) then return letter end
    if world.water[tile % 256] then return "~" end
    return tile < 0x8000 and "." or " "
  end }, markers
end

function N.liveMaps(game)
  local here = game.player.map
  local out, seen = { { mapId = Ids.map(here), ox = 0, oy = 0, active = true } }, { [here] = true }
  for map in pairs(game.scene.shown or {}) do
    if not seen[map] and Ids.map(map) then
      seen[map] = true
      out[#out + 1] = { mapId = Ids.map(map), ox = 0, oy = 0, active = false }
    end
  end
  table.sort(out, function(a, b)
    if a.active ~= b.active then return a.active end
    return a.mapId < b.mapId
  end)
  return out
end

function N.invalidate(game, map)
  game.world.encounters = {}
  N.rebuild(game, map)
end

local function pokegear(game)
  if not game.player.gear or game.events and game.events.pendingGear then return nil, "no Pokégear yet" end
  return require("src.core.game4.Gear")
end
function N.gear(game)
  local Gear, why = pokegear(game)
  if not Gear then return nil, why end
  local Calls, p = require("src.core.game4.Calls"), game.player
  local ring = field("Phone").ringing(game)
  local signal = Maps.all[p.map].callOut and true or false
  local out = { cards = { "settings" }, contacts = {}, stations = {}, ringing = ring and ring.contact,
    radioOn = game.audio ~= nil and game.audio.radio ~= nil }
  if p.radioCard then
    out.cards[#out.cards + 1] = "radio"
    out.stations = require("src.core.game4.Radio").heard(p, game.dialogue, out.radioOn)
  end
  if p.mapCard then out.cards[#out.cards + 1] = "map" end
  out.cards[#out.cards + 1] = "phone"
  for i, id in ipairs(Gear.listed(game.cart, p)) do
    local entry = Calls.entry(game.cart, id)
    out.contacts[i] = { id = id, name = Gear.callerName(game, id), trainerClass = Gear.role(game.dialogue, entry.class),
      mapId = Ids.map(entry.map), canCall = signal, wantsRematch = Calls.seeking(p, id), hasGift = Calls.gift(p, id) > 0 }
  end
  return out
end
local function has(rows, id)
  for _, row in ipairs(rows) do if row == id or type(row) == "table" and row.id == id then return true end end
end
function N.openGear(game, card, contact)
  local gear, why = N.gear(game)
  if not gear then return nil, why end
  card = card or "phone"
  if not has(gear.cards, card) then return nil, "no such card: " .. tostring(card) end
  if contact ~= nil and (card ~= "phone" or not has(gear.contacts, contact)) then return nil, "no such contact" end
  if not require("src.core.game4.FieldMenu").openGear(game, card, contact) then return nil, "no Pokégear in here" end
  return true
end
function N.tuneRadio(game, id)
  local gear, why = N.gear(game)
  if not gear then return nil, why end
  if not game.player.radioCard then return nil, "no Radio Card" end
  if id ~= nil and not has(gear.stations, id) then return nil, "no such station here" end
  local device = require("src.core.game4.Gear").new(game.cart, game.player)
  if not device.radio then return nil, "the radio needs a new import" end
  device.audio, device.game = game.audio, game
  device.radio:tune(id)
  return true
end

function N.clock()
  local date = os.date("*t")
  local h = date.hour
  return { weekday = date.wday - 1, hour = h, minute = date.min,
    period = h < 4 and 4 or h < 10 and 0 or h < 17 and 1 or h < 20 and 2 or 3 }
end

-- files/fielddata/script/scr_seq: 0962_W40, 0225_R29, 0938_T29, 0243_R36, 0232_R32, 0941_T30, 0246_R37
local siblings = {
  { "MONICA", 94, 1, 244, 0xD7 }, { "TUSCANY", 33, 2, 248, 0xD8 }, { "WESLEY", 88, 3, 241, 0xD5 },
  { "ARTHUR", 40, 4, 238, 0xB1 }, { "FRIEDA", 36, 5, 245, 0xD9 }, { "SANTOS", 89, 6, 237, 0xD4 },
  { "SUNNY", 41, 0, 242, 0xA5 },
}
function N.weekly(game)
  local p, out = game.player, {}
  local function flag(id) return p.flags[tostring(id)] == true end
  local function var(id) return p.vars and p.vars[tostring(id)] or 0 end
  local function add(row) out[#out + 1] = row end
  local met = var(0x4094) == 7
  for _, row in ipairs(siblings) do
    add({ id = row[1], kind = "sibling", map = row[2], days = { row[3] }, item = not met and row[4] or nil,
      done = flag(met and 0xABC or row[5]) })
  end
  -- files/fielddata/script/scr_seq/scr_seq_0151.s:99
  for i, map in ipairs({ 102, 104 }) do
    add({ id = "BUG_CONTEST_" .. i, kind = "contest", map = map, days = { 2, 4, 6 }, done = flag(0xAA7) })
  end
  -- files/fielddata/script/scr_seq/scr_seq_0094_D37R0102.s:34
  local tunnel, takeover = 199, var(0x4077) == 3
  add({ id = "HAIRCUT_OLDER", kind = "haircut", map = tunnel, days = { 2, 4, 6 }, done = flag(0xAA0), locked = takeover })
  add({ id = "HAIRCUT_YOUNGER", kind = "haircut", map = tunnel, days = { 0, 3, 5 }, done = flag(0xAA0), locked = takeover })
  add({ id = "HERB_SHOP", kind = "shop", map = tunnel, days = { 0, 6 }, locked = takeover })
  add({ id = "BARGAIN_SHOP", kind = "shop", map = tunnel, days = { 1 }, from = 4, to = 10, done = flag(0xAB7), locked = takeover })
  -- files/fielddata/script/scr_seq/scr_seq_0903_T25R1005.s:17
  add({ id = "RETURN_FRUSTRATION", kind = "gift", map = 195, days = { 0 } })
  -- files/fielddata/script/scr_seq/scr_seq_0058_D25R0103.s:13
  add({ id = "LAPRAS", kind = "pokemon", map = 154, days = { 5 }, species = 131, done = flag(0xAB8) })
  -- files/fielddata/script/scr_seq/scr_seq_0008_D02R0102.s:11
  add({ id = "CLEFAIRY_DANCE", kind = "scene", map = 513, days = { 1 }, from = 20, to = 4, species = 35, done = flag(0xAB5) })
  local Swarm = field("Swarm")
  if Swarm.active(p) then
    local map, _, species = Swarm.today(game.cart, p)
    add({ id = "OUTBREAK", kind = "outbreak", map = map, species = species })
  end
  return out
end
function N.placeName(game, map) return N.words(game, 279, Maps.all[map].section) end

function N.egg(game, record)
  if not record.eggCycles then return end
  return record.eggCycles, field("Egg").left(game.cart, game.player, record)
end

function N.dayCare(game)
  local DayCare, p = field("DayCare"), game.player
  local care = p.daycare or { mons = {} }
  local boarders, last = {}, care.mons[2]
  for i, record in ipairs(care.mons) do
    local level = DayCare.grown(game.cart, record)
    boarders[i] = { mon = record, row = Records.mon(game.cart, record, p), level = record.level, now = level,
      fee = DayCare.price(game.cart, p, i) }
  end
  local chance = last and DayCare.chance(game.cart, p) or 0
  local steps = last and 255 - last.boarded % 256
  return { boarders = boarders, compatibility = chance, egg = care.egg ~= nil,
    steps = last and not care.egg and (steps == 0 and 256 or steps) or nil, chance = chance / 100 }
end

local unsupported = { activeBlockAt = true, replaceBlock = true }
return DSWorldAPI.new(N, function(name)
  if DSWorldAPI.methods[name] then return true end
  local label = Cart.labelFor()
  return false, unsupported[name] and "not on " .. label .. ": its maps are 3D models, not blocks"
    or "not available on " .. label
end)
