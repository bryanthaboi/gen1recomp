-- Pictures of the Pokédex, the summary and the registered items, for looking
-- at, reached with the keys a player has. Run in an isolated heartgold-test-*
-- identity with HEARTGOLD_BATTLE_FRAMES set to an output directory. Each
-- screen is there with two screens, one above the other, and with one.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_dex must run in a heartgold-test-* profile")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local Seen = require("src.core.game4.dex.Seen")
  local dir = assert(os.getenv("HEARTGOLD_BATTLE_FRAMES"), "Set HEARTGOLD_BATTLE_FRAMES")
  local g = love.graphics
  game.strict, game.title = true, nil

  local p = Profile.new(0, "ETHAN")
  Profile.prepare(p)
  p.map, p.x, p.z, p.dir, p.starter = 33, 665, 404, "up", 155
  p.dex, p.nationalDex, p.gear, p.bag, p.shoes = true, true, true, true, true
  p.trainerCard, p.canSave, p.optionsButton = true, true, true
  p.inventory = {["444"] = 1, ["450"] = 1, ["445"] = 1, ["468"] = 1}
  p.registered, p.coins = {444, 445}, 1234
  p.party = {
    {species = 155, level = 14, moves = {33, 43, 52, 98}, isStarter = true, metLocation = 126, metLevel = 5,
      metDate = "2026-01-02", ribbons = {["0"] = true, ["1"] = true, ["9"] = true}},
    {species = 175, level = 1, egg = true, eggCycles = 8, eggLocation = 2013, eggDate = "2026-01-02", moves = {45}},
    {species = 16, level = 20, moves = {33, 28}, nickname = "BIRDY", ot = "KENYA", otId = 1234, otGender = 1},
  }
  for id = 1, 493 do
    if id % 5 > 0 then Seen.see(p, {species = id, gender = id % 2}) end
    if id % 3 > 0 then Seen.catch(p, {species = id, gender = 1 - id % 2}) end
  end
  Roster.prepare(game.cart, p)
  game.player = p
  game:place()
  game.fade, game.areaTimer = nil, 0
  if game.events then game.events.thread = nil end

  local shots = {}
  local function run(n) for _ = 1, n do game:update(1 / 60) end end
  local function take()
    game:draw()
    local picture = g.newCanvas(256, game.dualScreen and 384 or 192, {dpiscale = 1})
    g.push("all")
    g.reset()
    g.setCanvas(picture)
    g.draw(game.canvas, 0, 0, 0, .5, .5)
    if game.dualScreen then g.draw(game.bottom, 0, 192, 0, .5, .5) end
    g.pop()
    shots[#shots + 1] = picture
  end
  local function press(key, frames)
    game:keypressed(key)
    run(2)
    game:keyreleased(key)
    run(frames or 60)
  end
  local function save(name)
    local w, h = 0, 0
    for _, shot in ipairs(shots) do w, h = w + 260, math.max(h, shot:getHeight()) end
    local sheet = g.newCanvas(w, h, {dpiscale = 1})
    g.push("all")
    g.reset()
    g.setCanvas(sheet)
    for i, shot in ipairs(shots) do g.draw(shot, (i - 1) * 260, 0); shot:release() end
    g.pop()
    local data = sheet:newImageData()
    local f = assert(io.open(dir .. "/" .. name .. ".png", "wb"))
    f:write(data:encode("png"):getString())
    f:close()
    data:release()
    sheet:release()
    shots = {}
  end
  local function shot(key, frames) press(key, frames); take() end

  for _, two in ipairs({true, false}) do
    local suffix = two and "two" or "one"
    if (game.dualScreen or false) ~= two then press("f6", 2) end
    -- The field with its item buttons, then one used and put away.
    take()
    shot("y", 120)
    assert(game.dialog, "the Coin Case says how many Coins there are")
    game.textTime = 1e9
    press("left", 10)
    assert(not game.dialog, "a direction puts it away")
    save("items-" .. suffix)

    game.menu = require("src.core.game4.Dex").new(game.cart, p, function() game.menu, game.fieldPanel = nil, nil end)
    game.menu.game, game.menu.audio, game.fieldPanel = game, game.audio, true
    local dex = game.menu
    run(60)
    take()
    shot("return", 90)
    shot("right", 20)
    shot("return", 90)
    if not two then shot("tab", 10) end
    shot("right", 100)
    if not two then shot("tab", 10) end
    shot("right", 100)
    if not two then shot("tab", 10) end
    save("pages-" .. suffix)
    press("backspace", 90)
    shot("y", 60)
    dex.want.type1 = 9
    shot("escape", 200)
    if game.menu ~= dex then error("Start closed the Pokédex") end
    shot("backspace", 90)
    save("search-" .. suffix)
    for _ = 1, 4 do if game.menu then press("backspace", 90) end end
    assert(not game.menu, "B leaves the Pokédex")

    game.menu = require("src.core.game4.Party").new(game.cart, p, function() game.menu, game.fieldPanel = nil, nil end)
    game.menu.game, game.menu.audio, game.fieldPanel = game, game.audio, true
    run(10)
    press("return", 10)
    shot("return", 60)
    if not two then shot("tab", 10); press("tab", 10) end
    shot("right", 20)
    shot("right", 20)
    shot("left", 20)
    press("left", 20)
    shot("down", 60)
    if not two then shot("tab", 10); press("tab", 10) end
    shot("down", 60)
    press("backspace", 60)
    take()
    save("summary-" .. suffix)
    press("backspace", 30)
    assert(not game.menu, "B leaves the party")
  end

  -- What a new catch shows, with the battle on the other screen.
  game:startBattle(16, 5, function() end, nil, nil, {scripted = true})
  local b = game.battle
  for _ = 1, 3000 do run(1); if b.phase == "choose" then break end end
  for _, two in ipairs({true, false}) do
    if (game.dualScreen or false) ~= two then press("f6", 2) end
    game:draw()
    local entered = b.register
    b.register = function(_, after) after() end
    game.battle = b
    game:capture({species = 16, level = 5, gender = 0}, true, nil, function() end)
    b.register = entered
    run(120)
    take()
    game.menu, game.fieldPanel = nil, nil
  end
  save("caught")
  print("heartgold_dex: ok")
end
