-- Pictures of battle scenery and of moves in play, for looking at. Run in an
-- isolated heartgold-test-* identity with HEARTGOLD_BATTLE_FRAMES set to an
-- output directory. HEARTGOLD_MOVES names the moves ("52,57:foe,89"), "all"
-- for every one or "all:1-100", and HEARTGOLD_BACKDROPS the backdrops
-- ("1,4,12"). Each move gives one sheet of eight moments. Every tick is drawn,
-- or every few with HEARTGOLD_STEP, so an error in any of them stops the
-- driver. HEARTGOLD_DOUBLE=1 has the second pair of a double battle do it, and
-- HEARTGOLD_DOLL=1 puts both sides behind a substitute.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_moves must run in a heartgold-test-* profile")
  local Animation = require("src.core.game4.battle.Animation")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local Rules = require("src.core.game4.battle.Rules")
  local dir = os.getenv("HEARTGOLD_BATTLE_FRAMES")
  local moves = os.getenv("HEARTGOLD_MOVES") or "33,52,57:foe,89,45,94,63,14"
  local backdrops = os.getenv("HEARTGOLD_BACKDROPS") or "1,4,5,7,11,12,13,14,15,16"
  local step = tonumber(os.getenv("HEARTGOLD_STEP")) or 1
  local g = love.graphics
  game.strict, game.title = true, nil
  if game.dualScreen then game:keypressed("f6"); game:keyreleased("f6") end

  local function save(name, canvas)
    if not dir or dir == "" then return end
    local data = canvas:newImageData()
    local f = assert(io.open(dir .. "/" .. name .. ".png", "wb"))
    f:write(data:encode("png"):getString())
    f:close()
    data:release()
  end

  local p = Profile.new(0, "Ethan")
  Profile.prepare(p)
  p.map, p.x, p.z, p.dir, p.starter = 33, 665, 404, "up", 155
  p.party = {{species = 155, level = 30, moves = {33}, isStarter = true}}
  Roster.prepare(game.cart, p)
  game.player = p
  game:place()
  game.fade, game.areaTimer = nil, 0
  if game.events then game.events.thread = nil end
  local Battle = require("src.core.game4.battle.Battle")
  local double, dolls = os.getenv("HEARTGOLD_DOUBLE"), os.getenv("HEARTGOLD_DOLL")
  local b
  if double then
    p.party[2] = {species = 158, level = 30, moves = {33}}
    b = Battle.trainer(game.cart, p, 10, function() end)
  else
    b = Battle.new(game.cart, p, 16, 30)
    b.foe = Rules.mon(game.cart, 16, 30)
    b.entryHP = b.foe.hp
  end
  game.battle = b
  b:start(game)
  for i = 1, 4800 do
    game:update(1 / 60)
    if b.phase == "choose" then break end
    if double and i % 30 == 0 then b:keypressed("z") end
  end
  assert(b.phase == "choose", "no prompt")
  b.panel, b.menu = nil, "field"
  game:draw()

  for id in backdrops:gmatch("%d+") do
    b.backdrop, b.terrain, b.tile, b.ui.field, b.ui.pictures = tonumber(id), nil, 0, nil, nil
    game:draw()
    save(("backdrop-%02d"):format(id), game.canvas)
  end
  b.backdrop, b.terrain, b.tile, b.ui.field, b.ui.pictures = 0, nil, 2, nil, nil

  local sheet = g.newCanvas(1024, 384, {dpiscale = 1})
  local function show(id, foe)
    local user, target = double and b.allies[2] or b.ally, double and b.foes[2] or b.foe
    if foe then user, target = target, user end
    local move = Rules.move(game.cart, id, {})
    local before = target.hp
    if move.category ~= 2 then target.hp = before - 5 end
    b.printer = nil
    if dolls then user.volatile.substitute, target.volatile.substitute = 9, 9 end
    Animation.action(b, user, target, move, id == 164 and 348 or nil, user.hp, before)
    local a = b.anim
    local last = a.shows and not dolls and a.shows[1].length + 3 or a.length
    local shown = 0
    for tick = 0, last - 1, step do
      a.frame = tick
      game:draw()
      if tick >= math.floor((shown + .5) * last / 8) and shown < 8 then
        g.push("all")
        g.reset()
        g.setCanvas(sheet)
        g.draw(game.canvas, shown % 4 * 256, math.floor(shown / 4) * 192, 0, .5, .5)
        g.pop()
        shown = shown + 1
      end
    end
    target.hp, b.anim = before, nil
    save(("move-%03d%s"):format(id, foe and "-foe" or ""), sheet)
    assert(a.shows, "no pictures for move " .. id)
  end
  local first, final = moves:match("^all:?(%d*)%-?(%d*)$")
  if first then
    for id = tonumber(first) or 1, tonumber(final) or 467 do show(id) show(id, true) end
  else
    for id, side in moves:gmatch("(%d+)(:?%a*)") do show(tonumber(id), side ~= "") end
  end
  print("heartgold_moves: ok")
end
