-- The ground of the Safari Zone, where the player places objects and takes
-- them away again (field_control.c), and its Safari Balls.
local Place = require("src.core.game4.safari.Place")
local Zone = require("src.core.game4.safari.Zone")
local ballsOut = 8803

return {
  action=Place.script,
  -- The game is over without Balls. After a battle that is told at once, so
  -- this is only for someone who still walks about.
  arrive=function(game, dest)
    local p = game.player
    if dest.map == Zone.map and Zone.active(p) and Zone.balls(p) == 0 then game.events:begin(ballsOut) end
  end,
  -- Flying out, or waking up in a Pokémon Center, ends the visit too.
  enter=function(game)
    local p = game.player
    if Zone.active(p) and p.map ~= Zone.map and p.map ~= Zone.gate then p.flags["2407"] = nil end
  end,
}
