-- Start after mounting the cartridge, before openSlot captures save defaults.
local DSHost = require("src.mods.DSHost")
local State = require("src.core.game4.State")
local ModHost = {}

function ModHost.start(game)
  DSHost.start(game, game.version)
end

function ModHost.close(game)
  local loader = game.mods
  if loader and loader.game ~= game then return end
  if loader or game.adopted then State.close(game) end
  DSHost.close(game)
end

return ModHost
