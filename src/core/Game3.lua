-- Pokemon FireRed service owner (Gen 3 peer of Game / Game2).
-- Boot: copyright → title → main menu → Oak → gender → field (FR_* maps only).

local function lazyReq(name)
  local m = package.loaded[name]
  if type(m) == "table" then return m end
  return require(name)
end

local FixedStep = require("src.core.FixedStep")
local Input = require("src.core.Input")
local GameViewport = require("src.render.GameViewport")
local SaveData = require("src.core.SaveData")
local Schema = require("src.core.game3.save_schema_firered")
local MapIds = require("src.core.game3.map_ids")
local Profile = require("src.core.game3.profile")
local Runtime = require("src.core.game3.runtime")
local Audio = require("src.core.game3.audio")
local Warm = require("src.core.game3.warm")
local Options = require("src.core.game3.options")
local Dataset = require("src.core.game3.dataset")
local Display = require("src.core.game3.display")
local Boot = require("src.ui.game3.boot")
local Help = require("src.ui.game3.help_system")

local QuestLog = require("src.ui.game3.quest_log")
local QuestRecorder = require("src.core.game3.quest_log_recorder")
local FieldModules = require("src.core.game3.field_modules")
local ModRuntime = require("src.mods.Runtime")
local GameViewport = require("src.render.GameViewport")

local s9Warned = {}
local function s9log(key, err)
  if s9Warned[key] then return end
  s9Warned[key] = true
  print("[game3] hot-path pcall failed (" .. key .. "): " .. tostring(err))
end

local Game3 = {}
Game3.__index = Game3

local function noop() end
local function pointerUnclaimed() return false end
local function resolveLogicSpeedVanilla(game) return game:_resolveLogicSpeed() end

Game3.SKIN_FAST_FORWARD = 4

-- pokefirered/src/item_use.c:159 SetUpItemUseOnFieldCallback
local FIELD_CB_SILENT = { bike = true, rod = true, map = true, escape = true }

function Game3.new()
  return setmetatable({
    generation = 3,
    input = Input,
    save = nil,
    session = nil,
    phase = "boot", -- boot UI | field
    boot = nil,
    returnToLauncher = nil,
    onExit = nil,
  }, Game3)
end

function Game3:_hasContinueSave()
  if not SaveData.load then return false end
  local ok, save = pcall(SaveData.load)
  if not ok or type(save) ~= "table" then return false end
  return save.engine == "game3" and type(save.map) == "string"
    and MapIds.isGame3Map(save.map, save.version)
end

local FIELD_CALLBACKS = {
  truck = "src.core.game3.truck_sequence", -- pokeemerald/src/overworld.c:1542
}

function Game3:_enterField(session, reason, opts)
  opts = opts or {}
  local fieldCallback = opts.fieldCallback and FIELD_CALLBACKS[opts.fieldCallback]
  self.session = session
  Options.bind(session, self.options)
  -- Continue restores stream; new_game already seeded inside Schema.newGame.
  local Rng = lazyReq("src.core.game3.rng")
  local perturbField = Schema.rulesFor(session.version).PERTURB_FIELD_RNG ~= false
  if reason == "continue" then
    if not Rng.restoreFromSession(session) then
      -- Legacy saves without rng: soft-reset-ish reseed.
      if perturbField then
        local tid = Rng.seedNewGame()
        if session.trainerId == nil then session.trainerId = tid end
      end
      Rng.captureToSession(session)
    else
      -- On GBA FRLG, continuing from title screen seeds/perturbs gRngValue with timer TM0
      if perturbField then Rng.perturb() end
    end
    -- pokefirered/src/overworld.c:348
    lazyReq("src.core.game3.ambient_cry").choose(session, session.map)
    -- pokefirered/src/overworld.c:350
    lazyReq("src.core.game3.roamer").onContinue(session, session.map)
  elseif session.rng then
    Rng.restoreFromSession(session)
    if perturbField then Rng.perturb() end
  end
  self.save = Schema.toSaveTable(session)
  self.phase = "field"
  self.boot = nil
  -- Drop boot/title BG+OAM so Display.present composites the field underlay only.
  local okBg, Bg = pcall(lazyReq, "src.core.game3.bg")
  if okBg and Bg and Bg.reset then Bg.reset() end
  local okOam, Oam = pcall(lazyReq, "src.core.game3.oam")
  if okOam and Oam and Oam.reset then Oam.reset() end
  local okF, Fade = pcall(lazyReq, "src.ui.game3.fade")
  if okF and Fade then
    if Fade.clear then Fade.clear() end
    if not fieldCallback then
      -- Come out of Oak's black screen onto the bedroom.
      if Fade.begin then Fade.begin(Fade.MODE.FROM_BLACK, 1) end
      Fade.lockInput = true -- pokefirered/src/field_fadetransition.c:441
    end
  end
  session._questNewScene=true
  local Map = lazyReq("src.core.game3.map")
  Map._announced = nil
  Map._nextEnterVia = (reason == "continue") and "continue" or "new_game"
  -- pokefirered/src/fieldmap.c:100
  Runtime.start(nil, self, session, { reason = reason or "new_game" })
  Map._nextEnterVia = nil
  pcall(function() require("src.core.game3.prewarm").session(session) end)
  local Syms = package.loaded["src.import.gba.syms"]
  if Syms and Syms.reset then Syms.reset() end
  collectgarbage("collect")
  if fieldCallback then require(fieldCallback).execute() end
  if reason == "continue" then
    if lazyReq("src.core.game3.profile").family(session) == "rse" then
      -- pokeemerald/src/overworld.c:1749
      lazyReq("src.core.game3.rse.init").call("tv", "tryPutTodaysRivalTrainerOnAir", nil, nil)
    end
    -- pokefirered/src/overworld.c:1717
    local okS, Space = pcall(lazyReq, "src.core.game3.scripting.space")
    if okS and Space and Space.runOnReturnToField then
      Space.runOnReturnToField()
    end
  end
end

function Game3:load(opts)
  local activeVersion = lazyReq("src.core.GameVersion").get()
  lazyReq("src.import.gba.versions").selectCache(activeVersion, Dataset.cache())
  lazyReq("src.core.game3.se_ids").select(activeVersion)
  lazyReq("src.core.game3.song_ids").select(activeVersion)
  lazyReq("src.core.game3.items_data").ensureModel()
  opts = opts or {}
  self.onExit = opts.onExit or self.onExit
  Input:init()
  self.input = Input
  Dataset.hydrate(self)
  if type(self.data) == "table" then self.data.generation = 3 end
  Help.reset()
  Help.install(Dataset.cache())
  QuestLog.install(Dataset.cache())

  local TouchControls = lazyReq("src.core.TouchControls")
  TouchControls:init()
  self.touchControls = TouchControls
  TouchControls:setHotkeyHandler(function(action, pressed)
    if not action then return end
    if action:sub(1, 4) == "key:" then
      local key = action:sub(5)
      if pressed then
        if self.keypressed then self:keypressed(key) end
      else
        if self.keyreleased then self:keyreleased(key) end
      end
      return
    end
    if action == "fast_forward_hold" then
      if pressed then
        if self._skinSpeedPrev == nil then
          self._skinSpeedPrev = self.speedOverride or false
        end
        self.speedOverride = Game3.SKIN_FAST_FORWARD
      else
        local prev = self._skinSpeedPrev
        self._skinSpeedPrev = nil
        self.speedOverride = (prev ~= false) and prev or nil
      end
    elseif action == "fast_forward_toggle" then
      if pressed then self:_cycleSpeed(1) end
    elseif action == "soft_reset" then
      if pressed and self.phase ~= "arena" then
        if self.input then self.input:reset() end
        TouchControls:reset()
        self:returnToTitle()
      end
    elseif action == "menu" then
      if pressed and self.phase == "field" and self.session then
        lazyReq("src.ui.game3.option_menu").show({ session = self.session, game = self })
      end
    end
  end)

  local okLoad, rawSave, recovered = false, nil, nil
  if SaveData.load then okLoad, rawSave, recovered = pcall(SaveData.load) end
  if not okLoad then rawSave, recovered = nil, nil end
  local saveStatus = "ok"
  if recovered then
    saveStatus = "error" -- pokefirered/src/main_menu.c:251
  elseif okLoad and rawSave == nil and SaveData.persistenceFs and SaveData.saveFilename then
    local okFs, exists = pcall(function()
      local fs = SaveData.persistenceFs(nil)
      return fs and fs.getInfo and fs.getInfo(SaveData.saveFilename()) ~= nil
    end)
    if okFs and exists then saveStatus = "invalid" end -- pokefirered/src/main_menu.c:246
  end
  local options = (SaveData.loadOptions and SaveData.loadOptions())
    or (rawSave and rawSave.options)
    or (SaveData.defaultOptions and SaveData.defaultOptions())
  self.options = options
  self:applyOptions(options)

  self:_exposeModData()
  self:_loadMods(opts)
  pcall(function() lazyReq("src.core.DiscordPresence").init(self) end)

  if opts.arena then
    FixedStep:init(function(dt)
      self:fixedUpdate(dt)
      self:_speedLockEdge()
    end)
    pcall(function()
      lazyReq("src.core.PresentSync").applyFixedStepPeriod()
    end)
    self:enterArena(opts.arena)
    return
  end

  -- Never auto-skip boot into a legacy Sevii sidecar.
  local continueOk = self:_hasContinueSave()
  lazyReq("src.ui.game3.start_menu").resetCursor() -- pokefirered/src/main.c:134
  self.boot = Boot.new(self)
  Boot.setHasContinue(self.boot, continueOk)
  if continueOk then
    Boot.setContinueInfo(self.boot, Boot.continueInfoFromSave(rawSave))
  end
  Boot.setSaveStatus(self.boot, saveStatus)
  Boot.setTextSpeed(self.boot, Options.block(self.options).textSpeed)
  self.phase = "boot"
  self.session = nil

  FixedStep:init(function(dt)
    self:fixedUpdate(dt)
    self:_speedLockEdge()
  end)
  pcall(function()
    lazyReq("src.core.PresentSync").applyFixedStepPeriod()
  end)
  if ModRuntime.wants("game.ready") then
    ModRuntime.emit("game.ready", { game = self })
  end
