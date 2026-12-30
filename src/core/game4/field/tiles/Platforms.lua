-- The magma of Blackthorn Gym (44): only the platforms that float on it can be
-- walked on. A step onto one of their buttons sets them off. The platforms
-- are in BlackthornGym.lua.
-- It also keeps the partner in its Ball where a script said so (op 783).
local Gym = require("src.core.game4.BlackthornGym")
local Platforms = {}

local delta = {up={0,-1},down={0,1},left={-1,0},right={1,0}}

function Platforms.step(_, p, dir, attr)
  if p.map ~= Gym.map or attr % 256 ~= Gym.magma then return end
  local d = delta[dir]
  if not Gym.under(p, p.x + d[1], p.z + d[2]) then return false end
end

-- FieldSystem_ProcessStep: the button comes before every other thing a step
-- can set off, but a trainer who sees the player comes first, and the button
-- then stays as it is.
function Platforms.arrive(game)
  local p, events = game.player, game.events
  if p.recalled then game.follower = nil end
  if p.map ~= Gym.map or events.thread then return end
  local i, action = Gym.button(p, p.x, p.z)
  if not i or events:spotted() then return end
  require("src.core.game4.field.Phone").stop(game)
  game.buffer = nil
  events.id = "platform "..i
  events.thread = coroutine.create(function() coroutine.yield("task", Gym.ride(game, i, action)) end)
  events:update(0)
end

-- Every map lets the partner out again, but Continue does not.
function Platforms.enter(game, via)
  if via ~= "boot" then game.player.recalled = nil end
end

return Platforms
