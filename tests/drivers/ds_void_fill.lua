return function(game)
  local gen = require("src.core.GameVersion").generation()
  local dir = assert(os.getenv("POKEPORT_SHOT_DIR"), "pass a shot folder")
  local U = dofile("tests/drivers/util.lua")
  local VoidFill = require("src.core.ds.VoidFill")
  local options = gen == 5 and game.host or game.options
  local date = os.date
  os.date = function(format, time)
    if format == "*t" and not time then
      return { year = 2026, month = 5, day = 12, hour = 12, min = 0, sec = 0, wday = 3, yday = 132, isdst = false }
    end
    return date(format, time)
  end
  options.pipelines, options.performance, options.dualScreen = {}, "high", false
  options.tilt = tonumber(os.getenv("VOID_TILT") or 2)
  options[require("src.core.ds.Zoom").key()] = tonumber(os.getenv("VOID_ZOOM") or -2)
  local at = {}
  for part in (os.getenv("VOID_AT") or (gen == 4 and "60,694,398" or "town,786,740")):gmatch("[^,]+") do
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
  local function free()
    if gen == 4 then game.events.thread, game.dialog, game.motion = nil, nil, nil
    else game.mode, game.script = "field", nil end
  end
  local function shot(name)
    game.shortcutHint, game.hint, game.toastTimer = nil, nil, 0
    assert(U.still(game, ("%s/%d_%s.png"):format(dir, gen, name)), "no picture")
  end
  local tag = os.getenv("VOID_TAG") or "void"
  for _, mode in ipairs(VoidFill.MODES) do
    options[VoidFill.key()] = mode
    VoidFill.apply(options)
    local function around()
      if gen == 4 then return game.world:surroundings(game.player.map) end
      return game.field:surroundings(game.player, 1)
    end
    local frames = 0
    repeat
      for _ = 1, 10 do free() coroutine.yield() end
      frames = frames + 10
      local at = around()
      local want = at and (mode == "black" and "black" or at:border(gen == 4 and game.player.map or 389, mode).model)
    until at and at.borderKey == want and not at.borderFade or frames >= 3000
    if frames >= 3000 then print("FAIL " .. mode .. " never settled") love.event.quit(1) return end
    shot(tag .. "_" .. mode)
    print("PASS " .. gen .. " " .. mode)
  end
  love.event.quit(0)
end