end

local function arenaSession(self, spec)
  local session
  local version = lazyReq("src.core.GameVersion").get()
  if spec and spec.slotId and SaveData.setActiveSlot then
    pcall(SaveData.setActiveSlot, version, spec.slotId)
  end
  local ok, save = pcall(SaveData.load)
  if ok and type(save) == "table" and save.engine == "game3" then
    local activeMods = self.modStatus and self.modStatus.loaded
    if SaveData.runMigrations then
      pcall(SaveData.runMigrations, save, self.mods and self.mods.migrations, activeMods)
    end
    local okS, loaded = pcall(Schema.fromSaveTable, save)
    if okS and type(loaded) == "table" then session = loaded end
  elseif spec and spec.role ~= "spectator" then
    lazyReq("src.core.Logger").warn("arena3: save slot %s could not be loaded", tostring(spec and spec.slotId))
  end
  session = session or { party = {}, bag = {} }
  if type(session.name) ~= "string" or session.name == "" then
    for _, row in ipairs((spec and spec.players) or {}) do
      if spec.seat ~= nil and tonumber(row.seat) == tonumber(spec.seat) then session.name = row.name end
    end
  end
  session.store = session.store or { flags = {}, vars = {} }
  return session
end

-- pokefirered/src/cable_club.c:964
function Game3:enterArena(spec)
  local session = arenaSession(self, spec)
  Options.bind(session, self.options)
  self.session = session
  self.save = Schema.toSaveTable(session)
  self.boot = nil
  Runtime.session = session
  Runtime._game = self
  self.phase = "arena"
  self.arena = lazyReq("src.ui.game3.arena_state").new(self, spec)
  return self.arena
end

function Game3:leaveArena()
  self.arena = nil
  if Runtime.session == self.session then Runtime.session = nil end
  if Runtime._game == self and not Runtime.isActive() then Runtime._game = nil end
end

function Game3:_exposeModData()
  local data = self.data
  if type(data) ~= "table" then return end
  data.gen3Pokemon = lazyReq("src.core.game3.pokemon")
  local Moves = lazyReq("src.core.game3.battle.moves")
  if not Moves._romLoaded then pcall(Moves.loadRomPack, Dataset.cache()) end
  data.gen3Moves = Moves
  local ItemsData = lazyReq("src.core.game3.items_data")
  pcall(ItemsData.ensureLoaded)
  data.gen3Items = ItemsData
  local Encounters = lazyReq("src.core.game3.encounters")
  data.gen3Encounters = Encounters._tables
  local Trainers = lazyReq("src.core.game3.scripting.trainers")
  local okT, pack = pcall(Trainers.pack)
  data.gen3Trainers = okT and type(pack) == "table" and pack or nil
  local Space = lazyReq("src.core.game3.scripting.space")
  local bundle = Space.bundle
  data.gen3Text = bundle and bundle.text or nil
  data.gen3Scripts = bundle and bundle.scripts or nil
  data.gen3RomText = lazyReq("src.core.game3.rom_text").overrides
end

function Game3:_loadMods(opts)
  local modOpts = opts and opts.modOpts or nil
  local ok, loader = pcall(function()
    local mods = lazyReq("src.mods.Loader").new()
    mods.game = self
    mods:load(self.data, modOpts)
    return mods
  end)
  if ok and loader then
    self.mods = loader
    self.modStatus = loader:status()
  else
    lazyReq("src.core.Logger").error(
      "mods failed to load, continuing without them: %s", tostring(loader))
  end
  -- After the merge, so a translation mod's catalog is what Strings() reads,
  -- as Game (src/core/Game.lua) and Game2 do.  Without it the catalog the
  -- launcher preloaded (every enabled mod's lang/strings.lua, whatever game
  -- it targets) stayed in place for the whole FireRed session.
  lazyReq("src.core.Strings").load(self.data)
  local Pipelines = lazyReq("src.render.Pipelines")
  Pipelines.install(self.data)
  Pipelines.applyOptions(self.options)
  local okC, Gen3Compat = pcall(lazyReq, "src.mods.Gen3Compat")
  if okC and type(Gen3Compat) == "table" and Gen3Compat.applyMerged then
    local okA, err = pcall(Gen3Compat.applyMerged, self)
    if not okA then
      lazyReq("src.core.Logger").error("Gen3Compat.applyMerged failed: %s", tostring(err))
    end
  end
end

function Game3:adoptSave(session, seedBuckets)
  if type(session) ~= "table" then return end
  if type(session.modData) ~= "table" then session.modData = {} end
  local loader = self.mods
  if not loader then return end
  if seedBuckets then
    for id, bucket in pairs(loader.modSave or {}) do
      if session.modData[id] == nil then session.modData[id] = bucket end
    end
  end
  loader.modSave = session.modData
end

function Game3:writeOptions()
  if type(self.options) ~= "table" then return end
  local write = SaveData.saveSessionOptions or SaveData.saveOptions
  if write then pcall(write, self.options) end
end
Game3.persistOptions = Game3.writeOptions

function Game3:restartWithMods()
  lazyReq("src.core.HostShell").restart()
end

function Game3:applyOptions(opts)
  opts = opts or self.options or {}
  self.options = opts
  local function try(mod, fn, ...)
    local ok, m = pcall(require, mod)
    if not ok or type(m) ~= "table" then return nil end
    local f = m[fn]
    if type(f) ~= "function" then return nil end
    local okCall, res = pcall(f, ...)
    if not okCall then return nil end
    return res
  end
  Audio.applyEngineOptions(opts)
  local cartOpts = Options.block(opts)
  lazyReq("src.core.game3.void_fill").setMode(cartOpts.voidFill)
  pcall(function()
    lazyReq("src.ui.game3.chrome").setFrameType(cartOpts.frameType)
  end)
  try("src.render.Tilt", "applyOptions", opts)
  try("src.render.Letterbox", "applyOptions", opts)
  try("src.render.Pipelines", "applyOptions", opts)
  try("src.render.Zoom", "applyOptions", opts)
  local shaderfxCleared = try("src.render.ShaderFX", "applyOptions", opts)
  try("src.core.VideoMode", "applyOptions", opts)
  try("src.core.Orientation", "applyOptions", opts)
  local FaithfulRes = lazyReq("src.core.FaithfulRes")
  if FaithfulRes.setNativeSize then
    FaithfulRes.setNativeSize(Display.W, Display.H)
  end
  try("src.core.FaithfulRes", "applyOptions", opts)
  try("src.core.ScreenPosition", "applyOptions", opts)
  try("src.core.VSync", "applyOptions", opts)
  try("src.core.FrameCap", "applyOptions", opts)
  try("src.core.LogicClock", "applyOptions", opts)
  try("src.core.PresentSync", "applyFixedStepPeriod")
  local caps = try("src.core.Performance", "applyOptions", opts)
  if type(caps) == "table" then
    if not caps.tilt then try("src.render.Tilt", "setLevel", 0) end
    if not caps.shaderfx then try("src.render.ShaderFX", "deactivate") end
    local okZ, Zoom = pcall(lazyReq, "src.render.Zoom")
    if okZ and Zoom then
      Zoom.allowSurvey = caps.survey
      if not caps.survey and (Zoom.offset or 0) < 0 then Zoom.offset = 0 end
    end
    if caps.fpsMax then
      try("src.core.FrameCap", "clampToPerformance", caps.fpsMax)
    end
  end
  self:applyTouchOptions(opts)
  if self.input and opts.bindings then
    self.input:applyBindings(opts.bindings)
  end
  if shaderfxCleared then self:writeOptions() end
