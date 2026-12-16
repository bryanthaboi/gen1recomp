local U = require("tests.drivers.util")
local DIR = os.getenv("POKEPORT_SHOT_DIR") or "/tmp/rs_mystery_events_list"

local failures = 0
local function check(ok, label)
  print((ok and "PASS " or "FAIL ") .. label)
  if not ok then failures = failures + 1 end
  return ok
end

local function finish()
  print((failures == 0 and "PASS" or "FAIL") .. " rs_mystery_events_list failures=" .. failures)
  love.event.quit(failures == 0 and 0 or 1)
  U.wait(10)
end

local LABELS = { "EON TICKET", "MARINE RIBBON", "LAND RIBBON", "SKY RIBBON", "COUNTRY RIBBON", "NATIONAL RIBBON" }

local function run(game)
  local Boot = require("src.ui.game3.boot")
  local Menu = require("src.ui.game3.rs.main_menu")
  local Events = require("src.ui.game3.rs.mystery_events")
  local MysteryGift = require("src.core.game3.mystery_gift")
  local Pal = require("src.core.game3.pal_fade")
  local version = require("src.core.GameVersion").get()
  local session = { version = version, bag = require("src.core.game3.bag").new(), party = {}, flags = {}, vars = {} }
  MysteryGift.fetchOnline = function() return { stub = true } end
  MysteryGift.cancelOnline = function() end
  MysteryGift.pollOnline = function()
    local events = {}
    for i, label in ipairs(LABELS) do events[i] = { label = label, bytes = "" } end
    return "ok", { events = events, news = {} }
  end
  local newEvents = Events.new
  Events.new = function(opts)
    opts.session, opts.writeSave = session, function() return true end
    return newEvents(opts)
  end
  local info = { name = "MAY", gender = 1, hours = 1, minutes = 2, badges = 0, dexCount = 1,
    mysteryEvents = true, frameType = 0 }
  local menu = Menu.new({ hasContinue = true, continueInfo = info, menuType = Menu.TYPE.HAS_MYSTERY_EVENT })
  menu.pal, menu.state = Pal.new(), "input"
  local drawErr
  local origDraw = Boot.draw
  Boot.draw = function()
    local ok, err = pcall(function() menu:draw() end)
    if not ok and not drawErr then drawErr = tostring(err) end
  end
  local function step(key)
    local inp = { new = {}, held = {} }
    if key then inp.new[key] = true end
    if menu.state == "events" then menu.events:frame(inp) else menu:frame(inp) end
    U.wait(1)
  end
  local target
  for i, item in ipairs(menu.items) do if item == "MYSTERY_EVENTS" then target = i end end
  check(target ~= nil, "main menu lists MYSTERY EVENTS")
  while menu.cursor < (target or 1) do
    menu:frame({ new = { down = true }, held = {} }); menu.state = "input"; U.wait(1)
  end
  U.shot(game, DIR .. "/3201_00_main_menu_mystery_events.png")
  step("a")
  for _ = 1, 120 do
    if menu.state == "events" then break end
    step()
  end
  check(menu.state == "events", "A on MYSTERY EVENTS opens the screen")
  local ev = menu.events
  for _ = 1, 2000 do
    if not ev or ev.state == "list" or ev.state == "result_print" then break end
    step(ev.printer and ev.printer:isActive() and "a" or nil)
  end
  check(ev and ev.state == "list", "the event list is up, state=" .. tostring(ev and ev.state))
  U.wait(4)
  U.shot(game, DIR .. "/3201_01_list_cursor_first_row.png")
  check(drawErr == nil, "list draws without error: " .. tostring(drawErr))
  for _ = 1, 4 do step("down") end
  U.wait(4)
  U.shot(game, DIR .. "/3201_02_list_cursor_scrolled.png")
  check(ev and ev.cursor == 5 and ev.scroll == 1, "cursor scrolls the list, cursor=" .. tostring(ev and ev.cursor))
  check(drawErr == nil, "scrolled list draws without error: " .. tostring(drawErr))
  step("b")
  Boot.draw = origDraw
  Events.new = newEvents
end

return function(game)
  for _ = 1, 900 do
    if game.phase == "boot" and game.boot then break end
    U.wait(1)
  end
  if not check(game.boot ~= nil, "boot reached") then return finish() end
  local ok, err = xpcall(function() run(game) end, debug.traceback)
  if not ok then check(false, "driver error: " .. tostring(err)) end
  finish()
end
