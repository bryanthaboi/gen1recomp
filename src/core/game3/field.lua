-- Game3 field loop coordinator (scripts, player input, heal/respawn).

local function lazyReq(name)
  local m = package.loaded[name]
  if type(m) == "table" then return m end
  return require(name)
end

local Player = require("src.core.game3.player")
local ModRuntime = require("src.mods.Runtime")
local RomText = require("src.core.game3.rom_text")

local Field = {}

local _locks = {}
Field._locks = _locks

function Field.isLocked()
  if not Field._locks then return false end
  return next(Field._locks) ~= nil
end

function Field.lock(tag)
  tag = tag or "default"
  Field._locks = Field._locks or {}
  Field._locks[tag] = true
end

function Field.unlock(tag)
  if Field._flyLanding then return end
  -- pokefirered/src/field_effect.c:1274 FallWarpEffect_7
  if Field._fallWarp then return end
  -- pokefirered/src/field_effect.c:2532 TeleportInFieldEffectTask3
  if Field._fieldCallback then return end
  -- pokefirered/src/map_preview_screen.c:439
  local MapPreviewScreen = package.loaded["src.ui.game3.map_preview_screen"]
  if MapPreviewScreen and MapPreviewScreen.isForestActive() then return end

  Field._locks = Field._locks or {}
  if tag then
    Field._locks[tag] = nil
  else
    Field._locks["default"] = nil
  end
end

setmetatable(Field, {
  __index = function(t, k)
    if k == "locked" then
      return Field.isLocked()
    end
    return rawget(t, k)
  end,
  __newindex = function(t, k, v)
    if k == "locked" then
      if v then
        Field.lock("default")
      else
        Field.unlock("default")
      end
      return
    end
    rawset(t, k, v)
  end,
})

Field.running = false
Field._mod = nil
Field._game = nil
Field._session = nil
Field.weather = 0
Field.metatileOverrides = {}
Field._overrideLayouts = {}
Field._waterfall = nil
Field._tempFlagMap = nil

local runtimeTalk
local inRuntimeTalk = false

local function finishRuntimeTalk(token)
  if not token or token.done then return end
  token.done = true
  if runtimeTalk == token then runtimeTalk = nil end
  if token.scriptHandle then token.scriptHandle:cancel() end
  Field._locks[token] = nil
  if not token.frozen and not token.object.scriptBusy then
    token.object.frozen = false
  end
  local Message = package.loaded["src.ui.game3.message"]
  if Message and Message._done == token.finish then
    Message._done = nil
    Message.close()
  end
end

local function runtimeTalkValid(token)
  local Objects = package.loaded["src.core.game3.objects"]
  local Compat = package.loaded["src.mods.Gen3Compat"]
  if token.provider and (not Compat or not Compat.scriptCtx
      or Compat.scriptCtx().game ~= token.provider) then return false end
  return not token.done and Field.running and Field._game == token.game
    and Field._session == token.session and ModRuntime.hooks == token.hooks
    and (not token.game.session or token.game.session == token.session)
    and Objects and Objects._mapId == token.mapId
    and Objects._byId[token.localId] == token.object
end

local function pollRuntimeTalk()
  local token = runtimeTalk
  if not token then return end
  if not runtimeTalkValid(token) then
    finishRuntimeTalk(token)
    return
  end
  if token.scriptHandle then
    if not token.scriptHandle:isRunning() then finishRuntimeTalk(token) end
    return
  end
  local Message = package.loaded["src.ui.game3.message"]
  if not Message or not Message.open or Message._done ~= token.finish then
    finishRuntimeTalk(token)
  end
end

-- pokefirered/src/event_object_movement.c:8959
local WALK_SLOWER_FRAMES = 32

-- pokefirered/src/fieldmap.c:103
function Field.clearMetatiles(layout)
  for _, written in pairs(Field._overrideLayouts) do
    if written.clearOverrides then written:clearOverrides() end
  end
  if layout and layout.clearOverrides then layout:clearOverrides() end
  Field.metatileOverrides = {}
  Field._overrideLayouts = {}
end

function Field.metatileOverrideAt(mapId, x, y)
  local bucket = mapId and Field.metatileOverrides[mapId]
  return bucket and bucket[y * 1024 + x] or nil
end

function Field.currentPair()
  local mapId = Field._session and Field._session.map
  local maps = Field._game and Field._game.data and Field._game.data.maps
  local def = mapId and maps and maps[mapId]
  return def and (def.pair or (def.midLayout and def.midLayout.pair)) or nil
end

Field._holdInput = false

function Field.holdInput(on)
  Field._holdInput = on == true
end

function Field.start(mod, game, session)
  finishRuntimeTalk(runtimeTalk)
  if session and session._continueWarpDeferred then
    lazyReq("src.core.game3.save_schema_firered").useContinueGameWarp(session)
  end
  Field._mod = mod
  Field._game = game
  Field._session = session
  Field.running = true
  Field._locks = {}
  Field.weather = 0
  Field._waterfall = nil
  Field._fishing = nil
  Field._flyLanding = nil
  Field._fieldCallback = false
  Field._holdInput = false
  if Player then Player.fishing = false end
  local Dive = lazyReq("src.core.game3.dive")
  Dive.reset()
  if Dive.enabled(session) then
    Dive.install()
    Field.installRseFieldEffects()
  end
  -- pokefirered/src/overworld.c:345
  Field._tempFlagMap = session and session.map
  Field.clearMetatiles()
  local PcAnim = package.loaded["src.core.game3.pc_anim"]
  if PcAnim then PcAnim.reset() end
  local SeagallopUi = package.loaded["src.ui.game3.seagallop"]
  if SeagallopUi and SeagallopUi.stop then SeagallopUi.stop() end
  if session then
    Player.syncFromSession(session)
  else
    Player.syncFromHost(game)
  end
  Player.syncSavePosition(game)

  -- Bind collision grid + EventObjects for current Sevii map.
  local mapId = session and session.map
  local data = game and game.data and game.data.maps
  local def = mapId and data and data[mapId]
  local Collision = lazyReq("src.core.game3.collision")
  local Objects = lazyReq("src.core.game3.objects")
  if def then
    Collision.bindMap(game, mapId, def)
    Objects.loadMap(game, mapId, def)
  end
end

function Field.stop()
  finishRuntimeTalk(runtimeTalk)
  local Stream = package.loaded["src.core.game3.asset_stream"]
  if Stream then Stream.cancelPending() end
  lazyReq("src.world.game3.Follower").reset()
  Field.running = false
  Field._session = nil
  Field._locks = {}
  Field._waterfall = nil
  Field._fishing = nil
  Field._flyLanding = nil
  Field._fieldCallback = false
  local PlayerMod = package.loaded["src.core.game3.player"]
  if PlayerMod then PlayerMod.fishing = false end
  local Warp = package.loaded["src.core.game3.warp"]
  if Warp and Warp.clear then Warp.clear() end
  local Doors = package.loaded["src.core.game3.doors"]
  if Doors and Doors.release then Doors.release() end
  Field._tempFlagMap = nil
end

function Field.getSession()
  return Field._session
end

function Field.update(_dt)
  if not Field.running then return end
  local game = Field._game
  pollRuntimeTalk()

  local Compat = package.loaded["src.mods.Gen3Compat"]
  if Compat and Compat.worldTick then Compat.worldTick(_dt) end

  -- pokefirered/src/field_tasks.c:66
  lazyReq("src.core.game3.forced_movement").runStepCallback(game)

  local Space = package.loaded["src.core.game3.scripting.space"]
  if Space and Space.vm then
    local ad = Space.vm.adapters
    if ad and ad.pollMovement then ad.pollMovement(0) end
    Space.vm:tick()
    -- pokefirered/src/field_control_avatar.c:212
    if not Space.vm:isRunning() then
      local world = game and (game.overworld or game.world)
      if not (Space._deferOnFrameForFade and world and world.mapSetup)
          -- pokefirered/src/overworld.c:1403
          and not Field.callbackPending() then
        local claiming = Space._pendingOnFrame
        Space._pendingOnFrame = false
        Space._deferOnFrameForFade = false
        if claiming or not Field.isLocked() then
          Space.runOnFrame()
          -- pokefirered/src/script.c:463 TryRunOnFrameMapScript
          if claiming and not Space.vm:isRunning() then
            Field.unlock()
          end
        end
      end
    end
  end

  local PcAnim = package.loaded["src.core.game3.pc_anim"]
  if PcAnim then PcAnim.update() end
  Field.runFrameTasks()
  lazyReq("src.core.game3.ambient_cry").tick(Field, Space, Field._session)

  -- Game3 owns locomotion + EventObjects (host World:step is paused).
  local Objects = lazyReq("src.core.game3.objects")
  Objects.update(game)
  local Ghosts = lazyReq("src.core.game3.ghosts")
  Ghosts.sync()
  Ghosts.update(game)
  -- Prepare nearby assets on a worker; share a main-thread texture budget.
  local MapMod = package.loaded["src.core.game3.map"]
  if MapMod and MapMod.stepWarm then MapMod.stepWarm(game) end

  Field.pollMapChange(game)
  pollRuntimeTalk()
  -- pokefirered/src/safari_zone.c:60 CB2_EndSafariBattle
  Field.pollSafariBalls(game)

  local input = game and game.input
  -- pokefirered/src/field_control_avatar.c:98
  local walkInput = input
  if Field.forcedMovementPending() or Field._holdInput then walkInput = nil end
  -- pokeemerald/src/overworld.c:911
  lazyReq("src.core.game3.dive").syncAvatar()
  -- pokefirered/src/overworld.c:1402
  local NativesEvents = package.loaded["src.core.game3.scripting.natives_events"]
  if NativesEvents and NativesEvents.pollWalkaway then
    NativesEvents.pollWalkaway(Space and Space.vm, input)
  end
  lazyReq("src.core.game3.field_effects").stepSurfBob()
  Player.update(game, walkInput)
  lazyReq("src.world.game3.Follower").update(game)
  Field.updateWaterfall(game)
  -- pokefirered/src/field_player_avatar.c:1691
  Field.updateFishing()

  local Hud = lazyReq("src.ui.game3.hud")
  local Runtime = package.loaded["src.core.game3.runtime"]
    or lazyReq("src.core.game3.runtime")
  local Message = package.loaded["src.ui.game3.message"]

  -- A-button talk / signs / PC, owned here (host pollInput is no-op on Sevii).
  -- START / pause menu is owned by Hud.update (avoids same-frame open+close).
  if input and input.wasPressed and input:wasPressed("a") then
    if not Hud.busy() then
      Field.interact(game)
    end
  end
  -- pokeemerald/src/field_control_avatar.c:153
  if input and input.wasPressed and input:wasPressed("b") and not Hud.busy() then
    lazyReq("src.core.game3.dive").tryEmerge()
  end

  -- Pret General tileset anims (water / flower / sand edge).
  local okA, TilesetAnim = pcall(lazyReq, "src.core.game3.tileset_anim")
  if okA and TilesetAnim and TilesetAnim.step then
    TilesetAnim.step()
  end

  local okFx, FieldEffects = pcall(lazyReq, "src.core.game3.field_effects")
  if okFx and FieldEffects and FieldEffects.step then
    FieldEffects.step()
  end

  local okD, Doors = pcall(lazyReq, "src.core.game3.doors")
  if okD and Doors and Doors.update then
    Doors.update()
  end

  local okS, SpecialAnim = pcall(lazyReq, "src.core.game3.special_field_anim")
  if okS and SpecialAnim and SpecialAnim.update then
    SpecialAnim.update()
  end

  local okStep, StepEvents = pcall(lazyReq, "src.core.game3.step_events")
  if okStep and StepEvents and StepEvents.update then
    StepEvents.update(_dt, game)
  end

  if Message and Message.tick then Message.tick() end
  Field.pollObtainSequence()
  lazyReq("src.core.game3.itemfinder").update()
end

-- pokefirered/src/field_effect.c:1104 FieldCallback_FlyIntoMap
Field._flyLanding = false

-- pokefirered/src/field_effect.c:1155 FieldCB_FallWarpExit
Field._fallWarp = false

-- pokefirered/src/overworld.c:117 gFieldCallback
Field._fieldCallback = false

