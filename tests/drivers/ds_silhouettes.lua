return function(game)
  local gen = require("src.core.GameVersion").generation()
  local dir = assert(os.getenv("POKEPORT_SHOT_DIR"), "pass a shot folder")
  local U = dofile("tests/drivers/util.lua")
  local date = os.date
  os.date = function(format, time)
    if format == "*t" and not time then
      return { year = 2026, month = 5, day = 12, hour = 12, min = 0, sec = 0, wday = 3, yday = 132, isdst = false }
    end
    return date(format, time)
  end
  math.randomseed(1)
  local options = gen == 5 and game.host or game.options
  options.pipelines, options.tilt, options.performance = {}, 0, "high"
  options[require("src.core.ds.Zoom").key()] = 0
  local spots = gen == 4 and {
    { "house", 60, 691, 402, { 689, 402 } }, { "trees", 60, 698, 402, { 700, 402 } }, { "open", 60, 694, 398 }, { "lab", 61, 7, 10 },
  } or {
    { "house", "town", 781, 743, { 783, 743 } }, { "open", "town", 786, 740 }, { "lab", "lab", 6, 8 },
  }
  for name, at in (os.getenv("SIL_MORE") or ""):gmatch("(%w+)=([^;]+)") do
    local v = {}
    for part in at:gmatch("[^,]+") do v[#v + 1] = tonumber(part) or part end
    spots[#spots + 1] = { name, v[1], v[2], v[3], v[4] and { v[4], v[5] }, v[6] }
  end
  local only = os.getenv("SIL_PLACE")
  local function place(at)
    if gen == 4 then
      local p = require("src.core.game4.Profile").new(0, "Ethan")
      p.map, p.x, p.z, p.dir = at[2], at[3], at[4], "down"
      p.starter, p.level, p.delivered, p.eggReturned = 155, 10, true, true
      p.party = { { species = 155, level = 50, moves = { 33 }, pp = { ["33"] = 35 } } }
      require("src.core.game4.battle.Roster").prepare(game.cart, p)
      p.travel = os.getenv("SIL_TRAVEL")
      game.title, game.player, game.battle = nil, p, nil
      game:place()
      game.fade, game.areaTimer = nil, 0
    else
      local p = game.player
      game.opening = nil
      p.map, p.x, p.y, p.dir, p.gender, p.name, p.stage = at[2], at[3], at[4], "down", "boy", "Hilbert", 4
      p.rail = at[6]
      if os.getenv("SIL_TRAVEL") == "surf" then
        if not p.services then require("src.core.game5.Services").visit(game) end
        p.services.surf = p.map
      end
      game.fresh, game.banner, game.season = nil, nil, 1
      game.background, game.mode, game.script = "field", "field", nil
    end
  end
  local function free()
    if gen == 4 then game.events.thread, game.dialog, game.motion = nil, nil, nil
    else game.mode, game.script = "field", nil end
  end
  local function move(to)
    local list = gen == 4 and game.world:objects(game.player.map) or game.field:actors(game.player)
    for _, a in ipairs(list) do
      if a.dir and not a.hidden and a.sprite ~= 0 then
        a.x, a.dir, a.movement, a.walk = to[1], "down", 0, nil
        a[gen == 4 and "z" or "y"] = to[2]
        a.floor = nil
        local as = tonumber(os.getenv("SIL_AS"))
        if as and gen == 4 then a.sprite = as elseif as then a.model, a.texture = as, game.field.models[as] end
        return true
      end
    end
  end
  local failed = 0
  for _, at in ipairs(spots) do
    if not only or only == at[1] then
      options.tilt = 0
      place(at)
      for _ = 1, 40 do coroutine.yield() end
      free()
      if at[5] and not move(at[5]) then failed = failed + 1 print("FAIL nobody to place at " .. at[1]) end
      for level = 0, 3 do
        for _ = 1, 40 do free() if at[5] then move(at[5]) end coroutine.yield() end
        game.shortcutHint, game.hint, game.toastTimer = nil, nil, 0
        assert(U.still(game, ("%s/%d_%s_%d.png"):format(dir, gen, at[1], level)), "no picture")
        print("PASS " .. gen .. " " .. at[1] .. " tilt " .. level)
        free()
        game:keypressed("3")
      end
    end
  end
  love.event.quit(failed == 0 and 0 or 1)
end
