-- LAYOUT_SIZE=844x390, LAYOUT_AT, LAYOUT_ZOOM, LAYOUT_TILT, LAYOUT_DUAL=1, LAYOUT_PLAIN=1 for no layer,
-- LAYOUT_HIGH=0, LAYOUT_COLORS, LAYOUT_SHADER.
return function(game)
  local gen = require("src.core.GameVersion").generation()
  local dir = assert(os.getenv("POKEPORT_SHOT_DIR"), "pass a shot folder")
  local U = dofile("tests/drivers/util.lua")
  local options = gen == 5 and game.host or game.options
  local date = os.date
  os.date = function(format, time)
    if format == "*t" and not time then
      return { year = 2026, month = 5, day = 12, hour = 12, min = 0, sec = 0, wday = 3, yday = 132, isdst = false }
    end
    return date(format, time)
  end
  local w, h = (os.getenv("LAYOUT_SIZE") or "1280x720"):match("(%d+)x(%d+)")
  love.window.updateMode(tonumber(w), tonumber(h), { resizable = true, minwidth = 1, minheight = 1 })
  options.pipelines, options.performance = {}, "high"
  options.dualScreen = os.getenv("LAYOUT_DUAL") == "1"
  options.game5 = { dualScreen = options.dualScreen }
  game.dualScreen = options.dualScreen
  options.highResModels = os.getenv("LAYOUT_HIGH") ~= "0"
  if os.getenv("LAYOUT_COLORS") then require("src.core.ds.Colors").set(options, os.getenv("LAYOUT_COLORS"), gen) end
  options.shaderfx, options.shaderfxSecondary = os.getenv("LAYOUT_SHADER"), nil
  options.tilt = tonumber(os.getenv("LAYOUT_TILT") or 0)
  options[require("src.core.ds.Zoom").key()] = tonumber(os.getenv("LAYOUT_ZOOM") or 0)
  game.flat = os.getenv("LAYOUT_PLAIN") == "1" or nil
  local at = {}
  for part in (os.getenv("LAYOUT_AT") or (gen == 4 and "60,694,398" or "town,786,740")):gmatch("[^,]+") do
    at[#at + 1] = tonumber(part) or part
  end
  if gen == 4 then
    local p = require("src.core.game4.Profile").new(0, "Ethan")
    p.map, p.x, p.z, p.dir = at[1], at[2], at[3], "down"
    p.starter, p.level, p.delivered, p.eggReturned = 155, 10, true, true
    p.party = { { species = 155, level = 50, moves = { 33 }, pp = { ["33"] = 35 } } }
    require("src.core.game4.battle.Roster").prepare(game.cart, p)
    game.title, game.player, game.battle = nil, p, nil
    game:applyOptions(options)
    game:place()
    game.fade, game.areaTimer = nil, 0
  else
    local p = game.player
    game.opening = nil
    p.map, p.x, p.y, p.dir, p.gender, p.name, p.stage = at[1], at[2], at[3], "down", "boy", "Hilbert", 4
    game.fresh, game.banner, game.season = nil, nil, 1
    game.background, game.mode, game.script = "field", "field", nil
    game:applyDisplay()
  end
  local tag = os.getenv("LAYOUT_TAG") or "layout"
  local function shot(name)
    assert(U.still(game, ("%s/%d_%s_%s.png"):format(dir, gen, tag, name)), "no picture")
  end
  local function settle(n)
    for _ = 1, n do
      if gen == 4 then game.events.thread, game.dialog, game.motion = nil, nil, nil
      else game.mode, game.script = "field", nil end
      game.shortcutHint, game.hint, game.toastTimer = nil, nil, 0
      coroutine.yield()
    end
  end
  settle(20)
  shot("field")
  local layer = game.layer
  print(("PASS layer %s"):format(layer and layer.width .. "x" .. layer.height .. " at " .. layer.modelDpi or "none"))
  if os.getenv("LAYOUT_MORE") == "1" then
    if gen == 4 then
      game.dialog, game.textTime, game.pages = "The field goes on\nbehind this text.", 99, {}
      coroutine.yield()
      shot("dialog")
      game.dialog = nil
      settle(2)
      game:action("escape")
    else game:press("start") end
    for _ = 1, 90 do coroutine.yield() end
    shot("menu")
  end
  love.event.quit(0)
end
