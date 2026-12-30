return function(game)
  local fs = love.filesystem
  local gen = require("src.core.GameVersion").generation()
  local dir = assert(os.getenv("POKEPORT_SHOT_DIR"), "pass a shot folder")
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
  if love.math then love.math.setRandomSeed(1) end
  local options = gen == 5 and game.host or game.options
  options.pipelines = {}

  local U = dofile("tests/drivers/util.lua")
  local function shot(name)
    local path = dir .. "/" .. gen .. "_" .. name .. ".png"
    assert(U.still(game, path), "no picture")
    local f = assert(io.open(path, "rb"))
    local image = love.image.newImageData(love.data.newByteData(f:read("*a")))
    f:close()
    local pixels = love.data.encode("string", "hex", love.data.hash("sha1", image:getString()))
    print("SHOT", gen, name, pixels)
    return pixels
  end

  local places, place
  if gen == 4 then
    local Profile = require("src.core.game4.Profile")
    game.title = nil
    game.world.random = function() return 100 end
    game.options.zoom = 0
    places = { town = { 60, 694, 398 }, lab = { 61, 7, 10 }, rain = { 60, 694, 398, weather = 2 },
      wipe = { 60, 694, 398, battle = 380 }, trainer = { 60, 694, 398, trainer = 2 } }
    local Trainer = require("src.core.game4.battle.Trainer")
    local function challenge(class)
      for id = 1, 736 do
        local ok, trainer = pcall(Trainer.load, game.cart, game.player, id)
        if ok and trainer.class == class and not trainer.double then
          game:challenge("trainer", id, function() end)
          break
        end
      end
      local intro = require("src.core.game4.battle.Intro").new(game, game.battle)
      game.battle.transition = intro
      for _ = 1, 120 do
        game:update(1 / 30)
        game:draw()
        if (intro.closer or 0) < -100 then return end
      end
      error("the camera never closed in")
    end
    local weather = game.world.weather
    local sky
    function game.world:weather(map) return sky or weather(self, map) end
    function place(name)
      local at = places[name]
      local p = Profile.new(0, "Ethan")
      p.map, p.x, p.z, p.dir = at[1], at[2], at[3], "down"
      p.starter, p.level, p.delivered, p.eggReturned = 155, 10, true, true
      p.party = { { species = 155, level = 50, moves = { 33 }, pp = { ["33"] = 35 } } }
      require("src.core.game4.battle.Roster").prepare(game.cart, p)
      game.paused, game.player, game.battle = false, p, nil
      game:place()
      game.fade, game.areaTimer, game.time = nil, 0, 100
      sky = at.weather
      game:update(1 / 60)
      for _, o in ipairs(game.world:objects(p.map)) do o.emote = 1 end
      if at.battle then
        math.randomseed(1)
        game:startBattle(at.battle, 45, function() end)
        for _ = 1, 50 do
          game:update(1 / 30)
          game:draw()
        end
        assert(game.battle.transition, "the wipe is over")
      end
      if at.trainer then challenge(at.trainer) end
      game.time, game.paused = 100, true
    end
  else
    game.opening = nil
    places = { town = { "town", 786, 740 }, lab = { "lab", 6, 8 }, gym = { "zone:121" },
      rain = { "town", 786, 740, weather = 2 }, rail = { "zone:249", 7, 0, rail = 13 },
      wipe = { "town", 786, 740, battle = true } }
    local cast = game.field.cast
    function game.field:cast(...)
      local list = cast(self, ...)
      if list[1] then list[1].icon, list[1].iconHeight = 0, 22 end
      return list
    end
    game.field.extras = { ["zone:249"] = { { id = 90, x = 4, y = 0, rail = 13, dir = "down", texture = 9, lift = 0 },
      { id = 91, x = 5, y = 2, rail = 13, dir = "left", texture = 9, lift = 0 } } }
    local standIn
    local Encounter = require("src.core.game5.Encounter")
    function place(name)
      local at = places[name]
      local zone = game.field:zone(at[1])
      local warp = zone and zone.warps and zone.warps[1]
      local p = game.player
      p.map, p.x, p.y, p.dir = at[1], at[2] or warp and warp.x or 10, at[3] or warp and warp.y or 10, "down"
      p.gender, p.name, p.stage = "boy", "Hilbert", 4
      game.paused = false
      game.fresh = nil
      game.background, game.mode, game.script = "field", "field", nil
      game.time, game.banner = 100, nil
      game.season, p.rail = 1, at.rail
      game.weather = at.weather and { map = p.map, id = at.weather, instant = true } or nil
      math.randomseed(1)
      local View = require("src.core.game5.field.WeatherView")
      game.field.weather, game.field.weatherMap = nil, nil
      local ok = pcall(function() for _ = 1, 30 do View.update(game, 1 / 30) end end)
      if not ok and not standIn then
        print("[skip] this import has no weather data, a stand-in proves the layer")
        standIn = View.draw
        function View.draw(...)
          if game.player.map ~= "town" or not game.weather then return end
          love.graphics.push("all")
          love.graphics.setColor(0.2, 0.3, 0.9, 0.4)
          for x = 0, 240, 24 do love.graphics.rectangle("fill", x, 0, 6, 192) end
          love.graphics.pop()
        end
      end
      if standIn then game.field.weather = nil end
      if game.encounter then Encounter.release(game.encounter) end
      game.encounter = nil
      if at.battle then
        game.encounter = Encounter.new(game, 0)
        game.encounter.started, game.mode = game.time - 90 / 60, "encounter"
      end
      game.paused = true
    end
  end

  local names = {}
  for name in pairs(places) do names[#names + 1] = name end
  table.sort(names)
  local plain = {}
  for _, dual in ipairs({ false, true }) do
    game.paused = false
    if game.dualScreen ~= dual then game:keypressed("f6") end
    for _, name in ipairs(names) do
      place(name)
      plain[name .. (dual and "2" or "")] = shot("plain_" .. name .. (dual and "_dual" or ""))
    end
  end
  if game.dualScreen then game.paused = false game:keypressed("f6") end
  if os.getenv("LAYERS_PLAIN") then return love.event.quit(0) end

  fs.createDirectory("mods/ds_layers")
  for _, file in ipairs({ "manifest.json", "main.lua" }) do
    local f = assert(io.open("tests/support/ds_layers/" .. file, "rb"))
    assert(fs.write("mods/ds_layers/" .. file, f:read("*a")))
    f:close()
  end
  require("src.mods.DSHost").start(game, require("src.core.GameVersion").get())
  local out = game.mods and game.mods.exports.ds_layers
  check(out ~= nil, "the test mod loads")
  if not out then return love.event.quit(1) end
  local Pipelines = require("src.render.Pipelines")
  local town = "town"
  local function press(key)
    local paused = game.paused
    game.paused = false
    game:keypressed(key)
    game.paused = paused
  end
  local function level(id, n)
    Pipelines.setLevel("ds_layers:" .. id, n)
  end
  local function agree()
    local g, ctx = love.graphics, out.ctx
    local canvas = g.newCanvas(512, 384, { dpiscale = 1 })
    g.push("all")
    g.reset()
    g.setCanvas(canvas)
    out.people(ctx, 1)
    g.pop()
    local ours, theirs = canvas:newImageData(), ctx.renderer.uprightCanvas:newImageData()
    local all, hit, wide = 0, 0, 0
    for y = 2, 381 do
      for x = 2, 509 do
        local _, _, _, alpha = theirs:getPixel(x, y)
        if alpha > 0.9 then
          all = all + 1
          if math.abs(x - 256) > 48 then wide = wide + 1 end
          local found
          for oy = -2, 2, 2 do
            for ox = -2, 2, 2 do
              local _, _, _, a = ours:getPixel(x + ox, y + oy)
              found = found or a > 0.9
            end
          end
          if found then hit = hit + 1 end
        end
      end
    end
    print("PEOPLE", gen, all, hit, wide)
    return all > 0 and hit / all > 0.97
  end
  place(town)
  check(shot("mod_off") == plain[town], "every layer off is pixel identical")
  check(not out.calls.old and not out.calls.drawWorld, "a drawWorld without the flag stays inert")
  local ticks = out.calls.update or 0
  game.paused = false
  game:update(1 / 60)
  check(out.calls.update == ticks + 1 and out.level == 0, "update ticks once a frame")
  place(town)
  press("f8")
  check(Pipelines.level("ds_layers:world") == 1 and options.pipelines["ds_layers:world"] == 1,
    "the hotkey steps the ladder and saves it")
  local first = shot("engine_actors")
  local ctx = out.ctx
  check(first ~= plain[town] and ctx and ctx.actorMode == "engine", "drawWorld replaces the field")
  check(ctx and ctx.generation == gen and ctx.claimed and not ctx.transition, "ctx says which frame it is")
  check(ctx and #ctx.actors > 0, "ctx.actors lists people")
  check(out.override ~= nil, "render.compose sees the override")
  if gen == 4 then
    local ok = true
    for _, a in ipairs(ctx.actors) do
      local x, y = game.scene:project(a.x, a.y, a.z)
      local px, py = ctx.project(a.x, a.y, a.z)
      ok = ok and math.abs(x - px) < 1e-6 and math.abs(y - py) < 1e-6
    end
    check(ok, "ctx.project matches the game's camera")
  end
  press("f8")
  check(shot("mod_actors") ~= first and out.ctx.actorMode == "mod", "the mod can draw the people")
  press("f6")
  check(game.dualScreen and shot("dual") ~= plain[town .. "2"] and out.ctx.bottomCanvas == game.bottom,
    "both screens on, the mod still draws the field")
  press("f6")
  out.size = 0.5
  shot("half_size")
  out.size, out.tint = nil, true
  check(shot("world_present") ~= first and out.calls.worldPresent > 0, "worldPresent grades the world")
  out.tint, out.stage = nil, "decline"
  check(shot("declined") == plain[town], "a declined frame is the game's own")
  out.stage, out.available = "world", false
  check(shot("unavailable") == plain[town], "so is one while the pipeline is not available")
  out.available, out.stage = nil, "throw"
  check(shot("retired") == plain[town] and not Pipelines.eligible("ds_layers:world"), "an error retires the pipeline")
  out.stage = "world"
  Pipelines.applyOptions({ pipelines = { ["ds_layers:world"] = 1 } })
  local rows = {}
  local page
  if gen == 4 then page = require("src.core.game4.Recomp").new(game)
  else page = require("src.core.ds.Recomp").new(game, options, { generation = 5 }) end
  for _, row in ipairs(page:top().view) do rows[row.id] = row end
  local row = rows["pipeline:ds_layers:world"]
  check(row and row.value() == "ENGINE", "the options list has a row for it")
  check(rows["pipeline:ds_layers:screen"] and not rows["pipeline:ds_layers:old"], "and none for an inert one")
  options.tilt = 3
  row.step(page:top().game, 1)
  check(row.value() == "MOD" and options.pipelines["ds_layers:world"] == 2 and options.tilt == 3,
    "its row saves the level and leaves Tilt alone")
  level("world", 1)
  for _, name in ipairs(names) do
    if name ~= town then
      place(name)
      check(shot("engine_" .. name) ~= plain[name], name .. " is claimed")
      check(out.ctx.transition == (name == "wipe" or name == "trainer"), name .. " knows whether a battle is starting")
      check(agree(), name .. " projects people where the game draws them")
      level("world", 2)
      place(name)
      check(shot("mod_" .. name) ~= plain[name] and out.ctx.actorMode == "mod", name .. " lets the mod draw them")
      level("world", 1)
    end
  end
  place(town)
  level("world", 0)
  level("owner", 1)
  local blank = require("src.mods.DSPipelines").blankFrames
  local black = shot("owner_blank")
  check(black ~= plain[town] and require("src.mods.DSPipelines").blankFrames > blank, "ownsField never shows the game's map")
  level("owner", 0)
  level("screen", 1)
  check(shot("present") ~= plain[town] and out.present.generation == gen, "present grades the whole window")
  level("screen", 0)
  check(shot("all_off") == plain[town], "switching everything off restores the game")
  require("src.mods.DSHost").close(game)
  check(shot("closed") == plain[town] and Pipelines.worldPipeline() == nil, "closing the session drops the pipelines")
  love.event.quit(failed == 0 and 0 or 1)
end
