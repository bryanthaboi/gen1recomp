-- Blackthorn Gym: three platforms float on the magma. Each has three buttons
-- in a row that turn it or push it to one side. A platform goes as far as it
-- is long that way, or turns a quarter, if no wall or floor is in the way.
-- The rules follow pokeheartgold's field/gymmick/blackthorn.c.
local Movement = require("src.core.game4.field.Movement")
local Gym = {map = 141, magma = 44, height = 48, models = {120,121,120}}

local floor = math.floor

-- The buttons lie on the row of the anchor, the middle one on the anchor
-- itself, and the floor is three tiles wide and reaches further back than
-- forward. All of that turns with the platform. width and length are what it
-- sweeps through, right is where its right side begins.
local shapes = {
  {width=5, length=7, right=3,
    -- How far it turns until it hits something, in 64ths of a quarter. The
    -- columns lie left of it, from the back to the front, and at its right.
    columns={{10,10,13,18,25,38,51},{64,64,23,28,35,45,55}}, edge={64,64,64,64,42}},
  {width=4, length=8, right=2,
    columns={{8,9,10,14,19,26,37,51},{64,17,19,23,28,35,46,55},{64,64,64,30,35,41,49,57}}, edge={64,20,30,46}},
}
shapes[3] = shapes[1]
local full = 64
local ways = {[0]="right","down","left","up"}
local delta = {right={1,0}, down={0,1}, left={-1,0}, up={0,-1}}

-- InitBlackthornGym runs on every visit, so leaving always restores the start.
function Gym.reset(p)
  p.blackthornGym = {{x=13,z=75,turn=0},{x=9,z=58,turn=1},{x=14,z=32,turn=0}}
  return p.blackthornGym
end

local function whole(n, first, last) return type(n) == "number" and n % 1 == 0 and n >= first and n <= last end

-- The saved state, or a fresh one if a save holds anything unusable.
function Gym.state(p)
  local s = p.blackthornGym
  if type(s) ~= "table" then return Gym.reset(p) end
  for i = 1, 3 do
    local at = s[i]
    if type(at) ~= "table" or not whole(at.x,0,95) or not whole(at.z,0,95) or not whole(at.turn,0,3) then
      return Gym.reset(p)
    end
  end
  return s
end

-- A point beside the anchor, once the platform has turned so many quarters.
local function around(at, dx, dz)
  for _ = 1, at.turn do dx, dz = -dz, dx end
  return at.x + dx, at.z + dz
end

-- The other way: where a tile lies on a platform that hasn't turned.
local function within(at, x, z)
  local dx, dz = x - at.x, z - at.z
  for _ = 1, at.turn do dx, dz = dz, -dx end
  return dx, dz
end

-- The platform whose floor covers a tile, or nil.
function Gym.under(p, x, z)
  for i, at in ipairs(Gym.state(p)) do
    local dx, dz = within(at, x, z)
    if dx >= -1 and dx <= 1 and dz >= -1 and dz <= 4 then return i end
  end
end

-- The platform and what its button on a tile does: "turn", or the side it
-- goes to.
function Gym.button(p, x, z)
  for i, at in ipairs(Gym.state(p)) do
    local dx, dz = within(at, x, z)
    if dz == 0 and dx >= -1 and dx <= 1 then
      return i, dx == 0 and "turn" or ways[(at.turn + 1 - dx) % 4]
    end
  end
end

-- Where a platform fits. It knows nothing of people or of other platforms.
local function free(world, x, z)
  local tile = world:tile(Gym.map, x, z)
  return tile ~= nil and tile < 0x8000 and tile % 256 == Gym.magma
end

-- Whether a row of tiles is free, from a point beside the anchor.
local function clear(world, at, x, z, stepX, stepZ, count)
  for i = 0, count - 1 do
    if not free(world, around(at, x + i*stepX, z + i*stepZ)) then return false end
  end
  return true
end

-- The first obstacle in the list decides, even if a later one is nearer.
local function reach(world, at, x, z, step, list)
  for i, part in ipairs(list) do
    if part < full and not free(world, around(at, x, z + (i-1)*step)) then return part end
  end
end

-- How far it can turn: a full quarter, a part of one, or nil if it is stuck.
function Gym.turning(world, i, at)
  local s = shapes[i]
  local left, back = -2, s.length - 3
  if not (clear(world, at, left, back + 1, 1, 0, s.width) and clear(world, at, left, -3, 1, 0, s.width)
      and clear(world, at, left - 1, -2, 0, 1, s.length)
      and clear(world, at, s.right, -2, 0, 1, s.width - 1)) then return end
  local main
  for column, list in ipairs(s.columns) do
    main = main or reach(world, at, -3 - column, back, -1, list)
  end
  return math.min(main or full, reach(world, at, 3, -2, 1, s.edge) or full)
end

