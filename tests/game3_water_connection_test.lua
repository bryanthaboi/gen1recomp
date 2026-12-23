package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
require("src.core.GameVersion").set("emerald")
local Collision = require("src.core.game3.collision")
local Field = require("src.core.game3.field")
local FieldMoves = require("src.core.game3.field_moves")
local ItemUse = require("src.core.game3.item_use")
local Map = require("src.core.game3.map")
local Player = require("src.core.game3.player")
local Runtime = require("src.core.game3.runtime")
local Space = require("src.core.game3.scripting.space")
local Scripts = require("src.core.game3.scripting.interaction_scripts")

-- A small version of Mossdeep's west shore. The player stands on land
-- at (0,1). The west connection has an offset of -1, so the water is (3,2).
local function layout()
  local cells = {}
  for i = 1, 16 do cells[i] = 0 end
  return {
    width = 4, height = 4, pair = "shore", cells = cells,
    collArray = function() return cells end,
    collAt = function(_, x, y) return cells[y * 4 + x + 1] end,
    midAt = function(_, x, y) return cells[y * 4 + x + 1] end,
    elevAt = function(self, x, y) return self:collAt(x, y) == 0x29 and 1 or 3 end,
  }
end

local shore = { midLayout = layout(), connections = {west = {map = "EM_ROUTE124", offset = -1}} }
local sea = { midLayout = layout() }
local maps = { EM_MOSSDEEP_CITY = shore, EM_ROUTE124 = sea }
local session = { version = "emerald", map = "EM_MOSSDEEP_CITY", party = {{moves = {57}}} }
local game = { data = {maps = maps}, session = session, save = {position = {}} }
Runtime.active, Runtime.session, Runtime._game = true, session, game
Field._session = session
Space.store = {flags = {[FieldMoves.badgeFlag("SURF")] = true}}
Scripts.behaviors.shore = {[0x29] = 0x15}
shore.midLayout.cells[9] = 0x29
sea.midLayout.cells[12] = 0x29
Collision.bindMap(game, session.map, shore)
Map.loadNeighborsDepth1(game, shore)
Player.reset(0, 1, "left")

T.check(Collision.isWater(0, 2), "local water still works")
T.check(not Collision.isWater(-1, 0), "neighbor land")
T.check(not Collision.isWater(-1, 3), "outside the offset span")
T.check(not Collision.isWater(4, 1), "no east connection")
T.check(not Collision.isWater(-2, 1), "beyond the adjacent strip")
T.check(not Collision.isWater(-1, -1), "no diagonal connections")
T.check(Collision.isWater(-1, 1), "water across the connection")
Player.facing = "down"
T.check(ItemUse.canFish(), "local water still accepts the rod")
Player.facing = "right"
T.check(not ItemUse.canFish(), "local land rejects the rod")
Player.facing = "left"
T.check(ItemUse.canFish(), "cast from the shore")
T.eq(Field.rseWaterScript(-1, 1), "EventScript_UseSurf", "Surf prompt on the shore")
T.eq(session.map, "EM_MOSSDEEP_CITY", "looking across the edge does not move the player")
Player.surfing = true
T.check(ItemUse.canFish(), "surfable behavior comes from the far side")
Scripts.behaviors.shore[0x29] = 0x13
T.check(not ItemUse.canFish(), "waterfalls still reject the rod")
Scripts.behaviors.shore[0x29] = 0x15
Player.surfing = false
T.check(not Collision.tryConnection(game, 0, 1, "left"), "cannot walk onto water")

-- A moving NPC can occupy the landing while the Surf animation plays.
local Ghosts = require("src.core.game3.ghosts")
Ghosts._pools.EM_ROUTE124 = {order = {1}, byId = {
  {visible = true, moving = true, cellX = 2, cellY = 2, targetX = 3, targetY = 2}
}}
local released = 0
T.check(not Player.startSurfing(game, function() released = released + 1 end), "reserved landing")
T.eq(released, 1, "rejected hop releases the field")
T.check(not Player.moving and not Player.surfHopping, "no hop into the occupied tile")
T.eq(session.map, "EM_MOSSDEEP_CITY", "blocked Surf stays on shore")
Ghosts.clear()

-- Keep the real connection, coordinate remap, jump and landing. Only
-- replace the full map loader, which would require imported game data.
Map.load = function(_, g, id, opts)
  T.eq(id, "EM_ROUTE124", "load the connected map")
  T.check(opts.seamless and opts.keepScript, "preserve the field effect")
  session.map = id
  Collision.bindMap(g, id, maps[id])
end
local done = 0
T.check(Player.startSurfing(game, function() done = done + 1 end), "start Surf")
T.check(Player.surfHopping and Player.jumping, "cross with the regular Surf hop")
T.eq(Player.cellX, 4, "begin one step outside the destination")
for _ = 1, Player.stepFrames do Player.tick(game) end
T.eq(Player.cellX, 3, "land on the last column")
T.eq(Player.cellY, 2, "apply the connection offset once")
T.check(Player.surfing and not Player.moving, "finish on water")
T.eq(game.save.position.map, "EM_ROUTE124", "save the destination map")
T.eq(game.save.position.x, 3, "save the landing column")
T.eq(game.save.position.y, 2, "save the landing row")
T.eq(done, 1, "release the field once")
T.finish("game3_water_connection")
