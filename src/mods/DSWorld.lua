local DSHost = require("src.mods.DSHost")
local DSMapScripts = require("src.mods.DSMapScripts")
local Runtime = require("src.mods.Runtime")
local DSWorld = {}

local lifecycles = { [4] = "src.core.game4.Lifecycle", [5] = "src.core.game5.Lifecycle" }

local function live(game) return game and game.data and game.player and DSHost.active(game) end
local function lifecycle(game) return require(lifecycles[game.mods.generation]) end
local function place(game, map) return lifecycle(game).mapId(game, map) end
local function save(game) return lifecycle(game).saveView(game) end

DSWorld.live, DSWorld.mapId = live, place

local function same(...) return ... end
local function no() return false end

local delta = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

function DSWorld.collision(game, allowed, dir, reason, x, y)
  if not (live(game) and Runtime.wantsHook("movement.collision")) then return allowed, reason end
  local p, d = game.player, delta[dir]
  local fromX, fromY = p.x, p.z or p.y
  local ctx = { map = { id = place(game) }, mover = p, dir = dir, fromX = fromX, fromY = fromY,
    toX = x or fromX + d[1], toY = y or fromY + d[2], reason = not allowed and (reason or "tile") or nil }
  local result = Runtime.call("movement.collision", same, allowed, ctx)
  return result and true or false, ctx.reason
end

function DSWorld.speed(game, seconds, ctx)
  if not (live(game) and Runtime.wantsHook("movement.speed")) then return seconds end
  local frames = math.max(1, math.floor(seconds * 60 + 0.5))
  ctx.player, ctx.input, ctx.save = game.player, require("src.core.Input"), save(game)
  local result = tonumber((Runtime.call("movement.speed", same, frames, ctx)))
  if not result or result ~= result or math.abs(result) == math.huge then return seconds end
  result = math.max(1, math.floor(result))
  return result == frames and seconds or result / 60
end

function DSWorld.warp(game, map, x, y, from)
  if not (live(game) and Runtime.wantsHook("warp.destination")) then return end
  local id = place(game, map)
  local m, nx, ny = Runtime.call("warp.destination", same, id, x, y, {
    warp = { x = from.x, y = from.y, destMap = id }, lastMap = place(game), data = game.data })
  m, nx, ny = m or id, tonumber(nx) or x, tonumber(ny) or y
  if m == id and nx == x and ny == y then return end
  local native = lifecycle(game).mapNumber(game, m)
  if not native or nx % 1 ~= 0 or ny % 1 ~= 0 then
    require("src.core.Logger").warn("warp.destination answered an unknown place: %s %s,%s",
      tostring(m), tostring(nx), tostring(ny))
    return
  end
  return native, nx, ny
end

local partner = setmetatable({}, { __mode = "k" })
function DSWorld.talking(game) return partner[game] end

local function respond(game, target, answer)
  if not DSMapScripts.active(game) then return answer() end
  local before = partner[game]
  partner[game] = target
  local done = DSMapScripts.talk(game, target)
  partner[game] = before
  if done then return true end
  return answer()
end

-- A person that a mod placed has no script: only the hook can answer for it.
function DSWorld.listens(game, target)
  return target.runtime and live(game) and Runtime.wantsHook("world.talk") or false
end

function DSWorld.talk(game, target, vanilla)
  local function answer() return respond(game, target, vanilla) end
  if not (live(game) and Runtime.wantsHook("world.talk")) then return answer(), false end
  local result, asked
  partner[game] = target
  Runtime.call("world.talk", function()
    asked, partner[game] = true, nil
    result = answer()
  end, game, target)
  partner[game] = nil
  return result, not asked
end

function DSWorld.spawned(game, objects)
  if not (live(game) and Runtime.wants("world.npc_spawned")) then return end
  local id, p, map = place(game), game.player, game.player.map
  for _, object in ipairs(objects) do
    if game.player ~= p or p.map ~= map then return end
    Runtime.emit("world.npc_spawned", { mapId = id, npcId = object.id, runtime = object })
  end
end

function DSWorld.engaged(game, npc, class, id, sight)
  if not (live(game) and Runtime.wants("world.trainer_engaged")) then return end
  Runtime.emit("world.trainer_engaged", { npc = npc, trainerClass = class, partyIndex = id,
    trainerId = id, mapId = place(game), sight = sight })
end

function DSWorld.boulder(game, id, x, y)
  if DSMapScripts.active(game) then
    DSMapScripts.boulder(game, require("src.mods.DSWorldAPI").find(DSMapScripts.world(game), game, place(game), game.player.map, id))
  end
  if not (live(game) and Runtime.wants("world.boulder_moved")) then return end
  Runtime.emit("world.boulder_moved", { mapId = place(game), npcId = id, x = x, y = y })
end

function DSWorld.blackedOut(game, map, x, y)
  if not (live(game) and Runtime.wants("world.blacked_out")) then return end
  Runtime.emit("world.blacked_out", { save = save(game),
    healTarget = { map = place(game, map), x = x, y = y } })
end

function DSWorld.beforeBattle(game, context, valid, start, cancel)
  if not (live(game) and Runtime.wantsHook("trainer.before_battle")) then return start() and false end
  local p, started = game.player, false
  context.mapId = place(game)
  local function continue(options)
    if started or not live(game) or game.player ~= p or not valid() then return false end
    started = true
    if type(options) == "table" and options.cancel == true then cancel() else start() end
    return true
  end
  local deferred = Runtime.call("trainer.before_battle", no, game, context, continue)
  if deferred ~= true and not started then continue() end
  return not started
end

function DSWorld.moveUser(game, move, vanilla)
  if not (live(game) and Runtime.wantsHook("fieldmove.eligibility")) then return vanilla() end
  local p = game.player
  local mon = Runtime.call("fieldmove.eligibility", function() return vanilla() end, move,
    { save = save(game), data = game.data, party = p.party, moveId = move })
  for _, own in ipairs(p.party) do
    if mon == own and not own.egg then return own end
  end
end

function DSWorld.toggled(game, map, id, visible)
  if not (live(game) and Runtime.wants("world.object_toggled")) then return end
  Runtime.emit("world.object_toggled", { mapId = map, objName = id, visible = visible })
end

function DSWorld.reloaded(game, map)
  if live(game) then Runtime.emit("map.reloaded", { mapId = map, reason = "invalidate" }) end
end

function DSWorld.encounterTable(game, dist, map, terrain, opts)
  if not (live(game) and Runtime.wantsHook("encounter.table")) then return dist end
  local result = Runtime.call("encounter.table", same, dist,
    { mapId = map, terrain = terrain, preview = true, opts = opts })
  return type(result) == "table" and result or dist
end

function DSWorld.scriptContext(game, id, object)
  return { game = game, save = save(game), mapId = place(game), scriptId = id,
    npcId = object and object.id, npc = object, overworld = { map = { id = place(game) } } }
end

function DSWorld.scriptStarted(game, id, object)
  if not (live(game) and (Runtime.wants("script.started") or Runtime.wants("script.ended"))) then return end
  local ctx = DSWorld.scriptContext(game, id, object)
  if Runtime.wants("script.started") then Runtime.emit("script.started", { ctx = ctx, key = id }) end
  return ctx
end

function DSWorld.scriptEnded(game, ctx, completed)
  if not (ctx and live(game) and Runtime.wants("script.ended")) then return end
  Runtime.emit("script.ended", { ctx = ctx, completed = completed == true, key = ctx.scriptId })
end

return DSWorld