function Field.callbackPending()
  if Field._fieldCallback or Field._flyLanding or Field._fallWarp then return true end
  local mapBlock = Field._session and lazyReq("src.core.game3.profile").forSession(Field._session).map
  if mapBlock and mapBlock.onFrameAfterWarpExit then
    local Warp = package.loaded["src.core.game3.warp"]
    -- pokeemerald/src/field_screen_effect.c:317
    if Warp and Warp.isBusy() then return true end
  end
  return false
end

local DELTA = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

local function facing_cell(px, py, facing)
  local d = DELTA[facing or "down"] or DELTA.down
  return px + d[1], py + d[2]
end

--- Object cell for talk (pret CheckFacingObject): double past COLL_COUNTER desks.
local function facing_object_cell(fx, fy, facing)
  local Collision = lazyReq("src.core.game3.collision")
  local CollisionStd = lazyReq("src.core.game3.scripting.collision_std")
  local coll = Collision.cell and Collision.cell(fx, fy)
  if CollisionStd.isCounter(coll) then
    local d = DELTA[facing or "down"] or DELTA.down
    return fx + d[1], fy + d[2]
  end
  return fx, fy
end

local function get_map_bg_events(game, mapId)
  local session = Field._session
  mapId = mapId or (session and session.map)
  local data = game and game.data and game.data.maps
  local def = mapId and data and data[mapId]
  local events = def and def.bgEvents
  if not events then
    local Space = package.loaded["src.core.game3.scripting.space"]
    local ev = Space and Space.bundle and Space.bundle.events and Space.bundle.events[mapId]
    events = ev and ev.bgEvents
  end
  return events or {}
end

local function bg_event_at(game, fx, fy, elevation, facingDir)
  local events = get_map_bg_events(game)
  for _, ev in ipairs(events) do
    if ev.scriptKey and lazyReq("src.core.game3.scripting.interaction_scripts").backgroundMatches(ev,fx,fy,elevation,facingDir) then
      return ev
    end
  end
  return nil
end

function Field.tapBackground(game, x, y, dir, elevation)
  if dir then
    local facing = {down=1, up=2, left=3, right=4}
    return bg_event_at(game, x, y, elevation or 0, facing[dir])
  end
  for _, event in ipairs(get_map_bg_events(game)) do
    if event.x == x and event.y == y and event.scriptKey then return true end
  end
end

local function hidden_item_store(session)
  local Runtime = package.loaded["src.core.game3.runtime"]
  local Space = package.loaded["src.core.game3.scripting.space"]
  if session and Runtime and Runtime.getSession and Runtime.getSession() == session
      and Space and Space.store then
    return Space.store, Space
  end
  return session and (session.store or session)
end

local function hidden_item_at(game, x, y, elevation)
  local session = Field._session
  local events = get_map_bg_events(game)
  local Flags = lazyReq("src.core.game3.scripting.flags")
  local store = hidden_item_store(session)
  for _, ev in ipairs(events) do
    if (ev.type == "hidden_item" or ev.kind == 7) and ev.x == x and ev.y == y then
      local flag = ev.flag or (ev.hiddenItemId and (0x3E8 + ev.hiddenItemId))
      if flag and not Flags.getFlag(store, nil, flag) then
        return ev
      end
    end
  end
  return nil
end

function Field.hiddenItemAt(game, x, y, elevation)
  return hidden_item_at(game or Field._game, x, y, elevation)
end

-- pokefirered/include/constants/menu.h:107
local STDSTRING_COINS = 23
local POCKET_STDSTRING = {
  ITEMS = 24, KEY_ITEMS = 25, POKE_BALLS = 26, TM_CASE = 27, BERRY_POUCH = 28,
}

local function std_string(id)
  return lazyReq("src.core.game3.scripting.adapters").stdString(id)
end

local function player_name(session)
  return (session and (session.playerName or session.name)) or "RED"
end

Field._obtainSeq = nil

-- pokefirered/data/scripts/obtain_item.inc:170
local function message_then_after_fanfare(first, second, delay)
  local Message = lazyReq("src.ui.game3.message")
  Message.showStay(first, { session = Field._session })
  Field._obtainSeq = { second = second, delay = delay or 0 }
end

function Field.pollObtainSequence()
  local seq = Field._obtainSeq
  if not seq then return end
  local Message = package.loaded["src.ui.game3.message"]
  if not (Message and Message.isOpen()) then
    Field._obtainSeq = nil
    return
  end
  if not Message.isWaiting() then return end
  local Audio = package.loaded["src.core.game3.audio"]
  if Audio and Audio.isFanfareFinished and not Audio.isFanfareFinished() then return end
  if seq.delay > 0 then
    seq.delay = seq.delay - 1
    return
  end
  Field._obtainSeq = nil
  Message.show(seq.second, { session = Field._session, done = function() Message.close() end })
end

local function hidden_flag(hidden)
  return hidden.flag or (hidden.hiddenItemId and (0x3E8 + hidden.hiddenItemId))
end

-- pokefirered/src/field_specials.c:158
local function set_hidden_item_flag(game, hidden)
  local session = Field._session
  local store, Space = hidden_item_store(session)
  local flag = hidden_flag(hidden)
  if flag and store then
    lazyReq("src.core.game3.scripting.flags").setFlag(store, nil, flag, true)
    if Space then Space.persistSession(nil, game or Field._game) end
  end
end

-- pokefirered/data/scripts/obtain_item.inc:197
local function pick_up_hidden_coins(game, hidden, qty)
  local session = Field._session
  local Bag = lazyReq("src.core.game3.bag")
  local Flags = lazyReq("src.core.game3.scripting.flags")
  local Corner = lazyReq("src.core.game3.scripting.natives_corner")
  local Message = lazyReq("src.ui.game3.message")
  local Audio = lazyReq("src.core.game3.audio")
  local store = hidden_item_store(session)
  local ctx = { playerName = player_name(session), stringVars = { tostring(qty), std_string(STDSTRING_COINS) } }
  local found = RomText.box("Text_FoundXCoins", ctx)
  local function refuse(key)
    Message.show(found .. "\f" .. RomText.box(key, ctx), { session = session, done = function() Message.close() end })
    return true
  end
  -- pokefirered/include/constants/flags.h:604
  if not Flags.getFlag(store, nil, 0x243) then
    return refuse("Text_NothingToPutThemIn")
  end
  if Corner.checkAddCoins(Bag.Coins.get(session), qty) == 0 then
    return refuse("Text_CoinCaseIsFull")
  end
  Bag.Coins.add(session, qty)
  set_hidden_item_flag(game, hidden)
  Audio.playFanfare("MUS_LEVEL_UP")
  message_then_after_fanfare(found, RomText.box("Text_PutCoinsAwayInCoinCase", ctx))
  return true
end

-- pokefirered/data/scripts/obtain_item.inc:158
local function pick_up_hidden_item(game, hidden, qty, foundKey, delay)
  local session = Field._session
  local Bag = lazyReq("src.core.game3.bag")
  local Items = lazyReq("src.core.game3.items")
  local ItemsData = lazyReq("src.core.game3.items_data")
  local Message = lazyReq("src.ui.game3.message")
  local Audio = lazyReq("src.core.game3.audio")
  local itemId = hidden.item
  local ctx = { playerName = player_name(session), stringVars = { "", Items.displayName(itemId) } }
  local found = RomText.box(foundKey, ctx)
  local bag = session and session.bag
  if not bag or not Bag.add(bag, itemId, qty) then
    -- pokefirered/data/scripts/obtain_item.inc:190
    Message.show(found .. "\f" .. RomText.box("Text_TooBadBagFull", ctx),
      { session = session, done = function() Message.close() end })
    return true
  end
  set_hidden_item_flag(game, hidden)
  -- pokefirered/data/scripts/obtain_item.inc:27
  Audio.playFanfare("MUS_LEVEL_UP")
  ctx.stringVars[3] = std_string(POCKET_STDSTRING[ItemsData.pocketOf(itemId)] or POCKET_STDSTRING.ITEMS)
  message_then_after_fanfare(found, RomText.box("Text_PutItemAway", ctx), delay)
  return true
end

-- pokefirered/data/scripts/obtain_item.inc:148
function Field.pickUpHiddenItem(game, hidden)
  if not hidden then return false end
  local session = Field._session
  local Flags = lazyReq("src.core.game3.scripting.flags")
  local store = hidden_item_store(session)
  local flag = hidden_flag(hidden)
  if flag and Flags.getFlag(store, nil, flag) then
    return false
  end
  local qty = hidden.quantity or 1
  if lazyReq("src.core.game3.profile").family(session) == "rse" then
    -- pokeemerald/src/field_control_avatar.c:348
    local Space = package.loaded["src.core.game3.scripting.space"]
    local key = Space and Space.vm and Space.scriptKey("EventScript_HiddenItemScript")
    if not key then return false end
    Space.vm._presetSpecial = { [0x8004] = flag, [0x8005] = tonumber(hidden.item) or 0 }
    return Space.startScript(key) == true
  end
  if (tonumber(hidden.item) or 0) == 0 then
    return pick_up_hidden_coins(game, hidden, qty)
  end
  return pick_up_hidden_item(game, hidden, qty, "Text_FoundOneItem")
end

-- pokefirered/data/scripts/itemfinder.inc:1
function Field.digUpUnderfootItem(game, hidden)
  if lazyReq("src.core.game3.profile").family(Field._session) == "rse" then
    -- pokeemerald/src/item_use.c:597
    lazyReq("src.ui.game3.message").close()
    return false
  end
  if not hidden then return false end
  local Flags = lazyReq("src.core.game3.scripting.flags")
  local flag = hidden_flag(hidden)
  if flag and Flags.getFlag(hidden_item_store(Field._session), nil, flag) then
    return false
  end
  -- pokefirered/src/itemfinder.c:245
  return pick_up_hidden_item(game, hidden, 1, "Text_DugUpItemFromGround", 60)
end

-- pokefirered/src/itemfinder.c:131
function Field.useItemfinder(session, showOWMessage)
  session = session or Field._session
  local P = package.loaded["src.core.game3.player"]
  local px = (session and (session.playerX or session.x)) or (P and (P.cellX or P.x)) or 0
  local py = (session and (session.playerY or session.y)) or (P and (P.cellY or P.y)) or 0
  local game = Field._game
  local mapId = session and session.map
  local Flags = lazyReq("src.core.game3.scripting.flags")
  local Message = lazyReq("src.ui.game3.message")
  local Itemfinder = lazyReq("src.core.game3.itemfinder")
  local Map = lazyReq("src.core.game3.map")
  local store = hidden_item_store(session)
  local layout = mapId and Map.ensureMidLayout(game, mapId)
  local result = Itemfinder.scan({
    px = px,
    py = py,
    events = get_map_bg_events(game, mapId),
    flagSet = function(ev)
      local flag = hidden_flag(ev)
      return not flag or Flags.getFlag(store, nil, flag)
    end,
    width = layout and layout.width,
    height = layout and layout.height,
    neighbors = Map.neighbors,
    neighborList = Map.neighborList,
    eventsFor = function(id) return get_map_bg_events(game, id) end,
  })

  if not result then
    local text = RomText.box(Itemfinder.textKey("nothing", session))
    if showOWMessage then
      -- pokefirered/src/itemfinder.c:150
      Message.show(text, { session = session, done = function() Message.close() end })
    end
    return false, "itemfinder", text, nil
  end
  local key = Itemfinder.textKey(result.underfoot and "onTop" or "nearby", session)
  local text = RomText.box(key)
  if showOWMessage then
    Field.lock()
    Itemfinder.start({
      result = result,
      facing = P and P.facing,
      onMessage = function(msgKey, done)
        Message.show(RomText.box(msgKey), { session = session, done = done })
      end,
      onDone = function()
        if result.underfoot then
          -- pokefirered/src/itemfinder.c:499
          Field.digUpUnderfootItem(game, result.item)
        else
          -- pokefirered/src/itemfinder.c:485
          Message.close()
        end
        Field.unlock()
      end,
    })
  end
  local info = { x = px + result.itemX, y = py + result.itemY, underfoot = result.underfoot }
  return true, "itemfinder", text, info
end