-- How many tiles it can go to one side, and how many it wants to go.
function Gym.sliding(world, i, at, way)
  local s, d = shapes[i], delta[way]
  local x = ways[at.turn] == way and s.right or -3
  for tile = 0, s.width - 1 do
    local moved = {x=at.x + d[1]*tile, z=at.z + d[2]*tile, turn=at.turn}
    if not clear(world, moved, x, -2, 0, 1, s.length) then return tile, s.width end
  end
  return s.width, s.width
end

-- The ride ------------------------------------------------------------------
-- path[n] is how far the platform has got after n field updates: tiles, or
-- 64ths of a quarter turn. Before each tile there is an update that only
-- looks ahead. hit is the update of the knock against a wall.
local function slidePath(tiles, want)
  local path = {[0]=0}
  for tile = 1, tiles do
    for _, part in ipairs({0.5,1}) do path[#path+1] = tile - 1 + part end
    path[#path+1] = tile
  end
  if tiles == want then
    -- The last tile has nothing to look out for.
    path[#path] = nil
    return path, nil, #path + 3
  end
  local hit = #path + 1
  path[hit], path[hit+1] = tiles, tiles
  for part = 2*tiles - 1, 0, -1 do path[#path+1] = part/2 end
  return path, hit, #path + 2
end

local pace = 4 -- 64ths of a quarter
local function turnPath(far)
  local path = {[0]=0}
  if not far then return path, nil, 2 end
  if far == full then
    for n = 1, 16 do path[n] = n*pace end
    return path, nil, 18
  end
  -- It overshoots, is put back to where it hits, and comes back from there.
  local n = math.ceil(far/pace)
  for i = 1, n - 1 do path[i] = i*pace end
  path[n] = far
  for i = 1, n - 1 do path[n+i] = far - i*pace end
  path[2*n] = 0
  return path, 0, 2*n + 2
end

local Ride = {}
Ride.__index = Ride

-- Only the player is held up. Everybody else goes on looking around, but no
-- trainer speaks up before the ride is over.
local blind = {sight=function() end, spotted=function() end}

function Gym.ride(game, i, action)
  local world, p = game.world, game.player
  local at = Gym.state(p)[i]
  local self = setmetatable({game=game, at=at, index=i, x=p.x, z=p.z, time=0,
    others=setmetatable({events=blind}, {__index=game})}, Ride)
  if action == "turn" then
    local far = Gym.turning(world, i, at)
    self.path, self.hit, self.length = turnPath(far)
    self.quarter = far == full
  else
    local tiles, want = Gym.sliding(world, i, at, action)
    self.path, self.hit, self.length = slidePath(tiles, want)
    self.way, self.tiles = delta[action], tiles == want and tiles or 0
  end
  world.ride = self
  game:effect(2306)
  if self.hit == 0 then self:knock() end
  return self
end

function Ride:knock()
  self.hit = nil
  self.game:effect(2324)
end

-- How far it is, drawn between the last two updates.
function Ride:far()
  local n = floor(self.time + 1e-6)
  local last = #self.path
  local a, b = self.path[math.min(last, math.max(0, n-1))], self.path[math.min(last, n)]
  return a + (b - a)*math.max(0, math.min(1, self.time - n))
end

function Ride:update(dt)
  local game, p, at = self.game, self.game.player, self.at
  dt = math.min(dt, (self.length - self.time)/Movement.rate)
  self.time = self.time + dt*Movement.rate
  require("src.core.game4.field.Wander").update(self.others, dt)
  if self.hit and self.time + 1e-6 >= self.hit then self:knock() end
  if self.way then
    local far = self:far()
    p.x, p.z = self.x + self.way[1]*far, self.z + self.way[2]*far
  end
  if self.time + 1e-6 >= self.length - 1 and not self.quiet then
    self.quiet = true
    if game.audio then game.audio:stopEffect(2306) end
  end
  if self.time + 1e-6 < self.length then return false end
  if self.way then
    local dx, dz = self.way[1]*self.tiles, self.way[2]*self.tiles
    at.x, at.z = at.x + dx, at.z + dz
    p.x, p.z = self.x + dx, self.z + dz
    p.y = p.y and game.world:height(p.map, p.x, p.z, p.y)
  elseif self.quarter then at.turn = (at.turn + 1) % 4 end
  game.world.ride = nil
  return true
end

-- Where a platform is drawn, in tiles, and how far it has turned in quarters.
function Gym.place(world, i)
  local at = Gym.state(world.player or {})[i]
  local ride = world.ride
  if not ride or ride.index ~= i or ride.at ~= at then return at.x, at.z, at.turn end
  local far = ride:far()
  if ride.way then return at.x + ride.way[1]*far, at.z + ride.way[2]*far, at.turn end
  return at.x, at.z, at.turn + far/full
end

return Gym
