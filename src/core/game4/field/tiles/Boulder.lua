-- Boulders that Strength moves, and the holes they fall into.
-- The rules follow Task_PushBoulder in player_avatar_actions.c. While Strength
-- is in use (flag 2402, which every warp and map edge ends) walking into a
-- boulder pushes it one tile. The player stays behind and has to follow it.
-- Boulders are saved where they lie, with the other people of the map, and are
-- back in their places on the next visit. One that fell stays below.
local Movement = require("src.core.game4.field.Movement")
local Phone = require("src.core.game4.field.Phone")
local Travel = require("src.core.game4.field.Travel")
local Wander = require("src.core.game4.field.Wander")
local Boulder = {}

local rock, strength, rolls, fell = 84, "2402", 1574, 10015
local delta = {up={0,-1},down={0,1},left={-1,0},right={1,0}}
-- Field updates: a tile for the boulder, one more until the player is free, a
-- step on the spot for the player, and a turn from a standstill.
local stride, rest, onSpot, turn = 16, 1, 8, 3

-- The only holes are on B1F of the Ice Path, one for each boulder: where it
-- is, and the flag that hides the same boulder on the floor below. To the
-- land they are plain floor.
local holes = {[237]={
  [0]={x=11,z=10,below=494}, {x=10,z=18,below=495}, {x=18,z=7,below=496}, {x=19,z=19,below=497},
}}

local Push = {}
Push.__index = Push

-- how is what Game4 needs to let the Pokémon behind stand still.
local function push(game, boulder, dir, floor)
  local d = delta[dir]
  boulder.from = {x=boulder.x, z=boulder.z}
  boulder.x, boulder.z, boulder.floor = boulder.x + d[1], boulder.z + d[2], floor
  boulder.walk = setmetatable({target={x=boulder.x, z=boulder.z}}, {__index=boulder})
  game.stride = 1 + game.stride % 2
  game.motion = setmetatable({boulder=boulder, dx=d[1], dz=d[2], time=0, foot=game.stride, ticks=onSpot, how={}}, Push)
  game.motion:draw()
end

-- from is "turn" if this press turned the player around, and "slide" at the
-- end of a slide over ice.
function Boulder.bump(game, object, dir, from)
  local p = game.player
  if object.sprite ~= rock or not p.flags[strength] or from == "slide" then return end
  local barred, floor = game.world:barred(p.map, object, dir)
  if barred then return end
  -- From a standstill the first press only turns, so that nobody pushes a
  -- boulder that they just wanted to look at.
  if from == "turn" and not (game.matTime and game.time - game.matTime < 1.5 / Movement.rate) then
    game.turnGrace = game.time + turn / Movement.rate - 1e-8
    return true
  end
  Phone.stop(game)
  Travel.stop(game)
  game:effect(rolls)
  push(game, object, dir, floor)
  return true
end

function Push:draw()
  local boulder, back = self.boulder, 1 - math.min(1, self.time / stride)
  boulder.walk.x, boulder.walk.z = boulder.x - self.dx * back, boulder.z - self.dz * back
end

function Push:update(game, dt)
  self.time = self.time + dt * Movement.rate
  if self.time + 1e-6 < stride + rest then
    self:draw()
    -- Everybody else goes on with what they were doing.
    return Wander.update(game, dt)
  end
  local boulder, p = self.boulder, game.player
  boulder.from, boulder.walk, game.motion = nil, nil, nil
  require("src.mods.DSWorld").boulder(game, boulder.id, boulder.x, boulder.z)
  local hole = holes[p.map] and holes[p.map][boulder.id]
  if not hole or boulder.x ~= hole.x or boulder.z ~= hole.z then return end
  p.flags[tostring(boulder.flag)], p.flags[tostring(hole.below)] = true, false
  boulder.hidden = true
  game.events:begin(fell)
end

function Push:position(hero)
  hero.frame = Movement.pose(self.time, onSpot, self.foot)
  return 0
end

return Boulder
