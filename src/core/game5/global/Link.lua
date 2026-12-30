local GameVersion = require("src.core.GameVersion")
local Shared = require("src.core.game4.global.Link")
local Terminal = require("src.online.global.Terminal")
local Link = { job = Shared.job }

function Link.write(game)
  local writer = game.home and "src.core.game5.Persistence" or "src.core.game5.Lifecycle"
  local ran, ok = pcall(require(writer).write, game)
  return ran and ok == true
end

function Link.terminal(game)
  local p = game.player
  return Terminal.new({ version = GameVersion.get(), transport = Link.transport,
    save = function() return game.player end, write = function() return Link.write(game) end,
    name = function() return p.name end, gender = function() return p.gender == "girl" and 1 or 0 end })
end

return Link
