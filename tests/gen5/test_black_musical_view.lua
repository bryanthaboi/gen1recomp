-- Focused host, input, save-lock, focus-loss, teardown and visual-layout
-- tests for the offline Pokémon Musical stage (#6001).
-- Offline/synthetic checks run without BLACK_ROM (CI-safe).
-- Prepared IRBO integration checks run when BLACK_ROM is supplied.
love = require("tests.love_stub")
love.audio = nil
local T = require("tests.harness").suite("Black Musical host and controls")
local SaveData = require("src.core.SaveData")
assert(SaveData.persistenceFs() == love.filesystem, "must remain in-memory")

local Game5 = require("src.core.Game5")
local Scenes = require("src.core.game5.Scenes")
local Input = require("src.core.Input")
local Preferences = require("src.core.game4.Preferences")
local MusicalView = require("src.core.game5.activities.MusicalView")

-- 1. Exact touch geometry alignment (OV132 +0x229C..+0x22D2: 16..48 & 208..240, y 144..176).
T.eq(MusicalView.hit(16, 144), 7, "left button top-left corner -> slot 7")
T.eq(MusicalView.hit(48, 176), 7, "left button bottom-right corner -> slot 7")
T.eq(MusicalView.hit(32, 160), 7, "left button center -> slot 7")
T.eq(MusicalView.hit(208, 144), 8, "right button top-left corner -> slot 8")
T.eq(MusicalView.hit(240, 176), 8, "right button bottom-right corner -> slot 8")
T.eq(MusicalView.hit(224, 160), 8, "right button center -> slot 8")
T.eq(MusicalView.hit(15, 160), nil, "outside left button x<16 ignored")
T.eq(MusicalView.hit(49, 160), nil, "outside left button x>48 ignored")
T.eq(MusicalView.hit(32, 143), nil, "outside left button y<144 ignored")
T.eq(MusicalView.hit(32, 177), nil, "outside left button y>176 ignored")
T.eq(MusicalView.hit(207, 160), nil, "outside right button x<208 ignored")
T.eq(MusicalView.hit(241, 160), nil, "outside right button x>240 ignored")
T.eq(MusicalView.hit(128, 160), nil, "center strip ignored")
T.check(Scenes.active("musical") == true, "Scenes.active locks musical mode")

-- 1b. The moving stage fills the upper or only screen, and multibyte
--     titles and names stay valid UTF-8 when trimmed.
do
  local sceneCalls, drawnText = {}, {}
  local fakeFont = {
    width = function(_, s)
      local n = 0
      for _ in s:gmatch("[^\128-\191][\128-\191]*") do n = n + 6 end
      return n
    end,
    draw = function(_, s) drawnText[#drawnText + 1] = s end,
  }
  local origRect, origColor = love.graphics.rectangle, love.graphics.setColor
  love.graphics.rectangle = function() end
  love.graphics.setColor = function() end
  local shinyMon = {id = 585, form = 3, shiny = true}
  local st = {
    mon = shinyMon,
    player = 0,
    title = "A Sweet Soirée",
    tick = 5,
    appeals = 0,
    timeline = {openTick = 10, closeTick = 20, endTick = 30},
    actors = {
      [0] = {species = 585, props = {[7] = {id = 28}, [8] = {id = 63}}, busy = 0},
      [1] = {species = 29, props = {}, busy = 0},
      [2] = {species = 32, props = {}, busy = 0},
      [3] = {species = 499, props = {}, busy = 0},
    },
  }
  st.scene = {draw = function(_, g, stage) sceneCalls[#sceneCalls + 1] = {g = g, stage = stage} end}
  local gFake = {
    cart = nil,
    musical = st,
    font = fakeFont,
    small = fakeFont,
    time = 0.5,
    buttons = {},
    text = {get = function(_, _, i) return i == 31 and "Soirée Parasol" or "Pokémon Cane" end},
    battle = {
      label = function() return "Nidoran♀-Soirée" end,
      name = function(_, id) return id == 29 and "Nidoran♀" or "Nidoran♂" end,
    },
  }
  MusicalView.draw(gFake, nil)
  T.eq(st.error, nil, "single screen draws with shiny/form mon and multibyte strings")
  T.eq(#sceneCalls, 1, "single screen draws the stage once")
  T.check(sceneCalls[1] and sceneCalls[1].g == gFake and sceneCalls[1].stage == st,
    "the scene receives the live stage")
  local single = #drawnText
  T.check(single > 0, "single screen labels the hands")
  MusicalView.draw(gFake, 1)
  T.eq(#sceneCalls, 2, "the upper screen draws the stage")
  T.eq(#drawnText, single, "nothing covers the upper stage")
  MusicalView.draw(gFake, 2)
  T.eq(#sceneCalls, 2, "the lower screen keeps the hand controls")
  T.check(#drawnText > single, "the lower screen labels the hands")
  T.eq(st.error, nil, "both screens draw without an error")
  for slot = 0, 6 do st.actors[0].props[slot] = {id = slot} end
  local before, listed = #drawnText, 0
  MusicalView.draw(gFake, 2)
  for i = before + 1, #drawnText do if drawnText[i]:sub(1, 2) == "- " then listed = listed + 1 end end
  T.eq(listed, 9, "the lower screen lists every worn Prop")
  love.graphics.rectangle, love.graphics.setColor = origRect, origColor
  for _, s in ipairs(drawnText) do
    -- Every drawn string must be valid UTF-8 (no split multibyte sequence).
    local valid = s:gsub("[%z\1-\127]", ""):gsub("[\194-\223][\128-\191]", "")
      :gsub("[\224-\239][\128-\191][\128-\191]", "")
      :gsub("[\240-\244][\128-\191][\128-\191][\128-\191]", "")
    T.eq(valid, "", "trimmed label preserves valid UTF-8: " .. s)
  end
end

-- Minimal synthetic Game5 host for offline contract checks.
local function makeHost()
  Input:init()
  Input:reset()
  local g = Game5.new()
  g.host = {overworldSpeed = 4, battleSpeed = 4, menuSpeed = 4}
  g.player = {map = "zone:77", x = 8, y = 8, dir = "up", stage = 5, playtime = 0, flags = {}, vars = {}, party = {}}
  g.field = {}
  g.menu = {}
  g.options = {}
  g.audio = {
    update = function() end,
    advance = function() end,
    pause = function() end,
    stop = function() end,
    play = function() end,
    stopMusic = function() end,
    effect = function() end,
    effectPlaying = function() return false end,
    stopEffect = function() end,
  }
  g.time = 0
  g.mode = "field"
  g.background = "field"
  g.frameSpeed = 1
  g.dualScreen = false
  g.writeOptions = function() end
  g.notice = function() end
  g.scene = function(self, name) self.mode, self.background = name, name end
  return g
end

-- Helper to map DS lower coordinates into love window coords via Preferences.touch.
local function mockTouch(g, dual, upperHit, dsX, dsY)
  local orig = Preferences.touch
  Preferences.touch = function(_, _, isDual, wantUpper)
    if isDual and wantUpper then
      if upperHit then return dsX * 2, dsY * 2 end
      return nil
    end
    return dsX * 2, dsY * 2
  end
  g.dualScreen = dual
  g:pointer(dsX * 2, dsY * 2)
  Preferences.touch = orig
end

-- 2. Reject invalid playMusical calls cleanly.
do
  local g = makeHost()
  local ok1, err1 = g:playMusical({update = function() return true end}, {})
  T.check(ok1 == nil and type(err1) == "string", "rejects playMusical without active script")
  g.script = coroutine.create(function() end)
  local ok2, err2 = g:playMusical({}, {})
  T.check(ok2 == nil and type(err2) == "string", "rejects controller without update")
  local ok3, err3 = g:playMusical({update = function() return true end}, nil)
  T.check(ok3 == nil and type(err3) == "string", "rejects nil stage")
end

-- 3. Active stage: 1x speed lock, save/repeat/skip/focus-loss guards,
--    end-of-stream non-premature completion, and clean completion (no release on success).
do
  local g = makeHost()
  love.filesystem.write("saves/black/slot1.lua", "saved-before-musical")
  local seen = {}
  local released = 0
  local stage = {
    tick = 0,
    timeline = {openTick = 2, closeTick = 4, endTick = 5},
    teardownTicks = 0,
  }
  local ctrl = {
    update = function(_, dt, edges, tap)
      seen[#seen + 1] = {dt = dt, edges = edges, tap = tap}
      stage.tick = stage.tick + 1
      -- Must keep running past endTick (simulating audio wait + fade teardown).
      if stage.tick <= stage.timeline.endTick + 2 then
        return false
      end
      return true
    end,
    release = function() released = released + 1 end,
  }
  local doneOk, doneReason
  g:event(function(self)
    self.mode = "dialogue"
    doneOk, doneReason = self:playMusical(ctrl, stage)
  end)

  T.eq(g.mode, "musical", "playMusical enters musical mode")
  T.eq(g.musical, stage, "g.musical holds stage")
  T.eq(g:logicSpeed(), 1, "musical forces 1x speed despite 4x host options")
  g:skinAction("fast_forward_hold", true)
  T.eq(g.skinSpeed, nil, "fast_forward_hold ignored during musical")
  g:_cycleSpeed(1)
  T.eq(g:logicSpeed(), 1, "_cycleSpeed ignored during musical")
  T.check(not g:quickSaveAllowed(), "quickSaveAllowed false during musical")
  g:keypressed("f1", false)
  g:keypressed("f2", false)
  g:keypressed("f3", false)
  T.eq(love.filesystem.read("saves/black/slot1.lua"), "saved-before-musical",
    "F1/F2/F3 blocked during musical")

  -- Generic skip does NOT advance or cancel musical.
  Scenes.update(g, 0, true)
  g:press("a")
  T.eq(#seen, 0, "skip and direct g:press do not step musical")

  -- Tick 1: keyboard Left edge delivered; key repeat ignored.
  g:keypressed("left", false)
  g:keypressed("left", true)
  g:update(1 / 60)
  T.eq(#seen, 1, "one controller.update per fixed tick")
  T.check(seen[1].edges.left == true and seen[1].tap == nil, "left edge delivered on tick 1")

  -- Tick 2: dual-screen upper tap ignored; lower tap captured.
  mockTouch(g, true, true, 32, 160)
  T.eq(g.musicalTap, nil, "dual-screen upper tap ignored")
  mockTouch(g, true, false, 224, 160)
  T.check(g.musicalTap and g.musicalTap.x == 224 and g.musicalTap.y == 160,
    "dual-screen lower tap captured in DS coords")
  g:update(1 / 60)
  T.check(seen[2].tap and seen[2].tap.x == 224 and seen[2].tap.y == 160,
    "lower tap delivered on tick 2")

  -- Tick 3: focus loss clears queued tap and input edges.
  mockTouch(g, false, false, 32, 160)
  g:keypressed("right", false)
  g:focus(false)
  T.eq(g.musicalTap, nil, "focus loss clears queued musicalTap")
  g:focus(true)
  g:update(1 / 60)
  T.check(seen[3].tap == nil and not seen[3].edges.right,
    "focus loss drops queued tap and keyboard edge")

  -- Advance past endTick (ticks 4, 5, 6, 7): must NOT end early at endTick=5.
  for _ = 1, 3 do g:update(1 / 60) end
  T.eq(stage.tick, 6, "tick 6 > endTick=5")
  T.eq(g.mode, "musical", "end-of-stream does not prematurely finish stage")
  T.eq(g.musical, stage, "stage stays active during audio/fade teardown")

  -- Tick 7 stays active; tick 8 returns true and completes cleanly.
  g:update(1 / 60)
  T.eq(g.mode, "musical", "still active on teardown tick")
  g:update(1 / 60)
  T.check(doneOk == true and doneReason == nil, "playMusical returns true on completion")
  T.eq(g.musical, nil, "g.musical cleared on completion")
  T.eq(released, 0, "controller.release NOT called on normal completion")
  T.eq(g.mode, "field", "script finishes and restores field mode")
end

-- 4. Cancel (nil, nil), render error (stage.error), and reset() teardown call release once.
do
  local g = makeHost()
  local released = 0
  local doneOk, doneReason = "unset", "unset"
  local ctrl = {
    update = function(_, _, edges)
      if edges.b then return nil, nil end
      return false
    end,
    release = function() released = released + 1 end,
  }
  g:event(function(self)
    doneOk, doneReason = self:playMusical(ctrl, {tick = 0})
  end)
  g:keypressed("x", false) -- B button default key in Input
  Input:keypressed("x")
  -- Press logical B directly via Input mock if keybinding differs
  local origWas = Input.wasPressed
  Input.wasPressed = function(_, k) return k == "b" end
  g:update(1 / 60)
  Input.wasPressed = origWas
  T.check(doneOk == nil and doneReason == nil, "cancel returns nil, nil")
  T.eq(released, 1, "cancel calls controller.release once")
  T.eq(g.musical, nil, "cancel clears g.musical")
end

do
  local g = makeHost()
  local released = 0
  local doneOk, doneReason
  local stage = {tick = 0}
  local ctrl = {
    update = function() return false end,
    release = function() released = released + 1 end,
  }
  g:event(function(self)
    doneOk, doneReason = self:playMusical(ctrl, stage)
  end)
  -- Simulate MusicalView.draw catching a render failure.
  stage.error = "synthetic render error"
  g:update(1 / 60)
  T.check(doneOk == nil and doneReason == "synthetic render error", "render error aborts on next tick")
  T.eq(released, 1, "render error calls controller.release once")
  T.eq(g.musical, nil, "render error clears g.musical")
end

do
  local g = makeHost()
  local released = 0
  local ctrl = {
    update = function() return false end,
    release = function() released = released + 1 end,
  }
  g:event(function(self)
    self:playMusical(ctrl, {tick = 0})
  end)
  T.check(g.musical ~= nil, "musical active before reset")
  g:reset()
  T.eq(released, 1, "Game5:reset calls controller.release once")
  T.eq(g.musical, nil, "Game5:reset clears g.musical")
end

-- 5. Prepared IRBO integration checks against real MusicalPerformance.play + MusicalJudging.
--    Must NOT silently skip if controller or a/1/1/1..4 archive is missing when BLACK_ROM is set.
local romPath = os.getenv("BLACK_ROM")
if romPath and romPath ~= "" then
  local Performance = assert(require("src.core.game5.activities.MusicalPerformance"),
    "missing MusicalPerformance controller")
  assert(type(Performance.play) == "function", "missing Performance.play")
  local f = assert(io.open(romPath, "rb"))
  local raw = f:read("*a")
  f:close()
  local Cart = require("src.import.gen5.Cart")
  local Outfit = require("src.core.game5.activities.Outfit")
  local Text = require("src.core.game5.Text")
  local Battle = require("src.core.game5.Battle")
  local cart = Cart.open(raw)
  assert(cart:archive("a/1/1/1"), "missing a/1/1/1 archive")
  assert(cart:archive("a/0/4/5"), "missing a/0/4/5 archive")

  local g = makeHost()
  g.cart = cart
  g.text = Text.new(cart)
  g.battle = Battle.new(cart, nil, nil, g.text)
  g.track = 1047 -- Nimbasa theater track to verify restoration on completion & cancel
  local mon = {id = 499, level = 20, form = 0, shiny = true}
  local outfit = assert(Outfit.new(cart, mon))
  -- Equip both hand props (Red Parasol 28 -> marker 14/slot 7, Cane 63 -> marker 15/slot 8).
  assert(Outfit.equip(outfit, 28) and Outfit.equip(outfit, 63))
  T.check(outfit.placed[14] == 28 and outfit.placed[15] == 63,
    "equipped markers 14/15 match slots 7/8")

  -- 5a. Complete run: early input ignored, Left key + Right touch trigger both hands,
  --     waits past endTick for audioBusy & fade teardown, commits result & restores music,
  --     save slot untouched during stage.
  love.filesystem.write("saves/black/slot1.lua", "pre-show-save")
  local audioEffects, stoppedEffects, playedTracks = {}, {}, {}
  local busyCountdown = 0
  g.audio.effect = function(_, id)
    audioEffects[#audioEffects + 1] = id
    busyCountdown = 6
    return true
  end
  g.audio.effectPlaying = function(_, id)
    return id ~= nil and busyCountdown > 0
  end
  g.audio.stopEffect = function(_, id)
    stoppedEffects[id] = true
    busyCountdown = 0
  end
  g.music = function(self, track)
    self.track = track
    playedTracks[#playedTracks + 1] = track or false
  end

  math.randomseed(12345)
  local state = {points = 0, best = {}, shows = {}}
  local function perform(title)
    local stage, err = Performance.new(g, state, 1, title, mon, outfit)
    if not stage then return nil, err end
    local result, why = Performance.play(g, state, stage)
    return result, result and stage or why
  end
  local result, outStage
  g:event(function(self)
    result, outStage = perform("Stardom")
  end)
  T.eq(g.mode, "musical", "Performance.play enters musical mode")
  T.check(g.musical ~= nil and g.musical.timeline ~= nil, "live stage attached to g.musical")
  local st = g.musical
  T.check(st.moving and st.scene, "the choreography and set are ready")
  local sceneReleases = 0
  local releaseScene = st.scene.release
  st.scene.release = function(scene) sceneReleases = sceneReleases + 1 releaseScene(scene) end

  -- Early tap before openTick should not spend slot 7.
  mockTouch(g, false, false, 32, 160)
  g:update(1 / 60)
  T.eq(st.appeals, 0, "early input before openTick does not spend hand")

  -- Step to openTick + 1, trigger slot 7 via keyboard Left.
  while g.musical and st.tick <= st.timeline.openTick do g:update(1 / 60) end
  local origWas = Input.wasPressed
  Input.wasPressed = function(_, k) return k == "left" end
  g:update(1 / 60)
  Input.wasPressed = origWas
  T.check(st.actors[st.player].props[7].spent == true, "Left key triggers hand slot 7 (marker 14)")
  T.eq(st.appeals, 1, "Left key increments player appeals")
  T.eq(st.moving.focused, st.player, "the Appeal takes the spotlight")
  T.eq(st.moving.tick, st.tick, "the choreography follows the judging clock")
  T.check(#audioEffects >= 1, "onUse triggered prop SFX")
  T.check(not g:quickSaveAllowed(), "save stays locked mid-performance")

  -- Wait for busy cooldown, then trigger slot 8 via touch (224, 160).
  while g.musical and (st.actors[st.player].busy or 0) > 0 do
    if busyCountdown > 0 then busyCountdown = busyCountdown - 1 end
    g:update(1 / 60)
  end
  mockTouch(g, false, false, 224, 160)
  g:update(1 / 60)
  T.check(st.actors[st.player].props[8].spent == true, "Right touch (224,160) triggers hand slot 8 (marker 15)")
  T.eq(st.appeals, 2, "Right touch increments player appeals to 2")

  -- Advance to endTick, hold audioBusy true for 3 ticks after endTick+1 to prove
  -- end-of-stream is NOT treated as completion while audio is still playing.
  while g.musical and st.tick <= st.timeline.endTick do
    busyCountdown = 0
    g:update(1 / 60)
  end
  T.eq(g.mode, "musical", "stage stays active right after endTick")
  busyCountdown = 3
  for _ = 1, 3 do
    T.eq(g.mode, "musical", "stage waits while audioBusy is true")
    g:update(1 / 60)
    busyCountdown = busyCountdown - 1
  end
  T.eq(g.mode, "musical", "stage still runs fade updates after audioBusy clears")
  local safety = 0
  while g.musical and safety < 30 do
    safety = safety + 1
    g:update(1 / 60)
  end
  T.check(safety >= 6 and safety < 30, "stage completed after teardown/fade ticks (" .. safety .. ")")
  T.check(result ~= nil and outStage == st, "Performance.play returned committed result and stage")
  T.check(state.shows[1] == 2 and type(state.musicalPoints) == "number" and state.musicalPoints >= 0,
    "state updated on completed performance")
  T.eq(g.track, 1047, "theater music restored on completion")
  T.eq(g.musical, nil, "g.musical cleared after completion")
  T.eq(sceneReleases, 1, "the set is released once")
  T.eq(love.filesystem.read("saves/black/slot1.lua"), "pre-show-save",
    "save slot untouched during musical")

  -- 5b. Interrupted run (B cancel mid-stage): clean abort, restores music, leaves state/save unchanged.
  local beforeMusical, beforeBest = state.musicalPoints, state.shows[1]
  local cancelRes, cancelErr = "unset", "unset"
  g:event(function(self)
    cancelRes, cancelErr = perform("Stardom")
  end)
  T.eq(g.mode, "musical", "second run enters musical mode")
  g:update(1 / 60)
  Input.wasPressed = function(_, k) return k == "b" end
  g:update(1 / 60)
  Input.wasPressed = origWas
  T.check(cancelRes == nil and cancelErr == nil, "B cancel aborts cleanly with nil, nil")
  T.eq(state.musicalPoints, beforeMusical, "B cancel does not alter cumulative musical points")
  T.eq(state.shows[1], beforeBest, "B cancel does not alter best appeals")
  T.eq(g.track, 1047, "B cancel restores prior music")
  T.eq(g.musical, nil, "g.musical cleared after cancel")
  T.eq(g.mode, "field", "mode restored after cancel")
  T.eq(love.filesystem.read("saves/black/slot1.lua"), "pre-show-save",
    "save slot untouched on cancel")
end

T.finish()
