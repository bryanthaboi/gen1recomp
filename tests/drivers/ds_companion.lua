-- Both DS screens on two displays, the second one pretended. COMPANION_SIZE=1920x1080.
return function(game)
  local gen = require("src.core.GameVersion").generation()
  local dir = assert(os.getenv("POKEPORT_SHOT_DIR"), "pass a shot folder")
  local U = dofile("tests/drivers/util.lua")
  local Bridge = require("src.render.SecondScreen")
  local queue, frames, last = {}, 0, nil
  Bridge.detected = function() return true end
  Bridge.builtIn = function() return true end
  Bridge.setEnabled = function() end
  Bridge.push = function(image)
    frames, last = frames + 1, image:encode("png")
    return true
  end
  Bridge.pollTouch = function() return table.remove(queue, 1) end
  local w, h = (os.getenv("COMPANION_SIZE") or "1920x1080"):match("(%d+)x(%d+)")
  love.window.updateMode(tonumber(w), tonumber(h), { resizable = true, minwidth = 1, minheight = 1 })
  local options = gen == 5 and game.host or game.options
  options.dualScreen, game.dualScreen, options.game5 = true, true, { dualScreen = true }
  if gen == 4 then
    local p = require("src.core.game4.Profile").new(0, "Ethan")
    p.map, p.x, p.z, p.dir = 60, 694, 398, "down"
    p.starter, p.level, p.delivered, p.eggReturned = 155, 10, true, true
    p.party = { { species = 155, level = 50, moves = { 33 }, pp = { ["33"] = 35 } } }
    require("src.core.game4.battle.Roster").prepare(game.cart, p)
    game.title, game.player, game.battle = nil, p, nil
    game:applyOptions(options)
    game:place()
    game.fade, game.areaTimer = nil, 0
  else
    local p = game.player
    game.opening = nil
    p.map, p.x, p.y, p.dir, p.gender, p.name, p.stage = "town", 786, 740, "down", "boy", "Hilbert", 4
    game.fresh, game.banner, game.season = nil, nil, 1
    game.background, game.mode, game.script = "field", "field", nil
    game:applyDisplay()
  end
  local function shot(name)
    local after, stop = frames + 2, love.timer.getTime() + 5
    while frames < after and love.timer.getTime() < stop do coroutine.yield() end
    assert(last, "nothing reached the display")
    assert(U.still(game, ("%s/%d_top_%s.png"):format(dir, gen, name)), "no picture")
    local file = assert(io.open(("%s/%d_bottom_%s.png"):format(dir, gen, name), "wb"))
    file:write(last:getString())
    file:close()
  end
  local function settle(n)
    for _ = 1, n do
      if gen == 4 then game.events.thread, game.dialog, game.motion = nil, nil, nil
      else game.mode, game.script = "field", nil end
      coroutine.yield()
    end
  end
  local ok = true
  local function check(value, name)
    ok = ok and value
    print((value and "PASS " or "FAIL ") .. name)
  end
  settle(40)
  local limit = love.timer.getTime() + 8
  while frames < 5 and love.timer.getTime() < limit do settle(1) end
  shot("field")
  check(require("src.core.ds.Companion").apart() and frames > 1, "the lower screen went to the display")
  check(game.layer ~= nil, "the field fills the window")
  if gen == 4 then
    queue = { "down,140,330", "up,140,330" }
    for _ = 1, 90 do coroutine.yield() end
    check(game.menu ~= nil, "a tap on the display opened the menu")
  else
    game:press("start")
    for _ = 1, 60 do coroutine.yield() end
    local before = game.mode
    queue = { "down,120,90", "up,120,90" }
    for _ = 1, 90 do coroutine.yield() end
    check(game.mode ~= before, "a tap on the display chose from the menu: " .. tostring(before) .. " " .. tostring(game.mode))
  end
  shot("menu")
  love.event.quit(ok and 0 or 1)
end