--- Step-onto coord events (Pallet Oak gate, etc.). Returns true if a script started.
function Field.tryCoordEvents(game, cx, cy)
  game = game or Field._game
  if not Field.running then return false end
  if Field.locked then return false end

  local Space = package.loaded["src.core.game3.scripting.space"]
    or lazyReq("src.core.game3.scripting.space")
  if not Space.active or not Space.startScript then return false end
  if Space.vm and Space.vm.isRunning and Space.vm:isRunning() then
    return false
  end

  local session = Field._session
  local mapId = session and session.map
  local data = game and game.data and game.data.maps
  local def = mapId and data and data[mapId]
  local events = def and def.coordEvents
  if not events then
    local ev = Space.bundle and Space.bundle.events and Space.bundle.events[mapId]
    events = ev and ev.coordEvents
  end
  if type(events) ~= "table" then return false end

  local Flags = lazyReq("src.core.game3.scripting.flags")
  local Ctx = lazyReq("src.core.game3.scripting.ctx")
  local store = Space.store
  local ctx = (Space.vm and Space.vm.ctx) or Ctx.new()

  local P = lazyReq("src.core.game3.player")
  local DIR_BY_FACING = { down = 1, up = 2, left = 3, right = 4 }
  local facingDir = DIR_BY_FACING[P.facing] or 1

  local CoordWeather = lazyReq("src.core.game3.coord_weather")
  local elevation = tonumber(P.currentElevation or P.elevation) or 0
  for _, ev in ipairs(events) do
    -- pokeemerald/src/field_control_avatar.c:883
    if ev.x == cx and ev.y == cy and CoordWeather.isWeatherEvent(ev)
        and ((tonumber(ev.elevation) or 0) == 0 or tonumber(ev.elevation) == elevation) then
      CoordWeather.run(ev.var)
    end
    if ev.x == cx and ev.y == cy and ev.scriptKey then
      local var = tonumber(ev.var)
      if var then
        local cur = Flags.getVar(store, ctx, var)
        local want = tonumber(ev.value) or 0
        if cur ~= want then
          -- not this trigger
        else
          lazyReq("src.core.game3.link.link_players").forceSeatFacing(cx, cy)
          Space.startScript(ev.scriptKey, nil, facingDir)
          return true
        end
      else
        lazyReq("src.core.game3.link.link_players").forceSeatFacing(cx, cy)
        Space.startScript(ev.scriptKey, nil, facingDir)
        return true
      end
    end
  end
  return false
end

-- pokefirered/include/constants/metatile_behaviors.h:27
local MB_STRENGTH_BUTTON = 0x20
-- pokefirered/include/constants/metatile_behaviors.h:78
local MB_FALL_WARP = 0x66

local function boulderCell(game, cx, cy)
  local Collision = package.loaded["src.core.game3.collision"]
    or lazyReq("src.core.game3.collision")
  local beh = Collision.behavior and Collision.behavior(cx, cy)
  return beh, Collision
end

-- pokefirered/src/field_control_avatar.c:1066
local function boulderFallThroughHole(game, obj, cx, cy)
  local beh, Collision = boulderCell(game, cx, cy)
  if beh == nil then return false end
  local hole
  if Collision.isFallWarp then
    hole = Collision.isFallWarp(beh) and true or false
  else
    hole = (beh == MB_FALL_WARP)
  end
  if not hole then return false end

  pcall(function()
    local Audio = lazyReq("src.core.game3.audio")
    local SE = lazyReq("src.core.game3.se_ids")
    if Audio.playSe and SE.SE_FALL then Audio.playSe(SE.SE_FALL) end
  end)

  -- pokefirered/src/event_object_movement.c:1520 RemoveObjectEventByLocalIdAndMap
  lazyReq("src.core.game3.objects").removeObject(
    obj.localId or (obj.def and (obj.def.localId or obj.def.index)))
  obj.moving = false

  -- pokefirered/src/event_object_movement.c:2546
  local reveal = tonumber(obj.trainerType)
    or tonumber(obj.def and obj.def.trainerType) or 0
  if reveal > 0 and reveal ~= 0xFFFF then
    local Space = package.loaded["src.core.game3.scripting.space"]
    if Space and Space.store then
      local Flags = lazyReq("src.core.game3.scripting.flags")
      Flags.setFlag(Space.store, Space.vm and Space.vm.ctx or nil, reveal, false)
    end
    local Objects = package.loaded["src.core.game3.objects"]
    if Objects and Objects.syncFlagVisibility then
      Objects.syncFlagVisibility(reveal, false)
    end
  end
  return true
end

-- pokefirered/src/field_control_avatar.c:1076
local function boulderActivateVictoryRoadSwitch(game, cx, cy)
  local beh, Collision = boulderCell(game, cx, cy)
  if beh == nil then return false end
  local button
  if Collision.isStrengthButton then
    button = Collision.isStrengthButton(beh) and true or false
  else
    button = (beh == MB_STRENGTH_BUTTON)
  end
  if not button then return false end

  local Space = package.loaded["src.core.game3.scripting.space"]
    or lazyReq("src.core.game3.scripting.space")
  if not Space.active or not Space.startScript then return false end
  if Space.vm and Space.vm.isRunning and Space.vm:isRunning() then return false end

  local session = Field._session
  local mapId = session and session.map
  local data = game and game.data and game.data.maps
  local def = mapId and data and data[mapId]
  local events = def and def.coordEvents
  if not events then
    local ev = Space.bundle and Space.bundle.events and Space.bundle.events[mapId]
    events = ev and ev.coordEvents
  end
  if type(events) ~= "table" then return false end

  local P = lazyReq("src.core.game3.player")
  local DIR_BY_FACING = { down = 1, up = 2, left = 3, right = 4 }
  local facingDir = DIR_BY_FACING[P.facing] or 1

  for _, ev in ipairs(events) do
    if ev.x == cx and ev.y == cy and ev.scriptKey then
      Space.startScript(ev.scriptKey, nil, facingDir)
      return true
    end
  end
  return false
end

-- pokefirered/src/field_player_avatar.c:1452
function Field.onBoulderMoved(game, obj, cx, cy)
  game = game or Field._game
  if not obj then return false end
  if not Field.running then return false end
  if Field.locked then return false end
  cx = tonumber(cx) or obj.cellX
  cy = tonumber(cy) or obj.cellY
  if not cx or not cy then return false end
  local fell = boulderFallThroughHole(game, obj, cx, cy)
  local pressed = boulderActivateVictoryRoadSwitch(game, cx, cy)
  return fell or pressed
end

--- A-button field interact: NPC talk → bgEvent → metatile interaction → Surf.
-- Returns true if a script (or handled action) started.
local function interacted(fx, fy, kind, target)
  if not ModRuntime.wants("world.interacted") then return end
  local Map = package.loaded["src.core.game3.map"]
  local session = Field._session
  ModRuntime.emit("world.interacted", {
    mapId = (session and session.map) or (Map and Map.current),
    x = fx, y = fy, kind = kind, target = target,
  })
end

local inInteract = false

local function interactRuntimeNpc(game, eo, Space, facingDir)
  if eo.moving or inRuntimeTalk then return false end
  local Objects = lazyReq("src.core.game3.objects")
  local Compat = package.loaded["src.mods.Gen3Compat"]
  local d = eo.def
  local owner = d.owner or eo.owner
  local token = { game = game, session = Field._session, hooks = ModRuntime.hooks,
    mapId = Objects._mapId, localId = eo.localId or d.localId or d.index,
    object = eo, frozen = eo.frozen }
  token.provider = Compat and Compat.scriptCtx and Compat.scriptCtx().game
  token.finish = function() finishRuntimeTalk(token) end
  local called, result = false, true
  local function talk()
    if called then return result end
    called, result = true, false
    if not runtimeTalkValid(token) then return false end
    if Field.locked or (Space.vm and Space.vm:isRunning()) then return false end
    if d.scriptKey then
      Objects.freeze(token.localId)
      Objects.facePlayer(token.localId, game)
      result = Space.startScript(d.scriptKey, token.localId, facingDir) == true
      if not result then
        token.finish()
        ModRuntime.reportError(owner, "runtime NPC script could not start: " .. tostring(d.scriptKey))
      end
      return result
    end
    local MapScripts = lazyReq("src.script.MapScripts")
    local mapId = token.mapId
    local script = MapScripts.talkScript(mapId, d.text)
    if not script and Compat and Compat.gen1MapId then
      mapId = Compat.gen1MapId(mapId)
      script = MapScripts.talkScript(mapId, d.text)
    end
    if script then
      local source = MapScripts.talkSource(mapId, d.text)
      token.source = source
      if not (Compat and Compat.runTalkScript) then
        ModRuntime.reportError(source and source.modId or owner,
          "runtime NPC registered talk script bridge is unavailable")
        return false
      end
      local nativeMessage = lazyReq("src.ui.game3.message")
      if nativeMessage.isOpen() then return false end
      runtimeTalk = token
      Field.lock(token)
      Objects.freeze(token.localId)
      Objects.facePlayer(token.localId, game)
      local handle, err = Compat.runTalkScript(script, {
        game = token.game, session = token.session, mapId = token.mapId,
        owner = source and source.modId or owner, source = source,
        lockToken = token, onDone = token.finish,
      })
      token.scriptHandle = handle
      if not handle then
        token.finish()
        ModRuntime.reportError(source and source.modId or owner,
          "runtime NPC registered talk script could not start: " .. tostring(err))
        return false
      end
      result = true
      return true
    end
    local data = game.data or {}
    local text = (data.text and data.text[d.text])
      or (data.gen3Text and data.gen3Text[d.text]) or d.text
    if type(text) ~= "string" and type(text) ~= "table" then return false end
    local nativeMessage = lazyReq("src.ui.game3.message")
    if nativeMessage.isOpen() then return false end
    runtimeTalk = token
    Field.lock(token)
    Objects.freeze(token.localId)
    Objects.facePlayer(token.localId, game)
    nativeMessage.show(text, token.finish)
    if not nativeMessage.open or nativeMessage._done ~= token.finish then
      token.finish()
      ModRuntime.reportError(owner, "runtime NPC message could not open")
      return false
    end
    result = true
    return true
  end
  inRuntimeTalk = true
  local ok, err = pcall(function()
    local talkTo = Compat and Compat.talkToWrapper and Compat.talkToWrapper()
    if talkTo and talkTo(Compat.resolve("src.world.OverworldController"), eo) then return end
    if ModRuntime.wantsHook("world.talk") then
      ModRuntime.call("world.talk", talk, game, eo)
    else
      talk()
    end
  end)
  inRuntimeTalk = false
  if not ok then
    token.finish()
    ModRuntime.reportError(token.source and token.source.modId or owner, err)
    return false
  end
  return result
end

-- pokefirered/src/field_control_avatar.c:787
local MB_SIGNPOST = 0x84
local MB_POKEMON_CENTER_SIGN = 0x87
local MB_POKEMART_SIGN = 0x88
local WALK_INTO_SIGN = {
  [MB_POKEMON_CENTER_SIGN] = "EventScript_PokecenterSign",
  [MB_POKEMART_SIGN] = "EventScript_PokemartSign",
  [0x91] = "EventScript_Indigo_UltimateGoal",
  [0x92] = "EventScript_Indigo_HighestAuthority",
}

-- pokefirered/src/field_control_avatar.c:745
function Field.tryWalkIntoSign(game, dir, probe)
  game = game or Field._game
  if dir ~= "up" and dir ~= "down" then return false end
  local FP = lazyReq("src.core.game3.profile").forSession(Field._session)
  if FP and FP.field and FP.field.walkIntoSigns == false then return false end
  local input = game and game.input
  if input and input.isDown and (input:isDown("left") or input:isDown("right")) then return false end
  if not Field.running or Field.locked then return false end
  local Space = package.loaded["src.core.game3.scripting.space"]
  if not (Space and Space.vm) then return false end
  if Space.vm.isRunning and Space.vm:isRunning() then return false end
  local P = lazyReq("src.core.game3.player")
  local Collision = lazyReq("src.core.game3.collision")
  local fx, fy = facing_cell(P.cellX, P.cellY, dir)
  local behavior = Collision.behavior(fx, fy)
  local key
  if behavior == MB_POKEMON_CENTER_SIGN or behavior == MB_POKEMART_SIGN then
    -- pokefirered/src/metatile_behavior.c:721
    if dir == "up" then key = WALK_INTO_SIGN[behavior] end
  elseif WALK_INTO_SIGN[behavior] then
    key = WALK_INTO_SIGN[behavior]
  elseif behavior == MB_SIGNPOST then
    -- pokefirered/src/field_control_avatar.c:815
    local layout = Collision._mapDef and Collision._mapDef.midLayout
    local elevation = layout and layout:elevAt(P.cellX, P.cellY) or 0
    if elevation == 0 then elevation = P.elevation or 0 end
    for _, ev in ipairs(get_map_bg_events(game)) do
      if ev.scriptKey and ev.x == fx and ev.y == fy
          and (not ev.elevation or ev.elevation == 0 or ev.elevation == elevation) then
        key = ev.scriptKey
        break
      end
    end
  end
  if not key then return false end
  if probe then return true end
  local facingDir = (dir == "up") and 2 or 1
  if not Space.startScript(key, nil, facingDir) then return false end
  -- pokefirered/src/script.c:260
  local ctx = Space.vm.ctx
  if ctx then
    ctx.walkAwayFromSignInhibitTimer = 6
    ctx.msgBoxIsCancelable = true
    ctx.canWalkAway = true
  end
  interacted(fx, fy, "sign", key)
  return true
