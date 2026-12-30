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
  for _, entry in ipairs(gen == 5 and { "OPTIONS", "RECOMP" } or { "OPTIONS" }) do
    if entry == "OPTIONS" then open()
    else
      key("escape")
      wait(40)
      game:openRecomp()
    end
    local last = game.menu.recomp:top()
    last.index = #last.view
    check(last.view[last.index].id == "launcher", "LAUNCHER is last in " .. entry)
    key("z")
    wait(60)
    local asks = game.mode == "confirm"
    if gen == 4 then asks = game.dialog ~= nil end
    check(asks and not game.leaving, "LAUNCHER asks first from " .. entry)
    for _ = 1, 4 do key("x") wait(20) end
    check(gen == 4 or not game.leaving, "and B stays")
  end
  love.event.quit(failed == 0 and 0 or 1)
end
