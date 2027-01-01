-- #3234: opening the PokeNav map must leave options.lua readable.
-- Run twice on one POKEPORT_IDENTITY:
--   OPTIONS_STEP=map    changes settings, opens the map, writes options.lua
--   OPTIONS_STEP=after  a fresh launch; the settings must still be there
local U = require("tests.drivers.util")
local DIR = os.getenv("POKEPORT_SHOT_DIR") or "/tmp/em_options_nesting_3234"
local STEP = os.getenv("OPTIONS_STEP") or "map"

local failures = 0
local function result(ok, label)
  print((ok and "PASS " or "FAIL ") .. label)
  if not ok then failures = failures + 1 end
  return ok
end

local function finish()
  print((failures == 0 and "PASS" or "FAIL") .. " options_nesting_3234 " .. STEP .. " failures=" .. failures)
  love.event.quit(failures == 0 and 0 or 1)
  U.wait(10)
end

local function checkFile(label)
  local SaveData = require("src.core.SaveData")
  local body = SaveData.persistenceFs(nil).read("options.lua") or ""
  local Serializer = require("src.core.SaveSerializer")
  local data, err = Serializer.decode(body)
  local levels, block = 0, (Serializer.decode(body, { maxDepth = math.huge }) or {}).emerald
  while type(block) == "table" do levels, block = levels + 1, block.emerald end
  print(("INFO %s: options.lua is %d bytes, emerald nested %d deep, reader says %s")
    :format(label, #body, levels, data and "ok" or tostring(err)))
  return data, levels
end

-- opens each OPTION page that shows a changed setting and captures it
local function shootOptions(game, session, name)
  require("src.ui.game3.screens").get("option", session).show({ session = session, game = game })
  U.wait(60)
  local Menu = require("src.ui.game3.rse.option_menu")
  for _, group in ipairs({ "speed", "video", "graphics", "battle" }) do
    local page = Menu._st.pages[1]
    for i, row in ipairs(page.rows) do
      if row.id == "group." .. group then
        while page.index ~= i do U.tap(game, "down") U.wait(6) end
      end
    end
    U.tap(game, "a")
    U.wait(10)
    U.still(game, DIR .. "/" .. name .. "_" .. group .. ".png")
    U.tap(game, "b")
    U.wait(10)
  end
  U.tap(game, "b")
  U.wait(60)
end

return function(game)
  for _ = 1, 900 do
    if game.phase == "boot" and game.boot then break end
    U.wait(1)
  end
  if STEP == "after" then checkFile("at launch") end
  game:_handleBootAction({ action = "new_game", name = "BRENDAN", gender = 0 })
  U.wait(240)

  local Runtime = require("src.core.game3.runtime")
  local Options = require("src.core.game3.options")
  local Screens = require("src.ui.game3.screens")
  local session = Runtime.getSession()
  if not result(session ~= nil, "new game reached the field") then return finish() end

  if STEP == "after" then
    result(game.options.videoMode == "borderless", "video mode kept (" .. tostring(game.options.videoMode) .. ")")
    result((game.options.mods or {}).example_mod == false, "disabled mod still disabled ("
      .. tostring((game.options.mods or {}).example_mod) .. ")")
    result(Options.textSpeed(session) == 2, "text speed FAST kept (" .. Options.textSpeed(session) .. ")")
    result(Options.battleStyle(session) == "set", "battle style SET kept (" .. Options.battleStyle(session) .. ")")
    result(Options.frameType(session) == 6, "frame 7 kept (" .. Options.frameType(session) + 1 .. ")")
    shootOptions(game, session, "options_after_restart")
    return finish()
  end

  game.options.videoMode = "borderless"
  game.options.mods = game.options.mods or {}
  game.options.mods.example_mod = false
  Options.set(session, "textSpeed", 2)
  Options.set(session, "battleStyle", 1)
  Options.set(session, "frameType", 6)
  game:writeOptions()
  checkFile("before the map")
  shootOptions(game, session, "options_before_map")

  local Space = require("src.core.game3.scripting.space")
  local C = require("src.core.game3.constants").of("emerald")
  require("src.core.game3.scripting.flags").setFlag(Space.store, nil, C:require("flags", "FLAG_SYS_POKENAV_GET"), true)
  local Map = require("src.core.game3.map")
  local route
  for id in pairs(game.data.maps) do if id:sub(-9) == "_ROUTE104" then route = id end end
  Map.load(Runtime._mod, game, route, { x = 10, y = 10, facing = "down" })
  U.wait(90)
  session = Runtime.getSession()

  local Pokenav = Screens.get("pokenav", session)
  Pokenav.show({ session = session, game = game })
  local function onMenu(id)
    for _ = 1, 900 do
      local s = Pokenav.active()
      if s and s.phase == "menu" and s.menuId == id and not s:busy(s.screenTask) and not s:busy(s.loopTask) then
        return true
      end
      U.wait(1)
    end
    return false
  end
  result(onMenu("main_menu"), "PokeNav opens")
  U.tap(game, "a")
  result(onMenu("region_map"), "HOENN MAP opens")
  U.wait(300)
  U.still(game, DIR .. "/pokenav_map.png")
  U.tap(game, "b")
  U.wait(120)
  U.tap(game, "b")
  for _ = 1, 300 do if not Pokenav.isOpen() then break end U.wait(1) end
  result(not Pokenav.isOpen(), "PokeNav closes")

  game.options.speedOverworld = 2
  game:writeOptions()
  local data, levels = checkFile("after the map")
  result(data ~= nil, "options.lua can be read")
  result(levels == 1, "options.lua holds one emerald table (" .. levels .. ")")
  finish()
end