end

Field._frameTasks = {}

-- pokeemerald/src/task.c:110
function Field.addFrameTask(fn)
  Field._frameTasks = Field._frameTasks or {}
  Field._frameTasks[#Field._frameTasks + 1] = fn
end

function Field.runFrameTasks()
  local list = Field._frameTasks
  if not list or #list == 0 then return end
  local keep = {}
  for _, fn in ipairs(list) do
    local ok, done = pcall(fn)
    if ok and not done then keep[#keep + 1] = fn end
  end
  Field._frameTasks = keep
end

function Field.interact(game)
  game = game or Field._game
  if not Field.running then return false end
  if inRuntimeTalk then return false end
  local Compat = package.loaded["src.mods.Gen3Compat"]
  local replaced = not inInteract and Compat and Compat.interactWrapper and Compat.interactWrapper()
  if replaced then
    inInteract = true
    local ok, res = pcall(replaced, Compat.resolve("src.world.OverworldController"))
    inInteract = false
    if not ok then error(res, 0) end
    return res
  end

  local Runtime = package.loaded["src.core.game3.runtime"]
  if Runtime and Runtime.uiBusy and Runtime.uiBusy() then return false end
  if Field.locked then return false end

  local Space = package.loaded["src.core.game3.scripting.space"]
    or lazyReq("src.core.game3.scripting.space")
  if Space.vm and Space.vm.isRunning and Space.vm:isRunning() then
    return false
  end
  if not Space.active or not Space.startScript then return false end

  local P = lazyReq("src.core.game3.player")
  if P.moving or P.boulderPush then return false end

  local Objects = lazyReq("src.core.game3.objects")
  local Collision = lazyReq("src.core.game3.collision")
  local CollisionStd = lazyReq("src.core.game3.scripting.collision_std")

  local fx, fy = facing_cell(P.cellX, P.cellY, P.facing)
  local DIR_BY_FACING = { down = 1, up = 2, left = 3, right = 4 }
  local facingDir = DIR_BY_FACING[P.facing] or 1

  local FieldMoves = lazyReq("src.core.game3.field_moves")
  local party = Field._session and Field._session.party

  -- pokeemerald/src/overworld.c:2372
  local LinkPlayers = package.loaded["src.core.game3.link.link_players"]
  if LinkPlayers and LinkPlayers.tryInteract(fx, fy) then return true end

  -- 1) EventObject (nurse behind counter uses doubled cell; Cut tree / Rock / Boulder)
  local ox, oy = facing_object_cell(fx, fy, P.facing)
  local eo = Objects.at(ox, oy)
  if eo and eo.def then
    if eo.def.runtime then
      if not interactRuntimeNpc(game, eo, Space, facingDir) then return false end
      interacted(ox, oy, "npc", eo)
      return true
    end
    local gfx = eo.def.graphicsId or eo.def.gfx
    local FP = lazyReq("src.core.game3.profile").forSession(Field._session)
    local ramOnlyScript
    local function hasNpcScript()
      if eo.def.scriptKey then return true end
      if not Space.vm or (FP.id ~= "ruby" and FP.id ~= "sapphire") then return false end
      local lid = eo.localId or eo.def.localId or eo.def.index or 0
      ramOnlyScript = require("src.core.game3.rs.ram_script").select(Field._session, Space.vm, lid, nil)
      return ramOnlyScript ~= nil
    end
    -- pokeemerald/data/scripts/field_move_scripts.inc:60
    if FP.field and FP.field.fieldMoveScripts and eo.def.scriptKey then gfx = nil end
    if gfx == FieldMoves.GFX_IDS.CUT_TREE then
      local ctx = { party = party, store = Space.store, session = Field._session, facingObject = eo }
      local res = FieldMoves.tryCutOW(ctx)
      if res.ask then
        local Message = lazyReq("src.ui.game3.message")
        local Choice = lazyReq("src.ui.game3.choice")
        Message.show(res.ask, function()
          Choice.yesNo(function(yes)
            if yes then Field.executeFieldMove(res) else Message.close() end
          end)
        end)
        return true
      elseif res.text then
        local Message = lazyReq("src.ui.game3.message")
        Message.show(res.text)
        return true
      end
    elseif gfx == FieldMoves.GFX_IDS.ROCK_SMASH_ROCK then
      local ctx = { party = party, store = Space.store, session = Field._session, facingObject = eo }
      local res = FieldMoves.tryRockSmashOW(ctx)
      if res.ask then
        local Message = lazyReq("src.ui.game3.message")
        local Choice = lazyReq("src.ui.game3.choice")
        Message.show(res.ask, function()
          Choice.yesNo(function(yes)
            if yes then Field.executeFieldMove(res) else Message.close() end
          end)
        end)
        return true
      elseif res.text then
        local Message = lazyReq("src.ui.game3.message")
        Message.show(res.text)
        return true
      end
    elseif gfx == FieldMoves.GFX_IDS.PUSHABLE_BOULDER then
      local ctx = { party = party, store = Space.store, session = Field._session, facingObject = eo }
      local res = FieldMoves.tryStrengthOW(ctx)
      if res.ask then
        local Message = lazyReq("src.ui.game3.message")
        local Choice = lazyReq("src.ui.game3.choice")
        Message.show(res.ask, function()
          Choice.yesNo(function(yes)
            if yes then Field.executeFieldMove(res) else Message.close() end
          end)
        end)
        return true
      elseif res.text then
        local Message = lazyReq("src.ui.game3.message")
        Message.show(res.text)
        return true
      end
    elseif hasNpcScript() then
      local lid = eo.localId or eo.def.localId or eo.def.index or 0
      local talkTo = Compat and Compat.talkToWrapper and Compat.talkToWrapper()
      if talkTo and talkTo(Compat.resolve("src.world.OverworldController"), eo) then
        interacted(ox, oy, "npc", eo)
        return true
      end
      local function talk()
        Objects.freeze(lid)
        Objects.facePlayer(lid, game)
        local script = eo.def.scriptKey or ramOnlyScript
        if eo.def.scriptKey and Space.vm then script = require("src.core.game3.rs.ram_script").select(Field._session, Space.vm, lid, script) end
        Space.startScript(script, lid, facingDir)
      end
      if ModRuntime.wantsHook("world.talk") then
        ModRuntime.call("world.talk", talk, game, eo)
      else
        talk()
      end
      interacted(ox, oy, "npc", eo)
      return true
    end
  end

  -- 2) Extracted bgEvents (signs), face cell only, not doubled
  local layout=Collision._mapDef and Collision._mapDef.midLayout
  local elevation=layout and layout:elevAt(P.cellX,P.cellY) or 0
  if elevation==0 then elevation=P.elevation or 0 end
  local sign = bg_event_at(game, fx, fy, elevation, facingDir)
  if sign and sign.scriptKey then
    if Space.startScript(sign.scriptKey, nil, facingDir) then
      interacted(fx, fy, "sign", sign)
      return true
    end
  end

  -- pokeemerald/src/field_control_avatar.c:354
  if FieldMoves.isRse() and lazyReq("src.core.game3.rse.init").call("secretBase", "interactBg", nil, nil, fx, fy,
      P.facing, elevation) then
    interacted(fx, fy, "secret_base", nil)
    return true
  end

  -- pokefirered/src/field_control_avatar.c:498
  local hidden = hidden_item_at(game, fx, fy, elevation)
  if hidden and not hidden.underfoot then
    if Field.pickUpHiddenItem(game, hidden) then
      interacted(hidden.x, hidden.y, "hidden_item", hidden)
      return true
    end
  end

  -- 3) Original metatile interactions follow objects and map-specific scripts.
  local behavior=Collision.behavior(fx,fy)
  local key=lazyReq("src.core.game3.scripting.interaction_scripts").scriptFor(behavior,P.facing,
    layout and layout:elevAt(fx,fy)==elevation)
  if behavior==nil then key=CollisionStd.scriptFor(Collision.cell(fx,fy)) end
  if key and Space.startScript(key,nil,facingDir) then
    interacted(fx, fy, "script", key)
    return true
  end

  -- pokeemerald/src/field_control_avatar.c:448 GetInteractedWaterScript
  if FieldMoves.isRse() then
    local key = Field.rseWaterScript(fx, fy, behavior)
    if key and Space.startScript(Space.scriptKey(key), nil, facingDir) then
      interacted(fx, fy, "script", key)
      return true
    end
    -- pokeemerald/src/field_control_avatar.c:180
    return lazyReq("src.core.game3.dive").tryDiveDown() == true
  end

  -- 4) Water / Surf interact on facing water tile
  if not P.surfing and Collision.isWater and Collision.isWater(fx, fy) then
    local ctx = { party = party, store = Space.store, session = Field._session,
      isFacingWater = true, isFastCurrent = FieldMoves.isFastWater(behavior) }
    local res = FieldMoves.trySurfOW(ctx)
    if not res.ok and res.text then
      local Message = lazyReq("src.ui.game3.message")
      Message.show(res.text, function() Message.close() end)
      return true
    end
    if res.ask then
      local Message = lazyReq("src.ui.game3.message")
      local Choice = lazyReq("src.ui.game3.choice")
      Message.show(res.ask, function()
        Choice.yesNo(function(yes)
          if yes then Field.executeFieldMove(res) else Message.close() end
        end)
      end)
      return true
    end
  end

  -- 5) pokefirered/src/field_control_avatar.c:608
  if FieldMoves.isWaterfallBehavior(behavior) then
    local ctx = {
      party = party, store = Space.store, session = Field._session,
      isSurfing = P.surfing == true, isFacingWaterfall = true, facing = P.facing,
    }
    local res = FieldMoves.tryWaterfallOW(ctx)
    local Message = lazyReq("src.ui.game3.message")
    if res.ask then
      local Choice = lazyReq("src.ui.game3.choice")
      Message.show(res.ask, function()
        Choice.yesNo(function(yes)
          if yes then Field.executeFieldMove(res) else Message.close() end
        end)
      end)
      return true
    elseif res.text then
      Message.show(res.text)
      return true
    end
  end

  return false
end

-- pokeemerald/src/field_control_avatar.c:448
function Field.rseWaterScript(fx, fy, behavior)
  local P = lazyReq("src.core.game3.player")
  local Collision = lazyReq("src.core.game3.collision")
  local FieldMoves = lazyReq("src.core.game3.field_moves")
  local Space = package.loaded["src.core.game3.scripting.space"]
  local ctx = { store = Space and Space.store, session = Field._session }
  local party = Field._session and Field._session.party
  if FieldMoves.hasBadge(ctx, "SURF") and FieldMoves.partyMoveUser(party, "SURF")
      and not P.surfing and not P.underwater and Collision.isWater(fx, fy) then
    return "EventScript_UseSurf"
  end
  if FieldMoves.isWaterfallBehavior(behavior) then
    if FieldMoves.hasBadge(ctx, "WATERFALL") and P.surfing and P.facing == "up" then
      return "EventScript_UseWaterfall"
    end
    return "EventScript_CannotUseWaterfall"
  end
  return nil
end

local function deferUntilScriptEnds(fn)
  Field.locked = true
  Field.holdInput(true)
  lazyReq("src.core.game3.task").spawn(function()
    local Space = package.loaded["src.core.game3.scripting.space"]
    if Space and Space.vm and Space.vm:isRunning() then return false end
    Field.holdInput(false)
    fn()
    return true
  end)
end

local function partyMon(slot)
  local party = Field._session and Field._session.party
  return party and party[(tonumber(slot) or 0) + 1] or nil
end

