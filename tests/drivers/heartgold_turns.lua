-- Pictures of whole turns with moves that last: getting ready and striking,
-- a Power Herb, a move used asleep, one that comes back or is snatched, one
-- that calls another, and Baton Pass. Each battle gives one sheet of the
-- moments when a message has been written and of the pictures in between. Run
-- in an isolated heartgold-test-* identity with HEARTGOLD_BATTLE_FRAMES set to
-- an output directory. HEARTGOLD_TURNS names the battles ("fly,bide").
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_turns must run in a heartgold-test-* profile")
  local Battle = require("src.core.game4.battle.Battle")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local Rules = require("src.core.game4.battle.Rules")
  local dir = os.getenv("HEARTGOLD_BATTLE_FRAMES")
  local g = love.graphics
  game.strict, game.title = true, nil
  if game.dualScreen then game:keypressed("f6"); game:keyreleased("f6") end

  -- The player's move, the opponent's, how many turns, and what comes first.
  local battles = {
    fly = {19, 33, 2}, dig = {91, 89, 2}, herb = {76, 150, 1, item = 271}, snore = {173, 150, 1, asleep = true},
    talk = {214, 150, 1, asleep = true}, bide = {117, 33, 3}, coat = {277, 86, 1}, snatch = {289, 14, 1},
    nature = {267, 150, 1}, future = {248, 150, 3}, fling = {374, 150, 1, item = 273}, baton = {226, 150, 1},
    beam = {63, 150, 2}, beatup = {251, 150, 1},
  }
  local names = os.getenv("HEARTGOLD_TURNS") or "fly,dig,herb,snore,talk,bide,coat,snatch,nature,future,fling,baton,beam,beatup"
  for name in names:gmatch("%a+") do
    local row = assert(battles[name], name)
    local p = Profile.new(0, "Ethan")
    Profile.prepare(p)
    p.map, p.x, p.z, p.dir, p.starter = 33, 665, 404, "up", 155
    p.party = {{species = 155, level = 30, moves = {row[1], 33}, isStarter = true, item = row.item,
      status = row.asleep and "sleep" or nil, sleep = row.asleep and 4 or nil}, {species = 158, level = 30, moves = {33}}}
    Roster.prepare(game.cart, p)
    game.player = p
    game:place()
    game.fade, game.areaTimer = nil, 0
    if game.events then game.events.thread = nil end
    local b = Battle.new(game.cart, p, 143, 30)
    b.foe.moves, b.foe.pp = {}, {}
    b.foe.moves[1] = Rules.move(game.cart, row[2], b.foe.pp)
    b.random = function(n) return n > 1 and 2 or 1 end
    game.battle = b
    b:start(game)
    local sheet, count = g.newCanvas(1280, 960, {dpiscale = 1}), 0
    local function shot()
      if count >= 25 then return end
      game:draw()
      g.push("all")
      g.reset()
      g.setCanvas(sheet)
      local w, h = game.canvas:getDimensions()
      g.draw(game.canvas, count % 5 * 256, math.floor(count / 5) * 192, 0, 256 / w, 192 / h)
      g.pop()
      count = count + 1
    end
    local turn, message, still = 0, nil, 0
    for _ = 1, 9000 do
      game:update(1 / 60)
      if b.phase == "choose" and not b.anim then
        if turn == row[3] or b.panel then break end
        turn = turn + 1
        local rolling = b.ally.volatile.rolling
        b:_act(rolling and rolling.move or b.ally.moves[1])
        message = nil
      elseif turn > 0 then
        -- A picture when the message is there, and every half second after.
        if b.message ~= message then message, still = b.message, 0 end
        still = still + 1
        if still == 40 or still > 40 and still % 40 == 0 and b.anim then shot() end
      end
      if b.phase == "done" or b.phase == "result" then break end
    end
    shot()
    assert(turn == row[3] or b.phase == "result" or b.phase == "done", name .. " stopped in turn " .. turn)
    if dir and dir ~= "" then
      local data = sheet:newImageData()
      local f = assert(io.open(dir .. "/turns-" .. name .. ".png", "wb"))
      f:write(data:encode("png"):getString())
      f:close()
    end
    print("turns: " .. name .. " " .. count .. " pictures")
  end
  love.event.quit(0)
end
