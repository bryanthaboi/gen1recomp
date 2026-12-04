local U = require("tests.drivers.util")
local Map = require("src.core.game3.map")
local Objects = require("src.core.game3.objects")
local Runtime = require("src.core.game3.runtime")

return function(game)
  for _ = 1, 900 do
    if game.phase == "boot" and game.boot then break end
    U.wait(1)
  end
  game:_handleBootAction({ action = "new_game", name = "RED" })
  U.wait(240)

  local ok, err = pcall(function()
    assert(Runtime.getSession(), "field did not boot")
    local tracked = setmetatable({}, { __mode = "v" })
    for cycle = 1, 4 do
      Map.load(nil, game, "FR_OAKS_LAB", { x = 6, y = 4, facing = "up" })
      local actor = assert(Objects.forDraw()[1], "lab did not spawn drawable objects")
      assert(cycle == 1 or tracked[cycle - 1] ~= actor, "map reload did not replace objects")
      tracked[cycle] = actor
      game:_drawFrame(240, 160)
    end
    collectgarbage("collect")
    collectgarbage("collect")
    for i = 1, 3 do
      assert(tracked[i] == nil, "field retained a prior map object from reload " .. i)
    end
    assert(tracked[4], "active map no longer has its object")
    print("PASS 3160 old LeafGreen lab objects are released after reload and draw")
  end)
  if not ok then print("FAIL 3160 " .. tostring(err)) end
  love.event.quit(ok and 0 or 1)
end
