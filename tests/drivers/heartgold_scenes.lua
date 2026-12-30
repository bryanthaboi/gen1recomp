-- Pictures of what surrounds the moves of a battle: the rows of Balls, both
-- Pokémon of a double battle coming out, HP as numbers, a box that leaves, the
-- trainer who steps in, the weather before its message, Castform's other
-- shapes and Transform. Every scene is a sheet of the upper screen, or of both
-- with HEARTGOLD_BOTH=1. Run in an isolated heartgold-test-* identity with
-- HEARTGOLD_BATTLE_FRAMES set to an output directory. HEARTGOLD_SCENES names
-- the scenes ("start,twins").
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_scenes must run in a heartgold-test-* profile")
  local Battle = require("src.core.game4.battle.Battle")
  local Panels = require("src.core.game4.battle.PanelInput")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local Trainer = require("src.core.game4.battle.Trainer")
  local dir = assert(os.getenv("HEARTGOLD_BATTLE_FRAMES"), "HEARTGOLD_BATTLE_FRAMES")
  local both = os.getenv("HEARTGOLD_BOTH") == "1"
  local g = love.graphics
  game.strict, game.title = true, nil
  if game.dualScreen ~= both then game:keypressed("f6"); game:keyreleased("f6") end

  local twins
  for id = 1, 400 do twins = twins or Trainer.isDouble(game.cart, id) and id end

  -- who: a trainer's number or a wild species. each: ticks between pictures.
  -- turns: moves to use. hp: what the first opponent has left. from, to: when
  -- to look, by what is on screen.
  local function gauge(b) return b.gauges and next(b.gauges) ~= nil end
  local function coming(b) return gauge(b) or b.anim and b.anim.kind == "send" end
  local function thrown(b) return b.anim and b.anim.kind == "send" and b.anim.frame >= 0 end
  local function leaving(b)
    if b.anim and b.anim.kind == "recall" then return true end
    for _, at in pairs(b.fell or {}) do if b.time - at < .4 then return true end end
    return coming(b) or b.visitor ~= nil
  end
  local function pictures(b) return b.anim and b.anim.kind == "move" end
  local scenes = {
    start = {trainer = 20, each = 4, see = coming},
    twins = {trainer = twins, each = 4, see = thrown, follow = true},
    numbers = {trainer = twins, each = 30, see = function(b) return b.phase == "choose" end, numbers = true},
    next = {trainer = 20, each = 5, turns = 1, hp = 1, see = leaving, after = true},
    last = {trainer = 20, each = 7, turns = 9, hp = 1, see = leaving, after = true, alone = true},
    lost = {trainer = 260, each = 7, turns = 9, weak = true, see = leaving, after = true},
    -- Two that still stand go back together.
    pair = {trainer = 260, second = 263, each = 3, turns = 9, weak = true, see = leaving, after = true},
    rain = {wild = 19, map = 33, each = 8, weather = "rain", see = pictures},
    hail = {wild = 19, each = 8, weather = "hail", see = pictures},
    sun = {wild = 19, each = 8, weather = "sun", see = pictures},
    sand = {wild = 19, each = 8, weather = "sand", see = pictures},
    fog = {wild = 19, each = 8, weather = "fog", see = pictures},
    room = {wild = 19, each = 8, room = true, see = pictures},
    castform = {wild = 351, mine = 351, ability = 59, each = 6, weather = "sun", see = pictures},
    cherrim = {wild = 421, mine = 421, ability = 122, each = 6, weather = "sun", see = pictures, doll = true},
    potion = {wild = 19, each = 6, turns = 1, item = 17, see = pictures, after = true},
    boost = {wild = 19, each = 6, turns = 1, item = 57, see = pictures, after = true},
    shift = {trainer = twins, each = 1, see = function(b) return b.panel ~= nil end, refuse = true},
    transform = {wild = 3, mine = 132, moves = {144}, turns = 1, each = 8, see = pictures, after = true},
  }
  local names = os.getenv("HEARTGOLD_SCENES") or "start,twins,numbers,next,last,lost,rain,castform,transform"
  for name in names:gmatch("%a+") do
    local row = assert(scenes[name], name)
    local p = Profile.new(0, "Ethan")
    Profile.prepare(p)
    p.map, p.x, p.z, p.dir, p.starter = 33, 665, 404, "up", 155
    p.party = {}
    for i, species in ipairs({row.mine or 155, 158, 16, 175}) do
      p.party[i] = {species = species, level = row.weak and 2 or 40, moves = row.moves or {33}, ability = row.ability,
        isStarter = i == 1, egg = i == 4 or nil}
    end
    Roster.prepare(game.cart, p)
    for i, record in ipairs(p.party) do
      local mon = Roster.mon(game.cart, record)
      if i == 2 then record.experience = mon.growth.u32(4 * 41) - 1 end
      if i == 3 then record.status = "poison" end
      if row.weak and i > 1 then record.hp = 0 end
    end
    game.player = p
    game:place()
    game.fade, game.areaTimer = nil, 0
    if game.events then game.events.thread = nil end
    game.followerVisible = function() return row.follow or false end
    local over
    local b = row.trainer and Battle.trainer(game.cart, p, row.trainer, function() over = true end, row.second)
      or Battle.new(game.cart, p, row.wild, 40, function() over = true end)
    if row.ability then b.foe.ability = row.ability end
    if row.doll then b.ally.volatile.substitute = 20 end
    game.battle = b
    b:start(game)
    b.weather = row.weather
    if row.room then b.field.trickRoom = 9 end
    local wide, high = 256, both and 384 or 192
    local columns, lines = 5, both and 2 or 5
    local sheet, count, sheets
    local function save()
      if not sheet or count == 0 then return end
      sheets = (sheets or 0) + 1
      local data = sheet:newImageData()
      local f = assert(io.open(("%s/scene-%s-%d.png"):format(dir, name, sheets), "wb"))
      f:write(data:encode("png"):getString())
      f:close()
      data:release()
      sheet:release()
      sheet = nil
    end
    local function shot()
      if not sheet then sheet, count = g.newCanvas(wide * columns, high * lines, {dpiscale = 1}), 0 end
      game:draw()
      g.push("all")
      g.reset()
      g.setCanvas(sheet)
      local w, h = game.canvas:getDimensions()
      local x, y = count % columns * wide, math.floor(count / columns) * high
      g.draw(game.canvas, x, y, 0, 256 / w, 192 / h)
      if both then g.draw(game.bottom, x, y + 192, 0, 256 / w, 192 / h) end
      g.pop()
      count = count + 1
      if count == columns * lines then save() end
    end
    local tick, turn, wait = 0, 0, 0
    local function living() return b:livingFoes()[1] end
    for _ = 1, 12000 do
      game:update(1 / 30)
      if over or b.phase == "done" or (sheets or 0) >= 3 then break end
      if b.phase == "choose" and b.menu == "options" then b:keypressed("x")
      elseif b.phase == "choose" and not b.anim and not b.panel then
        if row.numbers then
          wait = wait + 1
          if wait == 10 then b:keypressed("z") elseif wait == 40 then b:keypressed("escape") elseif wait == 70 and not both then b:keypressed("x") end
          if wait > 100 then break end
        elseif row.refuse then
          b.ally.volatile.trapped = true
          b.panel = Panels.new(game.cart, p, "party", function() end, b)
          b.panel.page, b.panel.selected, b.panel.cursor, b.panel.mon = "shift", 3, 1, b.panel.mons[3]
          b.panel:_select()
          shot()
          break
        elseif turn == (row.turns or 0) then break
        else
          turn = turn + 1
          if row.alone then while #b:_foeReserves() > 0 do b.trainer.party[b:_foeReserves()[1]].hp = 0 end end
          if row.hp and living() then living().mon.hp = turn == 1 and row.alone and living().mon.maxHp or row.hp end
          if row.alone and turn == 1 then living().mon.hp = math.floor(living().mon.maxHp / 2) + 1 end
          if row.item then
            p.inventory[tostring(row.item)] = 1
            b.ally.hp, p.party[1].hp = 20, 20
            b:useItem(row.item, 1)
          else b:_act(b.ally.moves[1], b.double and living().mon or nil) end
        end
      elseif b.panel then
        if b.panel.page == "party" then
          for i, record in ipairs(p.party) do
            if Roster.eligible(record) and not b:isActiveSlot(i) then b.panel.cursor = b.panel:place(i) end
          end
        end
        b.panel:keypressed("z")
      end
      if (not row.after or turn > 0) and row.see(b) then
        if tick % row.each == 0 then shot() end
        tick = tick + 1
      end
    end
    save()
    print("SCENE", name, sheets or 0, tick)
  end
  game.followerVisible = function() return false end
  love.event.quit(0)
end