end

function Game3:applyTouchOptions(opts)
  if not self.touchControls then return end
  opts = opts or self.options or {}
  local g3 = type(opts.game3) == "table" and opts.game3 or nil
  local flat = type(opts.touchControls) == "table" and opts.touchControls or {}
  local layout = (g3 and type(g3.touchControls) == "table") and g3.touchControls or flat
  if g3 then g3.haptics, g3.hotbar = nil, nil end
  local moved = false
  if layout ~= flat and (layout.enabled ~= nil or layout.skin ~= nil) then
    if layout.enabled == false and flat.enabled ~= false then flat.enabled = false end
    if flat.skin == nil then flat.skin = layout.skin end
    layout.enabled, layout.skin = nil, nil
    opts.touchControls = flat
    moved = true
  end
  self.touchControls:applyOptions({
    touchControls = {
      enabled = flat.enabled, skin = flat.skin,
      layouts = layout.layouts, positions = layout.positions, scale = layout.scale,
    },
    haptics = opts.haptics,
    hotbar = opts.hotbar,
    generation = 3,
  })
  if moved and self.options == opts then self:writeOptions() end
end

-- pokefirered/src/main.c:325
function Game3:_aliasLA()
  local input = self.input
  if not input or not input.setButtonAlias then return end
  local on
  if self.session then
    on = Options.lEqualsA(self.session)
  elseif type(self.options) == "table" then
    on = tonumber(Options.block(self.options).buttonMode) == 2
  end
  input:setButtonAlias("l", on and "a" or nil)
end

function Game3:_handleRegisteredItem()
  local input = self.input
  if not input or not input.wasPressed or not input:wasPressed("select") then
    return
  end
  local session = self.session
  local item = session and session.registeredItem
  if not item then return end
  -- src/item_menu.c:2025
  local Map = package.loaded["src.core.game3.map"]
  if Map and lazyReq("src.core.game3.link.union_room").isUnionMap(Map.current) then return end
  -- src/overworld.c:2813
  local Link = package.loaded["src.core.game3.link"]
  if type(Link) == "table" and Link.link ~= nil and Link.inLinkRoom() == true then return end
  local Runtime = package.loaded["src.core.game3.runtime"]
  if Runtime and Runtime.uiBusy and Runtime.uiBusy() then return end
  local Field = package.loaded["src.core.game3.field"]
  if Field and Field.locked then return end
  local P = package.loaded["src.core.game3.player"]
  if P and P.boulderPush then return end
  local Profile = lazyReq("src.core.game3.profile")
  if Profile.family(session) == "rse" then
    -- pokeemerald/src/item_menu.c:2025 UseRegisteredKeyItemOnField
    local Pike = lazyReq("src.core.game3.rse.frontier.pike")
    local Pyramid = lazyReq("src.core.game3.rse.frontier.pyramid")
    if Pike.inBattlePike(session) or Pyramid.inPyramid(session) then return end
  end
  local Bag = lazyReq("src.core.game3.bag")
  local ItemUse = lazyReq("src.core.game3.item_use")
  if not session.bag or not Bag.has(session.bag, item, 1) then
    session.registeredItem = nil
    return
  end
  local ok, kind, text = ItemUse.useField(session, session.bag, item, nil)
  if kind == "vs_seeker" then
    -- pokefirered/src/item_use.c:712
    if ok then
      lazyReq("src.core.game3.vs_seeker").use(session, self)
    elseif text then
      lazyReq("src.ui.game3.hud").openMessage(self, text)
    end
    return
  end
  -- pokefirered/src/item_use.c:159 SetUpItemUseOnFieldCallback
  if text and not (ok and FIELD_CB_SILENT[kind]) then
    lazyReq("src.ui.game3.hud").openMessage(self, text)
  end
end

function Game3:_handleBootAction(action)
  if not action then return end
  if action.action == "continue" then
    local ok, save = pcall(SaveData.load)
    if ok and save and save.engine == "game3" then
      if ModRuntime.wants("save.loading") then
        ModRuntime.emit("save.loading", { raw = save })
      end
      local activeMods = self.modStatus and self.modStatus.loaded
      if SaveData.runMigrations then
        SaveData.runMigrations(save, self.mods and self.mods.migrations, activeMods)
      end
      local modsDiff = SaveData.modsDiff and SaveData.modsDiff(save, activeMods) or nil
      local session = Schema.fromSaveTable(save)
      Options.bind(session, self.options)
      self:adoptSave(session, not self._modSaveAdopted)
      self._modSaveAdopted = true
      self.sessionStartedAt = os.time()
      self.questPlayback = FieldModules.enabled("questLog", session) and QuestLog.begin(session) or nil
      if self.questPlayback then
        self.session=session
        self.phase="quest_log"
        Audio.stopAll()
      else
        self:_enterField(session, "continue")
      end
      if modsDiff and SaveData.modsDiffNotice then
        local notice = SaveData.modsDiffNotice(modsDiff, save.meta)
        if notice then lazyReq("src.core.Logger").warn("%s", notice) end
      end
      if ModRuntime.wants("save.loaded") then
        ModRuntime.emit("save.loaded", { save = session, meta = session.meta, modsDiff = modsDiff })
      end
    end
    return
  end
  if action.action == "new_game" then
    local session = Schema.newGame({
      name = action.name,
      rivalName = action.rivalName,
      gender = action.gender or 0,
      start = action.start or MapIds.newGameStart(),
      trainerIdLower = action.trainerIdLower,
    })
    self:adoptSave(session, not self._modSaveAdopted)
    self._modSaveAdopted = true
    self.sessionStartedAt = os.time()
    if ModRuntime.wants("save.created") then
      ModRuntime.emit("save.created", { save = session })
    end
    self:_enterField(session, "new_game", { fieldCallback = action.fieldCallback })
    return
  end
  if action.action == "exit" then
    Audio.stopAll()
    if self.returnToLauncher then
      self.returnToLauncher()
    elseif self.onExit then
      self.onExit()
    elseif love.event and love.event.quit then
      love.event.quit()
    end
    return
  end
end

function Game3:fixedUpdate(dt)
  self:_aliasLA()
  if ModRuntime.wantsHook("input.step") then
    ModRuntime.call("input.step", noop, self, dt or FixedStep.STEP)
  end
  if self.input and self.input.step then self.input:step() end
  if self.phase == "arena" then
    if self.session then Audio.applyOptions(self.session) end
    if self.arena then self.arena:update(dt) end
    return
  end
  if (self.input and self.input.softResetStep and self.input:softResetStep()) or self.softResetRequested then
    self.softResetRequested = nil
    if self.input then self.input:reset() end
    if self.touchControls then self.touchControls:reset() end
    self:returnToTitle()
    return
  end
  if self.phase == "quest_log" then
    local p=self.questPlayback
    local scene=p:current()
    Audio.applyOptions(self.session)
    if scene and scene.song then Audio.playSong(scene.song) end
    Audio.pumpBgm()
    p:update({a=self.input:wasPressed("a"),b=self.input:wasPressed("b")})
    if p.done then
      self.questPlayback=nil
      self.input:reset()
      self:cancelPointers()
      self:_enterField(self.session,"continue")
    end
    return
  end
  if not (self.input and self.input.captureArmed)
      and FieldModules.enabled("helpSystem") and Help.update(self) then
    -- Keep streaming BGM fed without advancing fanfare/script callbacks.
    Audio.pumpBgm()
    return
  end
  if self.session then Audio.applyOptions(self.session) end

  local Rng = lazyReq("src.core.game3.rng")
  local custom = self.phase == "boot" and self.boot and self.boot.custom
  local ownRng = custom and custom.mods.params.sceneOwnsRng
  if not (ownRng and ownRng[self.boot.phase]) then Rng.step() end

  if self.phase == "boot" and self.boot then
    local action = Boot.update(self.boot, self.input, dt)
    self:_handleBootAction(action)
    return
  end

  if self.phase == "field" then
    self:_handleRegisteredItem()
    if Runtime.isActive() then
      Runtime.update(dt)
      if FieldModules.enabled("questLog", self.session) then QuestRecorder.update(self) end
    end
  end
