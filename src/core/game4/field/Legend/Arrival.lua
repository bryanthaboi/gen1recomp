-- The bird comes down, beats its wings and cries, and a ring of
-- light spreads from it. Reference: Task_BirdFinalApproach.
local Movement = require("src.core.game4.field.Movement")
local Sound = require("src.core.game4.field.Sound")
local Arrival = {}
Arrival.__index = Arrival

-- Everything that belongs to one bird, verified at OV2 0x22515D0..0x22518DE
-- in both US HeartGold (IPKE) and Europe v10 SoulSilver (IPGE).
local birds = {
  heartgold = {species=250, object=5, height=120, flap=2314, start=1, ring={0,40,-16}},
  soulsilver = {species=249, object=5, height=160, flap=2318, start=18, ring={0,0,-280}, foreground=true},
}
local ring, rings, pictures = 34, {35,36,37}, 45
local between = 24 -- ticks from one flap's sound to the next
-- The ticks after landing: the wings go up, the cry, the wings rest, the end.
local up, cry, down, over = 60, 110, 175, 206

function Arrival.new(s)
  local game, p = s.game, s.p
  local bird = birds[game.cart and game.cart.version] or birds.heartgold
  local actor = assert(s:actor(bird.object), "No bird on this map")
  return setmetatable({game=game, bird=bird, actor=actor, time=0, n=0,
    ground=game.world:height(p.map,actor.x,actor.z,actor.floor)}, Arrival)
end

function Arrival:advance()
  local game, bird, actor = self.game, self.bird, self.actor
  -- The first tick loads the ring and the second puts the bird in the air.
  local fall = self.n-2
  if fall < 0 then return end
  if fall == 0 then actor.unseen = nil end
  if fall >= bird.start and fall <= bird.height and (fall-bird.start)%between == 0 then
    game:effect(bird.flap)
  end
  local n = fall-bird.height
  actor.y = n < 0 and self.ground-n or nil
  -- It glides, but beats its wings once with all its might.
  if n >= up and n < down then actor.frame, actor.runTick = 1, n-up
  else actor.frame, actor.runTick = nil, n < up and fall or n-down end
  if n == cry then Sound.cry(game,bird.species) end
  if n > cry and n <= down then
    local p, at = game.player, bird.ring
    game.world.effect = {model=ring, clips=rings, tick=math.min(n-cry,pictures-1), foreground=bird.foreground, x=p.x*16+8+at[1],
      y=game.world:height(p.map,p.x,p.z,p.y)+at[2], z=p.z*16+8+at[3]}
  else game.world.effect = nil end
  if n >= over then self.done, actor.runTick = true, nil end
end

function Arrival:update(dt)
  self.time = self.time+dt*Movement.rate
  while not self.done and self.n < math.floor(self.time+1e-6) do
    self.n = self.n+1
    self:advance()
  end
  return self.done
end

return Arrival
