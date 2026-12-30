return function(game)
  local gen = require("src.core.GameVersion").generation()
  local dir = assert(os.getenv("POKEPORT_SHOT_DIR"), "pass a shot folder")
  local Tilt = require("src.render.Tilt")
  local U = dofile("tests/drivers/util.lua")
  local failed = 0
  local function check(ok, name)
    if not ok then failed = failed + 1 end
    print((ok and "PASS " or "FAIL ") .. gen .. " " .. name)
  end
  local options = gen == 5 and game.host or game.options
  options.pipelines, options.tilt = {}, 0
  options[require("src.core.ds.Zoom").key()] = 0
  local p
  if gen == 4 then
    game.title = nil
    p = require("src.core.game4.Profile").new(0, "Ethan")
    p.map, p.x, p.z, p.dir = 60, 694, 398, "down"
    p.starter, p.optionsButton, p.canSave, p.delivered, p.eggReturned = 155, true, true, true, true
    p.party = { { species = 155, level = 50, moves = { 33 }, pp = { ["33"] = 35 } } }
    require("src.core.game4.battle.Roster").prepare(game.cart, p)
    game.player, game.battle = p, nil
    game:place()
    game.fade = nil
  else
    game.opening = nil
    p = game.player
    p.map, p.x, p.y, p.dir, p.gender, p.name, p.stage = "town", 786, 740, "down", "boy", "Hilbert", 4
    game.fresh, game.season = nil, 1
    game.background, game.mode, game.script = "field", "field", nil
  end
  local function wait(n) for _ = 1, n or 30 do coroutine.yield() end end
  local function free() if gen == 4 then game.events.thread, game.dialog = nil, nil else game.script = nil end end
  local function key(k)
    game:keypressed(k)
    game:keyreleased(k)
    wait(3)
  end
  local function shot(name)
    game.shortcutHint, game.hint = nil, nil
    assert(U.still(game, dir .. "/" .. gen .. "_" .. name .. ".png"), "no picture")
  end
  local function dual(on)
    if game.dualScreen ~= on then key("f6") end
    wait(4)
  end
  local function open()
    free()
    if gen == 4 then
      game.menu = require("src.core.game4.FieldMenu").new(game)
      game.menu:choose(game, 7)
    else
      game.mode = "menu"
      game.menu:begin(game.player, true, game)
      game:menuAction(5)
    end
    wait(40)
  end
  wait()
  dual(false)
  open()
  local menu = game.menu.recomp
  check(menu ~= nil, "OPTIONS opens")
  local root, order = menu:top(), {}
  for i, row in ipairs(root.view) do order[i] = row.id end
  print("ORDER", table.concat(order, " "))
  shot("root")
  for i, row in ipairs(root.view) do
    if row.group then
      root.index = i
      key("z")
      local ids = {}
      for n, member in ipairs(menu:top().view) do ids[n] = member.id end
      print("GROUP", row.id, table.concat(ids, " "))
      shot(row.id:gsub("group.", ""))
      if row.id == "group.extras" then
        for level = 1, 4 do
          key("right")
          check(Tilt.level == level % 4 and options.tilt == level % 4, "tilt row " .. Tilt.levelLabel())
        end
      elseif row.id == "group.speed" then
        local function speed() return gen == 4 and p.settings[1] + 1 or p.speed or 2 end
        local before = speed()
        key("right")
        check(speed() == before % 3 + 1, "text speed steps")
        shot("typing")
        key("left")
        check(speed() == before, "and back")
      end
      check(menu:top() ~= root, row.id .. " stays open")
      key("x")
      check(menu:top() == root, "back from " .. row.id)
    end
  end
  root.index = #root.view
  key("up")
  shot("end")
  dual(true)
  root.index = 1
  key("z")
  wait(60)
  shot("dual")
  key("x")
  key("x")
  wait(60)
  check(not game.menu or not game.menu.recomp, "closes")
  key("x")
  wait(60)
  dual(false)
  shot("after")
  open()
  local last = game.menu.recomp:top()
  last.index = #last.view
  check(last.view[last.index].id == "launcher", "LAUNCHER is last")
  key("z")
  wait(60)
  local asks = game.mode == "confirm"
  if gen == 4 then asks = game.dialog ~= nil end
  check(asks and not game.leaving, "LAUNCHER asks first")
  for _ = 1, 4 do key("x") wait(20) end
  check(gen == 4 or not game.leaving, "and B stays")
  love.window.setMode(390, 844, { resizable = true })
  if gen == 4 then
    for _, early in ipairs({ true, false }) do
      free()
      p.optionsButton = not early
      game.menu = require("src.core.game4.FieldMenu").new(game)
      check(game.menu.icons[7] and game.menu.icons[8], early and "OPTIONS and EXIT before the story gives OPTIONS" or "OPTIONS and EXIT")
      shot(early and "menu_early" or "menu")
      local left, top, scale = require("src.core.game4.Preferences").viewport(false)
      game:mousepressed(left + 2 * scale * 124, top + 2 * scale * 122, 1, false)
      check(game.menu.recomp, "a tap opens OPTIONS")
      game.menu = nil
    end
  else
    for _, stage in ipairs({ 0, 4 }) do
      free()
      p.stage, game.mode = stage, "menu"
      game.menu.openAt, game.menu.closeAt = nil, nil
      game.menu:begin(p, true, game)
      check(game.menu:focus(5), "OPTIONS at stage " .. stage)
      shot("menu_" .. stage)
    end
  end
  local function tap(x, y)
    local left, top, scale = require("src.core.game4.Preferences").viewport(game.dualScreen)
    game:mousepressed(left + 2 * scale * x, top + 2 * scale * (y + (game.dualScreen and 192 or 0)), 1, false)
    game:mousereleased(0, 0, 1)
    wait(40)
  end
  for _, screens in ipairs({ false, true }) do
    if gen == 4 then
      for _, name in ipairs({ "title", "dialog", "menu", "fade" }) do game[name] = nil end
      game.player = p
      game:place()
      game.fade = nil
    else
      p.stage = 4
      game.player, game.opening, game.season = p, nil, 1
      game.background, game.mode, game.script = "field", "field", nil
    end
    dual(screens)
    wait(20)
    local function menu()
      free()
      if gen == 4 then game.menu = require("src.core.game4.FieldMenu").new(game)
      else
        game.mode = "menu"
        game.menu:begin(p, true, game)
        game.menu.openAt, game.menu.closeAt = nil, nil
      end
      wait(4)
    end
    local name = screens and "two screens" or "one screen"
    menu()
    shot("exit_menu_" .. (screens and 2 or 1))
    if gen == 4 then tap(124, 162) else tap(44, 180) end
    wait(60)
    shot("exit_ask_" .. (screens and 2 or 1))
    key("z")
    wait(60)
    check(game.player == p and (gen == 4 and game.menu or game.mode == "menu"), "EXIT asks on NO and returns to the menu, " .. name)
    menu()
    if gen == 4 then game.menu.cursor = 8 else game.menu:focus(8) end
    key("z")
    wait(150)
    key("up")
    key("z")
    wait(60)
    if gen == 4 then
      check(game.title and game.title.mode == "title" and not game.title.opening and not game.player, "YES is the title screen, " .. name)
    else
      check(game.mode == "title" and not game.leaving and game.player ~= p, "YES is the title screen, " .. name)
    end
    shot("exit_title_" .. (screens and 2 or 1))
    key("z")
    wait(200)
    check(gen == 4 and game.title.mode ~= "title" or gen == 5 and game.mode ~= "title", "and the title goes on, " .. name)
  end
  love.event.quit(failed == 0 and 0 or 1)
end