end

function Game3:speedCategory()
  local Stack = lazyReq("src.ui.game3.stack")
  for i = #(Stack._layers or {}), 1, -1 do
    if Stack._layers[i].isMenu then return "menu" end
  end
  local okB, Battle = pcall(lazyReq, "src.core.game3.battle")
  if okB and Battle and Battle.isActive and Battle.isActive() then
    return "battle"
  end
  if self.phase == "field" then return "overworld" end
  return "menu"
end

function Game3:isFixedSpeed()
  if self.phase == "arena" then return true end
  local Link = package.loaded["src.core.game3.link"]
  if type(Link) == "table" and Link.link ~= nil then return true end
  local MG = package.loaded["src.core.game3.minigames.common"]
  return type(MG) == "table" and MG.isActive ~= nil and MG.isActive() == true
end

local function unionRoomMap(id)
  return lazyReq("src.core.game3.link.union_room").isUnionMap(id)
end

function Game3:speedLocked()
  if self:isFixedSpeed() then return true, "link" end
  local Battle = package.loaded["src.core.game3.battle"]
  if type(Battle) == "table" and Battle.isActive and Battle.isActive() then
    local st = Battle.getState and Battle.getState()
    if type(st) == "table" and st.link then return true, "link" end
  end
  local Union = package.loaded["src.core.game3.link.union_room"]
  if type(Union) == "table" and Union.isActive and Union.isActive() then
    return true, "link"
  end
  local LinkMenu = package.loaded["src.ui.game3.link_menu"]
  if type(LinkMenu) == "table" then
    if LinkMenu.isOpen and LinkMenu.isOpen() then return true, "link" end
    local Direct = LinkMenu.Direct
    if type(Direct) == "table" and Direct.isOpen and Direct.isOpen() then
      return true, "link"
    end
  end
  if self.phase ~= "field" then return false end
  local Map = package.loaded["src.core.game3.map"]
  if type(Map) == "table" and unionRoomMap(Map.current) then
    return true, "link"
  end
  local Link = package.loaded["src.core.game3.link"]
  if type(Link) == "table" and Link.inLinkRoom then
    local ok, inRoom = pcall(Link.inLinkRoom)
    if ok and inRoom == true then return true, "link" end
  end
  return false
end

function Game3:_speedLockEdge()
  if (self._frameSpeed or 1) > 1 and self:speedLocked() then
    FixedStep:endFrame()
  end
end

function Game3:_resolveLogicSpeed()
  local GameSpeed = lazyReq("src.core.GameSpeed")
  local opts = self.options
  if type(opts) ~= "table" then return 1 end
  local key = GameSpeed.optionKey(self:speedCategory())
  return math.max(1, GameSpeed.clamp(opts[key]))
end

function Game3:logicSpeed()
  if self:speedLocked() then return 1 end
  local override = tonumber(self.speedOverride)
  if override then return math.max(1, override) end
  local b = self.phase == "boot" and self.boot
  if b and (b.phase == Boot.PHASE.INTRO or b.phase == Boot.PHASE.TITLE
      or b.phase == Boot.PHASE.TITLE_CRY or b.phase == Boot.PHASE.TITLE_RESTART) then
    return 1
  end
  if not ModRuntime.wantsHook("core.logic_speed") then return self:_resolveLogicSpeed() end
  return lazyReq("src.core.GameSpeed").clamp(ModRuntime.call("core.logic_speed",
    resolveLogicSpeedVanilla, self))
end

function Game3:_cycleSpeed(dir)
  if type(self.options) ~= "table" then return end
  if self:speedLocked() then return end
  local GameSpeed = lazyReq("src.core.GameSpeed")
  local key = GameSpeed.optionKey(self:speedCategory())
  local nextSpeed = GameSpeed.step(self.options[key], dir)
  for _, c in ipairs(GameSpeed.CATEGORIES) do
    self.options[GameSpeed.optionKey(c)] = nextSpeed
  end
  self:writeOptions()
end

function Game3:zoomGateOK()
  if self.phase ~= "field" then return false end
  local okB, Battle = pcall(lazyReq, "src.core.game3.battle")
  if okB and Battle and Battle.isActive and Battle.isActive() then return false end
  local Field = package.loaded["src.core.game3.field"]
  if Field and Field.locked then return false end
  local Shop = package.loaded["src.ui.game3.shop_menu"]
  if Shop and Shop.isShopCamera and Shop.isShopCamera() then return false end
  return true
end

function Game3:zoomStep(delta)
  if not self:zoomGateOK() then return end
  local Zoom = lazyReq("src.render.Zoom")
  local Renderer = lazyReq("src.render.Renderer")
  local offset = Zoom.step(delta, Renderer:fitScale())
  if type(self.options) == "table" then
    self.options.zoom = offset
    lazyReq("src.core.DeferredWrite").schedule("options", function() self:writeOptions() end)
  end
end

local function updateTilt(dt)
  lazyReq("src.render.Tilt").update(dt)
end

local function updatePipelines(dt)
  lazyReq("src.render.Pipelines").update(dt)
end

local function updatePresence(dt)
  lazyReq("src.core.DiscordPresence").update(dt)
end

function Game3:update(dt)
  lazyReq("src.core.DeferredWrite").tick()
  local speed = self:logicSpeed()
  self._frameSpeed = speed
  FixedStep.maxAccum = FixedStep.catchupLimit(speed, dt)
  FixedStep:update(dt, speed)
  self._audioAccum = (self._audioAccum or 0) + dt
  local STEP = 1 / 60
  local guard = 0
  while self._audioAccum >= STEP and guard < 8 do
    self._audioAccum = self._audioAccum - STEP
    guard = guard + 1
    local okA, errA = pcall(Audio.update, STEP)
    if not okA then s9log("audio", errA) end
  end
  if self._audioAccum > 0.25 then self._audioAccum = 0 end
  local okT, errT = pcall(updateTilt, dt)
  if not okT then s9log("tilt", errT) end
  local okP, errP = pcall(updatePipelines, dt)
  if not okP then s9log("pipelines", errP) end
  pcall(updatePresence, dt)
  local okW, errW = pcall(Warm.step)
  if not okW then s9log("warm", errW) end
  Game3.stepGC()
end

Game3.GC_BUDGET_SEC = 0.0003
Game3.GC_MAX_STEPS = 64
Game3.GC_CEILING_KB = 256 * 1024
Game3._gcNextKB = nil

function Game3.stepGC()
  if not collectgarbage then return end
  local timer = love and love.timer
  if timer and timer.getTime then
    local t0 = timer.getTime()
    local steps = 0
    while steps < Game3.GC_MAX_STEPS and timer.getTime() - t0 < Game3.GC_BUDGET_SEC do
      collectgarbage("step", 1)
      steps = steps + 1
    end
  else
    collectgarbage("step", 1)
  end
  if collectgarbage("count") > (Game3._gcNextKB or Game3.GC_CEILING_KB) then
    collectgarbage("collect")
    Game3._gcNextKB = math.max(Game3.GC_CEILING_KB, collectgarbage("count") * 2)
  end
end

function Game3:_drawHud(w, h)
  if not ModRuntime.wantsHook("render.hud") then return end
  local scale, ox, oy, _, _, scaleY = Display.fit(w, h)
  local viewport = {
    width = w, height = h,
    gameX = ox, gameY = oy,
    gameWidth = Display.W * scale, gameHeight = Display.H * (scaleY or scale),
    scale = scale,
  }
  love.graphics.push("all")
  local okR, errR = pcall(function() ModRuntime.call("render.hud", noop, self, viewport) end)
  if not okR then s9log("render.hud", errR) end
  love.graphics.pop()
