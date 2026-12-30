-- Regression test for #912 / #987 / #994 / #1091:
-- Verifies cross-game translation catalog, legacy input-handler, and simulation
-- clock isolation across desktop cold boot (OS X / Linux), iOS modCodeRan
-- in-process return, no-restart and busy-worker fallbacks, regular desktop
-- exit/restart into a fresh process, and host callback preservation.
-- ROM-free, headless, in-memory filesystem only (never touches real profiles).

package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq

local Session = require("tests.support.heartgold_session")
local startScenario = Session.start
local function nop() end

-- ============================================================================
-- SCENARIO 1: Ordinary desktop cold boot (OS X & Linux) with Red-only catalog
--   Launcher uses catalog -> HG cold boot must NOT inherit it -> return restores
--   launcher catalog -> Red->HG->Red keeps Red overrides & HG native -> saved
--   options unaffected; empty-catalog Red override clears cleanly on return.
-- ============================================================================
for _, desktopOS in ipairs({ "OS X", "Linux" }) do
  local c = startScenario({
    hostOS = desktopOS,
    canRestart = false, -- allow in-process return to test launcher & Red->HG->Red in one run
    redMod = true,
    catalog = true,
    seedOptions = function(o, SD)
      SD.setModEnabled(o, "red_iso_fixture", true, "red")
      o.musicVol = 4
      o.sfxVol = 5
    end,
  })
  eq(c.Strings("BACK"), "CBACK", "S1 " .. desktopOS .. " cold boot: launcher uses Red-only catalog BACK=CBACK")
  eq(c.Strings("ZOOM"), "CZOOM", "S1 " .. desktopOS .. " cold boot: launcher uses Red-only catalog ZOOM=CZOOM")

  local hg = c.play("heartgold")
  -- Loader discovery may check for an old schema file. Native menus have
  -- no reason to read one after the loader has found no compatible mods.
  local readsBeforeMenu = c.schemaReads
  eq(c.files["mod_option_schemas.json"], nil, "no Red schema exported by HeartGold")
  eq(hg.mods, nil, "S1 " .. desktopOS .. " cold boot: HG runs with no mod loader")
  eq(c.Strings("BACK"), "BACK", "S1 " .. desktopOS .. " cold boot: HG does NOT inherit CBACK")
  eq(c.Strings("ZOOM"), "ZOOM", "S1 " .. desktopOS .. " cold boot: HG does NOT inherit CZOOM")
  c.enterHgContinueMenu(hg)
  eq(hg.title.mode, "menu", "S1 " .. desktopOS .. " cold boot: HG reached Continue menu")
  local recompInk = c.openHgRecompLabels(hg)
  check(recompInk:find("|ZOOM|", 1, true) ~= nil and not recompInk:find("CZOOM", 1, true),
    "S1 " .. desktopOS .. " cold boot: HG Options draws native ZOOM (not CZOOM): " .. recompInk)
  check(recompInk:find("|BACK", 1, true) ~= nil and not recompInk:find("CBACK", 1, true),
    "S1 " .. desktopOS .. " cold boot: HG Options draws native BACK (not CBACK): " .. recompInk)
  eq(c.schemaReads, readsBeforeMenu, "S1 " .. desktopOS .. " cold boot: HG menus ignore mod schemas")

  -- Return from HG to launcher -> launcher restores catalog
  eq(love.quit(), true, "S1 " .. desktopOS .. " return from HG stays in process")
  check(c.launcher() ~= nil and c.game() == nil, "S1 " .. desktopOS .. " launcher restored after HG return")
  eq(c.Strings("BACK"), "CBACK", "S1 " .. desktopOS .. " return to launcher: catalog BACK=CBACK restored")
  eq(c.Strings("ZOOM"), "CZOOM", "S1 " .. desktopOS .. " return to launcher: catalog ZOOM=CZOOM restored")

  -- Red -> HG -> Red round-trip
  local red1 = c.play("red")
  eq(#red1.mods.order, 1, "S1 " .. desktopOS .. " Red #1: Red-only mod loaded on Red")
  eq(c.Strings("BACK"), "RBACK", "S1 " .. desktopOS .. " Red #1: renders own override RBACK")
  eq(c.Strings("ZOOM"), "RZOOM", "S1 " .. desktopOS .. " Red #1: renders own override RZOOM")
  c.tick(4) -- real Red ticks before returning!
  eq(love.quit(), true, "S1 " .. desktopOS .. " Red #1 -> launcher return")
  eq(c.Strings("BACK"), "CBACK", "S1 " .. desktopOS .. " launcher restored CBACK after Red #1")

  local hg2 = c.play("heartgold")
  eq(hg2.mods, nil, "S1 " .. desktopOS .. " HG #2: no mod loader")
  eq(c.Strings("BACK"), "BACK", "S1 " .. desktopOS .. " HG #2: native BACK after Red")
  c.enterHgContinueMenu(hg2)
  eq(hg2.title.mode, "menu", "S1 " .. desktopOS .. " HG #2: reaches Continue menu after ticked Red")
  eq(love.quit(), true, "S1 " .. desktopOS .. " HG #2 -> launcher return")
  eq(c.Strings("BACK"), "CBACK", "S1 " .. desktopOS .. " launcher restored CBACK after HG #2")

  local red2 = c.play("red")
  eq(#red2.mods.order, 1, "S1 " .. desktopOS .. " Red #2: Red-only mod still loads cleanly")
  eq(c.Strings("BACK"), "RBACK", "S1 " .. desktopOS .. " Red #2: keeps RBACK override")
  eq(c.Strings("ZOOM"), "RZOOM", "S1 " .. desktopOS .. " Red #2: keeps RZOOM override")

  -- Saved user settings unaffected
  c.SaveData.invalidateOptionsCache()
  local opts = c.SaveData.loadOptions()
  eq(opts.musicVol, 4, "S1 " .. desktopOS .. " saved setting musicVol preserved")
  eq(opts.sfxVol, 5, "S1 " .. desktopOS .. " saved setting sfxVol preserved")
  eq(c.SaveData.modEnabled(opts, "red_iso_fixture", "red"), true, "S1 " .. desktopOS .. " Red mod enablement preserved")
  c.checkCoreHostCallbacksIntact("S1 " .. desktopOS)
end

-- S1b: Empty launcher catalog (Red mod uses live strings:override only, NO lang/strings.lua)
do
  local c = startScenario({
    hostOS = "OS X",
    canRestart = false,
    redMod = true,
    catalog = false,
    seedOptions = function(o, SD) SD.setModEnabled(o, "red_iso_fixture", true, "red") end,
  })
  eq(c.Strings("BACK"), "BACK", "S1b empty catalog: cold launcher BACK is native")
  local red = c.play("red")
  eq(c.Strings("BACK"), "RBACK", "S1b empty catalog: Red applies live RBACK override")
  eq(love.quit(), true, "S1b empty catalog: return from Red to launcher")
  eq(c.Strings("BACK"), "BACK", "S1b empty catalog: launcher clears RBACK back to native BACK")
  local hg = c.play("heartgold")
  eq(c.Strings("BACK"), "BACK", "S1b empty catalog: HG gets native BACK")
  eq(hg.mods, nil, "S1b empty catalog: HG has no mod loader")
end

-- ============================================================================
-- SCENARIO 2: Clean unmodded controls (OS X, Linux, iOS) + frame-ticked Red->HG
-- ============================================================================
for _, osName in ipairs({ "OS X", "Linux", "iOS" }) do
  local c = startScenario({ hostOS = osName, redMod = false })
  eq(c.Strings("BACK"), "BACK", "S2 clean " .. osName .. ": launcher BACK is native")
  local hg = c.play("heartgold")
  eq(hg.mods, nil, "S2 clean " .. osName .. ": HG has no mod loader")
  c.enterHgContinueMenu(hg)
  eq(hg.title.mode, "menu", "S2 clean " .. osName .. ": HG Continue menu")
  eq(hg.title.index, 1, "S2 clean " .. osName .. ": initial menu cursor=1")
  c.press("down")
  eq(hg.title.index, 2, "S2 clean " .. osName .. ": Down advances title cursor to 2")
  local ink = c.openHgRecompLabels(hg)
  check(ink:find("|ZOOM|", 1, true) ~= nil and ink:find("|BACK", 1, true) ~= nil,
    "S2 clean " .. osName .. ": Recomp shows native ZOOM and BACK")
end

-- S2b: Clean unmodded real frame-ticked Red (4 frames) -> in-process return -> HG (#1091)
do
  local c = startScenario({ hostOS = "OS X", canRestart = false, redMod = false })
  local red = c.play("red")
  eq(#red.mods.order, 0, "S2b clean ticked Red->HG: Red unmodded")
  c.tick(4)
  eq(love.quit(), true, "S2b clean ticked Red->HG: in-process return to launcher")
  local hg = c.play("heartgold")
  eq(hg.mods, nil, "S2b clean ticked Red->HG: HG has no mod loader")
  c.enterHgContinueMenu(hg)
  check(hg.time > 1.5, "S2b clean ticked Red->HG: HG clock advances normally (time=" .. tostring(hg.time) .. ")")
  eq(hg.title.mode, "menu", "S2b clean ticked Red->HG: HG reaches Continue menu")
  c.press("down")
  eq(hg.title.index, 2, "S2b clean ticked Red->HG: HG Title Down advances 1 -> 2")
end

-- ============================================================================
-- SCENARIO 3: Simulated LÖVE iOS + modCodeRan in-process return
--   Red mod wraps Down key + upper-right touch + overrides RBACK/RZOOM + catalog.
--   Red ticks real frames. Overrides act ONLY while Red is mounted -> iOS
--   in-process love.quit() -> zero stale dispatch -> launcher restores catalog ->
--   HG title Down works, field touch works, Recomp draws native ZOOM/BACK.
-- ============================================================================
do
  local c = startScenario({
    hostOS = "iOS",
    canRestart = true, -- real iOS forces in-process when ModThreads.modCodeRan is true
    redMod = true,
    catalog = true,
    wrapDown = true,
    wrapTouch = true,
    seedOptions = function(o, SD)
      SD.setModEnabled(o, "red_iso_fixture", true, "red")
      o.musicVol = 6
    end,
  })
  local red = c.play("red")
  eq(#red.mods.order, 1, "S3 iOS: Red-only mod loaded on Red")
  local redExports = red.mods.exports.red_iso_fixture
  check(c.ModThreads.modCodeRan == true, "S3 iOS: ModThreads.modCodeRan set after Red mod ran")
  eq(c.Strings("BACK"), "RBACK", "S3 iOS: Red uses RBACK while mounted")

  -- While Red is mounted, Red's Down & touch wrappers MUST work on Red (with real ticks!)
  eq(redExports.blocked, 0, "S3 iOS: Red Down block counter starts at 0")
  c.press("down") -- also runs 4 real frames of love.update(1/60)
  eq(redExports.blocked, 1, "S3 iOS: Red Down wrapper active while Red is mounted")
  love.touchpressed(1, 468, 32, 0, 0, 1)
  eq(redExports.tapped, 1, "S3 iOS: Red touch wrapper active while Red is mounted")

  -- Return to launcher via real love.quit() (iOS + modCodeRan -> in-process return)
  local quitKeptAlive = love.quit()
  eq(quitKeptAlive, true, "S3 iOS: love.quit() returned in-process (kept app alive)")
  eq(c.restarts, 0, "S3 iOS: in-process return did not invoke HostShell.restart()")
  check(c.launcher() ~= nil and c.game() == nil, "S3 iOS: launcher active after in-process return")
  eq(c.Strings("BACK"), "CBACK", "S3 iOS: launcher restored catalog CBACK")

  -- Pressing Down / tapping in launcher must NOT dispatch to stale Red mod wrappers
  c.press("down")
  love.touchpressed(1, 468, 32, 0, 0, 1)
  eq(redExports.blocked, 1, "S3 iOS: zero stale keypress dispatch in launcher after Red unmount")
  eq(redExports.tapped, 1, "S3 iOS: zero stale touch dispatch in launcher after Red unmount")

  -- Launch HeartGold in same process -> Down MUST move title cursor 1 -> 2, touch opens menu, native labels
  local hg = c.play("heartgold")
  local readsBeforeMenu = c.schemaReads
  check(not (c.files["mod_option_schemas.json"] or ""):find("red_iso_fixture", 1, true),
    "S3 iOS: no Red schema survives HeartGold discovery")
  eq(hg.mods, nil, "S3 iOS: HG has no mod loader")
  eq(c.Strings("BACK"), "BACK", "S3 iOS: HG BACK is native (no RBACK/CBACK leak)")
  eq(c.Strings("ZOOM"), "ZOOM", "S3 iOS: HG ZOOM is native (no RZOOM/CZOOM leak)")
  c.enterHgContinueMenu(hg)
  eq(hg.title.mode, "menu", "S3 iOS: HG reached Continue menu")
  eq(hg.title.index, 1, "S3 iOS: HG Continue menu starts at index 1")
  c.press("down")
  eq(hg.title.index, 2, "S3 iOS: HG title Down moves cursor 1 -> 2 after Red unmount")
  eq(redExports.blocked, 1, "S3 iOS: zero stale keypress dispatch in HG after Red unmount")

  -- Enter field and confirm upper-right tap reaches HG (not swallowed by Red touch wrapper)
  if hg.title.mode == "menu" then
    if hg.title.index == 2 then c.press("up") end
    c.press("z")
    love.touchpressed(1, 468, 32, 0, 0, 1)
    c.tick(2)
    check(hg.menu ~= nil, "S3 iOS: HG upper-right field tap opens menu (not swallowed by Red mod)")
    eq(redExports.tapped, 1, "S3 iOS: zero stale touch dispatch in HG after Red unmount")
    if hg.menu then
      c.draw(hg)
      hg.menu.cursor = 7
      c.press("z")
      local recompInk = c.drawHgExtras(hg)
      check(recompInk:find("|ZOOM|", 1, true) ~= nil and not recompInk:find("RZOOM", 1, true) and not recompInk:find("CZOOM", 1, true),
        "S3 iOS: HG Options draws native ZOOM (not RZOOM/CZOOM): " .. recompInk)
      check(recompInk:find("|BACK", 1, true) ~= nil and not recompInk:find("RBACK", 1, true) and not recompInk:find("CBACK", 1, true),
        "S3 iOS: HG Options draws native BACK (not RBACK/CBACK): " .. recompInk)
    end
  end

  eq(c.schemaReads, readsBeforeMenu, "S3 iOS: HG menus ignore mod schemas")
  c.SaveData.invalidateOptionsCache()
  eq(c.SaveData.loadOptions().musicVol, 6, "S3 iOS: saved musicVol intact")
  eq(c.SaveData.modEnabled(c.SaveData.loadOptions(), "red_iso_fixture", "red"), true,
    "S3 iOS: Red mod stays enabled in options.lua")
  c.checkCoreHostCallbacksIntact("S3 iOS")
end

-- ============================================================================
-- SCENARIO 4: No-restart fallback (OS X & Linux) + Busy-worker fallback
-- ============================================================================
for _, desktopOS in ipairs({ "OS X", "Linux" }) do
  local c = startScenario({
    hostOS = desktopOS,
    canRestart = false,
    redMod = true,
    catalog = true,
    wrapDown = true,
  })
  local red = c.play("red")
  local redExports = red.mods.exports.red_iso_fixture
  c.press("down") -- includes real ticks
  eq(redExports.blocked, 1, "S4A " .. desktopOS .. " no-restart: Red Down wrapper works while mounted")

  eq(love.quit(), true, "S4A " .. desktopOS .. " no-restart: love.quit() stays in-process")
  eq(c.restarts, 0, "S4A " .. desktopOS .. " no-restart: HostShell.restart() not called")
  check(c.launcher() ~= nil, "S4A " .. desktopOS .. " no-restart: launcher rebuilt in-process")
  eq(c.Strings("BACK"), "CBACK", "S4A " .. desktopOS .. " no-restart: launcher catalog restored")
  c.press("down")
  eq(redExports.blocked, 1, "S4A " .. desktopOS .. " no-restart: zero stale dispatch in launcher")

  local hg = c.play("heartgold")
  eq(hg.mods, nil, "S4A " .. desktopOS .. " no-restart: HG has no mod loader")
  eq(c.Strings("BACK"), "BACK", "S4A " .. desktopOS .. " no-restart: HG does not inherit RBACK/CBACK")
  c.enterHgContinueMenu(hg)
  eq(hg.title.mode, "menu", "S4A " .. desktopOS .. " no-restart: HG reached Continue menu")
  c.press("down")
  eq(hg.title.index, 2, "S4A " .. desktopOS .. " no-restart: HG title Down moves cursor 1 -> 2")
  eq(redExports.blocked, 1, "S4A " .. desktopOS .. " no-restart: zero stale dispatch in HG")
  c.checkCoreHostCallbacksIntact("S4A " .. desktopOS .. " no-restart")
end

-- S4B: Busy-worker fallback (canRestart == true, ModThreads.settle returns false)
do
  local c = startScenario({
    hostOS = "OS X",
    canRestart = true,
    redMod = true,
    catalog = true,
    wrapDown = true,
  })
  local red = c.play("red")
  local redExports = red.mods.exports.red_iso_fixture
  c.press("down")
  eq(redExports.blocked, 1, "S4B busy-worker: Red Down wrapper works while mounted")

  c.ModThreads.track("busy_fixture", { isRunning = function() return true end })
  eq(love.quit(), true, "S4B busy-worker: love.quit() falls back to in-process return")

  eq(c.restarts, 0, "S4B busy-worker: HostShell.restart() skipped when worker busy")
  check(c.launcher() ~= nil, "S4B busy-worker: launcher active after busy fallback")
  eq(c.Strings("BACK"), "CBACK", "S4B busy-worker: launcher catalog restored")
  c.press("down")
  eq(redExports.blocked, 1, "S4B busy-worker: zero stale dispatch in launcher")

  local hg = c.play("heartgold")
  eq(hg.mods, nil, "S4B busy-worker: HG has no mod loader")
  eq(c.Strings("BACK"), "BACK", "S4B busy-worker: HG BACK native")
  c.enterHgContinueMenu(hg)
  eq(hg.title.mode, "menu", "S4B busy-worker: HG reached Continue menu")
  c.press("down")
  eq(hg.title.index, 2, "S4B busy-worker: HG title Down moves cursor 1 -> 2")
  eq(redExports.blocked, 1, "S4B busy-worker: zero stale dispatch in HG")
end

-- ============================================================================
-- SCENARIO 5: Regular desktop exit/restart path (OS X, canRestart() == true)
--   Distinguishes the desktop restart handoff from subsequent-session leakage:
--   full restart invokes HostShell.restart(), writes relaunch_to_launcher.txt,
--   and a fresh process booting from that filesystem consumes the marker,
--   restores launcher catalog, and runs clean HG with zero leakage.
-- ============================================================================
do
  local c = startScenario({
    hostOS = "OS X",
    canRestart = true,
    redMod = true,
    catalog = true,
    wrapDown = true,
    seedOptions = function(o, SD)
      SD.setModEnabled(o, "red_iso_fixture", true, "red")
      o.musicVol = 3
    end,
  })
  local red = c.play("red")
  local redExports = red.mods.exports.red_iso_fixture
  c.press("down")
  eq(redExports.blocked, 1, "S5 desktop restart: Red wrapper active while mounted")

  -- Closing Red window on desktop triggers restart-to-launcher handoff
  eq(love.quit(), true, "S5 desktop restart: love.quit() intercepts game close for launcher restart")
  eq(c.restarts, 1, "S5 desktop restart: HostShell.restart() invoked once")
  check(c.files["relaunch_to_launcher.txt"] ~= nil, "S5 desktop restart: relaunch marker written")
  c.SaveData.invalidateOptionsCache()
  eq(c.SaveData.loadOptions().musicVol, 3, "S5 desktop restart: saved options unaffected before restart")
  c.checkCoreHostCallbacksIntact("S5 desktop restart")

  -- Fresh restarted process booting from the persisted filesystem (relaunch handoff)
  local cNext = startScenario({
    hostOS = "OS X",
    canRestart = true,
    initialFiles = c.files,
  })
  eq(cNext.files["relaunch_to_launcher.txt"], nil, "S5 restarted process: relaunch marker consumed")
  check(cNext.launcher() ~= nil and cNext.game() == nil, "S5 restarted process: landed on launcher")
  eq(cNext.Strings("BACK"), "CBACK", "S5 restarted process: launcher uses Red catalog CBACK")
  local hg = cNext.play("heartgold")
  eq(hg.mods, nil, "S5 restarted process: HG has no mod loader")
  eq(cNext.Strings("BACK"), "BACK", "S5 restarted process: HG BACK is native")
  cNext.enterHgContinueMenu(hg)
  eq(hg.title.mode, "menu", "S5 restarted process: HG reached Continue menu")
  cNext.press("down")
  eq(hg.title.index, 2, "S5 restarted process: HG title Down moves cursor 1 -> 2")
  local ink = cNext.openHgRecompLabels(hg)
  check(ink:find("|ZOOM|", 1, true) ~= nil and not ink:find("CZOOM", 1, true),
    "S5 restarted process: HG Options draws native ZOOM: " .. ink)
  cNext.SaveData.invalidateOptionsCache()
  eq(cNext.SaveData.loadOptions().musicVol, 3, "S5 restarted process: saved options preserved")

  -- Regular launcher quit (no active Game) exits cleanly with 0 restarts
  local cQuit = startScenario({
    hostOS = "OS X",
    canRestart = true,
    redMod = true,
    catalog = true,
    seedOptions = function(o) o.musicVol = 2 end,
  })
  check(cQuit.launcher() ~= nil and cQuit.game() == nil, "S5 launcher quit: launcher active")
  check(not love.quit(), "S5 launcher quit: returns falsy (allows regular exit)")
  eq(cQuit.restarts, 0, "S5 launcher quit: 0 restarts")
  eq(cQuit.files["relaunch_to_launcher.txt"], nil, "S5 launcher quit: no relaunch marker written")
  cQuit.SaveData.invalidateOptionsCache()
  eq(cQuit.SaveData.loadOptions().musicVol, 2, "S5 launcher quit: saved options unaffected")

  -- S5B: Shipped love.run() FIFO delivery on desktop restart (queued Down behind EXIT GAME)
  -- plus solo EXIT (no key) and pre-issued HostShell.restart() controls.
  for _, subcase in ipairs({ "queued", "solo", "pending" }) do
    local cFifo = startScenario({
      hostOS = "OS X",
      canRestart = true,
      realHostRestart = true,
      useLoveRun = true,
      redMod = true,
      wrapDown = true,
    })
    local r = cFifo.play("red")
    local e = r.mods.exports.red_iso_fixture
    local q = {}
    local function enqueue(...) q[#q + 1] = { ... } end
    love.event.quit = function(kind) enqueue("quit", kind) end
    love.event.pump = nop
    love.event.poll = function()
      return function()
        if #q > 0 then return unpack(table.remove(q, 1)) end
      end
    end
    love.handlers.quit = nop
    local delivered, endingBeforeDown = 0, nil
    love.handlers.keypressed = function(...)
      delivered = delivered + 1
      endingBeforeDown = e.ending
      return love.keypressed(...)
    end

    if subcase == "pending" then
      cFifo.HostShell.restart()
    else
      local TitleState = require("src.ui.TitleState")
      local ts = TitleState.new(r, {})
      ts:openMenu()
      local menu = r.stack:top()
      local exitItem = menu.items[#menu.items]
      eq(exitItem.label, "EXIT GAME", "S5B " .. subcase .. ": Red title menu has EXIT GAME row")
      exitItem.onSelect()
    end
    if subcase ~= "solo" then
      enqueue("keypressed", "down", "down", false)
    end

    local result = cFifo.runFrame()
    eq(result, "restart", "S5B " .. subcase .. ": shipped love.run() frame returned restart")
    eq(e.ending, 1, "S5B " .. subcase .. ": Red session.ending fired once")
    if subcase == "queued" then
      eq(delivered, 1, "S5B queued: host event handler still received queued Down before restart")
      eq(endingBeforeDown, 1, "S5B queued: session.ending=1 already fired before queued Down")
      eq(e.blocked, 0, "S5B queued: stale Red Down wrapper did NOT fire after EXIT GAME")
    else
      eq(delivered, 0, "S5B " .. subcase .. ": 0 Down events delivered")
      eq(e.blocked, 0, "S5B " .. subcase .. ": Red wrapper blocked 0 events")
    end
  end
end

-- ============================================================================
-- SCENARIO 6: Unrelated host handlers preserved
--   6A: Host wrapper installed BEFORE Red boots
--   6B: Host replacement installed AFTER Red boots (does not chain to mod)
--   6C: Host chaining wrapper installed AFTER Red boots (chains to prev)
-- ============================================================================
do
  -- 6A: Host debug handler installed BEFORE Red boots
  local c = startScenario({
    hostOS = "iOS",
    canRestart = true,
    redMod = true,
    wrapDown = true,
  })
  local hostSeen = {}
  local mainKeypressed = love.keypressed
  love.keypressed = function(key, ...)
    hostSeen[#hostSeen + 1] = "pre:" .. tostring(key)
    if key == "f9" then return end
    return mainKeypressed(key, ...)
  end

  local red = c.play("red")
  local redExports = red.mods.exports.red_iso_fixture
  c.press("f9")
  c.press("down")
  eq(redExports.blocked, 1, "S6A pre-mod host handler: Red mod blocked Down while mounted")
  eq(love.quit(), true, "S6A pre-mod host handler: in-process return succeeded")

  local hg = c.play("heartgold")
  c.enterHgContinueMenu(hg)
  hostSeen = {}
  c.press("f9")
  c.press("down")
  eq(hg.title.mode, "menu", "S6A pre-mod host handler: HG reached Continue menu")
  eq(hg.title.index, 2, "S6A pre-mod host handler: HG title Down works after Red unmount")
  eq(redExports.blocked, 1, "S6A pre-mod host handler: Red wrapper no longer fires")
  check(table.concat(hostSeen, ","):find("pre:f9", 1, true) ~= nil
      and table.concat(hostSeen, ","):find("pre:down", 1, true) ~= nil,
    "S6A pre-mod host handler: unrelated host handler STILL receives f9 & down (" .. table.concat(hostSeen, ",") .. ")")

  -- 6B: Host replacement installed AFTER Red boots (does NOT call prior mod wrapper)
  local cRep = startScenario({
    hostOS = "iOS",
    canRestart = true,
    redMod = true,
    wrapDown = true,
  })
  local redRep = cRep.play("red")
  local repExports = redRep.mods.exports.red_iso_fixture
  local repSeen = {}
  local mainKeyRep = cRep.hostCallbacks.keypressed
  local replacement = function(key, ...)
    repSeen[#repSeen + 1] = "rep:" .. tostring(key)
    if key == "f9" then return end
    return mainKeyRep(key, ...)
  end
  love.keypressed = replacement
  eq(love.quit(), true, "S6B post-mod replacement: in-process return succeeded")
  eq(love.keypressed, replacement, "S6B post-mod replacement: newer host handler NOT clobbered on unmount")

  local hgRep = cRep.play("heartgold")
  cRep.enterHgContinueMenu(hgRep)
  repSeen = {}
  cRep.press("f9")
  cRep.press("down")
  eq(hgRep.title.mode, "menu", "S6B post-mod replacement: HG reached Continue menu")
  eq(hgRep.title.index, 2, "S6B post-mod replacement: HG title Down works")
  eq(repExports.blocked, 0, "S6B post-mod replacement: Red wrapper never fires")
  check(table.concat(repSeen, ","):find("rep:f9", 1, true) ~= nil
      and table.concat(repSeen, ","):find("rep:down", 1, true) ~= nil,
    "S6B post-mod replacement: replacement handler stays active (" .. table.concat(repSeen, ",") .. ")")

  -- 6C: Host chaining wrapper installed AFTER Red mod wrapped love.keypressed
  local c2 = startScenario({
    hostOS = "iOS",
    canRestart = true,
    redMod = true,
    wrapDown = true,
  })
  local red2 = c2.play("red")
  local red2Exports = red2.mods.exports.red_iso_fixture
  local outerSeen = {}
  local afterRedKeypressed = love.keypressed
  local outerWrapper = function(key, ...)
    outerSeen[#outerSeen + 1] = "post:" .. tostring(key)
    if key == "f9" then return end
    return afterRedKeypressed(key, ...)
  end
  love.keypressed = outerWrapper

  c2.press("down")
  eq(red2Exports.blocked, 1, "S6C post-mod chaining wrapper: Red mod blocked Down while mounted")
  eq(outerSeen[#outerSeen], "post:down", "S6C post-mod chaining wrapper: outer handler ran while Red mounted")
  eq(love.quit(), true, "S6C post-mod chaining wrapper: in-process return succeeded")
  eq(love.keypressed, outerWrapper, "S6C post-mod chaining wrapper: outer handler preserved on unmount")

  local hg2 = c2.play("heartgold")
  c2.enterHgContinueMenu(hg2)
  outerSeen = {}
  c2.press("f9")
  c2.press("down")
  eq(hg2.title.mode, "menu", "S6C post-mod chaining wrapper: HG reached Continue menu")
  eq(hg2.title.index, 2, "S6C post-mod chaining wrapper: HG title Down works after Red unmount")
  eq(red2Exports.blocked, 1, "S6C post-mod chaining wrapper: Red wrapper no longer fires through outer chain")
  check(table.concat(outerSeen, ","):find("post:f9", 1, true) ~= nil
      and table.concat(outerSeen, ","):find("post:down", 1, true) ~= nil,
    "S6C post-mod chaining wrapper: outer host handler NOT lost (" .. table.concat(outerSeen, ",") .. ")")

  -- 6D: Two Red mods chaining love.keypressed in one session + outer host wrapper
  local cDual = startScenario({
    hostOS = "iOS",
    canRestart = true,
    redMod = true,
    secondRedMod = true,
    wrapDown = true,
  })
  local redDual = cDual.play("red")
  eq(#redDual.mods.order, 2, "S6D dual Red mods: both Red mods loaded")
  local e1 = redDual.mods.exports.red_iso_fixture
  local e2 = redDual.mods.exports.red_iso_second
  local dualOuterSeen = 0
  local afterDual = love.keypressed
  local dualOuter = function(key, ...)
    if key == "down" then dualOuterSeen = dualOuterSeen + 1 end
    return afterDual(key, ...)
  end
  love.keypressed = dualOuter

  cDual.press("down")
  eq(dualOuterSeen, 1, "S6D dual Red mods: outer wrapper saw Down while Red mounted")
  eq(e2.seen, 1, "S6D dual Red mods: second Red mod saw Down while Red mounted")
  eq(e1.blocked, 1, "S6D dual Red mods: first Red mod blocked Down while Red mounted")
  eq(love.quit(), true, "S6D dual Red mods: in-process return succeeded")
  eq(love.keypressed, dualOuter, "S6D dual Red mods: outer wrapper identity preserved")

  local hgDual = cDual.play("heartgold")
  cDual.enterHgContinueMenu(hgDual)
  cDual.press("down")
  eq(hgDual.title.mode, "menu", "S6D dual Red mods: HG reached Continue menu")
  eq(hgDual.title.index, 2, "S6D dual Red mods: HG title Down advances 1 -> 2")
  eq(dualOuterSeen, 2, "S6D dual Red mods: outer wrapper still active in HG")
  eq(e1.blocked, 1, "S6D dual Red mods: first Red mod retired (zero stale calls)")
  eq(e2.seen, 1, "S6D dual Red mods: second Red mod retired (zero stale calls)")

  -- 6E: Red mod setting love.keypressed = nil restores host handler on unmount
  local cNil = startScenario({
    hostOS = "iOS",
    canRestart = true,
    redMod = true,
    clearKeypressed = true,
  })
  cNil.play("red")
  eq(love.keypressed, nil, "S6E clear keypressed: nil while Red mounted")
  eq(love.quit(), true, "S6E clear keypressed: in-process return succeeded")
  eq(love.keypressed, cNil.hostCallbacks.keypressed, "S6E clear keypressed: host keypressed restored on unmount")
  if love.keypressed then
    local hgNil = cNil.play("heartgold")
    cNil.enterHgContinueMenu(hgNil)
    cNil.press("down")
    eq(hgNil.title.index, 2, "S6E clear keypressed: HG title Down works after unmount")
  end
end

Session.restore()

T.finish("heartgold_cross_game_isolation")
