-- #1380 / #1498. A Red-only legacy HUD must stop when its session ends.
-- Reuse the ROM-free launcher fixture. The test mod lives only in memory.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness")
local Session = require("tests.support.heartgold_session")
local check, eq = T.check, T.eq

local function boot(opts)
  opts.redMod = true
  local c = Session.start(opts)
  -- Use the isolation fixture's manifest and load through the real Red sandbox.
  c.files["mods/red_iso_fixture/main.lua"] = [[
    local mod = ...
    local e, hud = mod.exports, { frames = 0 }
    e.ending, e.stale = 0, 0
    mod.events:on("session.ending", function()
      e.ending = e.ending + 1
      hud = nil
    end)
    for _, name in ipairs({ "update", "draw", "focus", "visible", "quit" }) do
      local prev = love[name]
      e[name] = 0
      love[name] = function(...)
        e[name] = e[name] + 1
        if e.ending > 0 then e.stale = e.stale + 1 end
        if name == "draw" then
          prev(...)
          hud.frames = hud.frames + 1
          return
        end
        -- While Red is mounted, the fixture swallows focus/visibility loss.
        if (name == "focus" or name == "visible") and (...) == false then return end
        return prev(...)
      end
    end
  ]]
  return c
end

local function paint(target, label)
  love.graphics.getStackDepth = function() return 0 end -- empty GraphicsFence stack
  local calls = 0
  target.draw = function() calls = calls + 1 end
  local ok, err = pcall(love.draw)
  check(ok, label .. " draw succeeded: " .. tostring(err))
  eq(calls, 1, label .. " host drew once")
end

local function mount(c)
  local red = c.play("red")
  local e = assert(red.mods.exports.red_iso_fixture)
  c.tick()
  paint(red, "mounted Red")
  eq(e.update, 1, "Red update active")
  eq(e.draw, 1, "Red HUD active")
  for _, name in ipairs({ "focus", "visible" }) do
    love[name](false)
    love[name](true)
    eq(e[name], 2, "mounted Red receives both edges of " .. name)
  end
  return red, e
end

local function heartgold(c, label)
  paint(c.launcher(), label .. " launcher")
  local g = c.play("heartgold")
  eq(g.mods, nil, label .. " HeartGold has no active mod loader")
  c.enterHgContinueMenu(g)
  eq(g.title.mode, "menu", label .. " reached Continue")
  paint(g, label .. " HeartGold")
  local input = require("src.core.Input")
  local pad = { isGamepad = function() return true end, isGamepadDown = function() return false end }
  for _, name in ipairs({ "focus", "visible" }) do
    local index, time = g.title.index, g.time
    love.gamepadpressed(pad, "dpdown")
    check(input:isDown("down"), name .. " starts with Down held")
    love[name](false)
    c.tick(2)
    check(g.paused and g.time == time, label .. " " .. name .. " loss pauses HeartGold")
    check(not input:isDown("down"), label .. " " .. name .. " loss releases Down")
    eq(g.title.index, index, label .. " " .. name .. " keeps the cursor still")
    love.gamepadreleased(pad, "dpdown")
    love[name](true)
    c.tick(2)
    check(not g.paused and g.time > time, label .. " " .. name .. " regain resumes HeartGold")
  end
end

-- iOS keeps the same launcher process. Exercise an ordinary return, then
-- remount underneath a debugger that forwards draw/focus but replaces visible.
do
  local c = boot({ hostOS = "iOS" })
  local hostVisible = love.visible
  local _, first = mount(c)
  eq(love.quit(), true, "Red returns to the launcher")
  eq(first.ending, 1, "Red ended once")
  c.checkCoreHostCallbacksIntact("after Red")
  heartgold(c, "in process")
  eq(first.stale, 0, "no retired Red callbacks in the launcher or HeartGold")
  eq(love.quit(), true, "HeartGold returns to the launcher")

  -- Nest the HUD between an earlier host observer and a later debugger.
  local hostDraws = 0
  love.draw = function(...)
    hostDraws = hostDraws + 1
    return c.hostCallbacks.draw(...)
  end
  local red, second = mount(c)
  T.neq(first, second, "fresh Red owner on remount")
  local debugCalls, wrappers = {}, {}
  for _, name in ipairs({ "draw", "focus", "visible" }) do
    local delegate = name == "visible" and hostVisible or love[name]
    debugCalls[name] = 0
    wrappers[name] = function(...)
      debugCalls[name] = debugCalls[name] + 1
      return delegate(...)
    end
    love[name] = wrappers[name]
  end
  paint(red, "debugger on Red")
  love.focus(true)
  love.visible(true)
  eq(second.draw, 2, "debugger forwards live draw")
  eq(second.focus, 3, "debugger forwards live focus")
  eq(second.visible, 2, "replacement bypasses the mod")
  eq(love.quit(), true, "remounted Red returns to the launcher")
  heartgold(c, "debugger")
  eq(hostDraws, 4, "host below the HUD sees both Red draws, launcher and HeartGold")
  for name, wrapper in pairs(wrappers) do
    eq(love[name], wrapper, "preserve debugger " .. name)
    eq(debugCalls[name], 3, "debugger receives all three " .. name .. " calls")
  end
  eq(love.quit(), true, "second HeartGold return")
  check(not love.quit(), "launcher shutdown allowed")
  eq(c.restarts, 0, "in-process path never requested restart")
  for i, e in ipairs({ first, second }) do
    eq(e.quit, 1, "only the live Red quit ran on mount " .. i)
    eq(e.ending, 1, "one ending for mount " .. i)
    eq(e.stale, 0, "no stale calls after mount " .. i)
  end
end

-- Real desktop EXIT GAME schedules a restart behind events already queued.
do
  local c = boot({ hostOS = "OS X", realHostRestart = true, useLoveRun = true })
  local red, e = mount(c)
  local queue, seen, shutdowns = {}, {}, 0
  require("src.core.SessionLifecycle").registerProcessShutdown(function() shutdowns = shutdowns + 1 end)
  love.event.quit = function(why) queue[#queue + 1] = { "quit", why } end
  love.event.pump = function() end
  love.event.poll = function()
    return function() if #queue > 0 then return unpack(table.remove(queue, 1)) end end
  end
  love.handlers.quit = function() end
  local title = require("src.ui.TitleState").new(red, {})
  title:openMenu()
  local items = red.stack:top().items
  eq(items[#items].label, "EXIT GAME", "desktop title exit")
  items[#items].onSelect()
  for _, name in ipairs({ "focus", "visible" }) do
    queue[#queue + 1] = { name, false }
    love.handlers[name] = function(value)
      eq(e.ending, 1, "session ended before queued " .. name)
      seen[#seen + 1] = name
      love[name](value)
    end
  end
  eq(c.runFrame(), "restart", "desktop restart delivered")
  eq(table.concat(seen, ","), "focus,visible", "host receives queued events in order")
  eq(e.quit, 1, "restart does not invoke retired quit")
  eq(e.stale, 0, "no mod callbacks in the outgoing queue")
  eq(shutdowns, 1, "process shutdown once")
  check(c.files["relaunch_to_launcher.txt"], "restart marker written")
  local fresh = Session.start({ initialFiles = c.files })
  eq(fresh.files["relaunch_to_launcher.txt"], nil, "fresh launcher consumes marker")
  heartgold(fresh, "fresh restart")
end

Session.restore()
T.finish("heartgold_callback_lifetime")
