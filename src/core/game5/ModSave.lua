-- Gen1Recomp's mod.save accompanies a successful cartridge save. It never
-- changes the 512 KiB image, and a failed native save cannot commit it.
local bit = require("bit")
local C = require("src.core.game5.native.Client").bind()
local Logger = require("src.core.Logger")
local SaveData = require("src.core.SaveData")
local SaveSerializer = require("src.core.SaveSerializer")
local Version = require("src.core.Version")
local Storage = require("src.mods.Storage")
local Runtime = require("src.mods.Runtime")
local copy = require("src.mods.Merge").deepCopy

local ModSave = {}
local sessions = setmetatable({}, { __mode = "k" })

local function has(frame, flag)
  return bit.band(frame.mod_events, flag) ~= 0
end

-- Keep the two consoles separate even when using the same imported trainer.
-- A new trainer in the same slot must never pick up the previous one's data.
local function matches(state, game, frame)
  return state and state.core == game.native and state.slot == frame.slot
    and state.player == (game.player or 1) and state.trainer == frame.mod_trainer
end

function ModSave.current(game)
  local frame = game.native and game.native.frame
  if not frame or game.loading or game.done or game.problem or not has(frame, C.BLACK_MOD_PROFILE) then
    return nil
  end
  local session = sessions[game.mods]
  local state = session and session.active
  if matches(state, game, frame) then return state.context.save end
end

-- The event gets a view. Only the loader-owned buckets are written back.
local function view(state)
  return { version = "black", modData = state.buckets, meta = copy(state.meta) }
end

local function valid(saved, id)
  if type(saved) ~= "table" or saved.version ~= "black" or type(saved.modData) ~= "table"
      or type(saved.meta) ~= "table" or saved.meta.playthroughId ~= id
      or type(saved.meta.mods) ~= "table" then return false end
  for _, mod in ipairs(saved.meta.mods) do
    if type(mod) ~= "table" or type(mod.id) ~= "string" or type(mod.version) ~= "string" then
      return false
    end
  end
  for key, bucket in pairs(saved.modData) do
    if type(key) ~= "string" or type(bucket) ~= "table" then return false end
  end
  return true
end

local function migrate(saved, loader, loaded)
  local draft, meta = copy(saved), copy(saved.meta)
  meta.format = Version.saveFormat
  SaveData.runMigrations(draft, loader.migrations, loaded, true)
  assert(valid(draft, meta.playthroughId) and SaveSerializer.encode(draft.meta) == SaveSerializer.encode(meta),
    "migration changed save identity, metadata or bucket structure")
  SaveSerializer.encode(draft.modData)
  return draft
end

local function open(game, loader, session, frame, fresh)
  local player = game.player or 1
  local id = ("bw%d_%d_%08x"):format(player, frame.slot, frame.mod_trainer)
  local context = { save = { version = "black", meta = { playthroughId = id } } }
  local saved
  if not fresh then saved = session.store:read(context, "data") end
  local loaded, retry = game.modStatus.loaded, false
  if not valid(saved, id) then
    saved = { version = "black", modData = {}, meta = { playthroughId = id, mods = {} } }
  elseif next(loader.migrations) then
    local ok, draft = pcall(migrate, saved, loader, loaded)
    if ok then
      saved = draft
    else
      Logger.warn("Ignored Black mod migration: %s", tostring(draft))
      retry = true
    end
  end
  for modId, bucket in pairs(session.defaults) do
    if type(saved.modData[modId]) ~= "table" then saved.modData[modId] = copy(bucket) end
  end
  local state = {
    core = game.native, player = player, slot = frame.slot, trainer = frame.mod_trainer,
    context = context, buckets = saved.modData, meta = saved.meta, keepVersions = retry,
  }
  session.consoles[game.native], session.active = state, state
  loader.modSave = state.buckets
  if fresh then
    Runtime.emit("save.created", { save = view(state) })
  elseif Runtime.wants("save.loaded") then
    local save = view(state)
    Runtime.emit("save.loaded", { save = save, meta = save.meta, modsDiff = SaveData.modsDiff(save, loaded) })
  end
  return state
end

-- F8 changes the active console between replies. Input and HUD hooks can
-- run before its next frame, so exchange the mod buckets at the same time.
function ModSave.switch(game)
  local loader = game.mods
  local session = sessions[loader]
  if not session then return end
  local state = session.consoles[game.native]
  session.active = state
  loader.modSave = state and state.buckets or copy(session.defaults)
end

-- Called before map events, so the first map.entered handler is in scope.
-- Never treat a menu, battle or player switch as loading a different save.
function ModSave.received(game, loader, frame)
  local session = sessions[loader]
  if not session then
    session = { store = Storage.saveCompanion(loader.fs), defaults = copy(loader.modSave),
      consoles = setmetatable({}, { __mode = "k" }), fresh = setmetatable({}, { __mode = "k" }) }
    sessions[loader] = session
  end
  -- New Game may fire during the introduction, before there is a game
  -- system or a valid trainer. Carry the edge to its first usable profile.
  local raw = game.native and game.native.frame
  if raw then
    if game.loading or has(raw, C.BLACK_MOD_CONTINUE) then session.fresh[game.native] = nil end
    if has(raw, C.BLACK_MOD_NEW) then session.fresh[game.native] = true end
  end
  if not frame then
    if game.native then session.consoles[game.native] = nil end
    if session.active then loader.modSave, session.active = copy(session.defaults), nil end
    return
  end
  local state = session.consoles[game.native]
  if not has(frame, C.BLACK_MOD_PROFILE) or frame.slot < 1 then return end
  local fresh = session.fresh[game.native]
  if not matches(state, game, frame) or fresh or has(frame, C.BLACK_MOD_CONTINUE) then
    session.fresh[game.native] = nil
    state = open(game, loader, session, frame, fresh)
  elseif session.active ~= state then
    session.active, loader.modSave = state, state.buckets
  end
  if has(frame, C.BLACK_MOD_SAVING) and Runtime.wants("save.writing") then
    local save = view(state)
    Runtime.emit("save.writing", { save = save, meta = save.meta })
  end
  if has(frame, C.BLACK_MOD_SAVED) and frame.save_status >= 0 and game.mods == loader then
    state.meta = SaveData.buildMeta(not state.keepVersions and game.modStatus.loaded or nil, state.meta)
    local ok, code, message = session.store:write(state.context, "data", view(state))
    if not ok then
      Logger.warn("Black mod data was not saved (%s): %s", code, message)
      game:notice("Game saved. Could not save mod data.")
    end
  end
end

return ModSave