end

function Game3:_drawFrame(w, h)
  if self.phase == "arena" then
    if self.arena then self.arena:draw(w, h) end
    return
  end

  if self.phase == "quest_log" or (self.phase == "boot" and self.boot) then
    local kind = (self.phase == "quest_log") and "quest" or "boot"
    local function drawBootFrame()
      if self.phase == "quest_log" then QuestLog.draw(self.questPlayback,self.session)
      elseif Help.isOpen() then Help.draw() else Boot.draw(self.boot) end
    end
    if not Display.presentUi(self, w, h, kind, drawBootFrame) then
      local canvas = Display.ensureCanvas("main")
      if canvas then
        love.graphics.push("all")
        love.graphics.setCanvas(canvas)
        love.graphics.origin()
        drawBootFrame()
        love.graphics.setCanvas()
        love.graphics.pop()
        Display.presentCanvas(self, canvas, w, h, false)
      else
        GameViewport.setTarget()
        drawBootFrame()
      end
    end
    return
  end

  if Runtime.isActive() then
    if Display.present(self, w, h) then
      return
    end
  end

  GameViewport.setTarget()
  love.graphics.clear(0.05, 0.05, 0.12)
  love.graphics.setColor(0.4, 0.8, 0.4)
  local map = self.session and self.session.map or "?"
  love.graphics.printf("Fire Red field: " .. tostring(map), 0, h * 0.45, w, "center")
end

function Game3:draw()
  GameViewport.begin(3)
  local w, h = GameViewport.dimensions()
  GameViewport.setTarget()
  self:_drawFrame(w, h)
  self:_drawHud(w, h)
  GameViewport.finish(self)
  -- Touch controls belong to the full OS window, outside the game viewport.
  if self.touchControls then self.touchControls:draw() end
end

-- one-line feedback above the touch key bar (TouchControls:notify); a
-- no-op without touch controls, so desktop keyboards are unchanged
function Game3:_notice(text)
  local tc = self.touchControls
  if tc and tc.notify then pcall(tc.notify, tc, text) end
end

function Game3:_hotkey(key)
  local hk = Input.hotkeyKey(key)
  if key == "f1" then
    -- both outcomes used to be silent, so a refused quick save (menu,
    -- dialogue, script running) looked exactly like a successful one
    if not self:quickSaveAllowed() then
      self:_notice("CAN'T SAVE RIGHT NOW")
    elseif self:saveGame() then
      self:_notice("SAVED")
    else
      self:_notice("SAVE FAILED")
    end
    return true
  elseif key == "f2" then
    local okLoad, saved = pcall(SaveData.load)
    if self.phase == "field" and okLoad and saved and saved.engine == "game3" then
      self:_tearDownField()
      pcall(function() lazyReq("src.core.game3.ghosts").clear() end)
      self:_handleBootAction({ action = "continue" })
      self:_notice("LOADED")
    elseif self.phase ~= "field" then
      self:_notice("CAN'T LOAD RIGHT NOW")
    else
      self:_notice("NO SAVE TO LOAD")
    end
    return true
  elseif hk == "1" then
    self:_cycleSpeed(1)
    return true
  elseif hk == "0" then
    self:_cycleSpeed(-1)
    return true
  elseif hk == "3" then
    if self:zoomGateOK() then
      local Tilt = lazyReq("src.render.Tilt")
      Tilt.cycle()
      -- tilt and a world pipeline are two answers to the same question
      if Tilt.level > 0 and not lazyReq("src.render.Pipelines").yieldToTilt(self.options) then
        Tilt.setLevel(0)
      end
      if type(self.options) == "table" then
        self.options.tilt = Tilt.level
        self:writeOptions()
      end
    end
    return true
  elseif hk == "4" then
    if not self:zoomGateOK() then self:_notice("ZOOM: ONLY WHILE WALKING") end
    if self:zoomGateOK() then
      local Zoom = lazyReq("src.render.Zoom")
      local Renderer = lazyReq("src.render.Renderer")
      local offset = Zoom.cycle(Renderer:fitScale())
      if type(self.options) == "table" then
        self.options.zoom = offset
        self:writeOptions()
      end
    end
    return true
  elseif key == "-" or key == "kp-" then
    self:zoomStep(-1)
    return true
  elseif key == "=" or key == "kp+" then
    self:zoomStep(1)
    return true
  end
  return self:pipelineHotkey(key)
end

function Game3:pipelineGate()
  if not self:zoomGateOK() then return nil, nil end
  if Runtime.uiBusy and Runtime.uiBusy() then return nil, self end
  return self, self
end

function Game3:pipelineHotkey(key)
  local Pipelines = lazyReq("src.render.Pipelines")
  local top, world = self:pipelineGate()
  if not Pipelines.hotkey(key, top, world) then return false end
  if type(self.options) == "table" then
    Pipelines.syncOptions(self.options)
    lazyReq("src.render.Tilt").setLevel(self.options.tilt or 0)
    self:writeOptions()
  end
  return true
end

function Game3:keypressed(key)
  local function vanilla()
    local armed = self.input and self.input.captureArmed
    local bound = self.input and self.input.keyBindings and self.input.keyBindings[key] ~= nil
    if not armed and not bound and self:_hotkey(key) then return end
    if self.input and self.input.keypressed then self.input:keypressed(key) end
  end
  if not ModRuntime.wantsHook("input.key") then return vanilla() end
  return ModRuntime.call("input.key", vanilla, self, { phase = "pressed", key = key })
end
function Game3:keyreleased(key)
  local function vanilla()
    if self.input and self.input.keyreleased then self.input:keyreleased(key) end
  end
  if not ModRuntime.wantsHook("input.key") then return vanilla() end
  return ModRuntime.call("input.key", vanilla, self, { phase = "released", key = key })
end

function Game3:_padPressedBody(joystick, button)
  if self.touchControls then self.touchControls:noteGamepad() end
  local Input2 = self.input
  if not Input2 then return end
  if Input2.captureArmed then
    if Input2.gamepadpressed then Input2:gamepadpressed(joystick, button) end
    return
  end
  local selectHeld = Input2.isDown and Input2:isDown("select")
  if not selectHeld and joystick and joystick.isGamepadDown then
    local ok, down = pcall(function() return joystick:isGamepadDown("back") end)
    selectHeld = ok and down == true
  end
  if not selectHeld and Input2.padAction then
    local action = Input2:padAction(button, true)
    if action == "speedUp" then
      self:_cycleSpeed(1)
      return
    elseif action == "speedDown" then
      self:_cycleSpeed(-1)
      return
    end
  end
  if selectHeld then
    local GamepadMap = lazyReq("src.core.GamepadMap")
    local digit = GamepadMap.displayChordDigit(button)
    if digit and self:_hotkey(digit) then return end
  end
  if Input2.gamepadpressed then Input2:gamepadpressed(joystick, button) end
end

function Game3:_padReleasedBody(joystick, button)
  if self.input and self.input.gamepadreleased then
    self.input:gamepadreleased(joystick, button)
  end
end

function Game3:gamepadpressed(joystick, button)
  if self.input and self.input.padEventSeen then self.input:padEventSeen(button) end
  local function vanilla() self:_padPressedBody(joystick, button) end
  if not ModRuntime.wantsHook("input.gamepad") then return vanilla() end
  return ModRuntime.call("input.gamepad", vanilla, self,
    { phase = "pressed", joystick = joystick, button = button })
end
function Game3:gamepadreleased(joystick, button)
  local function vanilla() self:_padReleasedBody(joystick, button) end
  if not ModRuntime.wantsHook("input.gamepad") then return vanilla() end
  return ModRuntime.call("input.gamepad", vanilla, self,
    { phase = "released", joystick = joystick, button = button })
end

-- pokefirered/src/start_menu.c:198
function Game3:saveOffered()
  local session = (Runtime.getSession and Runtime.getSession()) or self.session
  return lazyReq("src.ui.game3.start_menu").saveOffered(session, self)
end