function Field.installRseFieldEffects()
  local FieldEffects = lazyReq("src.core.game3.field_effects")
  local H = FieldEffects.HANDLERS
  -- pokeemerald/src/field_effect.c:2985
  H.FLDEFF_USE_SURF = H.FLDEFF_USE_SURF or function()
    local mon = partyMon(FieldEffects.fieldEffectArgument(0, 0))
    deferUntilScriptEnds(function() Field.executeFieldMove({ action = "surf", mon = mon }) end)
    return true
  end
  -- pokeemerald/src/field_effect.c:1828
  H.FLDEFF_USE_WATERFALL = H.FLDEFF_USE_WATERFALL or function()
    local mon = partyMon(FieldEffects.fieldEffectArgument(0, 0))
    deferUntilScriptEnds(function() Field.executeFieldMove({ action = "waterfall", mon = mon }) end)
    return true
  end
end

-- pokeemerald/src/fldeff_cut.c:138
local function rseCutPlan(mon)
  local P = lazyReq("src.core.game3.player")
  local Collision = lazyReq("src.core.game3.collision")
  local FieldMoves = lazyReq("src.core.game3.field_moves")
  local Pokemon = lazyReq("src.core.game3.pokemon")
  local hyper = false
  if mon and mon.species then
    local okA, ab = pcall(Pokemon.abilityId, mon.species, mon.personality)
    local C = lazyReq("src.core.game3.constants").of(lazyReq("src.core.game3.profile").forSession(nil).id)
    hyper = okA and ab ~= nil and ab == C.abilities.byName.ABILITY_HYPER_CUTTER
  end
  local elev = Collision.elevationAt(P.cellX, P.cellY)
  return FieldMoves.cutGrassPlan({
    x = P.cellX, y = P.cellY, elevation = elev,
    behavior = function(x, y) return Collision.behavior(x, y) end,
    elevationAt = function(x, y) return Collision.elevationAt(x, y) end,
    impassable = function(x, y)
      return not (Collision.isWalkable(x, y) or Collision.isWater(x, y))
    end,
  }, hyper)
end
Field.rseCutPlan = rseCutPlan

function Field.executeFieldMove(payload)
  if not payload then return end
  local Message = lazyReq("src.ui.game3.message")
  local Audio = lazyReq("src.core.game3.audio")
  local FieldEffects = lazyReq("src.core.game3.field_effects")
  local P = lazyReq("src.core.game3.player")
  local Objects = lazyReq("src.core.game3.objects")

  local act = payload.action
  -- pokefirered/data/scripts/field_moves.inc:12
  if payload.text and (act == "cut_tree" or act == "rock_smash" or act == "surf") then
    local rest = {}
    for k, v in pairs(payload) do rest[k] = v end
    rest.text = nil
    Message.show(payload.text, function()
      Message.close()
      Field.executeFieldMove(rest)
    end)
    return
  end
  local questKeys={cut_tree="UsedCut",cut_grass="UsedCut",surf="UsedSurf",strength="UsedStrength",
    flash="UsedFlash",rock_smash="UsedRockSmash",dig="UsedDigInLocation",
    teleport="UsedTeleportToLocation",sweet_scent="UsedSweetScent"}
  local key=questKeys[act]
  if key and Field._session and lazyReq("src.core.game3.field_modules").enabled("questLog", Field._session) then
    local Q=lazyReq("src.core.game3.quest_log_recorder")
    -- pokefirered/src/party_menu.c:4154
    local where=act=="teleport" and {map=Field._session.healMap} or Field._session
    Q.event(Field._session,key,{lazyReq("src.core.game3.pokemon").displayMonName(payload.mon),
      Q.location(Field._game,where)})
  end
  -- pokefirered/src/fldeff_rocksmash.c:39
  local function showMon(fn, opts)
    opts = opts or {}
    lazyReq("src.core.game3.field_move_show_mon").start(payload.mon, {
      pose = opts.pose ~= false, noDuck = opts.noDuck,
    }, fn)
  end
  local function removeObstacle(target, action, onDone)
    local lid = target and (target.localId or (target.def and (target.def.localId or target.def.index)))
    if not lid then return onDone() end
    local Movement = lazyReq("src.core.game3.scripting.movement")
    Objects.startTrack(lid, { Movement.decodeAction(action) }, function()
      Objects.removeObject(lid)
      onDone()
    end)
  end
  if act == "cut_tree" then
    Field.locked = true
    -- pokefirered/src/fldeff_cut.c:183
    showMon(function()
      if payload.se then Audio.playSe(payload.se) end
      -- pokefirered/data/scripts/field_moves.inc:27
      removeObstacle(payload.target, 0x69, function()
        Field.locked = false
      end)
    end)
  elseif act == "cut_grass" and lazyReq("src.core.game3.field_moves").isRse() then
    Field.locked = true
    -- pokeemerald/src/fldeff_cut.c:316
    showMon(function()
      local FieldMoves = lazyReq("src.core.game3.field_moves")
      local plan = payload.cutPlan or rseCutPlan(payload.mon)
      if payload.se then Audio.playSe(payload.se) end
      local Map = lazyReq("src.core.game3.map")
      local def = Map.currentDef()
      local layout = def and def.midLayout
      if plan and layout then
        local function getMid(x, y) return layout:midAt(x, y) end
        local function setMid(x, y, mid) Field.setMetatile(x, y, mid, false) end
        for _, c in ipairs(plan.cells) do
          local mid = getMid(c.x, c.y)
          local to = mid and FieldMoves.cutGrassMetatile(mid)
          if to then setMid(c.x, c.y, to) end
        end
        -- pokeemerald/src/fldeff_cut.c:338
        FieldMoves.fixLongGrass(P.cellX - plan.reach, P.cellY - (1 + plan.reach), plan.side, getMid, setMid)
        local Collision = lazyReq("src.core.game3.collision")
        if not Collision.isGrass(P.cellX, P.cellY) then FieldEffects.clearTallGrass() end
      end
      FieldEffects.startCutGrass(P.cellX, P.cellY, function()
        Field.locked = false
      end)
    end)
  elseif act == "dive" then
    -- pokeemerald/src/party_menu.c:3910 FieldCallback_Dive
    lazyReq("src.core.game3.dive").useDive(payload.slot, payload.mon)
  elseif act == "cut_grass" then
    Field.locked = true
    -- pokefirered/src/fldeff_cut.c:169
    showMon(function()
      if payload.se then Audio.playSe(payload.se) end
      local Map = lazyReq("src.core.game3.map")
      local def = Map.currentDef()
      local layout = def and def.midLayout
      if layout then
        local FieldMoves = lazyReq("src.core.game3.field_moves")
        local w, h = layout.width or 0, layout.height or 0
        local Collision = lazyReq("src.core.game3.collision")
        -- pokefirered/src/fldeff_rocksmash.c:31
        local elev = P.elevation or 0
        FieldMoves.mowGrass3x3(P.cellX, P.cellY, function(x, y) return layout:midAt(x, y) end,
          function(x, y, mid) Field.setMetatile(x, y, mid, false) end,
          function(x, y)
            -- pokefirered/src/fldeff_cut.c:219
            return x >= 0 and y >= 0 and x < w and y < h and layout:elevAt(x, y) == elev
              and Collision.isGrass(x, y)
          end)
        -- pokefirered/src/field_effect_helpers.c:313
        if not Collision.isGrass(P.cellX, P.cellY) then FieldEffects.clearTallGrass() end
      end
      FieldEffects.startCutGrass(P.cellX, P.cellY, function()
        Field.locked = false
      end)
    end)
  elseif act == "dotted_hole" then
    -- pokefirered/src/fldeff_cut.c:194
    Field.locked = true
    showMon(function()
      if payload.se then Audio.playSe(payload.se) end
      FieldEffects.startCutGrass(P.cellX, P.cellY, function()
        Field.openDottedHoleDoor()
      end)
    end)
  elseif act == "fly" and lazyReq("src.core.game3.profile").family(Field._session) == "rse" then
    Field.locked = true
    local RseMap = lazyReq("src.ui.game3.rse.region_map")
    -- pokeemerald/src/region_map.c:1647 CB2_OpenFlyMap
    RseMap.show({
      session = Field._session,
      mode = "fly",
      onPick = function(sec, info)
        info = info or {}
        info.dest = RseMap.flyWarpDestination(Field._session, sec, info.posWithinMapSec)
        Field.flyTo(sec, payload.mon, info)
      end,
      onClose = function(picked)
        if not picked then Field.locked = false end
      end,
    })
  elseif act == "fly" then
    -- pokefirered/src/region_map.c:3873 CB2_OpenFlyMap
    Field.locked = true
    lazyReq("src.ui.game3.region_map").show({
      session = Field._session,
      mode = "fly",
      onPick = function(section) Field.flyTo(section, payload.mon) end,
      onClose = function() Field.locked = false end,
    })
  elseif act == "braille_rs_strength" or act == "braille_rs_fly" then
    Field.locked = true
    showMon(function()
      local session = Field._session
      local Braille = lazyReq("src.core.game3.braille_field_rs")
      if Braille.isRs(session) then
        -- fldeff_strength.c:91
        if act == "braille_rs_strength" then
          if Braille.shouldDoStrength(session) then Braille.doStrength(session) end
        else
          Braille.doFly(session)
        end
      end
      Field.locked = false
    end)
  elseif act == "braille_regirock" or act == "braille_registeel" then
    Field.locked = true
    -- pokeemerald/src/braille_puzzles.c:264
    showMon(function()
      local session = Field._session
      if lazyReq("src.core.game3.constants").versionOf(session) == "emerald" then
        local BrailleField = lazyReq("src.core.game3.braille_field")
        local valid = act == "braille_regirock" and BrailleField.shouldDoRegirock(session)
          or act == "braille_registeel" and BrailleField.shouldDoRegisteel(session)
        if valid then BrailleField.doRegiEffect(session) end
      end
      Field.locked = false
    end)
  elseif act == "rock_smash" then
    Field.locked = true
    -- pokefirered/src/fldeff_rocksmash.c:123
    showMon(function()
      if payload.se then Audio.playSe(payload.se) end
      -- pokefirered/data/scripts/field_moves.inc:85
      removeObstacle(payload.target, 0x68, function()
        local handled = false
        local Space = package.loaded["src.core.game3.scripting.space"]
        local vm = Space and Space.vm
        local Constants = lazyReq("src.core.game3.constants")
        if vm and vm.ctx and Space.store and Constants.versionOf(Field._session) == "emerald" then
          -- pokeemerald/data/scripts/field_move_scripts.inc:88
          local special = Constants.active(Field._session):require("specials", "TryUpdateRusturfTunnelState")
          local Natives = lazyReq("src.core.game3.scripting.natives")
          local _, result = Natives.special(vm.ctx, special, vm.adapters)
          handled = result == 1
        end
        Field.locked = false
        -- pokefirered/data/scripts/field_moves.inc:88
        if not handled then Field.tryRockSmashEncounter() end
      end)
    end)
  elseif act == "strength" then
    Field.locked = true
    -- pokefirered/src/fldeff_strength.c:34
    showMon(function()
      if payload.flag then
        local Space = package.loaded["src.core.game3.scripting.space"]
        local Flags = lazyReq("src.core.game3.scripting.flags")
        if Space and Space.store then
          Flags.setFlag(Space.store, nil, payload.flag, true)
        end
        if Field._session and Field._session.flags then
          Field._session.flags[payload.flag] = true
        end
      end
      if payload.text then
        Message.show(payload.text, function()
          Message.close()
          Field.locked = false
        end)
      else
        Field.locked = false
      end
    end)
  elseif act == "surf" then
    Field.locked = true
    Audio.startSurfMusic()
    -- pokefirered/src/field_effect.c:3020
    showMon(function()
      P.startSurfing(Field._game, function()
        Field.locked = false
      end)
    end, { noDuck = true })
  elseif act == "waterfall" then
    -- pokefirered/data/scripts/field_moves.inc:178
    Field.locked = true
    local function ride()
      -- pokefirered/src/field_effect.c:1627
      showMon(function() Field.rideWaterfall("up", 0) end, { pose = false })
    end
    if payload.text then
      Message.show(payload.text, function()
        Message.close()
        ride()
      end)
    else
      ride()
    end
  elseif act == "flash" then
    Field.locked = true
    -- pokefirered/src/fldeff_flash.c:177
    showMon(function()
      if payload.se then Audio.playSe(payload.se) end
      if payload.flag then
        local Space = package.loaded["src.core.game3.scripting.space"]
        local Flags = lazyReq("src.core.game3.scripting.flags")
        if Space and Space.store then
          Flags.setFlag(Space.store, nil, payload.flag, true)
        end
      end
      local profile = lazyReq("src.core.game3.profile").forSession(Field._session)
      local script = profile.field and profile.field.flashScript
      if script then
        local Space = lazyReq("src.core.game3.scripting.space")
        local key = assert(Space.scriptKey(script), "ROM Flash script is not in the script cache: " .. script)
        assert(Space.vm, "Flash requires the field script VM")
        -- pokeruby/src/script.c:230
        Space.vm.ctx.fieldControlsLocked = true
        assert(Space.startScript(key), "ROM Flash script could not start: " .. script)
      else
        FieldEffects.startFlash(function()
          Field.locked = false
        end)
      end
    end)
  elseif act == "dig" or act == "braille_rs_dig" then
    Field.locked = true
    -- pokefirered/src/fldeff_dig.c:32
    showMon(function()
      local Session = Field._session
      -- pokeruby/src/rom6.c:202
      local RsBraille = lazyReq("src.core.game3.braille_field_rs")
      if RsBraille.isRs(Session) and RsBraille.shouldDoDig(Session) then
        RsBraille.doDig(Session)
        Field.locked = false
        return
      end
      -- pokeemerald/src/fldeff_dig.c:54
      if lazyReq("src.core.game3.constants").versionOf(Session) == "emerald" then
        local BrailleField = lazyReq("src.core.game3.braille_field")
        if BrailleField.shouldDoDig(Session) then
          BrailleField.doDig(Session)
          Field.locked = false
          return
        end
      end
      local warp = type(payload.warp) == "table" and payload.warp or {}
      local dest = warp.map or (Session and Session.healMap)
      -- pokefirered/src/fldeff_dig.c:39 StartDigFieldEffect
      lazyReq("src.core.game3.warp").startEscapeRope(Field._game, dest, warp.x, warp.y, function(m, x, y)
        Field.respawnAtHeal({ fieldMove = true, warp = { map = m, x = x, y = y } })
      end)
    end)
  elseif act == "teleport" then
    Field.locked = true
    -- pokefirered/src/fldeff_teleport.c:31
    showMon(function()
      if payload.se then Audio.playSe(payload.se) end
      FieldEffects.startTeleportOut(function()
        local Session = Field._session
        local Warp = lazyReq("src.core.game3.warp")
        local Fade = lazyReq("src.ui.game3.fade")
        local dest = type(payload.warp) == "table" and payload.warp.map
          or (Session and Session.healMap)
        local toMode, fromMode = Warp.fadeModes(Fade, Field._game, dest)
        -- pokefirered/src/field_effect.c:2421
        Fade.begin(toMode, 1, function()
          Warp.mapTransition(Field._game, dest, function()
            -- pokefirered/src/field_effect.c:2434
            Field._fieldCallback = true
            -- pokefirered/src/field_effect.c:2431
            Field.respawnAtHeal({ fieldMove = true, warp = payload.warp })
            -- pokefirered/src/field_effect.c:2454
            Player.setVisible(false)
            Field.locked = true
            -- pokefirered/src/field_effect.c:2449
            Fade.begin(fromMode, 1, function()
              FieldEffects.startTeleportIn(function()
                -- pokefirered/src/field_effect.c:2532
                Field._fieldCallback = false
                Warp.releaseField(Field)
              end)
            end)
          end)
        end)
      end)
    end)
  elseif act == "sweet_scent" then
    Field.locked = true
    -- pokefirered/src/fldeff_sweetscent.c:44
    showMon(function()
      if payload.se then Audio.playSe(payload.se) end
      FieldEffects.startSweetScent(function()
        Field.finishSweetScent(payload)
      end)
    end)
  end
