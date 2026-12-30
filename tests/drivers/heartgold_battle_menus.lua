-- Pictures of the menus of a battle: the page of targets for every range, the
-- party with its pages, the Bag and its button for the last item, and the box
-- of a wild Pokémon that was caught before. Sheets of the lower screen, or of
-- the only one with HEARTGOLD_SINGLE=1. Run in an isolated heartgold-test-*
-- identity with HEARTGOLD_BATTLE_FRAMES set to an output directory.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_battle_menus must run in a heartgold-test-* profile")
  local Battle = require("src.core.game4.battle.Battle")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local Rules = require("src.core.game4.battle.Rules")
  local dir = assert(os.getenv("HEARTGOLD_BATTLE_FRAMES"), "HEARTGOLD_BATTLE_FRAMES")
  local single = os.getenv("HEARTGOLD_SINGLE") == "1"
  local g = love.graphics
  game.strict, game.title = true, nil
  if (game.dualScreen or false) == single then game:keypressed("f6"); game:keyreleased("f6") end

  local sheet, count, name, sheets
  local columns, lines = 4, 4
  local function save()
    if not sheet or count == 0 then return end
    sheets = sheets + 1
    local data = sheet:newImageData()
    local f = assert(io.open(("%s/menus-%s-%d.png"):format(dir, name, sheets), "wb"))
    f:write(data:encode("png"):getString())
    f:close()
    data:release()
    sheet:release()
    sheet = nil
  end
  local function shot(upper)
    if not sheet then sheet, count = g.newCanvas(256 * columns, 192 * lines, {dpiscale = 1}), 0 end
    game:draw()
    local from = (single or upper) and game.canvas or game.bottom
    g.push("all")
    g.reset()
    g.setCanvas(sheet)
    local w, h = from:getDimensions()
    g.draw(from, count % columns * 256, math.floor(count / columns) * 192, 0, 256 / w, 192 / h)
    g.pop()
    count = count + 1
    if count == columns * lines then save() end
  end

  local function start(trainer, wild, second)
    local p = Profile.new(0, "Ethan")
    Profile.prepare(p)
    p.map, p.x, p.z, p.dir, p.starter = 33, 665, 404, "up", 155
    p.party = {
      {species = 155, level = 40, moves = {33, 382, 367}, isStarter = true, pp = {["33"] = 3}},
      {species = 158, level = 40, moves = {33, 75, 89, 240}, item = 234, pp = {["33"] = 1, ["75"] = 2, ["89"] = 3, ["240"] = 1}},
      {species = 175, level = 1, egg = true},
      {species = 16, level = 20, hp = 0},
      {species = 25, level = 20, status = "poison"},
    }
    for _, id in ipairs({17, 25, 26, 24, 30, 31, 32, 33, 38, 40, 57, 55, 4, 63}) do p.inventory[tostring(id)] = 3 end
    Roster.prepare(game.cart, p)
    p.caught["19"] = true
    game.player = p
    game:place()
    game.fade, game.areaTimer = nil, 0
    if game.events then game.events.thread = nil end
    game.followerVisible = function() return false end
    local b = trainer and Battle.trainer(game.cart, p, trainer, function() end, second)
      or Battle.new(game.cart, p, wild, 40, function() end)
    game.battle = b
    b:start(game)
    for _ = 1, 9000 do
      if b.phase == "choose" and not b.anim then return b end
      if b.phase == "choose" and b.menu == "options" then b:keypressed("x") end
      game:update(1 / 30)
    end
    error("no command")
  end
  local function settle() for _ = 1, 3 do game:update(1 / 30) end end
  local function press(b, keys)
    for key in keys:gmatch("%S+") do b:keypressed(key) settle() end
  end

  name, sheets = "targets", 0
  local twins
  for id = 1, 400 do twins = twins or require("src.core.game4.battle.Trainer").isDouble(game.cart, id) and id end
  local b = start(twins)
  for slot = 1, 2 do
    for _, id in ipairs({33, 367, 270, 14, 54, 240, 75, 89}) do
      b:_choose(slot)
      local mon = b.allies[slot]
      mon.moves = {Rules.move(game.cart, id, mon.pp)}
      b:_choose(slot)
      press(b, "z z z")
      shot()
    end
  end
  save()

  name, sheets = "party", 0
  b = start(nil, 19)
  shot(true)
  b.foe.status = "sleep"
  shot(true)
  b.foe.status = nil
  press(b, "z") shot()
  press(b, "right z") shot() shot(true)
  press(b, "z") shot()
  press(b, "z") shot(true) press(b, "z")
  press(b, "down z") shot()
  press(b, "right z") shot()
  press(b, "right z") shot()
  press(b, "z") shot()
  press(b, "right z") shot()
  press(b, "x x x") b.panel:_go("party", 3) press(b, "z") shot()
  press(b, "x x")
  save()

  name, sheets = "bag", 0
  b = start(nil, 19)
  press(b, "z left z") shot() shot(true)
  press(b, "z") shot()
  press(b, "right right") shot()
  for i, item in ipairs(b.panel.items) do if item == 38 then b.panel.sheet, b.panel.cursor = math.ceil(i / 6), (i - 1) % 6 + 1 end end
  press(b, "z") shot()
  press(b, "z") shot()
  press(b, "right z") shot()
  press(b, "right z") shot()
  for _ = 1, 40 do game:update(1 / 30) end
  shot() shot(true)
  press(b, "z")
  for _ = 1, 9000 do
    if b.phase == "choose" and not b.anim and not b.panel then break end
    b:keypressed("z")
    game:update(1 / 30)
  end
  press(b, "z left z") shot()
  press(b, "down down") shot()
  press(b, "z") shot()
  press(b, "x x x")
  b.ally.volatile.embargo = 5
  b.cursor = 2
  press(b, "z") b.panel:_go("bag", 4) press(b, "z")
  for i, item in ipairs(b.panel.items) do if item == 57 then b.panel.cursor = i end end
  press(b, "z z") shot()
  press(b, "z x x") b.panel:_go("bag", 1) press(b, "z z z z") shot()
  save()
  print("MENUS drawn")
  love.event.quit(0)
end
