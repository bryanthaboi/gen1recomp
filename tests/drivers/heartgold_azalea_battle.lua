-- Focused guest UI & input test for Azalea -> Route 34 battles (#414).
-- Verifies Twins 2v2 HUD & target selection, keyboard/touch/cancel in both
-- single-screen and dual-screen layouts, forced faint replacement, enemy &
-- player U-turn pivots, and battle backdrops for Slowpoke Well, Azalea Gym,
-- Ilex Forest and Route 34. Run in an isolated heartgold-test-* identity.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_azalea_battle must run in a heartgold-test-* profile")
  local Prefs = require("src.core.game4.Preferences")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local Rules = require("src.core.game4.battle.Rules")
  local Save = require("src.core.SaveData")
  local frameDir = os.getenv("HEARTGOLD_BATTLE_FRAMES")
  local original = Save.loadOptions()
  game.strict = true
  game.title = nil

  local function setDual(want)
    if game.dualScreen ~= want then
      game:keypressed("f6")
      game:keyreleased("f6")
      if game.player or game.title then game:draw() end
    end
    assert(game.dualScreen == want, "failed to toggle dualScreen=" .. tostring(want))
  end

  local function saveCanvas(path, canvas)
    local f = assert(io.open(path, "wb"))
    local data = canvas:newImageData()
    f:write(data:encode("png"):getString())
    data:release()
    f:close()
  end

  local function capture(name)
    game:draw()
    local data = game.canvas:newImageData()
    local pixels = data:getString()
    data:release()
    -- Check non-blank (at least two distinct byte values).
    local first = pixels:byte(1)
    local varied = false
    for i = 1, #pixels, 97 do
      if pixels:byte(i) ~= first then varied = true; break end
    end
    assert(varied, "captured blank canvas for " .. name)
    if frameDir and frameDir ~= "" then
      if game.dualScreen and game.bottom then
        saveCanvas(frameDir .. "/" .. name .. "-top.png", game.canvas)
        saveCanvas(frameDir .. "/" .. name .. "-bot.png", game.bottom)
      else
        saveCanvas(frameDir .. "/" .. name .. ".png", game.canvas)
      end
    end
    return pixels
  end

  local function stepUntil(pred, limit, label)
    for i = 1, limit or 2400 do
      game:update(1 / 60)
      if i % 30 == 0 then game:draw() end
      if pred() then game:draw(); return true end
    end
    error("timed out waiting for " .. (label or "condition"))
  end

  local function press(key)
    game:keypressed(key)
    game:keyreleased(key)
    game:update(1 / 60)
    game:draw()
  end

  -- Convert logical lower-screen DS coordinates (0..256, 0..192) into window pixels.
  local function tap(lx, ly, useTouch)
    game:draw()
    local left, top, scale = Prefs.viewport(game.dualScreen)
    local wx = left + lx * 2 * scale
    local wy = top + ((game.dualScreen and 384 or 0) + ly * 2) * scale
    if useTouch then
      game:touchpressed(1, wx, wy)
    else
      game:mousepressed(wx, wy, 1, false)
    end
    game:update(1 / 60)
    game:draw()
  end

  local function tapUpper(lx, ly)
    assert(game.dualScreen, "tapUpper requires dualScreen")
    game:draw()
    local left, top, scale = Prefs.viewport(true)
    local wx = left + lx * 2 * scale
    local wy = top + ly * 2 * scale
    game:touchpressed(1, wx, wy)
    game:update(1 / 60)
    game:draw()
  end

  local function makePlayer(map, x, z, party)
    local p = Profile.new(0, "Ethan")
    Profile.prepare(p)
    p.map, p.x, p.z, p.dir = map, x, z, "up"
    p.starter = party[1].species
    p.party = party
    Roster.prepare(game.cart, p)
    game.player = p
    game:place()
    game.fade, game.areaTimer = nil, 0
    if game.events then game.events.thread = nil end
    return p
  end

  local function middle(n) return math.ceil(n / 2) end

  -- 1. Twins Amy & Mimi (T10, Azalea Gym map 180) in DUAL-SCREEN mode.
  setDual(true)
  makePlayer(180, 3, 8, {
    {species = 153, level = 18, moves = {33, 75}, isStarter = true}, -- Bayleef (Tackle, Razor Leaf)
    {species = 158, level = 18, moves = {10, 55}},                   -- Totodile (Scratch, Water Gun)
    {species = 16,  level = 16, moves = {33, 16}},                   -- Pidgey reserve
  })
  game:challenge("trainer", 10, function() end)
  local b = assert(game.battle, "Twins battle did not start")
  assert(b.double, "Twins must start a double battle")
  b.random = middle
  stepUntil(function() return b.phase == "choose" end, 2400, "Twins choose prompt")
  assert(b.commandSlot == 1 and #b:livingFoes() == 2 and #b:livingAllies() == 2)
  capture("01-twins-dual-command")

  -- Upper screen touch must be ignored in dual-screen mode.
  tapUpper(128, 80)
  assert(b.menu == "field", "upper display tap must not advance battle command menu")

  -- Touch Fight -> moves -> Tackle -> target menu.
  tap(128, 80, false)
  assert(b.menu == "moves", "dual touch on Fight did not open moves menu (got " .. tostring(b.menu) .. ")")
  capture("02-twins-dual-moves")

  tap(64, 52, true)
  assert(b.menu == "target", "touch on single-target Tackle did not open target menu")
  capture("03-twins-dual-target")

  -- Touch Cancel bar in target menu -> returns to moves.
  tap(128, 172, true)
  assert(b.menu == "moves", "touch on target Cancel bar did not return to moves")

  -- Keyboard navigation & cancel inside target menu (right -> down to Cancel -> z, plus x).
  press("z")
  assert(b.menu == "target" and b.cursor == 4, "keyboard confirm on Tackle should start at the foe on the left")
  press("right")
  assert(b.cursor == 2, "right arrow should go to the foe on the right")
  press("down")
  assert(b.cursor == 3, "down arrow should go to the partner")
  press("down")
  assert(b.cursor == 5, "down arrow should move on to the target Cancel bar")
  press("z")
  assert(b.menu == "moves", "confirming target Cancel bar should return to moves")
  press("z")
  assert(b.menu == "target")
  press("x")
  assert(b.menu == "moves", "keyboard x in target menu should return to moves")

  -- Touch Tackle -> touch the foe on the right (its first) -> advances to slot 2!
  tap(64, 52, false)
  assert(b.menu == "target")
  tap(196, 44, false)
  assert(b.commandSlot == 2, "selecting target for slot 1 should advance to commandSlot 2")
  assert(b.pendingCommands[1] and b.pendingCommands[1].target == b.foes[1],
    "slot 1 target must be the foe on the right")
  capture("04-twins-dual-slot2")

  -- Touch bottom-center Cancel button on slot 2 -> returns to slot 1!
  tap(128, 176, true)
  assert(b.commandSlot == 1 and #b.pendingCommands == 0,
    "touching Cancel on slot 2 must return to slot 1")

  -- Keyboard cancel from slot 2 -> also returns to slot 1!
  tap(128, 80, false)
  tap(64, 52, false)
  tap(60, 44, false)
  assert(b.commandSlot == 2 and b.pendingCommands[1].target == b.foes[2])
  press("x")
  assert(b.commandSlot == 1 and #b.pendingCommands == 0,
    "keyboard x on slot 2 must return to slot 1")

  -- 2. Toggle to SINGLE-SCREEN mode (F6) mid-battle and verify touch + cancel!
  setDual(false)
  capture("05-twins-single-field")
  -- On the message: a tap on a box shows the numbers of the HP.
  tap(128, 168, false)
  assert(b.menu == "command", "single-screen tap on field should open command menu")
  capture("06-twins-single-command")
  tap(128, 80, false)
  assert(b.menu == "moves", "single-screen tap on Fight should open moves")
  tap(64, 52, true)
  assert(b.menu == "target", "single-screen tap on Tackle should open target menu")
  capture("07-twins-single-target")
  tap(128, 172, false)
  assert(b.menu == "moves", "single-screen target Cancel tap should return to moves")
  tap(128, 172, false)
  assert(b.menu == "command", "single-screen moves Back tap should return to command")

  -- Complete a full 2v2 turn in single-screen via touch!
  local foe1Hp, foe2Hp = b.foes[1].hp, b.foes[2].hp
  tap(128, 80, false) -- Fight
  tap(64, 52, false)  -- Tackle
  tap(60, 44, false)  -- the foe on the left
  assert(b.commandSlot == 2)
  tap(128, 168, false) -- field -> command
  tap(128, 80, false) -- Fight
  tap(64, 52, false)  -- Scratch
  tap(196, 44, false) -- the foe on the right
  stepUntil(function() return b.phase == "choose" or b.phase == "done" end, 2400, "Twins turn resolution")
  assert(b.foes[1].hp < foe1Hp and b.foes[2].hp < foe2Hp, "both opposing Twins Pokémon should take damage")

  -- 3. Forced replacement after a faint in doubles (dual-screen).
  setDual(true)
  b.allies[1].hp = 0
  b:_save()
  b:_advance()
  stepUntil(function() return b.panel and b.panel.forced end, 1800, "doubles forced replacement panel")
  assert(b.panel.cursor == 1, "forced replacement starts at the one that fell")
  capture("08-twins-forced-replace")
  press("down")
  press("z")
  press("z")
  stepUntil(function() return b.phase == "choose" and not b.panel end, 1800, "replacement send-out")
  assert(b.activeSlots[1] == 3 and b.activeSlots[2] == 2, "Pidgey should replace slot 1 while partner stays in slot 2")
  capture("09-twins-after-replace")
  game.battle = nil

  -- 4. Bugsy (T21) enemy U-turn pivot + player U-turn forced switch panel.
  makePlayer(180, 3, 8, {
    {species = 123, level = 22, moves = {369, 33}, isStarter = true}, -- Scyther with U-turn (369)
    {species = 158, level = 22, moves = {55, 10}},
  })
  game:challenge("trainer", 21, function() end)
  local bugsy = assert(game.battle)
  bugsy.random = middle
  stepUntil(function() return bugsy.phase == "choose" end, 2400, "Bugsy choose prompt")
  assert(bugsy.foe.species == 123 and bugsy.trainer.battleMusic == 1118 and bugsy.trainer.victoryMusic == 1131)
  -- Make enemy Scyther use U-turn and survive player's weak Tackle -> pivots to Kakuna/Metapod!
  bugsy.foe.moves = {Rules.move(game.cart, 369, bugsy.foe.pp)}
  bugsy.ally.maxHp, bugsy.ally.hp = 300, 300
  bugsy.foe.maxHp, bugsy.foe.hp = 300, 300
  tap(128, 80, false) -- Fight
  tap(192, 52, false) -- Move 2 (Tackle)
  stepUntil(function() return bugsy.phase == "choose" end, 2400, "Bugsy Scyther U-turn pivot")
  assert(bugsy.foe.species ~= 123, "Bugsy Scyther should have pivoted out via U-turn")
  local scytherAlive = false
  for _, m in ipairs(bugsy.trainer.party) do
    if m.species == 123 and m.hp > 0 then scytherAlive = true end
  end
  assert(scytherAlive, "Bugsy Scyther must remain alive in reserves after U-turn")
  capture("10-bugsy-uturn-enemy")

  -- Player uses U-turn (Move 1) -> opens forced pivot switch panel -> switches in Totodile!
  bugsy.foe.maxHp, bugsy.foe.hp = 300, 300
  tap(128, 80, false) -- Fight
  tap(64, 52, false)  -- Move 1 (U-turn)
  stepUntil(function() return bugsy.panel and bugsy.panel.forced and bugsy.pivotSlot == 1 end,
    2400, "player U-turn forced switch panel")
  capture("11-player-uturn-panel")
  press("right") -- reserve slot 2 (Totodile)
  press("z")
  press("z")
  stepUntil(function() return bugsy.phase == "choose" and not bugsy.panel end, 2400, "player U-turn switch-in")
  assert(bugsy.active == 2 and bugsy.ally.species == 158, "player U-turn should bring in reserve Totodile")
  game.battle = nil

  -- 5. New location backdrops: Slowpoke Well B1F, Azalea Gym, Ilex Forest, Route 34.
  setDual(false)
  local scenes = {
    {name = "12-bg-well",    map = 177, x = 27,  z = 3,   species = 79, level = 6,  backdrop = 10, terrain = 5},
    {name = "13-bg-gym",     map = 180, x = 3,   z = 8,   trainer = 68,             backdrop = 8,  terrain = 9},
    {name = "14-bg-ilex",    map = 117, x = 32,  z = 10,  species = 46, level = 5,  backdrop = 3,  terrain = 5},
    {name = "15-bg-route34", map = 38,  x = 363, z = 420, species = 96, level = 10, backdrop = 0,  terrain = 2},
  }
  local bgPixels = {}
  for _, sc in ipairs(scenes) do
    makePlayer(sc.map, sc.x, sc.z, {{species = 155, level = 18, isStarter = true}})
    if sc.trainer then
      game:challenge("trainer", sc.trainer, function() end)
    else
      game:startBattle(sc.species, sc.level)
    end
    local f = assert(game.battle)
    stepUntil(function() return f.phase == "choose" end, 2400, "backdrop " .. sc.name)
    assert(f.backdrop == sc.backdrop, sc.name .. " backdrop mismatch: got " .. tostring(f.backdrop))
    assert(f.terrain == sc.terrain, sc.name .. " terrain mismatch: got " .. tostring(f.terrain))
    bgPixels[sc.name] = capture(sc.name)
    game.battle = nil
  end
  assert(bgPixels["12-bg-well"] ~= bgPixels["13-bg-gym"]
    and bgPixels["13-bg-gym"] ~= bgPixels["14-bg-ilex"]
    and bgPixels["14-bg-ilex"] ~= bgPixels["15-bg-route34"]
    and bgPixels["12-bg-well"] ~= bgPixels["14-bg-ilex"],
    "distinct locations must render distinct battle backdrops")

  game:applyOptions(original)
  assert(game:writeOptions())
  print("HeartGold azalea battle: Twins 2v2 HUD/target/touch/cancel (single+dual), forced replacement, Bugsy+player U-turn, and 4 backdrops passed")
end
