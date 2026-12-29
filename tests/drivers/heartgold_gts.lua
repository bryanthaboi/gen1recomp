-- The Global Terminal's GTS, from the counter to a trade. Run in an isolated
-- heartgold-test-* identity with a shot folder. GTS_URL=1 uses the server of
-- POKEPORT_SYNC_URL, else the one of the tests answers. GTS_AWAY=1 has none, and
-- GTS_ONE=1 shows one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_gts must run in a heartgold-test-* profile")
  local Link = require("src.core.game4.global.Link")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local dir = os.getenv("POKEPORT_SHOT_DIR")
  local g = love.graphics
  local failed = false
  local function check(ok, what)
    print((ok and "PASS " or "FAIL ") .. what)
    failed = failed or not ok
  end

  local offers = {}
  local server = require("tests.gen4.support.gts").new(offers)
  server.wait = 3
  if not os.getenv("GTS_URL") then Link.transport = server.transport end

  game.strict, game.title = true, nil
  local p = Profile.new(0, "Ethan")
  Profile.prepare(p)
  p.map, p.x, p.z, p.dir, p.starter = 207, 8, 5, "up", 155
  local function mon(species, more)
    local out = {species = species, level = 30, moves = {33, 45}, ivs = {9, 9, 9, 9, 9, 9}, pid = species * 7919}
    for k, v in pairs(more or {}) do out[k] = v end
    return out
  end
  p.party = {mon(155, {nickname = "EMBER"}), mon(64), mon(175, {egg = true, eggCycles = 5}), mon(25, {item = 17})}
  p.box = {}
  for i = 1, 9 do p.box[i] = mon(i * 11, {pcSlot = i * 2}) end
  for i = 1, 251 do p.seen[tostring(i)] = true end
  Roster.prepare(game.cart, p)
  for _, one in ipairs(p.party) do require("src.core.game4.Identity").prepare(game.cart, one) end
  game.player = p
  game:place()
  game.fade, game.areaTimer = nil, 0
  if game.events then game.events.thread = nil end
  offers[1] = {id = "one", record = mon(95, {level = 27, item = 233, ot = "KAZ", otId = 4, otGender = 0}),
    mon = {species = 95, level = 27, gender = 1, form = 0, nickname = "ROCKY", ot = "KAZ", item = 233, shiny = false, pid = 5},
    wanted = {species = 25, gender = 0, min = 10, max = 100}, trainer = {name = "KAZ", gender = 0, version = "heartgold"}}
  offers[1].record.nickname = "ROCKY"
  for i = 2, 7 do
    offers[i] = {id = "n" .. i, mon = {species = 90 + i, level = 10 * i, gender = i % 2 + 1, form = 0, ot = "RIN", item = 0, pid = i},
      wanted = {species = i, gender = i % 3, min = 1, max = 100}, trainer = {name = "RIN", gender = i % 2, version = "heartgold"}}
  end

  local function shot(name)
    if not dir then return end
    game:draw()
    local both = g.newCanvas(256, 384, {dpiscale = 1})
    g.push("all") g.reset() g.setCanvas(both)
    g.draw(game.canvas, 0, 0, 0, .5, .5)
    if game.dualScreen then g.draw(game.bottom, 0, 192, 0, .5, .5) end
    g.pop()
    local f = assert(io.open(dir .. "/" .. name .. ".png", "wb"))
    f:write(both:newImageData():encode("png"):getString())
    f:close()
  end
  if (game.dualScreen or false) ~= not os.getenv("GTS_ONE") then game:keypressed("f6") game:keyreleased("f6") end

  -- Music goes by the clock on the wall, which the driver is ahead of.
  if game.audio then game.audio.fanfarePlaying = function() return false end end
  local result
  local app = require("src.core.game4.gts.App").open(game, function(value) result = value end)
  local function step(n) for _ = 1, n or 1 do if not app.closed then app:update(1 / 60) end end end
  -- Whether it waits for somebody.
  local poll, asked = app.poll, -9
  app.poll = function(self)
    asked = self.tick
    return poll(self)
  end
  local function idle() return not app.detail and app.tick - asked <= 1 end
  local online = os.getenv("GTS_URL")
  local function settle(limit)
    for _ = 1, limit or 4000 do
      step()
      if online and app.busy then
        coroutine.yield()
        love.timer.sleep(.01)
      end
      if app.closed then return end
      if idle() then
        step(3)
        if idle() then return end
      end
    end
    error("the GTS doesn't get anywhere: " .. tostring(app.words and app.words.text))
  end
  local function press(...)
    for _, key in ipairs({...}) do
      app:keypressed(key)
      settle()
    end
  end

  if os.getenv("GTS_AWAY") then
    server.away = true
    settle()
    shot("30_away")
    check(app.words and app.words.waits, "it says that there is no connection")
    app:keypressed("z")
    for _ = 1, 2000 do step() if app.closed then break end end
    check(app.closed and #p.party == 4, "and leaves without touching the party")
    love.event.quit(failed and 1 or 0)
    while true do coroutine.yield() end
  end
  settle()
  shot("01_menu")
  check(app.scene and app.scene.rows and app.scene.rows[1] == 41, "the menu offers a deposit")
  press("z") shot("02_pick")
  press("right") press("z") shot("03_what")
  press("down", "z") shot("04_wanted")
  check(app.selector ~= nil, "the wanted Pokémon is asked for")
  press("z") shot("05_letters")
  press("z") shot("06_species")
  press("z") shot("07_gender")
  press("z") shot("08_level")
  press("z") shot("09_confirm")
  check(app.question ~= nil and app.scene.wanted.max == 100, "the conditions are repeated")
  press("z")
  shot("10_menu")
  local state = p.globalTerminal
  check(state.gts and state.gts.mon.species == 64 and #p.party == 3, "Kadabra is at the GTS and not in the party")
  press("z") shot("11_summary")
  press("z") press("z")
  shot("12_back")
  check(p.globalTerminal.gts == nil and #p.party == 4, "Kadabra is back")
  if app.words and app.words.waits then press("z") end

  press("down", "z") shot("13_search")
  press("z", "z", "z", "z") shot("14_chosen")
  press("right") press("down")
  app.scene.at = 6
  press("z") shot("15_found")
  if not os.getenv("GTS_URL") then
    app.scene.at = 5
    press("z") shot("16_result")
    press("right") shot("17_other")
    press("left") press("z") shot("18_trade")
    press("z") shot("19_pick")
    app.scene.at, app.scene.box = 4, 0
    press("z", "down")
    app:keypressed("z")
    for _ = 1, 1200 do step() if app.detail then break end end
    for i = 1, 60 do step(120) if i % 5 == 0 then shot(("20_film_%02d"):format(i)) end if not app.detail then break end end
    settle(20000)
    shot("21_after")
    local got = p.party[#p.party]
    check(got.species == 208 and got.item == nil, "Onix came and evolved")
    check(#p.party == 4 and p.globalTerminal.gts == nil, "Pikachu went")
    if app.words and app.words.waits then press("z") end
  else press("x", "z") end
  shot("22_menu")
  press("x") shot("23_leave")
  app:keypressed("z")
  for _ = 1, 2000 do step() if app.closed then break end end
  check(result == 1 and game.pc == nil, "back at the counter")
  love.event.quit(failed and 1 or 0)
  coroutine.yield()
end
