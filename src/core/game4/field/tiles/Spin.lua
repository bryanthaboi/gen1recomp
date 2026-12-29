-- The spinners of Viridian Gym (64 to 67, stopped by 77): stepping onto one
-- sets off a slide, which is one scene from end to end. See ViridianGym.lua.
local Gym = require("src.core.game4.ViridianGym")
local Spin = {}

-- FieldSystem_ProcessStep: a trainer who sees the player comes first, and the
-- arrow then does nothing. Otherwise it comes before every other thing a step
-- can set off, and neither this step nor the way counts for anything.
function Spin.arrive(game)
  local p, events = game.player, game.events
  if events.thread or not Gym.arrow(game.world, p.map, p.x, p.z) or events:spotted() then return end
  require("src.core.game4.field.Phone").stop(game)
  game.buffer, game.route, game.follower = nil, nil, nil
  events.id = "spinner"
  events.thread = coroutine.create(function() coroutine.yield("task", Gym.slide(game)) end)
  events:update(0)
end

return Spin
