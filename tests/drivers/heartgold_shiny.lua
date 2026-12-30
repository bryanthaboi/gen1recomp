-- Pictures of shiny Pokémon beside ordinary ones, for looking at. Run in an
-- isolated heartgold-test-* identity with HEARTGOLD_BATTLE_FRAMES set to an
-- output directory: battle.png (opening, sparkle and one's own), field.png,
-- summary.png, box.png and dex.png.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_shiny must run in a heartgold-test-* profile")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local Shiny = require("src.core.game4.battle.Shiny")
  local dir = assert(os.getenv("HEARTGOLD_BATTLE_FRAMES"), "Set HEARTGOLD_BATTLE_FRAMES")
  local g = love.graphics
  game.strict, game.title = true, nil

  local sheet, count
  local function open(columns, rows)
    sheet, count = g.newCanvas(columns * 256, rows * 192, {dpiscale = 1}), 0
    sheet:setFilter("nearest", "nearest")
  end
  local function take(columns, canvas)
    game:draw()
    g.push("all")
    g.reset()
    g.setCanvas(sheet)
    g.draw(canvas or game.canvas, count % columns * 256, math.floor(count / columns) * 192, 0, .5, .5)
    g.pop()
    count = count + 1
  end
  local function save(name)
    local data = sheet:newImageData()
    local f = assert(io.open(dir .. "/" .. name .. ".png", "wb"))
    f:write(data:encode("png"):getString())
    f:close()
    data:release()
  end
  local function dual(on)
    if (game.dualScreen or false) ~= on then game:keypressed("f6"); game:keyreleased("f6") end
  end
  dual(false)

  local p = Profile.new(0, "Ethan")
  Profile.prepare(p)
  p.map, p.x, p.z, p.dir, p.starter = 33, 665, 404, "up", 155
  local function mon(species, shiny)
    return {species = species, level = 30, moves = {33}, ivs = {9, 9, 9, 9, 9, 9},
      pid = shiny and Shiny.personality(p.trainerId) or 0x12345678}
  end
  p.party = {mon(155, true), mon(130, true), mon(130)}
  Roster.prepare(game.cart, p)
  game.player = p
  game:place()
  game.fade, game.areaTimer = nil, 0
  if game.events then game.events.thread = nil end

  -- The partner, ordinary and shiny, from two sides.
  open(4, 1)
  for _, lead in ipairs({3, 2}) do
    p.party[1], p.party[lead] = p.party[lead], p.party[1]
    for _, face in ipairs({"down", "left"}) do
      game.follower = {x = p.x, z = p.z + 1, dir = face, facing = face}
      take(4)
    end
    p.party[1], p.party[lead] = p.party[lead], p.party[1]
  end
  save("field")
  game:place()

  game:startBattle(130, 30, function() end, nil, nil, {scripted = true, shiny = true})
  local b = game.battle
  local wanted, sparkles, before = {10, 16, 24, 32, 40}, 0, nil
  open(4, 3)
  for _ = 1, 6000 do
    game:update(1 / 60)
    local a = b.anim
    local clip = a and a.sparkle
    if clip and clip ~= before then before, sparkles = clip, 0 end
    local at = clip and a.frame - clip.at
    if at and wanted[sparkles + 1] and at >= wanted[sparkles + 1] then
      sparkles = sparkles + 1
      take(4)
    end
    if b.phase == "choose" then break end
    if b.message and not a and b.printer and b.printer.done and not b.pictured then b.pictured = true; take(4) end
  end
  b.menu = "field"
  take(4)
  save("battle")
  game.battle = nil

  -- The summary of the party menu, then the Box with both screens.
  open(2, 1)
  for _, i in ipairs({2, 3}) do
    game.menu = require("src.core.game4.Party").new(game.cart, p, function() end)
    game.menu.game, game.fieldPanel = game, true
    game.menu.cursor = i
    game.menu:keypressed("z")
    game.menu:keypressed("z")
    game.menu:update(1)
    if game.menu.summary then game.menu.summary.view = 1 end
    take(2)
  end
  save("summary")
  game.menu, game.fieldPanel = nil, nil

  open(4, 1)
  dual(true)
  p.box = {table.remove(p.party), table.remove(p.party)}
  Roster.boxSlots(p)
  game.pc = require("src.core.game4.field.PC").new(game, function() end, 1)
  for _ = 1, 60 do game.pc:update(1 / 60) end
  take(4)
  take(4, game.bottom)
  game.pc:action("right")
  for _ = 1, 20 do game.pc:update(1 / 60) end
  take(4)
  take(4, game.bottom)
  save("box")
  game.pc = nil
  dual(false)

  open(2, 1)
  p.dex, p.seen["130"], p.caught["130"] = true, true, true
  for _, i in ipairs({1, 2}) do
    game.menu = require("src.core.game4.Dex").entry(game.cart, p, 130, function() end, p.box[i])
    game.menu.game, game.fieldPanel = game, true
    game.menu:update(1)
    take(2)
  end
  save("dex")
  print("heartgold_shiny: ok")
end
