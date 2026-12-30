-- Run with POKEPORT_DRIVER=tests/drivers/tap_walk.lua and POKEPORT_VERSION
-- set to red, gold, crystal or firered in an isolated test identity.
local U = require("tests.drivers.util")
local Tilt = require("src.render.Tilt")
local cases = {
  red = {walk={7,8}, sign={7,9}, door={5,5}},
  gold = {walk={10,7}, sign={8,8}, door={3,11}},
  firered = {walk={7,12}, sign={9,11}, door={6,7}},
}
cases.crystal = cases.gold

return function(game)
  local version = os.getenv("POKEPORT_VERSION")
  local test = assert(cases[version])
  U.wait(30)
  local function town()
    if test == cases.red then
      U.teleport(game, "PALLET_TOWN", 8, 10, "down")
    elseif test == cases.gold then
      game.world:setMap("NEW_BARK_TOWN", 8, 10, "down")
    else
      require("src.core.game3.map").load(nil, game, "FR_PALLET_TOWN", {x=8,y=10,facing="down"})
    end
    -- Keep the test's destination and return tiles free. Moving targets
    -- and re-planning are exercised separately in tests/engine/tap_walk.lua.
    local npcs = test == cases.firered and require("src.core.game3.objects").forDraw()
      or (test == cases.red and game.overworld or game.world).npcs
    for _, npc in ipairs(npcs) do npc.frozen = true end
    U.wait(70)
  end
  if test == cases.firered then
    game:_handleBootAction({action="new_game", name="RED"})
    U.wait(180)
  end
  town()

  local function tap(tile, touch)
    local v = assert(game.tapView, "missing field view")
    local x, y = tile[1]*16+8-v.camX, tile[2]*16+8-v.camY
    if v.angle > 0 then x,y = Tilt.groundPoint(x,y,v.width,v.height) end
    x,y = v.worldX+x*v.sx, v.worldY+y*v.sy
    if touch then
      game:touchpressed(42,x,y)
      game:touchreleased(42,x,y)
    else
      game:mousepressed(x,y,1,false)
      game:mousereleased(x,y,1,false)
    end
    local route = assert(game.tapWalk, ("tap ignored at %d,%d"):format(tile[1],tile[2]))
    assert(route.goal.x == tile[1] and route.goal.y == tile[2], "wrong tile")
    return route.field
  end

  local function waitFor(done, message)
    for _ = 1, 420 do
      if done() then return end
      U.wait(1)
    end
    local route = game.tapWalk
    local p = test == cases.firered and require("src.core.game3.player")
      or (test == cases.red and game.overworld or game.world).player
    error(("%s at %s (%d,%d), %s"):format(message, tostring(game.tapView and game.tapView.map),
      p.cellX, p.cellY, route and "walking" or "stopped"))
  end

  local field = tap(test.walk)
  local p = field.player
  waitFor(function() return p.moving end, "no movement")
  U.tap(game, "b")
  assert(not game.tapWalk, "manual input did not cancel")
  U.wait(25)
  Tilt.setLevel(2)
  U.wait(30)
  tap(test == cases.firered and {11,9} or {8,10}, true)
  waitFor(function() return p.moving end, "no return step")
  tap(test.walk, true)
  waitFor(function() return not game.tapWalk end, "walk stuck")
  assert(p.cellX == test.walk[1] and p.cellY == test.walk[2],
    ("missed destination, ended at %d,%d"):format(p.cellX,p.cellY))
  print("PASS tap, retarget, manual cancel and tilt", version)

  tap(test.sign)
  assert(game.tapWalk.goal.use, "sign not recognized")
  waitFor(function() return not field.ready() end, "sign did not open")
  assert(math.abs(p.cellX-test.sign[1])+math.abs(p.cellY-test.sign[2]) == 1, "wrong sign position")
  U.wait(5)
  assert(not game.tapWalk, "dialogue did not cancel")
  print("PASS sign", version)
  for _ = 1, 60 do
    if field.ready() then break end
    U.tap(game, "a")
    U.wait(5)
  end
  assert(field.ready(), "dialogue stuck")
  require("src.render.Zoom").step(-2, 5)
  Tilt.setLevel(0)
  U.wait(30)
  tap(test.door, true)
  assert(game.tapWalk.goal.warp, "door not recognized")
  waitFor(function() return p.moving end, "no step toward door")
  if os.getenv("POKEPORT_BACKGROUND") == "1" then game:focus(false) end
  game:focus(true)
  assert(game.tapWalk, "focus change dropped the door destination")
  waitFor(function() return game.tapView and game.tapView.map ~= field.id end, "door did not warp")
  U.wait(90)
  assert(not game.tapWalk, "walk survived map change")
  print("PASS door", version)
  local interior = game.tapView.map
  local room = test == cases.firered and require("src.core.game3.tap_field").new(game)
    or require("src.world.TapField").new(game, test == cases.red and 1 or 2)
  local mat
  for y = 0, 20 do
    for x = 0, 20 do
      if room.inside(x,y) and room.warp(x,y) and room.exit(x,y) == "down" then
        mat = {x,y}
      end
    end
  end
  assert(mat, "room has no exit mat")
  do
    waitFor(room.ready, "room did not settle")
    local v = game.tapView
    local x,y = v.worldX+(mat[1]*16+8-v.camX)*v.sx, v.worldY+(mat[2]*16+24-v.camY)*v.sy
    game:mousepressed(x,y,1,false)
    game:mousereleased(x,y,1,false)
    assert(game.tapWalk and game.tapWalk.goal.exit=="down", "exit mat not recognized")
    waitFor(function() return game.tapView and game.tapView.map ~= interior end, "exit failed")
    print("PASS exit", version)
    U.wait(90)
  end

  local target
  if test == cases.red then
    U.teleport(game, "PALLET_TOWN", 10, 1, "up")
    target = {10,-2}
  elseif test == cases.gold then
    game.world:setMap("NEW_BARK_TOWN", 1, 9, "left")
    target = {-2,9}
  else
    require("src.core.game3.map").load(nil, game, "FR_PALLET_TOWN", {x=12,y=1,facing="up"})
    target = {12,-2}
  end
  U.wait(50)
  local border = tap(target)
  local cross = assert(game.tapWalk.goal.cross, "neighbor not recognized")
  waitFor(function() return border.currentId() == cross.id end, "did not cross map boundary")
  waitFor(function() return not game.tapWalk and not border.player.moving end, "walk across boundary stuck")
  assert(border.player.cellX == cross.x and border.player.cellY == cross.y, "stopped short after crossing")
  print("PASS connected maps", version)
  local x, y
  if test == cases.red then
    x,y = 40,8
    U.teleport(game,"ROUTE_4",x,y,"down")
  elseif test == cases.gold then
    x,y = 4,10
    game.world:setMap("ROUTE_30",x,y,"down")
    game.world.noWildEncounters = true
  else
    x,y = 34,2
    require("src.core.game3.map").load(nil,game,"FR_ROUTE_22",{x=x,y=y,facing="down"})
  end
  U.wait(60)
  local landing = {x,y+3}
  local ledge = tap(landing)
  local jumper = ledge.player
  waitFor(function() return jumper.ledgeHop or jumper.jumping end,"did not jump")
  waitFor(function() return not game.tapWalk and not jumper.moving end,"jump stuck")
  assert(jumper.cellX == landing[1] and jumper.cellY == landing[2],
    ("stopped at %d,%d instead of %d,%d"):format(jumper.cellX,jumper.cellY,x,y+3))
  print("PASS jump and continue",version,x,y)
  if test == cases.red then
    U.teleport(game,"ROUTE_4",44,6,"right")
    U.wait(30)
    local side = tap({46,6}).player
    waitFor(function() return side.ledgeHop end,"did not jump right")
    waitFor(function() return not game.tapWalk end,"side jump stuck")
    assert(side.cellX == 46 and side.cellY == 6,"wrong horizontal landing")

    U.teleport(game,"ROUTE_4",13,16,"down")
    U.wait(30)
    local seam = tap({13,18})
    waitFor(function() return seam.player.ledgeHop end,"missed boundary jump")
    waitFor(function() return not game.tapWalk and not game.overworld.player.moving end,"boundary jump stuck")
    local landed = game.overworld.player
    assert(game.overworld.map.id == "ROUTE_3" and landed.cellX == 63 and landed.cellY == 0,
      "wrong boundary landing")
    print("PASS horizontal and connected ledges",version)
  end
  love.event.quit()
end