end

-- pokefirered/src/fldeff_sweetscent.c:62
function Field.finishSweetScent(payload)
  local Encounters = lazyReq("src.core.game3.encounters")
  local Runtime = package.loaded["src.core.game3.runtime"]
  local session = Field._session
  local mapId = session and session.map
  if not mapId then
    local Map = package.loaded["src.core.game3.map"]
    mapId = Map and Map.current
  end

  local function showFailMessage()
    local RomText = lazyReq("src.core.game3.rom_text")
    local Message = lazyReq("src.ui.game3.message")
    local failText = payload and payload.failText
    local failKey = payload and payload.failKey
    local textToShow
    if type(failText) == "table" then
      textToShow = failText
    elseif failKey and RomText and RomText.has and RomText.has(failKey) then
      textToShow = RomText.box(failKey)
    elseif type(failText) == "string" and RomText and RomText.has and RomText.has(failText) then
      textToShow = RomText.box(failText)
    elseif type(failText) == "string" and #failText > 0 and not failText:match("^Text_") and not failText:match("^gText_") then
      textToShow = failText
    else
      textToShow = RomText.box(lazyReq("src.core.game3.field_moves").textKey("NO_SWEET_SCENT_MONS"))
    end

    local ok, err = pcall(function()
      Message.show(textToShow, {
        session = session,
        done = function()
          Field.locked = false
          Message.close()
        end,
      })
    end)
    if not ok then
      Field.locked = false
      print("[game3/field] sweet scent fail message error: " .. tostring(err))
    end
  end

  local rules = Encounters.rules()
  if rules.sweetScentFacility then
    local handled = rules.sweetScentFacility(mapId)
    if handled == true then return end
    if handled == false then
      showFailMessage()
      return
    end
  end

  -- Weather suppression check: heavy precipitation (rain, downpour, snow) & fog suppress sweet scent
  local Weather = lazyReq("src.core.game3.weather")
  local curWeather = Weather and Weather.get and Weather.get()
  local weatherSuppressed = curWeather == Weather.RAIN
    or curWeather == Weather.SNOW
    or curWeather == Weather.RAIN_THUNDERSTORM
    or curWeather == Weather.DOWNPOUR
    or curWeather == Weather.FOG_HORIZONTAL
    or curWeather == Weather.FOG_DIAGONAL

  local px, py = (Player and Player.cellX) or 0, (Player and Player.cellY) or 0
  local terrain = not weatherSuppressed and Encounters.terrainAt(px, py) or nil
  local enc = (terrain == "land" or terrain == "water") and Encounters.rollSweetScent(mapId, terrain) or nil
  if enc then
    local BattleBridge = lazyReq("src.core.game3.battle_bridge")
    local ok, err = BattleBridge.startWild(Runtime and Runtime._mod, Field._game, enc, {})
    if ok then return end
    print("[game3/field] sweet scent startWild failed: " .. tostring(err))
  end

  showFailMessage()
end

-- pokefirered/src/wild_encounter.c:446
function Field.tryRockSmashEncounter()
  local Encounters = lazyReq("src.core.game3.encounters")
  local session = Field._session
  local mapId = session and session.map
  if not mapId then
    local Map = package.loaded["src.core.game3.map"]
    mapId = Map and Map.current
  end
  local enc = Encounters.rollRocks(mapId)
  if not enc then return false end
  local Runtime = package.loaded["src.core.game3.runtime"]
  local BattleBridge = lazyReq("src.core.game3.battle_bridge")
  local ok, err = BattleBridge.startWild(Runtime and Runtime._mod, Field._game, enc, {})
  if not ok then
    print("[game3/field] rock smash startWild failed: " .. tostring(err))
    return false
  end
  return true
end

-- pokefirered/src/field_player_avatar.c:1721 Fishing3
local FISHING_WAIT_FRAMES = 60
-- pokefirered/src/field_player_avatar.c:1755 Fishing5
local FISHING_DOT_FRAMES = 20
-- pokefirered/src/field_player_avatar.c:1741 Fishing4
local FISHING_DOT_MAX = 10
local FISHING_FIRST_ROUND_DOTS = 4

Field._fishing = nil

function Field.isFishing()
  return Field._fishing ~= nil
end

-- pokefirered/src/field_player_avatar.c:1679 StartFishing
function Field.startFishing(rod)
  if Field._fishing then return false end
  Field.locked = true
  Player.fishing = true
  -- field_player_avatar.c:1667
  Field._fishing = { rod = tonumber(rod) or 0, step = "wait", timer = 0, dots = 0, required = 0, rounds = 0,
    anim = "takeout", animT = 0 }
  return true
end

-- pokefirered/src/field_player_avatar.c:1954 AlignFishingAnimationFrames
function Field.fishingPose()
  local f = Field._fishing
  if not (f and Player.fishing) then return nil end
  local OwSprites = lazyReq("src.core.game3.ow_sprites")
  local facing = Player.facing or "down"
  local g = OwSprites.fishingFrame(facing, f.anim, f.animT)
  local x2, y2 = OwSprites.fishingOffset(OwSprites.fishingAbsFrame(facing, g), facing)
  return g, x2, y2
end

-- pokefirered/src/field_player_avatar.c:1936 Fishing16
local function fishingStop()
  Field._fishing = nil
  Player.fishing = false
  Field.locked = false
end

-- pokefirered/src/wild_encounter.c:519 FishingWildEncounter
function Field.tryFishingEncounter(rod)
  local okE, Encounters = pcall(lazyReq, "src.core.game3.encounters")
  if not (okE and Encounters and Encounters.rollFishing) then return false end
  local session = Field._session
  local mapId = session and session.map
  if not mapId then
    local Map = package.loaded["src.core.game3.map"]
    mapId = Map and Map.current
  end
  local fishOpts
  if lazyReq("src.core.game3.field_moves").isRse() then
    -- pokeemerald/src/wild_encounter.c:124
    local fx, fy = facing_cell(Player.cellX, Player.cellY, Player.facing)
    fishOpts = { x = fx, y = fy }
  end
  local enc = Encounters.rollFishing(mapId, tonumber(rod) or 0, fishOpts)
  if not enc then return false end
  if lazyReq("src.core.game3.field_moves").isRse() then
    -- pokeemerald/src/wild_encounter.c:796
    lazyReq("src.core.game3.rse.init").call("tv", "setPokemonAnglerSpecies", "SetPokemonAnglerSpecies", nil,
      tonumber(enc.species or enc.id) or 0)
  end
  local Runtime = package.loaded["src.core.game3.runtime"]
  local BattleBridge = lazyReq("src.core.game3.battle_bridge")
  local ok, err = BattleBridge.startWild(Runtime and Runtime._mod, Field._game, enc, {})
  if not ok then
    print("[game3/field] fishing startWild failed: " .. tostring(err))
    return false
  end
  return true
end

local function fishingMapId()
  local session = Field._session
  local mapId = session and session.map
  if mapId then return mapId end
  local Map = package.loaded["src.core.game3.map"]
  return Map and Map.current
end

