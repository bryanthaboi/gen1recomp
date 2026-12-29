-- Pictures of the Pokémon Storage System, for looking at. Run in an isolated
-- heartgold-test-* identity with HEARTGOLD_BATTLE_FRAMES set to an output
-- directory. Every shot is both screens, one above the other; one.png is how
-- it looks with one screen. BOXES names the sheets to draw, all without it.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_boxes must run in a heartgold-test-* profile")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local PC = require("src.core.game4.field.PC")
  local dir = assert(os.getenv("HEARTGOLD_BATTLE_FRAMES"), "Set HEARTGOLD_BATTLE_FRAMES")
  local wanted = os.getenv("BOXES")
  if wanted == "" then wanted = nil end
  local g = love.graphics
  game.strict, game.title = true, nil

  local sheet, count, columns, tall
  local function open(across, down, one)
    columns, tall = across, one and 192 or 384
    sheet, count = g.newCanvas(across * 256, down * tall, {dpiscale = 1}), 0
    sheet:setFilter("nearest", "nearest")
  end
  local function take()
    game:draw()
    g.push("all")
    g.reset()
    g.setCanvas(sheet)
    local x, y = count % columns * 256, math.floor(count / columns) * tall
    g.draw(game.canvas, x, y, 0, .5, .5)
    if tall == 384 then g.draw(game.bottom, x, y + 192, 0, .5, .5) end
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

  local p
  local function fresh()
    p = Profile.new(0, "Ethan")
    Profile.prepare(p)
    p.map, p.x, p.z, p.dir, p.starter = 33, 665, 404, "up", 155
    local function mon(species, more)
      local out = {species = species, level = 30, moves = {33, 45, 98}, ivs = {9, 9, 9, 9, 9, 9}, pid = species * 7919}
      for k, v in pairs(more or {}) do out[k] = v end
      return out
    end
    p.party = {mon(155, {nickname = "EMBER", markings = 5}), mon(130, {item = 17}), mon(175, {egg = true, eggCycles = 5}), mon(25)}
    p.box = {}
    for i = 1, 40 do
      p.box[i] = mon(i * 11 % 480 + 1, {pcSlot = i <= 22 and i or i + 20, item = i % 4 == 0 and 200 + i or nil})
    end
    p.wallpapers = {["0"] = true, ["3"] = true}
    p.inventory = {["17"] = 5, ["230"] = 1}
    Roster.prepare(game.cart, p)
    game.player = p
    game:place()
    game.fade, game.areaTimer = nil, 0
    if game.events then game.events.thread = nil end
  end
  local pc
  local function run(frames)
    for _ = 1, frames or 60 do
      game.time = game.time + 1 / 60
      if game.pc then pc:update(1 / 60) end
    end
  end
  local function start(mode)
    fresh()
    pc = PC.new(game, function() game.pc = nil end, mode)
    pc.stylus = {press = function(s, x, y) s.x, s.y = x, y end, held = function(s)
      if s.at then s.x, s.y = s.at[1], s.at[2]; return s.x, s.y end
    end}
    game.pc = pc
    run()
  end
  local function key(...) for _, k in ipairs({...}) do pc:action(k); run() end end
  local function tap(x, y) pc:pointer(x, y); run() end
  local function sheetOf(name, across, down, draw, one)
    if wanted and not (" " .. wanted .. " "):find(" " .. name .. " ", 1, true) then return end
    dual(not one)
    open(across, down, one)
    draw()
    save(name)
  end

  sheetOf("move", 6, 2, function()
    start(2); take()
    key("z"); take()
    pc.stylus.at = {150, 130}; tap(36, 72); take(); pc.stylus.at = nil; run()
    tap(40, 180); take()
    key("z"); take()
    pc.stylus.at = {130, 110}; tap(36, 72); take(); pc.stylus.at = nil; run()
    start(2); tap(130, 180); take()
    key("z", "right"); take()
    start(2); key("z", "z"); take()
    key("right", "down"); take()
    start(2); key("z", "down", "z"); take()
    key("x", "x", "x", "x"); take()
  end)
  sheetOf("menu", 6, 2, function()
    start(2); tap(84, 20); take()
    key("right", "down", "down"); take()
    key("z"); take()
    key("right", "right", "right", "right"); take()
    for _ = 1, 4 do tap(245, 40) end
    take()
    tap(59, 40); key("down", "z"); take()
    start(2); tap(84, 20); tap(220, 148); take()
    pc.detail = nil
    start(2); key("z", "down", "down", "down", "z", "z", "right", "z"); take()
    start(2); key("z", "up", "up", "z"); take()
    key("up", "z"); take()
    run(30); take()
  end)
  sheetOf("withdraw", 6, 1, function()
    start(1); take()
    key("z"); take()
    pc.stylus.at = {200, 150}; tap(24, 48); take(); pc.stylus.at = nil; run()
    pc:action("z"); run(40); take(); run()
    p.party[5], p.party[6] = p.party[1], p.party[1]
    key("z", "z"); take()
    start(1); key("up", "left"); take()
  end)
  sheetOf("deposit", 6, 2, function()
    start(0); take()
    key("z"); take()
    pc.stylus.at = {120, 150}; tap(36, 72); take(); pc.stylus.at = nil
    start(0); key("z"); pc:action("z")
    for _ = 1, 5 do run(3); take() end
    run(); take()
    key("right", "right"); take()
    pc:action("z"); run(14); take(); run(20); take()
  end)
  sheetOf("items", 6, 2, function()
    start(3); take()
    key("right", "right", "right", "z"); take()
    key("z"); take()
    key("z"); take()
    start(3); key("z"); take()
    pc.stylus.at = {100, 100}; tap(94, 48); take(); pc.stylus.at = nil; run()
    start(3); tap(40, 180); take()
    pc.stylus.at = {130, 110}; tap(76, 80); take(); pc.stylus.at = nil; run()
    start(3); tap(130, 180); take()
    key("down", "right", "z", "right"); take()
    key("z", "z"); take()
    start(3); key("down", "down", "down", "down", "down", "z"); take()
  end)
  sheetOf("one", 6, 2, function()
    start(2); take()
    key("z"); take()
    key("select"); take()
    key("select", "x"); tap(40, 180); take()
    key("x"); tap(130, 180); take()
    key("z", "down"); take()
    start(2); tap(84, 20); take()
    start(0); key("z"); take()
    key("z"); take()
    start(3); key("right", "right", "right", "z"); take()
    key("select"); take()
    start(1); key("x"); take()
  end, true)
  game.pc = nil
end
