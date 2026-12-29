-- Ice (32): whoever steps on it slides on the same way until something stops
-- them, and can then walk off in any direction. The blocks that slide on it
-- are in MahoganyGym.lua.
-- The rules follow ForcedMovement_Ice in player_avatar_movement.c. game.ice is
-- one slide: its speed, the loose block it ends at, and the way the player
-- looks if that isn't the way they go. None of it is saved: nobody can save on
-- the way, and after Continue the player stands still, even on ice.
local Gym = require("src.core.game4.MahoganyGym")
local Travel = require("src.core.game4.field.Travel")
local Ice = {}

local delta = {up={0,-1},down={0,1},left={-1,0},right={1,0}}
local opposite = {up="down",down="up",left="right",right="left"}
-- Field updates per tile at each speed. Downhill it gets faster, uphill
-- slower, and at the end of that the player drifts back one tile. No ice in
-- the game slopes, so only the Bicycle brings any speed along.
local paces, fastest, back = {[0]=4,3,2,2}, 3, 16

local function onIce(world, at) return (world:tile(at.map, at.x, at.z) or 0) % 256 == Gym.ice end

-- Whether the ground rises (1) or falls (-1) a quarter of a tile ahead.
local function slope(world, at, dir)
  if not at.y then return 0 end
  local d = delta[dir]
  local y = world:height(at.map, at.x + d[1] / 4, at.z + d[2] / 4, at.y)
  return y > at.y and 1 or y < at.y and -1 or 0
end

local function step(game, at, dir)
  local p = game.player
  return game.world:step(at.map, at.x, at.z, dir, p.starter, p.liftUp, {y=at.y, travel=p.travel})
end

-- The player looks elsewhere all the way.
local function looking(ticks, face)
  return {ticks=ticks, pose=face and function(hero) hero.dir = face end or nil}
end

function Ice.arrive(game, dest)
  local ice, world, p = game.ice, game.world, game.player
  game.ice = nil
  if ice and ice.face then p.dir = ice.face end
  if ice and ice.back then return end
  if not onIce(world, dest) then
    if ice and Travel.riding(p) then Travel.bump(game) end
    return
  end
  local dir = dest.dir
  local face = ice and ice.face
  -- A trainer who speaks up on the way turns the player around, but the slide
  -- goes on as before.
  local eyes = game.events.spotted and game.events:spotted(dest)
  if eyes then face = opposite[eyes[1].dir] end
  if face == dir then face = nil end
  local free, _, other = step(game, dest, dir)
  if not free then
    -- The step that Game4 tries now ends in bump, or in nothing at all.
    Travel.stop(game)
    if face then return end
    if other and Gym.loose(other) then game.ice = {block=other} end
    return dir
  end
  local speed = ice and ice.speed or Travel.riding(p) and game.bike and game.bike.speed or 0
  speed = math.min(fastest, speed - slope(world, dest, dir))
  if speed < 0 then
    if not step(game, dest, opposite[dir]) then return end
    game.ice = {back=true, face=face or dir}
    return opposite[dir], looking(back, face or dir)
  end
  game.ice = {speed=speed, face=face}
  return dir, looking(paces[speed], face)
end

-- Only somebody who slides is fast enough to push a block.
function Ice.bump(game, object, dir)
  local ice = game.ice
  if not ice or ice.block ~= object then return end
  game.ice = nil
  return Gym.push(game, object, dir)
end

function Ice.enter(game, via)
  if via ~= "connection" then game.ice = nil end
end

return Ice