-- pokeemerald/src/overworld.c:1445
function Game3:quickSaveAllowed()
  if self.phase ~= "field" then return false end
  local Hud = lazyReq("src.ui.game3.hud")
  if Hud.busy() or not Hud.startButtonAllowed() then return false end
  local Space = package.loaded["src.core.game3.scripting.space"]
  if Space and Space._pendingOnFrame then return false end
  return self:saveOffered()
end

function Game3:saveGame()
  if not self.session or self.phase == "quest_log" or self.phase == "arena" then return end
  if ModRuntime.wantsHook("save.write")
      and ModRuntime.call("save.write", function() return true end, self) == false then
    return false
  end
  if Runtime.getSession then
    local s = Runtime.getSession()
    if s then self.session = s end
  end
  local storageUi = package.loaded["src.ui.game3.box_storage_ui"]
  if storageUi and storageUi._session == self.session and storageUi.hasPendingMon
      and storageUi.hasPendingMon() then return false end
  pcall(function()
    lazyReq("src.core.game3.scripting.space").persistSession(nil, self)
  end)
  if FieldModules.enabled("questLog", self.session) then QuestRecorder.save(self) end
  local P = package.loaded["src.core.game3.player"]
  if P and P.facing and not P.moving and P.cellX == self.session.x and P.cellY == self.session.y then
    self.session.facing = P.facing
    self.session.surfing = P.surfing == true
    self.session.underwater = P.underwater == true
    self.session.biking = P.biking == true
    self.session.bikeType = P.bikeType
    self.session.elevation = P.elevation
  end
  local save = Schema.toSaveTable(self.session)
  local rules = Schema.rulesFor(self.session.version)
  if rules.saveLocation then
    local map, x, y, facing = rules.saveLocation(self.session, self)
    if map then save.map, save.x, save.y, save.facing = map, x, y, facing end
  end
  if SaveData.buildMeta then
    save.meta = SaveData.buildMeta(
      self.modStatus and self.modStatus.loaded, save.meta, self.sessionStartedAt)
    self.session.meta = save.meta
  end
  self.save = save
  if ModRuntime.wants("save.writing") then
    ModRuntime.emit("save.writing", { save = save, meta = save.meta })
  end
  if not SaveData.save then return false end
  local ok, written = pcall(SaveData.save, save)
  return ok and written ~= false
end

function Game3:resize() end

function Game3:mousepressed(x, y, button, istouch)
  if istouch then return end
  if os.getenv("POKEPORT_TOUCH") == "1" then
    return self:touchpressed("mouse", x, y)
  end
  if not ModRuntime.wantsHook("input.pointer") then return end
  self.modPointers = self.modPointers or {}
  local p = self.modPointers.mouse
  if p then
    p.held, p.x, p.y = (p.held or 1) + 1, x, y
  else
    self.modPointers.mouse = { source = "mouse", x = x, y = y,
                               held = 1, button = button }
  end
  self:pointerEvent("pressed", "mouse", "mouse", x, y, 0, 0, nil, button)
end

function Game3:mousemoved(x, y, dx, dy, istouch)
  if istouch then return end
  if os.getenv("POKEPORT_TOUCH") == "1" then
    return self:touchmoved("mouse", x, y, dx, dy)
  end
  local p = self.modPointers and self.modPointers.mouse
  if p then p.x, p.y = x, y end
  if not ModRuntime.wantsHook("input.pointer") then return end
  self:pointerEvent("moved", "mouse", "mouse", x, y, dx, dy)
end

function Game3:mousereleased(x, y, button, istouch)
  if istouch then return end
  if os.getenv("POKEPORT_TOUCH") == "1" then
    return self:touchreleased("mouse", x, y)
  end
  local p = self.modPointers and self.modPointers.mouse
  if not p then return end
  p.held = (p.held or 1) - 1
  if p.held <= 0 then self.modPointers.mouse = nil end
  if ModRuntime.wantsHook("input.pointer") then
    self:pointerEvent("released", "mouse", "mouse", x, y, 0, 0, nil, button)
  end
end

function Game3:wheelmoved(_, dy)
  if type(dy) ~= "number" then return end
  local function vanilla()
    if dy > 0 then
      self:zoomStep(1)
    elseif dy < 0 then
      self:zoomStep(-1)
    end
  end
  if not ModRuntime.wantsHook("input.wheel") then return vanilla() end
  return ModRuntime.call("input.wheel", vanilla, self, dy)
end
function Game3:textinput() end
function Game3:filedropped() end

function Game3:pointerEvent(phase, source, id, x, y, dx, dy, pressure, button)
  local gameX, gameY, insideGame = GameViewport.toLocal(x, y)
  return ModRuntime.call("input.pointer", pointerUnclaimed, self, {
    phase = phase, source = source, id = id, x = x, y = y,
    gameX = gameX, gameY = gameY, insideGame = insideGame,
    dx = dx or 0, dy = dy or 0, pressure = pressure, button = button,
  })
end

function Game3:touchpressed(id, x, y, dx, dy, pressure)
  if self.touchControls and self.touchControls:touchpressed(id, x, y) then return end
  if not ModRuntime.wantsHook("input.pointer") then return end
  local source = id == "mouse" and "mouse" or "touch"
  self.modPointers = self.modPointers or {}
  self.modPointers[id] = { source = source, x = x, y = y, pressure = pressure }
  self:pointerEvent("pressed", source, id, x, y, dx, dy, pressure)
end

function Game3:touchmoved(id, x, y, dx, dy, pressure)
  if self.touchControls then self.touchControls:touchmoved(id, x, y) end
  local p = self.modPointers and self.modPointers[id]
  if not p then return end
  if dx == nil then dx, dy = x - p.x, y - p.y end
  p.x, p.y = x, y
  if pressure ~= nil then p.pressure = pressure end
  if ModRuntime.wantsHook("input.pointer") then
    self:pointerEvent("moved", p.source, id, x, y, dx, dy, pressure)
  end
end

function Game3:touchreleased(id, x, y, dx, dy, pressure)
  if self.touchControls then self.touchControls:touchreleased(id, x, y) end
  local p = self.modPointers and self.modPointers[id]
  if not p then return end
  self.modPointers[id] = nil
  if ModRuntime.wantsHook("input.pointer") then
    self:pointerEvent("released", p.source, id, x, y, dx, dy, pressure)
  end
end

function Game3:cancelPointers()
  local pointers = self.modPointers
  if not pointers then return end
  self.modPointers = nil
  if not ModRuntime.wantsHook("input.pointer") then return end
  for id, p in pairs(pointers) do
    self:pointerEvent("cancelled", p.source, id, p.x, p.y, 0, 0,
                      p.pressure, p.button)
  end
end

function Game3:gamepadaxis(joystick, axis, value)
  local function vanilla()
    if math.abs(value) > 0.5 and self.touchControls then
      self.touchControls:noteGamepad()
    end
    if self.input and self.input.triggerAxis then
      local trigger, phase = self.input:triggerAxis(axis, value)
      if trigger then
        if phase == "pressed" then
          self:_padPressedBody(joystick, trigger)
        elseif phase == "released" then
          self:_padReleasedBody(joystick, trigger)
        end
        return
      end
    end
    local stickEvents = self.input and self.input.stickAxisEvents and self.input:stickAxisEvents(axis, value, joystick)
    if stickEvents then
      for i = 1, #stickEvents do
        local ev = stickEvents[i]
        if ev.phase == "pressed" then
          self:_padPressedBody(joystick, ev.button)
        elseif ev.phase == "released" then
          self:_padReleasedBody(joystick, ev.button)
        end
      end
      return
    end
    if self.input and self.input.gamepadaxis then self.input:gamepadaxis(joystick, axis, value) end
  end
  if not ModRuntime.wantsHook("input.gamepad") then return vanilla() end
  return ModRuntime.call("input.gamepad", vanilla, self,
    { phase = "axis", joystick = joystick, axis = axis, value = value })
end

function Game3:joystickpressed(joystick, button)
  local Map = lazyReq("src.core.GamepadMap")
  if Map.ignoreRawForJoystick(joystick) or Map.isAccelerometer(joystick) then return end
  if self.touchControls then self.touchControls:noteGamepad() end
  local Input2 = self.input
  if Input2 and Input2.joyAction and not Input2.captureArmed
      and not (Input2.isDown and Input2:isDown("select")) then
    local action = Input2:joyAction(button)
    if action == "speedUp" then
      self:_cycleSpeed(1)
      return
    elseif action == "speedDown" then
      self:_cycleSpeed(-1)
      return
    end
  end
  if Input2 and Input2.joystickpressed then Input2:joystickpressed(joystick, button) end
