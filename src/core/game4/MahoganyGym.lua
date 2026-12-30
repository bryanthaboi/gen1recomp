-- Mahogany Gym: blocks of ice stand on its floor and slide away when somebody
-- slides into them. A block that hits another freezes to it for good, or until
-- the player comes back in. The Seafoam Islands have the same blocks.
-- The rules follow pokeheartgold's field_misc_events.c.
local Movement = require("src.core.game4.field.Movement")
local Wander = require("src.core.game4.field.Wander")
local Gym = {sprite=406, ice=32}

local hit, slides, joins = 2309, 2310, 2311
local delta = {up={0,-1},down={0,1},left={-1,0},right={1,0}}
-- Field updates for a tile, and the height no block climbs or drops.
local stride, cliff = 8, 20

-- A frozen block looks away. That is all the difference the original knows.
function Gym.loose(o) return o.sprite == Gym.sprite and o.dir == "down" end

local function at(o, x, z) return o and o.x == x and o.z == z end

local Push = {}
Push.__index = Push

-- The player waits until the block has come to rest. A push takes the place of
-- the step that was stopped.
function Gym.push(game, block, dir)
  local d = delta[dir]
  game:effect(hit)
  game.motion = setmetatable({block=block, dx=d[1], dz=d[2], time=0, turn=Push.start}, Push)
  return true
end

-- A step is counted in whole updates and drawn in between.
function Push:update(game, dt)
  self.time = self.time + dt * Movement.rate
  while self.time + 1e-6 >= 1 do
    self.time = math.max(0, self.time - 1)
    self.turn(self, game)
    if game.motion ~= self then return end
  end
  if self.left then self:draw(self.left - self.time) end
  -- Everybody else goes on with what they were doing.
  Wander.update(game, dt)
end

function Push:start(game)
  game:effect(slides)
  self.turn = Push.look
end

-- What lies ahead decides, one tile at a time.
function Push:look(game)
  local world, map, block = game.world, game.player.map, self.block
  local x, z = block.x + self.dx, block.z + self.dz
  local y = world:height(map, block.x, block.z, block.floor)
  for _, o in ipairs(world:objects(map)) do
    if (at(o, x, z) or at(o.from, x, z)) and world:level(map, o, y) then
      self.other, self.turn = o, Push.join
      return
    end
  end
  local tile, floor = world:tile(map, x, z), world:height(map, x, z, y)
  if not tile or tile >= 0x8000 or tile % 256 ~= Gym.ice or math.abs(floor - y) >= cliff then
    return self:rest(game)
  end
  block.from = {x=block.x, z=block.z}
  block.x, block.z, block.floor = x, z, floor
  -- The original locks the way a sliding block looks, and never lets go of it
  -- if nothing is hit. leg is saved with the people of a map.
  block.leg = 1
  self.left, self.turn = stride, Push.move
  self:draw(stride)
end

function Push:draw(left)
  local block = self.block
  local v = block.walk or setmetatable({target={}}, {__index=block})
  block.walk = v
  local back = math.max(0, left) / stride
  v.x, v.z = block.x - self.dx * back, block.z - self.dz * back
  v.target.x, v.target.z = block.x, block.z
end

function Push:move()
  self.left = self.left - 1
  if self.left > 0 then return end
  self.left, self.block.from, self.block.walk = nil, nil, nil
  self.turn = Push.look
end

function Push:join(game)
  local other = self.other
  game:effect(joins)
  -- One that has slid before keeps looking the same way, and stays loose.
  if other.sprite == Gym.sprite and not other.leg then other.dir = "up" end
  self.block.dir, self.block.leg = "up", nil
  self:rest(game)
end

function Push:rest(game)
  if game.audio and game.audio.stopEffect then game.audio:stopEffect(slides) end
  self.wait, self.turn = 2, Push.done
end

function Push:done(game)
  self.wait = self.wait - 1
  if self.wait == 0 then game.motion = nil end
end

-- The player stands still meanwhile.
function Push.position() return 0 end

return Gym