-- pokefirered/src/field_player_avatar.c:1691 Task_Fishing
function Field.updateFishing()
  local f = Field._fishing
  if not f then return false end
  local Message = lazyReq("src.ui.game3.message")
  local Rng = lazyReq("src.core.game3.rng")
  f.timer = f.timer + 1
  f.animT = (f.animT or 0) + 1

  if f.step == "result" and f.anim == "putaway" and Player.fishing then
    local OwSprites = lazyReq("src.core.game3.ow_sprites")
    local _, ended = OwSprites.fishingFrame(Player.facing, f.anim, f.animT)
    -- pokefirered/src/field_player_avatar.c:1918 Fishing15
    if ended then Player.fishing = false end
  end

  if f.step == "wait" then
    if f.timer >= FISHING_WAIT_FRAMES then
      -- pokefirered/src/field_player_avatar.c:1740-1746
      local rand = Rng.Random() % 10
      local need = rand + 1
      if (f.rounds or 0) == 0 then need = rand + FISHING_FIRST_ROUND_DOTS end
      f.required = math.min(FISHING_DOT_MAX, need)
      f.dots = 0
      f.timer = 0
      f.step = "dots"
      Message.showStay("", { speed = 0 })
    end
  elseif f.step == "dots" then
    if f.timer >= FISHING_DOT_FRAMES then
      f.timer = 0
      if f.dots >= f.required then
        -- pokefirered/src/field_player_avatar.c:1761-1765
        f.rounds = (f.rounds or 0) + 1
        f.step = "bite"
      else
        f.dots = f.dots + 1
        -- pokefirered/src/field_player_avatar.c:1769
        local parts = {}
        for k = 0, f.dots - 1 do
          parts[#parts + 1] = "\252\18" .. string.char(k * 12) .. "·"
        end
        Message.showStay(table.concat(parts), { speed = 0 })
      end
    end
  elseif f.step == "bite" then
    -- pokefirered/src/field_player_avatar.c:1777 Fishing6
    f.step = "result"
    local okE, Encounters = pcall(lazyReq, "src.core.game3.encounters")
    local hasMons = okE and Encounters and Encounters.hasFishingMons
      and Encounters.hasFishingMons(fishingMapId()) or false
    if (not hasMons) or (Rng.Random() % 2 == 1) then
      -- pokefirered/src/field_player_avatar.c:1890 Fishing12
      f.anim, f.animT = "putaway", 0
      -- pokefirered/src/field_player_avatar.c:1895
      Message.show(RomText.box("gText_NotEvenANibble"), function()
        fishingStop()
        if lazyReq("src.core.game3.field_moves").isRse() then
          -- pokeemerald/src/field_player_avatar.c:2035
          lazyReq("src.core.game3.rse.init").call("tv", "recordFishingAttempt", "RecordFishingAttemptForTV", nil, false)
        end
      end)
    else
      -- pokefirered/src/field_player_avatar.c:1791
      f.anim, f.animT = "hooked", 0
      -- pokefirered/src/field_player_avatar.c:1848
      local rod = f.rod
      Message.show(RomText.box("gText_PokemonOnHook"), function()
        fishingStop()
        Field.tryFishingEncounter(rod)
        if lazyReq("src.core.game3.field_moves").isRse() then
          -- pokeemerald/src/field_player_avatar.c:1975
          lazyReq("src.core.game3.rse.init").call("tv", "recordFishingAttempt", "RecordFishingAttemptForTV", nil, true)
        end
      end)
    end
  end
  return true
end

-- pokefirered/src/field_specials.c:2310 CutMoveOpenDottedHoleDoor
function Field.openDottedHoleDoor()
  local FieldMoves = lazyReq("src.core.game3.field_moves")
  local RV = FieldMoves.RUIN_VALLEY
  Field.setMetatile(RV.doorX, RV.doorY, RV.doorOpen, false)
  pcall(function()
    local Audio = lazyReq("src.core.game3.audio")
    local SE = lazyReq("src.core.game3.se_ids")
    Audio.playSe(SE.SE_BANG)
  end)
  local Flags = lazyReq("src.core.game3.scripting.flags")
  local Space = package.loaded["src.core.game3.scripting.space"]
  if Space and Space.store then
    Flags.setFlag(Space.store, Space.vm and Space.vm.ctx or nil, RV.flag, true)
  end
  local session = Field._session
  if session and session.flags then session.flags[RV.flag] = true end
  Field.locked = false
  return true
end

Field.FLY_BAKED_REL = "region_map/fly_destinations.lua"
Field._flyBaked = nil
Field._flyBakedRoot = nil

local function fly_default_root()
  return lazyReq("src.import.gba.extract_island1").CACHE_ROOT
end

local function fly_row(key, row)
  assert(type(row) == "table" and type(row.map) == "string"
    and tonumber(row.x) and tonumber(row.y),
    "fly_destinations row " .. tostring(key) .. " is malformed")
  return { map = row.map, x = tonumber(row.x), y = tonumber(row.y),
    healLocation = tonumber(row.healLocation) }
end

function Field.installFlyDestinations(pack, root)
  assert(type(pack) == "table" and type(pack.fly_destinations) == "table",
    "fly_destinations pack has no fly_destinations table")
  Field._flyBaked = {}
  Field._flyBakedRoot = root or fly_default_root()
  local n = 0
  for key, row in pairs(pack.fly_destinations) do
    local dest = fly_row(key, row)
    if type(key) == "string" then Field._flyBaked[key] = dest end
    local num = tonumber(key) or tonumber(row.mapsec)
    if num then Field._flyBaked[num] = dest end
    n = n + 1
  end
  return n
end

function Field.loadFlyDestinations(cache, root)
  cache = cache or lazyReq("src.core.game3.dataset").cache()
  root = root or fly_default_root()
  local rel = root .. "/" .. Field.FLY_BAKED_REL
  local src = assert(cache and cache:read(rel), "missing cache file " .. rel)
  local pack = assert(load(src, "@" .. rel, "t", {}))()
  return Field.installFlyDestinations(pack, root)
end

function Field.flyDestinationsMounted()
  local root = fly_default_root()
  if Field._flyBaked ~= nil and Field._flyBakedRoot == root then return true end
  local cache = lazyReq("src.core.game3.dataset").cache()
  if not (cache and cache:read(root .. "/" .. Field.FLY_BAKED_REL)) then return false end
  Field.loadFlyDestinations(cache, root)
  return true
end

function Field.invalidateFlyDestinations()
  Field._flyBaked = nil
  Field._flyBakedRoot = nil
end

-- pokefirered/src/region_map.c:4023 SetFlyWarpDestination
function Field.flyDestination(section)
  if section == nil then return nil end
  if Field._flyBaked == nil or Field._flyBakedRoot ~= fly_default_root() then
    Field.loadFlyDestinations()
  end
  local baked = Field._flyBaked
  local num = tonumber(section)
  local hit = baked[section] or (num and baked[num])
  if hit then return hit end
  if not num then return nil end
  local okS, MapSections = pcall(lazyReq, "src.import.gba.map_sections_extract")
  local info = okS and MapSections and MapSections.SECTIONS and MapSections.SECTIONS[num]
  local id = info and info.id
  if not id then return nil end
  return baked[id]
end

-- pokefirered/src/overworld.c:289
local function resetCyclingRoadAfterTravel()
  local session = Field._session
  if not session then return end
  local Profile = lazyReq("src.core.game3.profile")
  local Flags = lazyReq("src.core.game3.scripting.flags")
  local Runtime = package.loaded["src.core.game3.runtime"]
  local Space = package.loaded["src.core.game3.scripting.space"]
  local profile = Profile.forSession(session)
  local defs = Flags.forVersion(profile.id)
  local roadName = profile.family == "rse"
    and "FLAG_SYS_CYCLING_ROAD" or "FLAG_SYS_ON_CYCLING_ROAD"
  local road = assert(defs.IDS[roadName])
  local scene = profile.family ~= "rse" and assert(defs.VAR_IDS.VAR_MAP_SCENE_ROUTE16)
  local live = Runtime and Runtime.getSession and Runtime.getSession()
  local seen = {}
  for _, store in ipairs({ session, session.store or false, Space and Space.store or false,
      live or false, live and live.store or false }) do
    if store and not seen[store] then
      seen[store] = true
      Flags.setFlag(store, nil, road, false)
      if store.flags then store.flags[roadName] = nil end
      if scene then
        Flags.setVar(store, nil, scene, 0)
        if store.vars then
          store.vars[tostring(scene)] = nil
          store.vars[string.format("0x%X", scene)] = nil
          store.vars.VAR_MAP_SCENE_ROUTE16 = nil
        end
      end
    end
  end
  Player.biking, Player.bikeType = false, nil
  Player.surfing, Player.surfHopping = false, false
  for _, s in ipairs({ session, live or false }) do
    if s then s.biking, s.bikeType = false, nil end
  end
  local save = Field._game and Field._game.save
  if save then
    save.biking, save.bikeType = false, nil
    if save.position then save.position.biking = false end
  end
end

-- pokefirered/src/field_effect.c:1065 ReturnToFieldFromFlyMapSelect
function Field.flyTo(section, mon, info)
  local dest = (info and info.dest)
    or assert(Field.flyDestination(section), "no fly destination for mapsec " .. tostring(section))
  if dest.healLocation and lazyReq("src.core.game3.field_modules").enabled("questLog", Field._session) then
    -- pokefirered/src/region_map.c:4029 SetUsedFlyQuestLogEvent
    local Q = lazyReq("src.core.game3.quest_log_recorder")
    Q.event(Field._session, "UsedFly", { lazyReq("src.core.game3.pokemon").displayMonName(mon),
      Q.location(Field._game, { map = dest.map }) })
  end
  Field.locked = true
  local FieldEffects = lazyReq("src.core.game3.field_effects")
  local function land()
    local Map = lazyReq("src.core.game3.map")
    resetCyclingRoadAfterTravel()
    Map.load(Field._mod, Field._game, dest.map, {
      x = dest.x, y = dest.y, facing = "down", depth1Connections = true,
    })
    Player.reset(dest.x, dest.y, "down")
    Player.syncToHost(Field._game)
    Player.setVisible(true)
  end
  if love and love.graphics then
    local Fade = lazyReq("src.ui.game3.fade")
    local Warp = lazyReq("src.core.game3.warp")
    local function flyOut()
      local toMode = Warp.fadeModes(Fade, Field._game, dest.map)
      -- pokefirered/src/field_effect.c:3324 FlyOutFieldEffect_WaitFlyOff
      Fade.begin(toMode, 1, function()
        Warp.mapTransition(Field._game, dest.map, function()
          land()
          -- pokefirered/src/field_effect.c:1104 FieldCallback_FlyIntoMap
          Player.setVisible(false)
          Field._flyLanding = true
          Field.locked = true
          Fade.begin(Fade.MODE.FROM_BLACK, 1, function()
            -- pokefirered/src/field_effect.c:1117 Task_FlyIntoMap
            FieldEffects.startFlyIn(function()
              Field._flyLanding = false
              Field.locked = false
            end)
          end)
        end)
      end)
    end
    -- pokefirered/src/field_effect.c:1073 FieldCallback_UseFly
    Fade.begin(Fade.MODE.FROM_BLACK, 1, function()
      -- pokefirered/src/field_effect.c:3241
      lazyReq("src.core.game3.field_move_show_mon").start(mon, { pose = true }, function()
        FieldEffects.startFlyOut(flyOut)
      end)
    end)
  else
    land()
    Field._flyLanding = false
    Field.locked = false
  end
  return true
end

-- pokefirered/src/metatile_behavior.c:266
function Field.forcedMovementPending()
  if Field._waterfall then return false end
  if not Player.surfing then return false end
  local Collision = lazyReq("src.core.game3.collision")
  local FieldMoves = lazyReq("src.core.game3.field_moves")
  local x, y = Player.cellX, Player.cellY
  if Player.moving then x, y = Player.targetX, Player.targetY end
  if not FieldMoves.isWaterfallBehavior(Collision.behavior(x, y)) then return false end
  -- pokefirered/src/field_player_avatar.c:295
  return Collision.canEnter(Field._game, x, y + 1, {
    fromX = x, fromY = y, dir = "down", surfing = true,
    elevation = Player.currentElevation,
  }) == true
end

-- pokefirered/src/safari_zone.c:60 CB2_EndSafariBattle
function Field.pollSafariBalls(game)
  if Field.locked then return false end
  local Battle = package.loaded["src.core.game3.battle"]
  if Battle and Battle.isActive and Battle.isActive() then return false end
  local Space = package.loaded["src.core.game3.scripting.space"]
  if Space and Space.vm and Space.vm.isRunning and Space.vm:isRunning() then return false end
  local Warp = package.loaded["src.core.game3.warp"]
  if Warp and Warp.isBusy and Warp.isBusy() then return false end
  local okS, Safari = pcall(lazyReq, "src.core.game3.safari")
  if not (okS and Safari and Safari.isActive) then return false end
  local session = Field._session
  if not Safari.isActive(session) then return false end
  if Safari.balls(session) > 0 then return false end
  -- pokefirered/data/scripts/safari_zone.inc:31 SafariZone_EventScript_OutOfBalls
  return Safari.outOfBalls(session, game or Field._game) and true or false
end

-- pokefirered/src/event_data.c:49
function Field.clearTempFieldEventData(game, mapId)
  local FieldMoves = lazyReq("src.core.game3.field_moves")
  local Flags = lazyReq("src.core.game3.scripting.flags")
  local Space = package.loaded["src.core.game3.scripting.space"]
  local session = Field._session
  local ids = FieldMoves.tempSysFlags()
  local data = game and game.data and game.data.maps
  local def = mapId and data and data[mapId]
  -- pokefirered/src/overworld.c:803
  if FieldMoves.isOutdoors(def and def.mapType) then
    ids[#ids + 1] = FieldMoves.SYS_FLAGS.FLASH_ACTIVE
  end
  for i = 1, #ids do
    local id = ids[i]
    if Space and Space.store then Flags.setFlag(Space.store, nil, id, false) end
    if session and session.flags then session.flags[id] = nil end
  end
end

-- pokefirered/src/overworld.c:797
function Field.pollMapChange(game)
  local session = Field._session
  local mapId = session and session.map
  if mapId == Field._tempFlagMap then return false end
  Field._tempFlagMap = mapId
  Field.clearTempFieldEventData(game or Field._game, mapId)
  return true
end

-- pokefirered/src/field_effect.c:1605
function Field.rideWaterfall(dir, delay)
  Field.locked = true
  Field._waterfall = { dir = dir or "up", wait = tonumber(delay) or 0, started = false, steps = 0 }
end

-- pokefirered/src/field_effect.c:1613
-- pokefirered/src/field_player_avatar.c:246
function Field.updateWaterfall(game)
  local Collision = lazyReq("src.core.game3.collision")
  local FieldMoves = lazyReq("src.core.game3.field_moves")
  local onWaterfall = FieldMoves.isWaterfallBehavior(Collision.behavior(Player.cellX, Player.cellY))

  local st = Field._waterfall
  if st then
    if st.wait > 0 then
      st.wait = st.wait - 1
      return
    end
    if Player.moving then return end
    -- pokefirered/src/field_effect.c:1659
    if (st.started and not onWaterfall) or st.steps >= 64 then
      Field._waterfall = nil
      Field.locked = false
      return
    end
    st.started = true
    st.steps = st.steps + 1
    Player.forceStep(st.dir, function() end)
    -- pokefirered/src/field_effect.c:1650
    Player.stepFrames = WALK_SLOWER_FRAMES
    return
  end

  if not onWaterfall or Field.locked or not Player.surfing then return end
  local Space = package.loaded["src.core.game3.scripting.space"]
  if Space and Space.vm and Space.vm.isRunning and Space.vm:isRunning() then return end
  local Runtime = package.loaded["src.core.game3.runtime"]
  if Runtime and Runtime.uiBusy and Runtime.uiBusy() then return end
  local tx, ty = Player.cellX, Player.cellY + 1
  -- pokefirered/src/field_player_avatar.c:295
  if not Collision.canEnter(game or Field._game, tx, ty, {
    fromX = Player.cellX, fromY = Player.cellY, dir = "down", surfing = true,
    elevation = Player.currentElevation,
  }) then return end
  if Player.moving then
    -- pokefirered/src/field_player_avatar.c:147
    if Player.targetX == tx and Player.targetY == ty then return end
    Player.moving = false
    Player.progress = 0
    Player.running = false
    Player.jumping = false
    Player.spriteYOffset = 0
    Player.targetX, Player.targetY = Player.cellX, Player.cellY
    Player.px, Player.py = Player.cellX * 16, Player.cellY * 16
    Player._onStepDone = nil
  end
  -- pokefirered/src/field_control_avatar.c:142
  if FieldMoves.isWaterfallBehavior(Collision.behavior(tx, ty)) then
    Player.forceStep("down", function() end)
  else
    Player.scriptStep("down")
  end
end

--- White-out / heal respawn via game3 map loader (H7).
function Field.respawnAtHeal(opts)
  local session = Field._session
  if not session then return end
  resetCyclingRoadAfterTravel()
  local HealLocations = lazyReq("src.core.game3.heal_locations")
  HealLocations.normalizeSession(session)
  local whiteOut = not (opts and opts.fieldMove)
  local healRow = HealLocations.model() == "heal_row"
  if whiteOut then
    -- pokefirered/src/overworld.c:1556
    local Space = package.loaded["src.core.game3.scripting.space"]
    if Space and Space.vm and Space.vm:isRunning() then Space.vm:halt(true) end
    if healRow then
      -- pokeemerald/src/overworld.c:360
      if Space and Space.runImmediately then Space.runImmediately("EventScript_WhiteOut") end
    else
      -- pokefirered/src/overworld.c:252
      Field.resetEliteFour()
    end
    -- pokefirered/src/overworld.c:1553 CB2_WhiteOut
    local okS, Safari = pcall(lazyReq, "src.core.game3.safari")
    if okS and Safari and Safari.reset then Safari.reset(session) end
  end
  if not (opts and opts.fieldMove) and ModRuntime.wants("world.blacked_out") then
    ModRuntime.emit("world.blacked_out", {
      save = session,
      healTarget = { map = session.healMap, x = session.healX, y = session.healY },
    })
  end
  if not (opts and opts.fieldMove) then
    -- pokefirered/src/overworld.c:1553 CB2_WhiteOut
    local Party = lazyReq("src.core.game3.party")
    Party.healAll(session.party)
  end
  local Map = lazyReq("src.core.game3.map")
  local start = lazyReq("src.core.game3.map_ids").newGameStart(session.version)
  local mapId = session.healMap or start.healMap or start.map
  local hx = session.healX or start.healX or start.x
  local hy = session.healY or start.healY or start.y
  local warp = opts and opts.warp
  if type(warp) == "string" then warp = { map = warp } end
  if type(warp) == "table" and type(warp.map) == "string" then
    -- pokefirered/src/overworld.c:656 SetWarpDestinationToEscapeWarp
    mapId = warp.map
    hx = tonumber(warp.x) or hx
    hy = tonumber(warp.y) or hy
  end
  -- pokefirered/src/overworld.c:1555
  local facing = (whiteOut and not healRow) and "up" or "down"
  Map.load(Field._mod, Field._game, mapId, {
    x = hx,
    y = hy,
    facing = facing,
    depth1Connections = true,
    heal = true,
  })
  Player.reset(hx, hy, facing)
  Player.syncToHost(Field._game)
  -- pokefirered/src/overworld.c:1561
  if whiteOut then lazyReq("src.core.game3.quest_log_recorder").cut(session) end
  -- pokefirered/src/heal_location.c:119 SetWhiteoutRespawnHealerNpcAsLastTalked
  local healerId = tonumber(session.healHealerLocalId)
  if healerId and not (opts and opts.fieldMove) then
    local Space = package.loaded["src.core.game3.scripting.space"]
    if Space and Space.store then
      local Flags = lazyReq("src.core.game3.scripting.flags")
      local Ctx = lazyReq("src.core.game3.scripting.ctx")
      Flags.setVar(Space.store, Space.vm and Space.vm.ctx or nil, Ctx.VAR_LAST_TALKED, healerId)
    end
  end
  if whiteOut and healRow then
    -- pokeemerald/src/overworld.c:1563
    local Fade = lazyReq("src.ui.game3.fade")
    if Fade.active or (Fade.t or 0) > 0 then Fade.begin(Fade.MODE.FROM_BLACK, 1) end
  end
  if whiteOut and not healRow then
    -- pokefirered/src/overworld.c:1558
    local home = HealLocations.get(1)
    lazyReq("src.ui.game3.whiteout_rush").start(Field._game, session, {
      home = home and home.map == mapId,
      healerLocalId = healerId,
    })
  end
  -- Map.load already locked; ON_FRAME / releaseall own unlock.
end

-- data/scripts/hall_of_fame.inc:24
local CHAMPION_TRAINERS = { 438, 439, 440, 739, 740, 741 }

function Field.resetEliteFour()
  local Space = package.loaded["src.core.game3.scripting.space"]
  local store = Space and Space.store
  if not store then return end
  local Flags = lazyReq("src.core.game3.scripting.flags")
  local ctx = Space.vm and Space.vm.ctx or nil
  for _, name in ipairs({ "FLAG_DEFEATED_LORELEI", "FLAG_DEFEATED_BRUNO", "FLAG_DEFEATED_AGATHA",
      "FLAG_DEFEATED_LANCE", "FLAG_DEFEATED_CHAMP" }) do
    Flags.setFlag(store, ctx, Flags.IDS[name], false)
  end
  for _, trainerId in ipairs(CHAMPION_TRAINERS) do
    Flags.setFlag(store, ctx, Flags.trainerFlagId(trainerId), false)
  end
  Flags.setVar(store, ctx, Flags.IDS.VAR_MAP_SCENE_POKEMON_LEAGUE, 0)
end

function Field.setHealPoint(mapId, x, y)
  local session = Field._session
  if not session then return end
  session.healMap = mapId
  session.healX = x
  session.healY = y
end

--- pret ScrCmd_setrespawn → SetLastHealLocationWarp (we store whiteout tile).
function Field.setRespawn(healLocationId)
  local session = Field._session
  if not session then return false end
  local HealLocations = lazyReq("src.core.game3.heal_locations")
  return HealLocations.applyToSession(session, healLocationId)
end

function Field.setWeather(id)
  Field.weather = tonumber(id) or 0
  local Weather = lazyReq("src.core.game3.weather")
  Weather.apply(Field.weather)
end

local function passableColl(mapDef, pair, mid)
  local Interaction = lazyReq("src.core.game3.scripting.interaction_scripts")
  local behaviors = pair and Interaction.behaviors and Interaction.behaviors[pair]
  local beh = behaviors and behaviors[mid]
  if beh ~= nil then
    local ScriptColl = lazyReq("src.core.game3.scripting.collision")
    return (ScriptColl.fromCell(mid, 0, beh, mapDef.kind))
  end
  local okR, Register = pcall(lazyReq, "src.import.gba.register")
  local midIndex = okR and Register and Register._midIndex
  local row = midIndex and pair and midIndex[pair] and midIndex[pair][mid]
  if not row then
    error(("[gen3] metatile %d has no attributes in tileset pair %s"):format(mid, tostring(pair)), 2)
  end
  return row.coll
end

local undefinedMidSeen = {}

local function noteUndefinedMid(pair, mid, mapId, x, y)
  local Interaction = lazyReq("src.core.game3.scripting.interaction_scripts")
  local behaviors = pair and Interaction.behaviors and Interaction.behaviors[pair]
  if not behaviors or behaviors[mid] ~= nil then return end
  local key = tostring(pair) .. ":" .. mid
  if undefinedMidSeen[key] then return end
  undefinedMidSeen[key] = true
  lazyReq("src.core.Logger").warn("[gen3] metatile %d is not defined by tileset pair %s (written at %s %d,%d)",
    mid, tostring(pair), tostring(mapId), x, y)
end

-- pokefirered/src/scrcmd.c:2103
function Field.setMetatile(x, y, metatile, isImpassable)
  if type(metatile) ~= "number" or metatile % 1 ~= 0 then
    return nil, ("invalid metatile id %s"):format(tostring(metatile))
  end
  x, y = tonumber(x) or 0, tonumber(y) or 0
  isImpassable = isImpassable == true or (tonumber(isImpassable) or 0) ~= 0
  -- pokefirered/src/fieldmap.c:407
  isImpassable = isImpassable or metatile % 0x1000 >= 0x400
  metatile = metatile % 0x400
  local session = Field._session
  local mapId = session and session.map
  local game = Field._game
  local data = game and game.data and game.data.maps
  local mapDef = mapId and data and data[mapId]
  local layout = mapDef and mapDef.midLayout
  local pair = layout and (mapDef.pair or layout.pair)
  local coll = layout and (isImpassable and 0x07 or passableColl(mapDef, pair, metatile))
  if mapId then
    local bucket = Field.metatileOverrides[mapId]
    if not bucket then
      bucket = {}
      Field.metatileOverrides[mapId] = bucket
    end
    bucket[y * 1024 + x] = {
      x = x, y = y, metatile = metatile, impassable = isImpassable,
    }
  end
  if ModRuntime.wants("world.block_replaced") then
    ModRuntime.emit("world.block_replaced", { mapId = mapId, bx = x, by = y, block = metatile })
  end
  local mid = metatile
  if layout then
    noteUndefinedMid(pair, mid, mapId, x, y)
    -- pokefirered/src/fieldmap.c:407
    layout:applyOverride(x, y, mid, coll, layout:elevAt(x, y))
    Field._overrideLayouts[mapId] = layout
    local Collision = lazyReq("src.core.game3.collision")
    if not (Collision.patchCell and Collision.patchCell(mapId, mapDef, x, y)) then
      Collision.bindMap(game, mapId, mapDef)
    end
    -- applyOverride already invalidated the view cell (FieldView.invalidateLayoutCell).
    local FieldView = package.loaded["src.core.game3.field_view"]
    local LayoutNative = package.loaded["src.core.game3.layout_native"]
    if FieldView and not (FieldView.invalidateLayoutCell and LayoutNative
        and layout.applyOverride == LayoutNative.applyOverride) then
      FieldView._nativeDirty = true
    end
  end
  local world = game and (game.overworld or game.world)
  if world and world.map and world.map.setBlock then
    pcall(function()
      world.map:setBlock(x, y, metatile)
    end)
  end
  return true
end

return Field
