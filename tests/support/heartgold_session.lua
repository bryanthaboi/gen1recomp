-- Shared ROM-free launcher and game fixture. All profiles and mods live in memory.
local eq = require("tests.harness").eq

local function nop() end
local function obj() return {} end
local function no() return false end

-- Save initial package.loaded keys so each scenario boots main.lua cleanly.
local BASE_LOADED = {}
for k, v in pairs(package.loaded) do
  -- require is still loading this helper. Never restore its in-progress marker.
  if k ~= ... then BASE_LOADED[k] = v end
end

local function resetModules()
  for k in pairs(package.loaded) do
    if k:match("^src%.") or k:match("^tests%.modkit") then
      package.loaded[k] = nil
    end
  end
  package.preload["src.core.Game"] = nil
  _G.bootGame = nil
  _G.POKEPORT_LOOP_RESTART = nil
end

local function makeMemFs(files)
  local Sdk = require("tests.modkit.sdk")
  local fs = Sdk.memfs(files)
  fs._mounts = {}
  fs.remove = function(path) files[path] = nil; return true end
  fs.createDirectory = function() return true end
  return fs
end

-- Build a self-contained headless main.lua scenario with in-memory FS and leaf stubs.
-- Real main.lua, RomImporter:play, bootGame, returnToLauncher, rebuildLauncherInProcess,
-- SessionLifecycle, Strings, SaveData, LauncherMods, Loader, LegacyCompat, Sandbox,
-- FixedStep, Game, Game4, Profile, Title, FieldMenu, Recomp all run unmodified.
local function startScenario(opts)
  opts = opts or {}
  resetModules()

  local hostOS = opts.hostOS or "OS X"
  local files = {}
  if opts.initialFiles then
    for k, v in pairs(opts.initialFiles) do files[k] = v end
  end

  local ctx = {
    files = files,
    ink = {},
    quitIntent = nil,
    restarts = 0,
    lastLauncher = nil,
    schemaReads = 0,
  }

  -- Stub only non-logic audio/hardware backends before requiring src.*
  for _, name in ipairs({
    "src.core.Music", "src.core.Sound", "src.core.ChipAudio",
    "src.render.SecondScreen", "src.audio.AudioMix",
    "src.core.HostDisplay", "src.core.NxDisplay",
    "src.core.DiscordPresence",
    "src.net.Gen1Tls", "src.debug.SwitchDiagnostics",
    "src.import.LauncherWindow", "src.import.LauncherSplash",
  }) do
    package.loaded[name] = setmetatable({}, { __index = function() return nop end })
  end
  package.loaded["src.render.Renderer"] = setmetatable({
    WIDTH = 160, HEIGHT = 144, MAX_UI_WIDTH = 640, MAX_UI_HEIGHT = 576,
  }, { __index = function() return nop end })
  package.loaded["src.core.G1RFolder"] = { ensure = no }
  package.loaded["src.update.Boot"] = { run = no }
  package.loaded["src.online.Client"] = {}
  package.loaded["src.online.Trade"] = {}
  package.loaded["src.ui.SkinStudio"] = { available_desktop = no }
  package.loaded["src.core.TouchControls"] = {
    init = nop, reset = nop, setHotkeyHandler = nop, applyOptions = nop, draw = nop,
    keepClear = nop, near = no,
    visible = no, noteGamepad = nop, joystickremoved = nop,
    touchpressed = no, touchmoved = nop, touchreleased = nop,
  }
  package.loaded["src.core.Orientation"] = {
    applyOptions = nop,
    isIOS = function() return hostOS == "iOS" end,
    isAndroid = function() return hostOS == "Android" end,
  }
  package.loaded["src.ui.Screens"] = { get = function() return { new = obj } end, push = nop }
  package.loaded["src.world.OverworldController"] = {}

  -- Fresh fake LÖVE table backed strictly by in-memory memfs
  local fs = makeMemFs(files)
  for _, fnName in ipairs({ "read", "getInfo" }) do
    local orig = assert(fs[fnName])
    fs[fnName] = function(path, ...)
      if path == "mod_option_schemas.json" then
        ctx.schemaReads = ctx.schemaReads + 1
      end
      return orig(path, ...)
    end
  end

  _G.love = {
    filesystem = fs,
    system = { getOS = function() return hostOS end },
    event = { quit = function(why) ctx.quitIntent = why or "quit" end },
    handlers = {},
    arg = { parseGameArguments = function() return {} end },
    mouse = { setCursor = nop },
    timer = { getTime = function() return 1 end, step = nop },
    window = { setTitle = nop, getMode = function() return 1024, 768, {} end },
    graphics = setmetatable({
      getCanvasFormats = obj,
      newCanvas = function() return { release = nop, setFilter = nop } end,
    }, {
      __index = function(_, k)
        if k == "getDimensions" or k == "present" or k == "getPixelDimensions" then return nil end
        return nop
      end,
    }),
  }

  local SaveData = require("src.core.SaveData")
  SaveData.portableFs = function() return fs end
  assert(SaveData.persistenceFs() == fs, "isolation test must use in-memory fs only")
  SaveData.resetSlotState()
  SaveData.invalidateOptionsCache()

  -- Stub only ROM/art/audio leaf modules under src.core.game4; keep real Game4, Profile, Title, FieldMenu, Recomp
  local function stubG4(name, t) package.loaded["src.core.game4." .. name] = t end
  local font = {
    width = function(_, text) return #tostring(text) * 5 end,
    draw = function(_, t) ctx.ink[#ctx.ink + 1] = tostring(t) end,
    wrap = function(_, t) return { tostring(t) } end,
  }
  stubG4("UiArt", { member = nop, screen = nop, cell = function() return nop end })
  stubG4("battle.Widgets", { map = function() return { copy = nop, render = nop } end })
  stubG4("TitleArt", { logo = obj, background = obj, credits = obj, menu = function() return { window = nop } end })
  stubG4("title.Opening", { new = function() return { draw = nop } end, rate = 60, duration = 99999,
    skippable = 220, white = 31 })
  local screens = require("src.core.game4.Preferences")
  screens.modelDpi = function() return 1 end
  stubG4("Preferences", { touchControls = obj, viewport = function() return 0, 0, 1 end,
    makeRoom = nop,
    lower = function() return 0, 384, 512, 384 end,
    configureScreens = screens.configureScreens,
    newScreen = screens.newScreen,
    apply = nop,
    reset = nop,
    scale = function() return 1 end,
    zoom = nop,
    touch = function(x, y) return x, y end,
  })
  stubG4("Audio", { new = function() return { play = nop, stop = nop, pause = nop, update = nop, cry = nop, titleFade = nop, applyOptions = nop } end })
  stubG4("World", { new = function() return { setPlayer = nop, resetObjects = nop, restore = nop, snapshot = obj, objects = function() return {} end, canStand = function() return true end } end })
  local labels = {
    [442] = { [0] = "CONTINUE", [1] = "NEW GAME" },
    [196] = { [4] = "SAVE", [5] = "OPTIONS", [12] = "MENU", [19] = "CONFIRM" },
    [45]  = { [9] = "TEXT SPEED" },
  }
  stubG4("Dialogue", { new = function() return { message = function(_, bank, id) return (labels[bank] or {})[id] or ("HG" .. bank .. "." .. id) end } end })
  stubG4("Scene", { new = function() return { lifting = no, update = nop, draw = nop } end })
  stubG4("Font", { new = function() return font end })
  stubG4("Hud", { new = function() return { font = font, message = nop, yesNo = nop, draw = nop, fade = nop } end })
  for _, n in ipairs({ "Starter", "battle.Battle", "battle.Wild", "field.Intro", "field.Follower", "field.Stairs", "field.Threshold", "field.Rope", "Inventory", "Dex", "Party", "Bag", "Gear" }) do
    stubG4(n, { new = obj })
  end
  for _, n in ipairs({ "battle.Roster", "field.Egg", "field.DayCare", "Identity" }) do
    stubG4(n, { prepare = nop })
  end
  stubG4("field.Events", { new = function() return { enter = nop, update = nop } end })
  stubG4("field.Movement", { follow = nop, pose = function() return 0 end })
  stubG4("field.Phone", { stop = nop, ringing = no, update = nop, sound = nop, try = nop })
  require("src.import.gen4.Cart").cached = function(version) return {version=version} end

  require("src.ui.Theme").load = nop
  require("src.render.Font").load = nop

  -- Synthetic Data.load for Red boot without ROM
  local Data = require("src.core.Data")
  Data.load = function(self)
    self.pokemon, self.moves, self.maps = {}, {}, {}
    self:seedDefaults()
    self._pristineKeys = {}
    for k in pairs(self) do self._pristineKeys[k] = true end
  end

  -- Keep real src.core.Game, disabling only hardware applyOptions
  package.preload["src.core.Game"] = function()
    local g = assert(loadfile("src/core/Game.lua"))()
    g.applyOptions = nop
    return g
  end

  -- Configure HostShell restartability for the scenario
  local HostShell = require("src.core.HostShell")
  HostShell.restarting = false
  if opts.canRestart ~= nil then
    HostShell.canRestart = function() return opts.canRestart end
  else
    HostShell.canRestart = function() return true end
  end
  if not opts.realHostRestart then
    HostShell.restart = function()
      ctx.restarts = ctx.restarts + 1
      HostShell.restarting = true
      return true
    end
  end

  local GameVersion = require("src.core.GameVersion")
  if not opts.initialFiles then
    -- Seed a valid HeartGold save in slot1 so HG reaches the Continue menu
    GameVersion.set("heartgold")
    local Profile = require("src.core.game4.Profile")
    local slot = assert(SaveData.createSlot("heartgold"))
    assert(SaveData.setActiveSlot("heartgold", slot))
    local p = Profile.new(0, "Test")
    Profile.prepare(p)
    p.canSave = true
    p.optionsButton = true
    assert(SaveData.save(p))
    GameVersion.set("red")

    -- Seed optional Red-only fixture mod
    local Json = require("src.link.Json")
    if opts.redMod then
      local root = "mods/red_iso_fixture/"
      files[root .. "manifest.json"] = Json.encode({
        id = "red_iso_fixture",
        name = "Red Isolation Fixture",
        api = 3,
        version = "1.0.0",
        entry = "main.lua",
        games = { "red" },
      })
      local body = [[
        local m = ...
        local e = m.exports
        e.blocked = 0
        e.tapped = 0
        e.ending = 0
        m.events:on("session.ending", function() e.ending = e.ending + 1 end)
        m.options:define({ { key = "flag", default = "red_912" } })
        m.content.strings:override("BACK", "RBACK")
        m.content.strings:override("ZOOM", "RZOOM")
      ]]
      if opts.wrapDown then
        body = body .. [[
        local prev = love.keypressed
        love.keypressed = function(key, ...)
          if key == "down" then
            e.blocked = (e.blocked or 0) + 1
            return
          end
          if prev then return prev(key, ...) end
        end
        ]]
      end
      if opts.wrapTouch then
        body = body .. [[
        local prevTouch = love.touchpressed
        love.touchpressed = function(id, x, y, ...)
          if x and y and x > 400 and y < 55 then
            e.tapped = (e.tapped or 0) + 1
            return
          end
          if prevTouch then return prevTouch(id, x, y, ...) end
        end
        ]]
      end
      if opts.clearKeypressed then
        body = body .. [[
        love.keypressed = nil
        ]]
      end
      files[root .. "main.lua"] = body
      if opts.catalog then
        files[root .. "lang/strings.lua"] = [[return { BACK = "CBACK", ZOOM = "CZOOM" }]]
      end
      if opts.secondRedMod then
        local root2 = "mods/red_iso_second/"
        files[root2 .. "manifest.json"] = Json.encode({
          id = "red_iso_second",
          name = "Red Isolation Second",
          api = 3,
          version = "1.0.0",
          entry = "main.lua",
          games = { "red" },
        })
        files[root2 .. "main.lua"] = [[
          local m = ...
          local e = m.exports
          e.seen = 0
          local prev = love.keypressed
          love.keypressed = function(key, ...)
            if key == "down" then e.seen = e.seen + 1 end
            if prev then return prev(key, ...) end
          end
        ]]
      end
    end

    -- Seed explicit user options to prove saved settings survive transitions unaffected
    if opts.seedOptions then
      local o = SaveData.loadOptions()
      opts.seedOptions(o, SaveData)
      assert(SaveData.saveOptions(o))
    end
  end

  -- Stub only RomImporter.new/isReady; keep real RomImporter:play & onComplete handoff
  local Rom = require("src.import.RomImporter")
  Rom.isReady = function(v) return v == "red" or v == "blue" or v == "heartgold" or v == "soulsilver" end
  Rom.new = function(cb, rOpts)
    local self = setmetatable({
      ready = { red = true, blue = true, heartgold = true, soulsilver = true },
      onComplete = cb,
      tab = rOpts and rOpts.initialTab,
      activeCart = {},
      ignoreReturningPointer = nop,
      update = nop,
    }, { __index = Rom })
    ctx.lastLauncher = self
    return self
  end

  -- Load real main.lua and invoke love.load({}) (or real love.run() when requested)
  dofile("main.lua")
  ctx.hostCallbacks = {
    errorhandler = love.errorhandler,
    errhand = love.errhand,
    update = love.update,
    draw = love.draw,
    run = love.run,
    quit = love.quit,
    keypressed = love.keypressed,
    touchpressed = love.touchpressed,
  }
  if opts.useLoveRun then
    ctx.runFrame = assert(love.run(), "expected frame step function from love.run()")
  else
    love.load({})
  end

  -- A mounted mod can wrap love.update. Inspect main.lua's own closure.
  local function up(name)
    for i = 1, 200 do
      local n, v = debug.getupvalue(ctx.hostCallbacks.update, i)
      if n == name then return v end
      if not n then break end
    end
    error("missing main.lua upvalue: " .. name)
  end

  ctx.fs = fs
  ctx.SaveData = SaveData
  ctx.GameVersion = GameVersion
  ctx.Strings = require("src.core.Strings")
  ctx.ModThreads = require("src.mods.ModThreads")
  ctx.HostShell = HostShell
  ctx.game = function() return up("Game") end
  ctx.launcher = function() return up("Importer") end
  ctx.play = function(ver)
    local l = assert(ctx.launcher(), "expected launcher active before play(" .. ver .. ")")
    l:play(ver)
    return assert(ctx.game(), "expected game active after play(" .. ver .. ")")
  end
  ctx.tick = function(n)
    for _ = 1, (n or 1) do love.update(1 / 60) end
  end
  ctx.press = function(k)
    love.keypressed(k, k, false)
    ctx.tick(2)
    love.keyreleased(k)
    ctx.tick(2)
  end
  ctx.draw = function(g)
    ctx.ink = {}
    if g.title then g.title:draw(g)
    elseif g.menu then g.menu:draw(g) end
    return table.concat(ctx.ink, "|")
  end
  ctx.enterHgContinueMenu = function(g)
    ctx.tick(220)
    ctx.press("z"); ctx.tick(110)
    ctx.press("z"); ctx.tick(150)
  end
  ctx.drawHgExtras = function(g)
    local root = g.menu.recomp:top()
    for i, row in ipairs(root.view) do
      if row.id == "group.extras" then root.index = i end
    end
    ctx.press("z")
    return ctx.draw(g)
  end
  ctx.openHgRecompLabels = function(g)
    if not (g.title and g.title.mode == "menu") then return "" end
    if g.title.index == 2 then ctx.press("up") end
    ctx.press("z") -- enter field
    ctx.press("escape") -- open field menu
    ctx.draw(g)
    g.menu.cursor = 7
    ctx.press("z") -- open Options
    return ctx.drawHgExtras(g)
  end
  ctx.checkCoreHostCallbacksIntact = function(label)
    eq(love.errorhandler, ctx.hostCallbacks.errorhandler, label .. ": love.errorhandler intact")
    eq(love.errhand, ctx.hostCallbacks.errhand, label .. ": love.errhand intact")
    eq(love.update, ctx.hostCallbacks.update, label .. ": love.update intact")
    eq(love.draw, ctx.hostCallbacks.draw, label .. ": love.draw intact")
    eq(love.run, ctx.hostCallbacks.run, label .. ": love.run (emergency quit loop) intact")
    eq(love.quit, ctx.hostCallbacks.quit, label .. ": love.quit intact")
  end
  return ctx
end

local function restore()
  resetModules()
  for k, v in pairs(BASE_LOADED) do package.loaded[k] = v end
end

return { start = startScenario, restore = restore }
