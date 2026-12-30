-- The Global Terminal's GTS in Black, from the counter's script to a trade.
-- Run in an isolated black-test-* identity with a shot folder. GTS_AWAY=1 has
-- no server, and GTS_ONE=1 shows one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^%a+%-test%-"), "black_gts must run in a test profile")
  local Link = require("src.core.game5.global.Link")
  local Storage = require("src.core.game5.Storage")
  local dir = os.getenv("POKEPORT_SHOT_DIR")
  local g = love.graphics
  local failed = false
  local function check(ok, what)
    print((ok and "PASS " or "FAIL ") .. what)
    failed = failed or not ok
  end

  local offers = {}
  local server = require("tests.gen4.support.gts").new(offers)
  server.wait, server.away = 3, os.getenv("GTS_AWAY") ~= nil
  Link.transport = server.transport
  if (game.dualScreen or false) ~= not os.getenv("GTS_ONE") then game:keypressed("f6") game:keyreleased("f6") end

  local p = require("src.core.game5.Profile").new(game.version)
  p.name, p.stage, p.starter, p.postgame = "Hilbert", 65, 495, true
  p.map, p.x, p.y, p.dir = "zone:41", 10, 5, "up"
  p.flags[0x73] = true
  p.party = {}
  for i, id in ipairs({ 495, 16, 532, 25 }) do p.party[i] = game.battle:mon(id, 20) end
  p.party[2].nickname = "COO"
  p.boxes[1] = {}
  for i = 1, 9 do p.boxes[1][i * 2] = game.battle:mon(500 + i * 3, 10 + i) end
  for id = 1, 649 do p.seen[tostring(id)] = true end
  game.player, game.continue = p, nil
  game:scene("field")
  game.audio.fanfarePlaying = function() return false end
  local real = game.battle:mon(533, 25)
  real.otName, real.otId, real.otGender = "KAZ", 4, 0
  offers[1] = { id = "one", record = require("src.online.global.Cargo").new(5, game):pack(real),
    mon = { species = 533, level = 25, gender = 1, form = 0, nickname = "ROCKY", ot = "KAZ", item = 233, shiny = false, pid = 5 },
    wanted = { species = 16, gender = 0, min = 10, max = 100 }, trainer = { name = "KAZ", gender = 0, version = "black" } }
  offers[1].record.nickname = "ROCKY"
  for i = 2, 7 do
    offers[i] = { id = "n" .. i, mon = { species = 494 + 9 * i, level = 10 * i, gender = i % 2 + 1, form = 0, ot = "RIN", item = 0, pid = i },
      wanted = { species = 500 + i, gender = i % 3, min = 1, max = 100 }, trainer = { name = "RIN", gender = i % 2, version = "black" } }
  end

  local function shot(name)
    if not dir then return end
    game:draw()
    local both = g.newCanvas(256, 384, { dpiscale = 1 })
    g.push("all") g.reset() g.setCanvas(both)
    g.draw(game.canvas, 0, 0, 0, .5, .5)
    if game.dualScreen then g.draw(game.bottom, 0, 192, 0, .5, .5) end
    g.pop()
    local f = assert(io.open(dir .. "/" .. name .. ".png", "wb"))
    f:write(both:newImageData():encode("png"):getString())
    f:close()
  end

  game:event(function() local ran, why = require("src.core.game5.script.Script").run(game, game.field:zone("zone:41"), 10105, { script = 10105, id = 3 })
    if not ran then print("script", why) end end)
  local app
  for _ = 1, 4000 do
    if game.global then app = game.global break end
    if game.mode == "dialogue" or game.mode == "confirm" then game:press("a")
    elseif game.mode == "services" then
      local pick
      for i, row in ipairs(game.service.rows or {}) do
        if row == "Yes" or row == "Global Trade" or row == "GTS" or row == "Trade" then pick = i end
      end
      if pick then game.service.index = pick end
      game:press(pick and "a" or "b")
    end
    game:step(1 / 60)
    if not game.script then break end
  end
  check(app ~= nil, "the counter opens the GTS")
  if not app then
    print(game.mode, game.page)
    return love.event.quit(1)
  end
  local poll, asked = app.poll, -9
  app.poll = function(self)
    asked = self.tick
    return poll(self)
  end
  local function step(n) for _ = 1, n or 1 do if not app.closed then app:step(1 / 30) end end end
  local function settle(limit)
    for _ = 1, limit or 4000 do
      step()
      if app.closed or app.tick - asked <= 1 then return true end
    end
    check(false, "it stops somewhere")
  end
  local function press(key)
    app:keypressed(key)
    step(2)
    settle()
  end

  step(40)
  shot("01_enter")
  settle()
  if server.away then
    shot("02_away")
    for _ = 1, 6 do if not app.closed then press("z") end end
    for _ = 1, 600 do step() end
    check(app.closed == true, "without a server the counter lets the player go")
    love.event.quit(failed and 1 or 0)
    return
  end
  shot("02_main")
  press("z")
  shot("03_pick")
  press("right")
  press("z")
  shot("04_what")
  press("z")
  shot("05_summary")
  press("z")
  press("z")
  press("down")
  press("z")
  shot("06_groups")
  press("z")
  shot("07_letters")
  press("z")
  shot("08_species")
  press("z")
  shot("09_gender")
  if app.selector then press("z") end
  shot("10_level")
  if app.selector then press("z") end
  shot("11_sure")
  press("z")
  check(app.gts:holding() ~= nil and #p.party == 3, "a Pokémon is left at the GTS")
  shot("12_left")
  press("z")
  shot("13_held")
  press("z")
  press("z")
  shot("14_back")
  while app.words and app.words.waits do press("z") end
  check(app.gts:holding() == nil and #p.party == 4, "it comes back")
  press("down")
  press("z")
  shot("15_search")
  press("z")
  press("z")
  press("z")
  press("z")
  shot("16_chosen")
  press("right")
  press("down")
  press("z")
  shot("17_found")
  app:pointer(200, 30)
  step(2)
  settle()
  shot("18_result")
  press("right")
  shot("19_next")
  press("left")
  press("z")
  press("z")
  shot("20_give")
  press("z")
  press("down")
  app:keypressed("z")
  local n = 0
  for i = 1, 3000 do
    step()
    if app.scene and app.scene.lower == app.stage and i % 45 == 0 and n < 12 then
      n = n + 1
      shot(("21_film%02d"):format(n))
    end
    if app.words and app.words.waits then app:keypressed("z") end
    if not (app.scene and app.scene.lower == app.stage) and n > 0 then break end
  end
  settle()
  shot("22_after")
  local got
  for _, mon in ipairs(p.party) do got = got or mon.nickname == "ROCKY" and mon end
  check(got ~= nil, "the trade arrives")
  check(got and got.id == 534, "and evolves from being traded")
  for _ = 1, 8 do if app.words and app.words.waits then press("z") end end
  press("x")
  press("z")
  for _ = 1, 900 do step() end
  check(app.closed == true, "it closes")
  for _ = 1, 600 do
    if game.mode == "dialogue" or game.mode == "confirm" then game:press("a") end
    if game.mode == "services" then game:press("b") end
    game:step(1 / 60)
    if not game.script then break end
  end
  check(not game.script and game.mode == "field", "and the counter's script ends")
  shot("23_field")
  love.event.quit(failed and 1 or 0)
end
