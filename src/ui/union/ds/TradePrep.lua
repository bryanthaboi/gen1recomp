local Page = require("src.ui.union.ds.Page")

local Screen = {}

function Screen.open(game, model, onDone)
  return Page.open(game.unionRoom.ui, "trade", model, onDone)
end

return Screen
