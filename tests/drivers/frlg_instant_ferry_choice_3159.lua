local U = require("tests.drivers.util")
local Choice = require("src.ui.game3.choice")
local Map = require("src.core.game3.map")
local Message = require("src.ui.game3.message")
local Space = require("src.core.game3.scripting.space")

return function(game)
  for _ = 1, 900 do
    if game.phase == "boot" and game.boot then break end
    U.wait(1)
  end
  game:_handleBootAction({ action = "new_game", name = "RED" })
  U.wait(240)

  local show = Message.show
  local ok, err = pcall(function()
    local origin = "FR_TWO_ISLAND_HARBOR"
    Map.load(nil, game, origin, { x = 8, y = 5, facing = "down" })
    U.wait(60)
    assert(Space.mapId == origin, "Two Island harbor did not load")
    Message.show = function(text, opts)
      opts = opts or {}
      opts.speed = 0
      return show(text, opts)
    end
    U.tap(game, "a")
    U.wait(12)
    assert(Choice.active and Choice.cursor == 1 and #Choice.options == 3,
      "opening A press skipped the destination list")
    local shot = assert(os.getenv("POKEPORT_SHOT_DIR")) .. "/3159_destination_menu.png"
    assert(U.still(game, shot), "destination menu capture failed")
    print("PASS 3159 one A press leaves the destination list open")
    U.tap(game, "down")
    assert(Choice.cursor == 2, "down did not move to the second destination")
    U.tap(game, "a")
    assert(not Choice.active, "fresh A press did not accept the destination")
    for _ = 1, 120 do
      if Space.mapId ~= origin then break end
      U.tap(game, "a")
      U.wait(12)
    end
    assert(tostring(Space.mapId):find("THREE_ISLAND", 1, true),
      "ferry did not sail to Three Island: " .. tostring(Space.mapId))
    print("PASS 3159 fresh input sails to Three Island")
  end)
  Message.show = show
  if not ok then print("FAIL 3159 " .. tostring(err)) end
  love.event.quit(ok and 0 or 1)
end
