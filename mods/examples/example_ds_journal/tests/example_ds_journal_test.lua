-- ROM-free. Load the shipped mod through the sandbox on each DS host.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.modkit")
local Runtime = require("src.mods.Runtime")
local g = love.graphics
local rectangle, printText = g.rectangle, g.print
local box, label
g.rectangle = function(_, x, y, w, h) box = { x = x, y = y, w = w, h = h } end
g.print = function(text) label = text end

for _, version in ipairs({ "heartgold", "soulsilver", "black", "white" }) do
  local run = T.sdk.loadMod("mods/examples/example_ds_journal", { version = version, data = {} })
  local journal = assert(run.loader.exports.example_ds_journal)
  local game = { roaming = function(self) return not self.menu end }
  run.loader.game = game
  local view = { gameX = 83, gameY = 37, gameWidth = 384, gameHeight = 288, scale = 1.5 }
  local calls = 0
  local function vanilla(host, viewport)
    calls = calls + 1
    T.check(host == game and viewport == view, "passes the HUD arguments through")
  end
  local function render()
    box, label = nil, nil
    Runtime.call("render.hud", vanilla, game, view)
  end
  T.eq(journal.steps, 0, version .. " begins a fresh session")
  Runtime.emit("game.ready", { game = game })
  T.check(journal.ready, "the game is ready before the first map")
  render()
  T.eq(label, nil, "no field counter on the title screen")

  local mapId
  if version == "heartgold" or version == "soulsilver" then
    game.player = { map = 37, x = 448, y = 0, z = 470 }
    require("src.core.game4.State").adopt(game)
    game.scene = { height = function() return 0 end }
    mapId = "ROUTE_33"
  else
    game.mods, game.modStatus = run.loader, run.loader:status()
    game.background = "field"
    game.version = version
    game.player = require("src.core.game5.Profile").new(version)
    game.field = { zone = function() return { id = 391 } end }
    require("src.core.game5.Lifecycle").enter(game, true)
    mapId = "ZONE_391"
  end
  render()
  T.eq(journal.mapId, mapId, "reads the active map via world:current")
  if journal.generation == 5 then
    require("src.core.game5.Lifecycle").stepped(game)
  else
    Runtime.emit("map.entered", { mapId = mapId })
    Runtime.emit("world.stepped", { mapId = mapId })
  end
  render()
  T.eq(journal.entries, 1, "counts the map entry")
  T.eq(journal.steps, 1, "rendering does not advance steps")
  T.eq(label, "Steps 1", "shows the session count")
  T.check(box and box.x > view.gameX + view.gameWidth / 2 and box.y >= view.gameY
    and box.x + box.w <= view.gameX + view.gameWidth
    and box.y + box.h <= view.gameY + view.gameHeight, "counter stays inside primary LCD")
  game.menu = { recomp = true }
  render()
  T.eq(label, nil, "counter hides behind a menu")
  T.eq(journal.draws, 2, "only field renders draw the counter")
  T.eq(calls, 4, "every HUD call reaches the next handler once")
  T.eq(#run.errors, 0, "healthy callbacks")
  run.release()
end
g.rectangle, g.print = rectangle, printText
T.finish("example_ds_journal")