end

function Game3:joystickreleased(joystick, button)
  if self.input and self.input.joystickreleased then self.input:joystickreleased(joystick, button) end
end

function Game3:joystickaxis(joystick, axis, value)
  if math.abs(value) > 0.5 and self.touchControls then
    self.touchControls:noteGamepad()
  end
  if self.input and self.input.joystickaxis then self.input:joystickaxis(joystick, axis, value) end
end

function Game3:joystickhat(joystick, hat, direction)
  if direction ~= "c" and self.touchControls then
    self.touchControls:noteGamepad()
  end
  if self.input and self.input.joystickhat then self.input:joystickhat(joystick, hat, direction) end
end

function Game3:_releaseModInput()
  if self.mods and self.mods.releaseModInput then self.mods:releaseModInput() end
  self:cancelPointers()
end

function Game3:joystickadded()
  self:_releaseModInput()
end

function Game3:joystickremoved(joystick)
  self:_releaseModInput()
  if self.touchControls then self.touchControls:joystickremoved() end
end

function Game3:focus(f)
  if self.input then self.input:reset() end
  if self.touchControls then self.touchControls:reset() end
  self:_releaseModInput()
  if f then
    if self.input then self.input:reconcile() end
    Audio.onFocusGained()
  else
    lazyReq("src.core.DeferredWrite").flush("options")
  end
end

function Game3:visible(v)
  if v then
    self:onResume()
  else
    lazyReq("src.core.DeferredWrite").flush("options")
    if self.input then self.input:reset() end
    if self.touchControls then self.touchControls:reset() end
    self:cancelPointers()
  end
end

function Game3:onResume()
  if self.input then
    self.input:reset()
    self.input:reconcile()
  end
  if self.touchControls then self.touchControls:reset() end
  self:cancelPointers()
  Audio.onFocusGained()
end

local function closeFlag(flag)
  return function(m)
    m[flag] = false
    for k, v in pairs(m) do
      if type(k) == "string" and type(v) == "function" and k:match("^_on%u") then m[k] = nil end
    end
  end
end

local function dropField(field)
  return function(m) m[field] = nil end
end

-- pokefirered/src/main.c:480
local SOFT_RESET = {
  { "src.core.game3.battle.init", "reset" },
  { "src.core.game3.battle.level_up_streaks", "reset" },
  { "src.core.game3.battle_bridge", "reset" },
  { "src.core.game3.battle_transition", "abort" },
  { "src.core.game3.task", "clear" },
  { "src.core.game3.step_events", "flush" },
  { "src.core.game3.field_move_show_mon", "reset" },
  { "src.core.game3.pokecenter_heal", dropField("_fx") },
  { "src.core.game3.field", dropField("_frameTasks") },
  { "src.core.game3.ss_anne_cutscene", "reset" },
  { "src.core.game3.itemfinder", "reset" },
  { "src.core.game3.special_field_anim", "stopEscalator" },
  { "src.core.game3.pc_anim", "reset" },
  { "src.core.game3.camera_object", "reset" },
  { "src.core.game3.trade_scene", "cancel" },
  { "src.core.game3.scripting.natives_listmenu", "close" },
  { "src.ui.game3.hud", "clearWaitButton" },
  { "src.ui.game3.mon_pic", "hide" },
  { "src.ui.game3.museum_fossil_pic", "reset" },
  { "src.ui.game3.seagallop", "stop" },
  { "src.ui.game3.map_preview_screen", "reset" },
  { "src.ui.game3.cave_transition", "clear" },
  { "src.ui.game3.map_name_popup", "dismiss" },
  { "src.ui.game3.help_window", "reset" },
  { "src.ui.game3.whiteout_rush", dropField("_state") },
  { "src.ui.game3.trade_scene", "close" },
  { "src.ui.game3.shop_menu", "reset" },
  { "src.ui.game3.choice", "reset" },
  { "src.ui.game3.message", "reset" },
  { "src.ui.game3.money_box", "hide" },
  { "src.ui.game3.coins_box", "hide" },
  { "src.ui.game3.elevator_window", "hide" },
  { "src.ui.game3.berry_powder_box", "hide" },
  { "src.ui.game3.minigame_records", "reset" },
  { "src.ui.game3.hall_of_fame", "reset" },
  { "src.ui.game3.hall_of_fame_pc", "reset" },
  { "src.ui.game3.credits", "reset" },
  { "src.ui.game3.start_menu", closeFlag("open") },
  { "src.ui.game3.start_menu", "resetCursor" }, -- pokefirered/src/start_menu.c:64
  { "src.ui.game3.bag_menu", closeFlag("open") },
  { "src.ui.game3.berry_pouch", closeFlag("open") },
  { "src.ui.game3.tm_case", closeFlag("open") },
  { "src.ui.game3.party_menu", closeFlag("open") },
  { "src.ui.game3.summary_menu", closeFlag("open") },
  { "src.ui.game3.pokedex", closeFlag("open") },
  { "src.ui.game3.option_menu", closeFlag("open") },
  { "src.ui.game3.rs.option_menu", "close" },
  { "src.ui.game3.rs.bag_menu", "reset" },
  { "src.ui.game3.rs.berry_tag", "reset" },
  { "src.ui.game3.rs.mail_reader", "reset" },
  { "src.ui.game3.rs.mail_composer", "reset" },
  { "src.ui.game3.rs.trendy_phrase", "reset" },
  { "src.ui.game3.rs.easy_chat_editor", "reset" },
  { "src.ui.game3.rs.egg_hatch", "reset" },
  { "src.ui.game3.rs.summary_menu", "reset" },
  { "src.ui.game3.rs.pokenav.init", "reset" },
  { "src.ui.game3.rs.diploma", "reset" },
  { "src.ui.game3.rs.trainer_card", "reset" },
  { "src.ui.game3.rs.battle_tower_records", "reset" },
  { "src.ui.game3.rs.link_records", "reset" },
  { "src.ui.game3.rs.cable_lobby", "reset" },
  { "src.ui.game3.rs.credits", "reset" },
  { "src.ui.game3.rs.glass_workshop", "reset" },
  { "src.core.game3.rse.weather_flash_rs", "reset" },
  { "src.core.game3.rs.enigma", "reset" },
  { "src.ui.game3.rs.daycare_party", "reset" },
  { "src.ui.game3.rs.daycare_level_menu", "reset" },
  { "src.core.game3.rse.orb_effect_rs", "reset" },
  { "src.core.game3.rse.battle_tower_rs", "reset" },
  { "src.core.game3.rse.secret_base_battle_rs", "reset" },
  { "src.core.game3.rse.fan_club_lifecycle_rs", "resetCache" },
  { "src.core.game3.rse.tv", "resetData" },
  { "src.core.game3.rs.tv_daily", "resetData" },
  { "src.ui.game3.save_menu", closeFlag("open") },
  { "src.ui.game3.trainer_card", closeFlag("open") },
  { "src.ui.game3.pc_menu", closeFlag("open") },
  { "src.ui.game3.item_pc", closeFlag("open") },
  { "src.ui.game3.box_storage_ui", "reset" },
  { "src.ui.game3.region_map", closeFlag("open") },
  { "src.ui.game3.daycare_menu", closeFlag("open") },
  { "src.ui.game3.fame_checker", closeFlag("open") },
  { "src.ui.game3.move_relearner", closeFlag("open") },
  { "src.ui.game3.rse.move_relearner", closeFlag("open") },
  { "src.ui.game3.egg_hatch", closeFlag("open") },
  { "src.ui.game3.evolution_scene", closeFlag("open") },
  { "src.ui.game3.diploma", closeFlag("open") },
  { "src.ui.game3.trainer_tower_records", closeFlag("open") },
  { "src.ui.game3.teachy_tv", closeFlag("open") },
  { "src.ui.game3.slot_machine", closeFlag("open") },
  { "src.ui.game3.mod_manager", closeFlag("open") },
  { "src.ui.game3.controls_menu", "close" },
  { "src.ui.game3.shaderfx_menu", "close" },
  { "src.ui.game3.prize_corner", "reset" },
  { "src.ui.game3.stat_growth", closeFlag("_open") },
  { "src.ui.game3.release_seq", function(m) m.active = false; m.onComplete = nil end },
  { "src.ui.game3.naming", closeFlag("openFlag") },
  { "src.ui.game3.easy_chat", closeFlag("openFlag") },
  { "src.ui.game3.rse.wall_clock", "reset" },
  { "src.ui.game3.rse.starter_choose", "reset" },
  { "src.core.game3.truck_sequence", "reset" },
  { "src.core.game3.dive", "reset" },
  { "src.core.game3.field_weather_rse", "stop" },
  { "src.core.game3.rotating_gate", "reset" },
  { "src.core.game3.rotating_tile_puzzle", "free" },
  { "src.core.game3.special_scene_rse", "reset" },
  { "src.core.game3.fldeff_misc", "reset" },
  { "src.core.game3.rse.match_call", "reset" },
  { "src.ui.game3.rse.pokedex", "reset" },
  { "src.ui.game3.rse.region_map", "reset" },
  { "src.ui.game3.rse.option_menu", "reset" },
  { "src.ui.game3.rse.bag_menu", "reset" },
  { "src.ui.game3.rse.summary_menu", "reset" },
  { "src.ui.game3.rse.credits", "reset" },
  { "src.ui.game3.rse.item_storage", "reset" },
  { "src.ui.game3.rse.mail", "reset" },
  { "src.ui.game3.rse.mailbox", "reset" },
  { "src.ui.game3.mail", "reset" },
  { "src.ui.game3.mailbox", "reset" },
  { "src.ui.game3.rse.pokenav.init", "reset" },
  { "src.ui.game3.rse.pokenav.call_window", "reset" },
  { "src.ui.game3.rse.cable_car", "reset" },
  { "src.ui.game3.rse.rayquaza_scene", "reset" },
  { "src.ui.game3.rse.decoration", "reset" },
  { "src.ui.game3.rs.decoration", "reset" },
  { "src.core.game3.rse.secret_base", "reset" },
  { "src.ui.game3.rse.pokeblock_case", "reset" },
  { "src.ui.game3.rs.pokeblock_case", "reset" },
  { "src.ui.game3.rse.use_pokeblock", "reset" },
  { "src.ui.game3.rs.use_pokeblock", "reset" },
  { "src.ui.game3.rs.move_relearner", "reset" },
  { "src.ui.game3.rse.pokeblock_feed", "reset" },
  { "src.ui.game3.rse.berry_tag", "reset" },
  { "src.ui.game3.rse.berry_blender", "reset" },
  { "src.ui.game3.rs.berry_blender", "reset" },
  { "src.ui.game3.rse.slot_machine", "reset" },
  { "src.ui.game3.rse.roulette", "reset" },
  { "src.ui.game3.rse.contest", "reset" },
  { "src.ui.game3.rse.contest_party", "reset" },
  { "src.ui.game3.rse.contest_results", "reset" },
  { "src.ui.game3.rse.contest_painting", "reset" },
  { "src.ui.game3.rs.contest_painting", "reset" },
  { "src.ui.game3.rs.shop_menu", "reset" },
  { "src.ui.game3.rse.contest_entry_pic", "reset" },
  { "src.ui.game3.rse.frontier_pass", "reset" },
  { "src.ui.game3.rse.frontier_records", "reset" },
  { "src.ui.game3.rse.dome_tourney", "reset" },
  { "src.ui.game3.rse.factory_select", "reset" },
  { "src.ui.game3.rse.factory_swap", "reset" },
  { "src.ui.game3.rse.pyramid_bag", "reset" },
  { "src.ui.game3.rse.pyramid_retire", "reset" },
  { "src.ui.game3.rse.trainer_hill_records", "reset" },
  { "src.ui.game3.fade", "clear" },
}

