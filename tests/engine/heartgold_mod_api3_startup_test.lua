-- #2812: Real Game4 startup with one API 3 mod fixture.
-- Exercises normal launcher -> Game4:load() -> ModHost.start() -> Continue ->
-- real field events (map.entered, map.exited, world.stepped) -> mod.world map
-- read -> mod.storage persistence across a true cold Continue, with an untargeted
-- control that exercises the same save without running any mods.
-- Reuses tests.support.heartgold_session with zero manual Loader wiring.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness").suite("HeartGold API 3 startup")
local Session = require("tests.support.heartgold_session")

local MOD_ID = "hg_api3_startup"
local MOD_MANIFEST = ('{"id":"%s","name":"HG API3 Startup","version":"1.0.0",'
  .. '"api":3,"games":["%s"],"entry":"main.lua"}')
local MOD_MAIN = [[
local mod = ...
local out = mod.exports
local world = mod.world
local storage = mod.storage

out.events = {}
out.ended = 0
out.loaded = 0
out.ready = 0
out.steps = 0

mod.events:on("game.ready", function(ev)
  out.ready = out.ready + 1
  out.atTitle = ev.game == mod.game and mod.game.title ~= nil
end)

mod.hooks:wrap("input.step", function(next, game, dt)
  if game == mod.game and dt > 0 then out.steps = out.steps + 1 end
  return next(game, dt)
end)

mod.hooks:wrap("core.logic_speed", function(next, game)
  return out.speed or next(game)
end)

mod.hooks:wrap("render.hud", function(next, game, viewport)
  out.viewport = viewport
  return next(game, viewport)
end)

mod.events:on("flag.changed", function(ev)
  out.changed = ev.name
end)

mod.hooks:wrap("save.write", function(next, game)
  if out.veto then return false end
  return next(game)
end)

mod.events:on("save.writing", function()
  mod.save:set("lastMap", world:current().mapId)
end)

mod.events:on("mods.loaded", function()
  out.loaded = out.loaded + 1
end)

mod.events:on("map.entered", function(ev)
  local cur, why = world:current()
  out.events[#out.events + 1] = {
    kind = "map.entered",
    mapId = ev.mapId,
    via = ev.via,
    fromMapId = ev.fromMapId,
    curMap = cur and cur.mapId,
    curX = cur and cur.x,
    curY = cur and cur.y,
    curElevation = cur and cur.elevation,
    curWhy = why,
  }
end)

mod.events:on("map.exited", function(ev)
  out.events[#out.events + 1] = {
    kind = "map.exited",
    mapId = ev.mapId,
    toMapId = ev.toMapId,
  }
end)

mod.events:on("world.stepped", function(ev)
  local cur = world:current()
  out.events[#out.events + 1] = {
    kind = "world.stepped",
    mapId = ev.mapId,
    x = ev.x,
    y = ev.y,
    facing = ev.facing,
    curMap = cur and cur.mapId,
    curX = cur and cur.x,
    curY = cur and cur.y,
  }
  local prev = storage:read(mod.game, "visits")
  local count = (prev and prev.count or 0) + 1
  if cur.mapId == "AZALEA" then world:setFlag("mod:visited", true) end
  out.lastStepWriteOk, out.lastStepWriteCode = storage:write(mod.game, "visits", {
    count = count,
    lastMap = cur and cur.mapId,
    x = cur and cur.x,
    y = cur and cur.y,
  })
end)

mod.events:on("save.loaded", function()
  out.events[#out.events + 1] = { kind = "save.loaded" }
end)

mod.events:on("session.ending", function()
  out.ended = out.ended + 1
end)

function out.current() return world:current() end
function out.selected() return storage:selected(mod.game) end
function out.read(key) return storage:read(mod.game, key or "visits") end
function out.write(value, key) return storage:write(mod.game, key or "visits", value) end
function out.context() return storage:context(mod.game) end
function out.savedMap() return mod.save:get("lastMap") end
function out.visited() return world:getFlag("mod:visited") end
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

local function storageFiles(files)
  local out = {}
  for path, body in pairs(files) do
    if path:sub(1, 12) == "mod_storage/" then out[path] = body end
  end
  return out
end

-- Prepare an isolated session with real Events/Movement/Stage (no ROM required)
-- so Game4:place() and Game4:walk() -> Game4:arrive() run the genuine HeartGold
-- field event call sites (map.entered, map.exited, world.stepped).
local function bootSession(diskFiles, targeted)
  local files = copyTable(diskFiles or {})
  files["mods/" .. MOD_ID .. "/manifest.json"] = MOD_MANIFEST:format(MOD_ID, targeted and "heartgold" or "all")
  files["mods/" .. MOD_ID .. "/main.lua"] = MOD_MAIN

  local c = Session.start({ canRestart = false, initialFiles = files })

  -- Reload real field.Events and field.Movement so real Lifecycle.transition
  -- and Lifecycle.stepped execute during Continue and walk without a ROM.
  package.loaded["src.core.game4.field.Movement"] = nil
  package.loaded["src.core.game4.field.Events"] = nil
  package.loaded["src.core.game4.field.DayCare"].step = function() return false end
  package.loaded["src.core.game4.field.Egg"].step = function() return false end
  local RealEvents = require("src.core.game4.field.Events")
  local origEventsNew = RealEvents.new
  RealEvents.new = function(game)
    local ev = origEventsNew(game)
    -- Pre-seed empty script headers for Route 33 (37) and Azalea (74) so
    -- Events:enter runs cleanly without cartridge script archives.
    ev.maps[37] = { init = {}, tiles = {}, bg = {}, conditions = {} }
    ev.maps[74] = { init = {}, tiles = {}, bg = {}, conditions = {} }
    return ev
  end

  local Runtime = require("src.mods.Runtime")
  local g = c.play("heartgold")
  -- Attach synthetic floor/tile/step geometry onto the live World & Scene.
  g.world.height = function(_, _, _, _, y) return y or 0 end
  g.world.tile = function() return 0 end
  g.world.allObjects = function() return {} end
  g.world.objects = function() return {} end
  g.world.step = function(_, map, x, z, dir)
    if map == 37 and dir == "left" then
      return { map = 74, x = x - 1, z = z, y = 32 }
    elseif map == 74 and dir == "right" then
      return { map = 37, x = x + 1, z = z, y = 32 }
    end
  end
  g.scene.height = function(_, map, x, z, y) return g.world:height(map, x, z, y) end

  return {
    c = c,
    g = g,
    Runtime = Runtime,
    SaveData = c.SaveData,
    snapshot = function()
      local out = copyTable(c.files)
      for path in pairs(out) do
        if path:sub(1, 5) == "mods/" then out[path] = nil end
      end
      return out
    end,
    continueGame = function()
      c.enterHgContinueMenu(g)
      T.eq(g.title and g.title.mode, "menu", "HeartGold reached Continue menu")
      g.title.index = 1
      g.title:action(g, "z")
      T.eq(g.title, nil, "Continue entered the overworld")
    end,
    step = function(dir)
      g:walk(dir)
      if g.motion then g:updateMotion(5) end
    end,
  }
end

-- Seed slot1 on Route 33 (448, 470, facing left, floor y=32) with saved enable
-- for the API 3 fixture so normal discovery sees it for explicit targets.
local seedDisk, slot1
do
  local init = Session.start({ initialFiles = {} })
  local Profile = require("src.core.game4.Profile")
  slot1 = assert(init.SaveData.createSlot("heartgold"))
  assert(init.SaveData.setActiveSlot("heartgold", slot1))
  local p = Profile.new(0, "GOLD")
  Profile.prepare(p)
  p.fieldVersion = 2
  p.map, p.x, p.z, p.y, p.dir = 37, 448, 470, 32, "left"
  p.canSave, p.optionsButton = true, true
  T.eq(init.SaveData.save(p), true, "seeded Route 33 HeartGold save in slot1")

  local opts = init.SaveData.loadOptions()
  init.SaveData.setModEnabled(opts, MOD_ID, true, "heartgold")
  T.check(init.SaveData.saveOptions(opts), "saved per-game enable for fixture")
  seedDisk = copyTable(init.files)
end

-- ------- 1. An enabled games:["all"] mod still cannot run in HeartGold
do
  local untargeted = bootSession(seedDisk, false)
  T.eq(untargeted.g.mods, nil, "untargeted Game4 startup mounts no mod loader")
  T.eq(untargeted.g.modStatus, nil, "untargeted Game4 startup has no modStatus")
  T.eq(type(untargeted.g.save), "function", "Game4:save remains callable on untargeted boot")
  T.eq(untargeted.Runtime.wants("map.entered"), false, "no map.entered listener on untargeted boot")
  T.eq(untargeted.Runtime.wants("world.stepped"), false, "no world.stepped listener on untargeted boot")
  T.eq(untargeted.Runtime.wants("save.loaded"), false, "no save.loaded listener on untargeted boot")
  T.eq(untargeted.c.files["mod_option_schemas.json"], nil, "no option schema written on untargeted boot")

  local storageBefore = storageFiles(untargeted.c.files)
  local idsBefore = copyTable(untargeted.SaveData.loadOptions().playthroughIds)
  untargeted.continueGame()
  untargeted.step("left")
  T.same({ untargeted.g.player.map, untargeted.g.player.x, untargeted.g.player.z }, { 74, 447, 470 },
    "untargeted HeartGold still walks normally across Route 33 -> Azalea")
  T.eq(untargeted.g.player.modData, nil, "untargeted playthrough creates no modData")
  T.eq(untargeted.g:save(), true, "untargeted HeartGold saves cleanly")
  T.same(storageFiles(untargeted.c.files), storageBefore,
    "untargeted startup + Continue + walk + save creates zero mod_storage files")
  T.same(untargeted.SaveData.loadOptions().playthroughIds, idsBefore,
    "untargeted startup + Continue + save mints no playthroughIds")
  T.eq(love.quit(), true, "untargeted HeartGold returns cleanly to launcher")
  T.eq(untargeted.g.adopted, nil, "untargeted quit closes adventure adoption")
end

-- ------- 2. Normal Game4 startup (no manual loader wiring) -> field events + world + storage -> cold Continue
local afterSessionDisk, pid1
do
  local live = bootSession(seedDisk, true)
  local loader = assert(live.g.mods, "Game4:load() started ModHost automatically")
  local probe = assert(loader.exports[MOD_ID],
    "API 3 fixture loaded via normal Game4 startup: " .. table.concat(loader.errors, " / "))
  T.eq(#loader.errors, 0, "API 3 fixture loaded with zero errors")
  T.eq(loader.game, live.g, "ModHost bound loader.game to live Game4")
  T.eq(type(live.g.save), "function", "Game4:save remains callable with ModHost mounted")
  T.eq(probe.loaded, 1, "API 3 fixture observed mods.loaded once")
  T.check(probe.ready == 1 and probe.atTitle, "game.ready runs once after title initialization")

  -- The session normally skips the renderer. Exercise Game4:draw with the
  -- real viewport calculation and an in-memory graphics target.
  local prefs = require("src.core.game4.Preferences")
  prefs.hudViewport = assert(loadfile("src/core/game4/Preferences.lua"))().hudViewport
  prefs.present = function() end
  love.graphics.getDimensions = function() return 1024, 768 end
  love.graphics.getPixelDimensions = function() return 2048, 1536 end
  live.g.dualScreen = true
  live.g:draw()
  T.same(probe.viewport, { width = 1024, height = 768, gameX = 256, gameY = 0,
    gameWidth = 512, gameHeight = 384, scale = 2, dpiX = 2, dpiY = 2 },
    "render.hud receives the primary LCD in window coordinates")
  live.g.dualScreen = false

  -- Title before Continue: world read and active storage both refuse cleanly.
  local titleCur, titleWhy = probe.current()
  T.eq(titleCur, nil, "title mod.world:current() returns nil before Continue")
  T.eq(titleWhy, "no adventure is open", "title mod.world:current() explains why")
  local titleRead, titleReadCode = probe.read("visits")
  T.eq(titleRead, nil, "title active storage read refused before Continue")
  T.eq(titleReadCode, "not_in_playthrough", "title active storage reports not_in_playthrough")
  local titleSel, titleSelCode = probe.selected()
  T.eq(titleSel, nil, "pre-mod save has no selected playthrough before first Continue")
  T.eq(titleSelCode, "no_selected_playthrough", "title selected() reports no_selected_playthrough")

  -- Continue enters Route 33 -> fires real map.entered + save.loaded.
  live.continueGame()
  T.check(probe.steps > 0, "input.step receives fixed ticks while navigating the title")
  probe.speed = 3
  T.eq(live.g:logicSpeed(), 3, "logic speed hook changes the running game")
  probe.speed = nil
  pid1 = live.g.player.meta and live.g.player.meta.playthroughId
  T.check(type(pid1) == "string" and pid1 ~= "", "Continue assigned playthroughId for pre-mod save")
  T.eq(#probe.events, 2, "Continue delivered map.entered then save.loaded")
  T.same(probe.events[1], {
    kind = "map.entered",
    mapId = "ROUTE_33",
    via = "boot",
    fromMapId = nil,
    curMap = "ROUTE_33",
    curX = 448,
    curY = 470,
    curElevation = 32,
    curWhy = nil,
  }, "API 3 map.entered payload and live mod.world:current() match Route 33")
  T.eq(probe.events[2].kind, "save.loaded", "save.loaded followed map.entered on Continue")

  -- Seed initial counter in mod.storage before stepping.
  T.eq(probe.write({ count = 1, lastMap = "ROUTE_33", x = 448, y = 470 }), true,
    "API 3 mod wrote initial visit record to mod.storage")
  T.eq(probe.context().playthroughId, pid1, "mod.storage context matches adopted playthroughId")

  -- Real walk step crosses Route 33 (37) -> Azalea (74): fires map.exited, map.entered, world.stepped.
  live.step("left")
  T.eq(probe.changed, "mod." .. MOD_ID .. ".visited", "mod flag emits its namespaced event")
  T.eq(#probe.events, 5, "walk connection delivered map.exited, map.entered, and world.stepped")
  T.same(probe.events[3], { kind = "map.exited", mapId = "ROUTE_33", toMapId = "AZALEA" },
    "API 3 received map.exited (ROUTE_33 -> AZALEA)")
  T.same(probe.events[4], {
    kind = "map.entered",
    mapId = "AZALEA",
    via = "connection",
    fromMapId = "ROUTE_33",
    curMap = "AZALEA",
    curX = 447,
    curY = 470,
    curElevation = 32,
    curWhy = nil,
  }, "API 3 received map.entered for AZALEA with current() already updated")
  T.same(probe.events[5], {
    kind = "world.stepped",
    mapId = "AZALEA",
    x = 447,
    y = 470,
    facing = "left",
    curMap = "AZALEA",
    curX = 447,
    curY = 470,
  }, "API 3 received world.stepped with matching x/y (p.x/p.z) and mod.world:current()")
  T.eq(probe.lastStepWriteOk, true, "world.stepped listener persisted updated counter to mod.storage")
  T.same(probe.read("visits"), { count = 2, lastMap = "AZALEA", x = 447, y = 470 },
    "in-session storage reflects step-updated Azalea state")

  -- Save via real Game4:save and exit cleanly via love.quit() -> ModHost.close.
  local path = live.SaveData.saveFilename("heartgold")
  local before = live.c.files[path]
  probe.veto = true
  T.eq(live.g:save(), false, "save.write veto stops the write")
  T.eq(live.c.files[path], before, "veto leaves the previous save intact")
  T.eq(probe.savedMap(), nil, "veto skips save.writing")
  probe.veto = false
  T.eq(live.g:save(), true, "real Game4:save succeeded after API 3 field events and storage writes")
  T.eq(love.quit(), true, "eligible HeartGold quit cleanly")
  T.eq(probe.ended, 1, "session.ending delivered once on quit")
  T.eq(live.g.mods, nil, "ModHost.close cleared game.mods")
  T.eq(live.g.adopted, nil, "ModHost.close cleared adventure adoption")
  T.eq(live.Runtime.wants("world.stepped"), false, "ModHost.close retired field listeners")

  afterSessionDisk = live.snapshot()
end

-- ------- 3. Cold Continue on a fresh Game4 + ModHost startup reads persisted map + storage
do
  local cold = bootSession(afterSessionDisk, true)
  local loader = assert(cold.g.mods, "cold restart started ModHost automatically")
  local probe = assert(loader.exports[MOD_ID], "cold restart loaded fresh API 3 fixture")
  T.eq(probe.loaded, 1, "cold restart emitted mods.loaded once on fresh instance")

  -- On title before Continue: selected() already sees persisted Azalea visit counter=2.
  local titleCur, titleWhy = probe.current()
  T.check(titleCur == nil and titleWhy == "no adventure is open",
    "cold title mod.world:current() refuses before Continue")
  local sel, selErr = probe.selected()
  T.check(type(sel) == "table", "cold title mod.storage:selected() resolves saved slot: " .. tostring(selErr))
  if type(sel) == "table" then
    T.eq(sel:context().playthroughId, pid1, "cold title selected() preserves playthroughId")
    T.same(sel:read("visits"), { count = 2, lastMap = "AZALEA", x = 447, y = 470 },
      "cold title selected() reads persisted step counter=2")
  end

  -- Cold Continue restores Azalea (447, 470), fires map.entered + save.loaded, and keeps storage.
  cold.continueGame()
  T.eq(probe.visited(), true, "mod world flag survives a cold Continue")
  T.eq(probe.savedMap(), "AZALEA", "mod.save written in save.writing survives a cold Continue")
  T.eq(cold.g.player.meta.playthroughId, pid1, "cold Continue retained durable playthroughId")
  if type(sel) == "table" then
    local staleW, staleCode = sel:write("visits", { count = 999 })
    T.check(staleW == false and staleCode == "not_in_playthrough",
      "cold title selected() handle invalidates once Continue opens the adventure")
  end
  T.eq(#probe.events, 2, "cold Continue delivered map.entered and save.loaded")
  T.same(probe.events[1], {
    kind = "map.entered",
    mapId = "AZALEA",
    via = "boot",
    fromMapId = nil,
    curMap = "AZALEA",
    curX = 447,
    curY = 470,
    curElevation = 32,
    curWhy = nil,
  }, "cold Continue map.entered and mod.world:current() both read AZALEA 447,470")
  T.eq(probe.events[2].kind, "save.loaded", "cold Continue delivered save.loaded")
  T.same(probe.read("visits"), { count = 2, lastMap = "AZALEA", x = 447, y = 470 },
    "mod.storage counter=2 survives cold Continue through normal Game4 startup")

  -- Walking back right onto Route 33 increments storage to 3.
  cold.step("right")
  T.same(probe.current(), {
    mapId = "ROUTE_33",
    x = 448,
    y = 470,
    facing = "right",
    elevation = 32,
    block = { tileSize = 16, cellSize = 16, coordinateBase = 0, kind = "tile" },
  }, "cold session step back updates mod.world:current() to ROUTE_33 448,470")
  T.same(probe.read("visits"), { count = 3, lastMap = "ROUTE_33", x = 448, y = 470 },
    "cold session world.stepped increments persisted counter 2 -> 3")

  T.eq(love.quit(), true, "cold eligible session quit cleanly")
  T.eq(probe.ended, 1, "cold session delivered session.ending once")
end

-- ------- 4. Untargeted control on the already-populated disk leaves mod_storage untouched
do
  local untargetedAfter = bootSession(afterSessionDisk, false)
  local beforeStorage = storageFiles(untargetedAfter.c.files)
  local beforeIds = copyTable(untargetedAfter.SaveData.loadOptions().playthroughIds)
  T.check(next(beforeStorage) ~= nil, "persisted disk contains prior mod_storage files")
  T.eq(untargetedAfter.g.mods, nil, "untargeted restart mounts no loader even with saved mod_storage")
  T.eq(untargetedAfter.Runtime.wants("world.stepped"), false, "untargeted restart registers no field callbacks")

  untargetedAfter.continueGame()
  untargetedAfter.step("right")
  T.same({ untargetedAfter.g.player.map, untargetedAfter.g.player.x, untargetedAfter.g.player.z }, { 37, 448, 470 },
    "untargeted restart walks cleanly back onto Route 33")
  T.eq(untargetedAfter.g:save(), true, "untargeted restart saves cleanly")
  T.eq(untargetedAfter.SaveData.load("heartgold").modData[MOD_ID].lastMap, "AZALEA",
    "saving with the mod absent preserves its embedded data")
  T.same(storageFiles(untargetedAfter.c.files), beforeStorage,
    "untargeted restart leaves all mod_storage files byte-identical")
  T.same(untargetedAfter.SaveData.loadOptions().playthroughIds, beforeIds,
    "untargeted restart preserves prior playthroughIds mapping unchanged")
  T.eq(love.quit(), true, "untargeted restart quit cleanly")
end

Session.restore()
T.finish()
