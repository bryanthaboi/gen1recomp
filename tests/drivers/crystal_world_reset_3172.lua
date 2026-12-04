local U = require("tests.drivers.util")
local Save = require("src.core.gen2.Save")

return function(game)
  U.wait(60)
  local ok, err = pcall(function()
    local identity = os.getenv("POKEPORT_IDENTITY")
    assert(identity and identity ~= "" and identity ~= "pokemon-love2d"
      and identity ~= "pokeport-test-caches" and not identity:match("^g1r%-"), "use a fresh test identity")
    local mapId = "GOLDENROD_UNDERGROUND_SWITCH_ROOM_ENTRANCES"
    local world = assert(game.world)
    world:warpToMapId(mapId, 16, 5, "down")
    U.wait(40)
    assert(world.map.id == mapId)
    local key = assert(world:mapCallbackScript("MAPCALLBACK_TILES"))
    local gate = assert(world.scripts[key][1].event)
    local obj = assert(world.map.def.objects[1])
    local x, y = obj.x, obj.y
    local function door(expected, collision)
      local map = assert(game.world).map
      assert(map.id == mapId and map:blockId(8, 3) == expected, "wrong shutter block")
      assert(map:cellCollision(16, 6) == collision, "wrong shutter collision")
    end
    door(0x3e, 0x07)
    assert(not world.events:get(gate), "baseline door flag should be clear")
    assert(game:writeSave() ~= false, "could not save isolated baseline")
    local version = game.save.version
    for _, route in ipairs({ "continue", "returnToTitle", "softReset" }) do
      world = game.world
      world.events:set(gate, true)
      assert(world:runMapCallback("MAPCALLBACK_TILES"))
      door(0x2d, 0x00)
      world:moveObject(2, x + 1, y + 1)
      assert(obj.x == x + 1 and obj.y == y + 1, "object did not move")
      if route ~= "continue" then game[route](game) end
      game:continueGame(assert(Save.load(version)))
      U.wait(30)
      assert(not game.world.events:get(gate), "unsaved door flag leaked")
      door(0x3e, 0x07)
      assert(obj.x == x and obj.y == y, "unsaved object position leaked")
      print("PASS 3172 " .. route .. " restores unsaved map edits")
    end
    game.world.events:set(gate, true)
    assert(game.world:runMapCallback("MAPCALLBACK_TILES"))
    assert(game:writeSave() ~= false, "could not save the open door flag")
    game:continueGame(assert(Save.load(version)))
    U.wait(30)
    assert(game.world.events:get(gate), "saved door flag was lost")
    door(0x2d, 0x00)
    print("PASS 3172 the saved door flag reapplies the open shutter")
  end)
  if not ok then print("FAIL 3172 " .. tostring(err)) end
  love.event.quit(ok and 0 or 1)
end