local function clearFieldScreens()
  for _, e in ipairs(SOFT_RESET) do
    local mod = package.loaded[e[1]]
    if type(mod) == "table" then
      local fn = e[2]
      if type(fn) == "string" then
        if mod[fn] then pcall(mod[fn]) end
      else
        pcall(fn, mod)
      end
    end
  end
  local LeagueLighting = package.loaded["src.core.game3.league_lighting"]
  if LeagueLighting and LeagueLighting.reset then pcall(LeagueLighting.reset) end
  local Map = lazyReq("src.core.game3.map")
  Map.disableMusicChange = Map.MUSIC_DISABLE_OFF
  local FieldView = lazyReq("src.core.game3.field_view")
  FieldView.hideActors = false
  FieldView.setCameraPanning(0, 0)
end

function Game3:_tearDownField()
  self:cancelPointers()
  self.questPlayback=nil
  Help.reset()
  Audio.stopAll()
  Audio.clearSavedSong()
  local Stack = lazyReq("src.ui.game3.stack")
  Stack.clear()
  clearFieldScreens()
  if Runtime.isActive() then
    Runtime.stop(nil, self)
  end
  local Objects = package.loaded["src.core.game3.objects"]
  if Objects and Objects.reset then pcall(Objects.reset) end
  local Field = package.loaded["src.core.game3.field"]
  if Field and Field.clearMetatiles then pcall(Field.clearMetatiles) end
end

function Game3:returnToTitle(opts)
  opts = opts or {}
  self:_tearDownField()
  self.phase = "boot"
  self.session = nil

  local okLoad, rawSave, recovered = false, nil, nil
  if SaveData.load then okLoad, rawSave, recovered = pcall(SaveData.load) end
  if not okLoad then rawSave, recovered = nil, nil end
  local saveStatus = "ok"
  if recovered then
    saveStatus = "error"
  elseif okLoad and rawSave == nil and SaveData.persistenceFs and SaveData.saveFilename then
    local okFs, exists = pcall(function()
      local fs = SaveData.persistenceFs(nil)
      return fs and fs.getInfo and fs.getInfo(SaveData.saveFilename()) ~= nil
    end)
    if okFs and exists then saveStatus = "invalid" end
  end
  local continueOk = self:_hasContinueSave()
  lazyReq("src.ui.game3.start_menu").resetCursor()
  self.boot = Boot.new(self)
  Boot.setHasContinue(self.boot, continueOk)
  if continueOk then
    Boot.setContinueInfo(self.boot, Boot.continueInfoFromSave(rawSave))
  end
  Boot.setSaveStatus(self.boot, saveStatus)
  Boot.setTextSpeed(self.boot, Options.block(self.options).textSpeed)
  if not self.boot.custom or opts.skipIntro then
    if self.boot.custom then self.boot.custom.coldBoot = false end
    self.boot.phase = Boot.PHASE.TITLE
    self.boot.timer = 0
    Boot.enterTitle(self.boot)
  end
end

function Game3:reset()
  self:cancelPointers()
  lazyReq("src.core.DeferredWrite").flush("options")
  self.questPlayback = nil
  Help.reset()
  Audio.endSession()
  lazyReq("src.ui.game3.stack").clear()
  clearFieldScreens()
  local WarpMod = package.loaded["src.core.game3.warp"]
  if WarpMod and WarpMod.clear then pcall(WarpMod.clear) end
  local DoorsMod = package.loaded["src.core.game3.doors"]
  if DoorsMod and DoorsMod.release then pcall(DoorsMod.release) end
  if Runtime.isActive() then
    pcall(function() Runtime.stop(nil, self) end)
  end
  local Ghosts = package.loaded["src.core.game3.ghosts"]
  if Ghosts and Ghosts.clear then pcall(Ghosts.clear) end
  for _, name in ipairs({ "src.core.game3.oam", "src.core.game3.bg", "src.core.game3.objects" }) do
    local mod = package.loaded[name]
    if mod and mod.reset then pcall(mod.reset) end
  end
  local Field = package.loaded["src.core.game3.field"]
  if Field and Field.clearMetatiles then pcall(Field.clearMetatiles) end
  Display.release()
  if self.touchControls then
    pcall(function() self.touchControls:setHotkeyHandler(nil) end)
    self.touchControls = nil
  end
  self.boot = nil
  self.arena = nil
  self.session = nil
  self.data = nil
  self.mods = nil
  self.modStatus = nil
  self._modSaveAdopted = nil
  self.phase = "boot"
  self.returnToLauncher = nil
  self.onExit = nil
end

function Game3:quit()
  self:cancelPointers()
  lazyReq("src.core.DeferredWrite").flush("options")
  if self:quickSaveAllowed() then self:saveGame() end
end

return Game3
