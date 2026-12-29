-- Pictures of what a trainer does besides moves, and of lost battles: calling
-- one back in single and double battles, an item, confusion and love, and the
-- end with a trainer who has something to say. Each scene gives one sheet. Run
-- in an isolated heartgold-test-* identity with HEARTGOLD_BATTLE_FRAMES set to
-- an output directory. HEARTGOLD_AI names the scenes ("call,lost").
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_ai must run in a heartgold-test-* profile")
  local Battle = require("src.core.game4.battle.Battle")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local Rules = require("src.core.game4.battle.Rules")
  local dir = os.getenv("HEARTGOLD_BATTLE_FRAMES")
  local g = love.graphics
  game.strict, game.title = true, nil
  if game.dualScreen then game:keypressed("f6"); game:keyreleased("f6") end

  -- The trainer, what the first opponent does, and what comes before.
  local scenes = {
    call = {5, {kind = "call", to = 2}},
    both = {10, {kind = "call", to = 3}},
    item = {5, {kind = "trainerItem", item = 25}, function(b) b.foe.hp = 5 end},
    dazed = {5, nil, function(b) b.ally.volatile.confused = 3 end},
    love = {5, nil, function(b) b.ally.volatile.infatuated = b.foe end},
    lost = {495, nil, function(b) b.ally.hp = 1 end},
    fled = {5, nil, function(b) b.ally.hp = 1 b.losable = true end},
  }
  for name in (os.getenv("HEARTGOLD_AI") or "call,both,item,dazed,love,lost,fled"):gmatch("%a+") do
    local row = assert(scenes[name], name)
    local p = Profile.new(0, "Ethan")
    Profile.prepare(p)
    p.map, p.x, p.z, p.dir, p.starter, p.money = 33, 665, 404, "up", 155, 3000
    p.party = {{species = 155, level = 20, moves = {33}, isStarter = true}}
    if name == "both" then p.party[2] = {species = 158, level = 20, moves = {33}} end
    Roster.prepare(game.cart, p)
    game.player = p
    game:place()
    game.fade, game.areaTimer = nil, 0
    if game.events then game.events.thread = nil end
    local b = Battle.trainer(game.cart, p, row[1], function() end)
    b.random = function(n) return n > 1 and 2 or 1 end
    -- One in reserve, whoever the trainer is.
    local extra = Rules.mon(game.cart, 74, 20)
    extra.gender = 0
    b.trainer.party[#b.trainer.party + 1] = extra
    local decided
    b._decide = function(_, mon)
      if row[2] and not decided then
        decided = {user = mon}
        for k, v in pairs(row[2]) do decided[k] = v end
        if name == "call" then decided.to = #b.trainer.party end
        return decided
      end
      return {user = mon, move = Rules.move(game.cart, 33, mon.pp), target = b.ally}
    end
    game.battle = b
    b:start(game)
    local sheet, count = g.newCanvas(1536, 1152, {dpiscale = 1}), 0
    local function shot()
      if count >= 36 then return end
      game:draw()
      g.push("all")
      g.reset()
      g.setCanvas(sheet)
      local w, h = game.canvas:getDimensions()
      g.draw(game.canvas, count % 6 * 256, math.floor(count / 6) * 192, 0, 256 / w, 192 / h)
      g.pop()
      count = count + 1
    end
    local turn, tick, from = 0, 0, (name == "lost" and 1400 or name == "fled" and 760) or 0
    for _ = 1, 9000 do
      game:update(1 / 60)
      if b.phase == "choose" and not b.anim then
        if turn > 0 and not (b.double and b.commandSlot == 2) then break end
        if turn == 0 and row[3] then row[3](b) end
        turn = turn + 1
        b:_act(b.ally.moves[1], b.double and b.foes[1] or nil)
      elseif turn > 0 then
        tick = tick + 1
        if tick > from and tick % 22 == 0 then shot() end
      end
      if b.phase == "done" then break end
    end
    if dir and dir ~= "" then
      local f = assert(io.open(dir .. "/ai-" .. name .. ".png", "wb"))
      f:write(sheet:newImageData():encode("png"):getString())
      f:close()
    end
    print("ai: " .. name .. " " .. count .. " pictures")
  end
  love.event.quit(0)
end
