-- ROM-free checks for Johto New Game async naming preservation and
-- Bug-Catching Contest Fly eligibility parity between Party menu and mod.world.
local T = require("tests.harness").suite("Johto intro naming and contest Fly")
local originalLove = love
love = love or require("tests.love_stub")

local Actors = require("src.core.game4.Actors")
local BugContest = require("src.core.game4.field.BugContest")
local BugContestMenu = require("src.core.game4.field.BugContestMenu")
local Fly = require("src.core.game4.field.Fly")
local Game4 = require("src.core.Game4")
local Input = require("src.core.Input")
local Intro = require("src.core.game4.field.Intro")
local Loader = require("src.mods.Loader")
local Maps = require("src.core.game4.Maps")
local MenuMoves = require("src.core.game4.field.MenuMoves")
local Runtime = require("src.mods.Runtime")
local Title = require("src.core.game4.Title")
local UnifiedWorld = require("src.mods.UnifiedWorld")
local WorldAPI = require("src.world.game4.WorldAPI")

local oldEvents, oldHooks, oldErrors = Runtime.events, Runtime.hooks, Runtime.errors
local function restoreRuntime()
  Runtime.install(oldEvents, oldHooks, oldErrors)
end

for _,version in ipairs({"heartgold","soulsilver"}) do
-- 1. Asynchronous real Game4:naming preserved across Oak updates, cursor/input
--    across ticks through confirmation, single intro.oak_speech.answered event
--    for name, and normal newGame callback.
do
  local bus = Loader.new({ fs = {}, generation = 4, version = version })
  Runtime.install(bus.events, bus.hooks, bus.errors)
  local seen = {}
  for _, name in ipairs({
    "intro.oak_speech.started", "intro.oak_speech.step",
    "intro.oak_speech.answered", "intro.oak_speech.finished",
  }) do
    seen[name] = {}
    bus.events:on(name, function(ev)
      seen[name][#seen[name] + 1] = ev
    end)
  end

  Input:init(true)
  local game = Game4.new(version)
  game.mods, game.data, bus.game = bus, {}, game
  game.audio = { play = function() end, cry = function() end, advance = function() end, update = function() end }
  game.scene = { update = function() end, lifting = function() return false end }
  game.hud = { font = { wrap = function(_, s) return { s } end } }
  game.dialogue = {
    message = function(_, bank, id, name, layout)
      if bank == 254 then return "GOLD" end
      return (name or (bank .. ":" .. tostring(id)))
        .. (layout and bank == 219 and id ~= 37 and id ~= 40 and "\r" or "")
    end,
  }
  game.effect = function() end

  local namingCalls = 0
  local realNaming = Game4.naming
  game.naming = function(self, kind, mon, after)
    namingCalls = namingCalls + 1
    return realNaming(self, kind, mon, after)
  end
  local started = {}
  game.newGame = function(self, sprite, name)
    started[#started + 1] = { sprite = sprite, name = name }
    self.player = { sprite = sprite, name = name, playtime = 0, settings = {} }
  end

  local title = setmetatable({ mode = "title", index = 1, trainer = 1, since = 0 }, Title)
  game.title = title
  title.intro = Intro.new(game, title)

  local function press(key)
    game:keypressed(key)
    game:keyreleased(key)
    game:step(1 / 60)
  end
  local function stepFrames(n)
    for _ = 1, n do game:step(1 / 60) end
  end

  -- Begin Oak speech so DSSpeech starts normally, then confirm Ethan -> id 40.
  title.index = 3
  press("z")
  T.eq(#seen["intro.oak_speech.started"], 1, "Oak speech emits started once")
  title.intro:askName(Actors.male)
  T.eq(title.mode, "oak", "Oak asks for player name")
  T.eq(title.intro.id, 40, "at message 40")

  -- Advance ticks until asynchronous Game4:naming opens game.namingScreen.
  for _ = 1, 200 do
    game:step(1 / 60)
    if game.namingScreen then break end
  end
  local screen = game.namingScreen
  T.check(screen ~= nil, "real Game4:naming opens game.namingScreen")
  T.eq(namingCalls, 1, "game:naming is called once when opening")

  -- Idle frames must preserve the active naming screen instance and cursor.
  stepFrames(10)
  T.check(game.namingScreen == screen, "idle Oak updates preserve the active naming screen")
  T.eq(namingCalls, 1, "idle Oak updates do not reopen game:naming")

  -- Move cursor and type "BM" across separate frames, then Escape -> tick -> Z.
  press("right")
  stepFrames(2)
  T.check(game.namingScreen == screen and screen.col == 2 and screen.row == 1,
    "cursor movement survives across ticks")
  press("z") -- "B"
  stepFrames(2)
  press("down")
  press("right")
  press("z") -- "M"
  stepFrames(3)
  T.check(game.namingScreen == screen and table.concat(screen.name) == "BM",
    "typed characters survive across ticks")

  press("escape") -- jump cursor to OK (col=13, row=0)
  stepFrames(2)
  T.check(game.namingScreen == screen and screen.col == 13 and screen.row == 0,
    "OK cursor position survives across ticks")
  press("z") -- confirm OK
  T.eq(game.namingScreen, nil, "confirming OK closes the naming screen")
  T.eq(title.mode, "confirmName", "confirming OK transitions to confirmName")
  T.eq(title.intro.name, "BM", "typed name reaches confirmName")
  T.eq(namingCalls, 1, "naming opened exactly once for the completed entry")

  -- Confirm name ("Yes") and run shrink to completion.
  press("z")
  T.eq(title.mode, "oak", "confirming name advances to closing Oak speech")
  T.eq(title.intro.id, 43, "at message 43")
  for _ = 1, 300 do
    if game.title == nil then break end
    if title.mode == "oak" then press("z") else game:step(1 / 60) end
  end
  T.eq(game.title, nil, "title closes after shrink")
  T.eq(#started, 1, "newGame callback runs once")
  T.same(started[1], { sprite = Actors.male, name = "BM" }, "newGame receives chosen sprite and typed name")

  local nameAnswers, genderAnswers = {}, {}
  for _, ev in ipairs(seen["intro.oak_speech.answered"]) do
    if ev.label == "name" then nameAnswers[#nameAnswers + 1] = ev
    elseif ev.label == "gender" then genderAnswers[#genderAnswers + 1] = ev end
  end
  T.eq(#genderAnswers, 1, "one intro.oak_speech.answered event for gender")
  T.eq(#nameAnswers, 1, "one intro.oak_speech.answered event for name")
  T.same({ nameAnswers[1].label, nameAnswers[1].value, nameAnswers[1].saveKey },
    { "name", "BM", "name" }, "name answer payload carries typed name")
  T.eq(#seen["intro.oak_speech.finished"], 1, "one intro.oak_speech.finished event")

  -- Re-entry after answering "No" on confirmName opens a fresh naming screen cleanly.
  local title2 = setmetatable({ mode = "title", index = 1, trainer = 2, since = game.time }, Title)
  game.title, game.player = title2, nil
  title2.intro = Intro.new(game, title2)
  title2.intro:askName(Actors.female)
  for _ = 1, 200 do
    game:step(1 / 60)
    if game.namingScreen then break end
  end
  local firstScreen = game.namingScreen
  T.check(firstScreen ~= nil, "second pass opens naming screen")
  press("z") -- "A"
  press("escape")
  press("z")
  T.eq(title2.mode, "confirmName", "reaches confirmName before declining")
  press("x") -- answer No -> repeats Oak's question (id 37)
  T.eq(title2.mode, "oak", "No returns to Oak")
  T.eq(title2.intro.id, 37, "Oak repeats gender question")
  title2.intro:askName(Actors.female)
  for _ = 1, 200 do
    game:step(1 / 60)
    if game.namingScreen then break end
  end
  local retryScreen = game.namingScreen
  T.check(retryScreen ~= nil and retryScreen ~= firstScreen, "retry opens a fresh naming screen")
  -- Already-active naming screen is preserved if Oak updates again.
  stepFrames(5)
  T.check(game.namingScreen == retryScreen, "retry naming screen stays intact across ticks")
  press("right")
  press("z") -- "B"
  press("escape")
  press("z")
  T.eq(title2.mode, "confirmName", "retry confirms into confirmName")
  T.eq(title2.intro.name, "B", "retry captures new name")

  -- Pre-existing active namingScreen is preserved across Oak id 40 updates.
  local callsBeforePre = namingCalls
  local title3 = setmetatable({ mode = "title", index = 1, trainer = 1, since = game.time }, Title)
  game.title, game.player = title3, nil
  title3.intro = Intro.new(game, title3)
  title3.intro:askName(Actors.male)
  local externalScreen = { action = function() end }
  game.namingScreen = externalScreen
  stepFrames(150)
  T.check(game.namingScreen == externalScreen, "pre-existing active namingScreen is preserved")
  T.eq(namingCalls, callsBeforePre, "Oak updates never clobber an already active namingScreen")
  game.namingScreen = nil

  restoreRuntime()
end

-- 2. Bug-Catching Contest Fly eligibility: Party menu (MenuMoves.refusal) and
--    mod.world (WorldAPI + UnifiedWorld canFly/flyTo) agree, with positive
--    non-contest National Park case.
do
  local originalFlyStart = Fly.start
  local flyCalls = {}
  Fly.start = function(_, slot, map)
    flyCalls[#flyCalls + 1] = { slot = slot, map = map }
  end

  local function makeParkGame(contestActive)
    local p = {
      map = 96, x = 20, z = 20, dir = "down",
      flags = { [tostring(0x9B0 + 11)] = true },
      badgeSet = { ["4"] = true },
      party = { { species = 16, moves = { 19, 230 } } },
    }
    if contestActive then
      p.flags["2451"] = true
      p.flags["2454"] = true
      p.contest = { balls = 20, elapsed = 0, held = { { species = 155 } }, slot = 1 }
    end
    -- The world API checks that the visited destination is in reach using
    -- the cartridge's town map. Supply one Johto destination, New Bark.
    local function townMap(_, name)
      if name == "gear.places" then return string.rep("\0", 100 * 16) end
      assert(name == "gear.fly")
      return string.char(60,0,60,0,11,255,14,12) .. string.rep("\0", 27 * 14 - 8)
    end
    local game = {
      player = p,
      adopted = { player = p },
      cart = { version = version, table = townMap },
      world = { tile = function() return 0 end, objects = function() return {} end },
      roaming = function() return true end,
    }
    return game, p
  end

  T.eq(Maps[96].fly, true, "National Park permits Fly outside the contest")

  -- Active Bug-Catching Contest: refused consistently by Party menu and mod.world.
  local gActive, pActive = makeParkGame(true)
  T.eq(BugContest.active(pActive), true, "contest is active")
  local layout = BugContestMenu.layout(pActive)
  local partyInContestMenu = false
  for _, slot in pairs(layout or {}) do if slot == 2 then partyInContestMenu = true end end
  T.check(partyInContestMenu, "Party remains accessible in Bug-Catching Contest menu")

  local movesActive = MenuMoves.of(pActive.party[1])
  local flyMove, sweetScentMove = movesActive[1], movesActive[2]
  T.eq(flyMove.move, 19, "Fly field move entry")
  T.eq(sweetScentMove.move, 230, "Sweet Scent field move entry")
  T.eq(MenuMoves.refusal(gActive, flyMove), 101, "Party menu refuses Fly during BugContest.active")
  T.eq(MenuMoves.refusal(gActive, sweetScentMove), nil, "Sweet Scent stays allowed during BugContest.active")

  local wOldActive = WorldAPI.new(gActive, "probe")
  local wNewActive = UnifiedWorld.new(function() return gActive end, 4, version, "probe")
  T.eq(wOldActive:canFly(), false, "WorldAPI:canFly is false during BugContest.active")
  T.eq(wNewActive:canFly(), false, "UnifiedWorld:canFly is false during BugContest.active")
  local okOld, whyOld = wOldActive:flyTo("NEW_BARK")
  local okNew, whyNew = wNewActive:flyTo("NEW_BARK")
  T.check(okOld == nil and whyOld == "fly unavailable", "WorldAPI:flyTo refuses during BugContest.active")
  T.check(okNew == nil and whyNew == "fly unavailable", "UnifiedWorld:flyTo refuses during BugContest.active")
  T.eq(#flyCalls, 0, "no flight started during BugContest.active")

  -- Positive non-contest National Park case: allowed consistently by Party menu and mod.world.
  local gFree, pFree = makeParkGame(false)
  T.eq(BugContest.active(pFree), false, "contest is inactive")
  local flyFree = MenuMoves.of(pFree.party[1])[1]
  T.eq(MenuMoves.refusal(gFree, flyFree), nil, "Party menu allows Fly in National Park outside contest")

  local wOldFree = WorldAPI.new(gFree, "probe")
  local wNewFree = UnifiedWorld.new(function() return gFree end, 4, version, "probe")
  T.eq(wOldFree:canFly(), true, "WorldAPI:canFly is true in National Park outside contest")
  T.eq(wNewFree:canFly(), true, "UnifiedWorld:canFly is true in National Park outside contest")
  T.eq(wOldFree:flyTo("NEW_BARK"), true, "WorldAPI:flyTo succeeds in National Park outside contest")
  T.eq(wNewFree:flyTo("NEW_BARK"), true, "UnifiedWorld:flyTo succeeds in National Park outside contest")
  T.eq(#flyCalls, 2, "both flyTo calls start flight to New Bark")
  T.same(flyCalls[1], { slot = 1, map = 60 }, "WorldAPI:flyTo passes slot 1 and map 60")
  T.same(flyCalls[2], { slot = 1, map = 60 }, "UnifiedWorld:flyTo passes slot 1 and map 60")

  -- Also verify partial contest state (contest table left over with flag 2454 cleared) does not block Fly.
  pFree.contest = { balls = 0, elapsed = 20 }
  T.eq(BugContest.active(pFree), false, "cleared catching flag means contest is not active")
  T.eq(MenuMoves.refusal(gFree, flyFree), nil, "Fly allowed once catching flag is cleared")
  T.eq(wNewFree:canFly(), true, "mod.world:canFly agrees once catching flag is cleared")

  Fly.start = originalFlyStart
end

end
love = originalLove
T.finish()
