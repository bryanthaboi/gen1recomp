return function(game)
  local gen = require("src.core.GameVersion").generation()
  local dir = assert(os.getenv("POKEPORT_SHOT_DIR"), "pass a shot folder")
  local only, movie = os.getenv("TILT_PLACE"), os.getenv("TILT_MOVIE")
  local Tilt, Zoom = require("src.render.Tilt"), require("src.render.Zoom")
  local failed = 0
  local function check(ok, name)
    if not ok then failed = failed + 1 end
    print((ok and "PASS " or "FAIL ") .. gen .. " " .. name)
  end
  local date = os.date
  os.date = function(format, time)
    if format == "*t" and not time then
      return { year = 2026, month = 5, day = 12, hour = 12, min = 0, sec = 0, wday = 3, yday = 132, isdst = false }
    end
    return date(format, time)
  end
  math.randomseed(1)
  local U = dofile("tests/drivers/util.lua")
  local options = gen == 5 and game.host or game.options
  local zoomKey = require("src.core.ds.Zoom").key()
  options.pipelines, options.tilt, options[zoomKey], options.performance = {}, 0, 0, "high"
  local places, place, free
  if gen == 4 then
    local Profile = require("src.core.game4.Profile")
    game.title = nil
    options.dualScreen = false
    game:applyOptions(options)
    places = { town = { 60, 694, 398 }, lab = { 61, 7, 10 }, rain = { 60, 694, 398, 2 },
      cave = { 60, 694, 398, 11 }, fog = { 60, 694, 398, 10 } }
    local weather, sky = game.world.weather, nil
    function game.world:weather(map) return sky or weather(self, map) end
    function place(at)
      local p = Profile.new(0, "Ethan")
      p.map, p.x, p.z, p.dir = at[1], at[2], at[3], "down"
      p.starter, p.level, p.delivered, p.eggReturned = 155, 10, true, true
      p.party = { { species = 155, level = 50, moves = { 33 }, pp = { ["33"] = 35 } } }
      require("src.core.game4.battle.Roster").prepare(game.cart, p)
      game.player, game.battle, sky = p, nil, at[4]
      game:place()
      game.fade, game.areaTimer = nil, 0
    end
    function free() game.events.thread, game.dialog, game.motion = nil, nil, nil end
  else
    game.opening = nil
    if game.dualScreen then game:toggleScreens(true) end
    places = { town = { "town", 786, 740 }, lab = { "lab", 6, 8 }, gym = { "zone:121" }, rail = { "zone:249", 7, 0, 13 } }
    function place(at)
      local zone = game.field:zone(at[1])
      local warp = zone and zone.warps and zone.warps[1]
      local p = game.player
      p.map, p.x, p.y, p.dir = at[1], at[2] or warp and warp.x or 10, at[3] or warp and warp.y or 10, "down"
      p.gender, p.name, p.stage, p.rail = "boy", "Hilbert", 4, at[4]
      game.fresh, game.banner, game.season = nil, nil, 1
      game.background, game.mode, game.script = "field", "field", nil
    end
    function free() game.mode, game.script = "field", nil end
  end
  for name, at in (os.getenv("TILT_MORE") or ""):gmatch("(%w+)=([^;]+)") do
    local spot = {}
    for part in at:gmatch("[^,]+") do spot[#spot + 1] = tonumber(part) or part end
    places[name] = spot
  end
  local function shot(name)
    game.shortcutHint, game.hint, game.toastTimer = nil, nil, 0
    assert(U.still(game, dir .. "/" .. gen .. "_" .. name .. ".png"), "no picture")
  end
  local function settle() for _ = 1, 40 do coroutine.yield() end end
  local names = {}
  for name in pairs(places) do if not only or only == name then names[#names + 1] = name end end
  table.sort(names)
  local zoom = tonumber(os.getenv("TILT_ZOOM") or 0)
  for _, name in ipairs(names) do
    place(places[name])
    settle()
    free()
    for _ = 1, math.abs(zoom) do game:keypressed(zoom < 0 and "-" or "=") free() end
    check(options[zoomKey] == zoom, name .. " zoom " .. Zoom.offsetLabel(options[zoomKey]))
    for level = 0, 3 do
      check(Tilt.level == level and (options.tilt or 0) == level, name .. " tilt " .. Tilt.levelLabel())
      if movie then
        for frame = 1, 30 do
          coroutine.yield()
          coroutine.yield()
          shot(("%s_movie_%d_%02d"):format(name, level, frame))
          if frame == 6 then free() game:keypressed("3") end
        end
      else
        settle()
        shot(name .. "_" .. Tilt.levelLabel() .. (zoom ~= 0 and "_" .. Zoom.offsetLabel(zoom) or ""))
        free()
        game:keypressed("3")
      end
      settle()
    end
    check(Tilt.level == 0 and Tilt.angle == 0, name .. " wraps to off")
    while options[zoomKey] ~= 0 do free() game:keypressed(zoom < 0 and "=" or "-") end
  end
  love.event.quit(failed == 0 and 0 or 1)
end
