-- Vermilion Gym: two electric gates in front of Lt. Surge. The switch of the
-- first lies in one of 15 bins, that of the second in a bin beside it. A wrong
-- second bin shuts the first gate and hides both switches anew.
-- The rules follow pokeheartgold's gymmick_init.c and field/gymmick/vermilion.c.
local Movement = require("src.core.game4.field.Movement")
local Gym = {map=365, badge=10, hum=2150}

-- The switches stay put for the whole visit. They use their own dice, so that
-- a script of the rolls for wild battles still fits.
Gym.random = math.random

-- Three rows of five bins, counted from zero, and those beside each.
local function beside(bin)
  local x, z, list = bin%5, math.floor(bin/5), {}
  if z > 0 then list[#list+1] = bin-5 end
  if x > 0 then list[#list+1] = bin-1 end
  if x < 4 then list[#list+1] = bin+1 end
  if z < 2 then list[#list+1] = bin+5 end
  return list
end
Gym.beside = beside

local function hide(s)
  s.first = Gym.random(15)-1
  local near = beside(s.first)
  s.second = near[Gym.random(#near)]
  return s
end

-- InitVermilionGym, on every visit. open counts the gates that are off, and
-- with the Badge both are.
function Gym.reset(p)
  local won = require("src.core.game4.Profile").hasBadge(p, Gym.badge)
  p.vermilionGym = won and {first=0,second=0,open=2} or hide({open=0})
  return p.vermilionGym
end

local function whole(n, last) return type(n) == "number" and n%1 == 0 and n >= 0 and n <= last end
function Gym.valid(s) return type(s) == "table" and whole(s.first,14) and whole(s.second,14) and whole(s.open,2) end

-- The saved state, or a fresh one if a save holds anything unusable.
function Gym.state(p) return Gym.valid(p.vermilionGym) and p.vermilionGym or Gym.reset(p) end

function Gym.resample(p) hide(Gym.state(p)) end

-- 0 nothing in it, 1 the first switch, 2 the second, 3 not the second, 4 both
-- gates are off already.
function Gym.search(p, bin)
  local s = Gym.state(p)
  if s.open == 2 then return 4 end
  if s.open == 1 then return bin == s.second and 2 or 3 end
  return bin == s.first and 1 or 0
end

-- Each gate: its prop and the three people nobody sees who stand in it. The
-- numbers are those of the map's people.
Gym.gates = {{prop=199,stops={3,4,5}},{prop=200,stops={0,1,2}}}

-- Two tiles of two updates each, with an update to find them, one to set them
-- off and one to see them done; then the lightning changes with a sound.
local change, length = 8, 9
local Lock = {}
Lock.__index = Lock

-- VermilionGymmick_GateAction. gate counts from zero, shut puts it back on.
function Gym.lock(game, gate, shut)
  return setmetatable({game=game, gate=gate+1, shut=shut==true, time=0}, Lock)
end

function Lock:update(dt)
  local game, gate = self.game, Gym.gates[self.gate]
  self.time = self.time + dt*Movement.rate
  local n = math.floor(self.time + 1e-6)
  if n >= change and not self.done then
    self.done = true
    for i, id in ipairs(gate.stops) do
      local o = game.world:object(Gym.map, id)
      if o then o.x = o.x + ((i < 3) == self.shut and 2 or -2) end
    end
    Gym.state(game.player).open = self.shut and self.gate-1 or self.gate
    game:effect(1571)
  end
  return n >= length
end

-- A gate that is off shows its prop at rest, without any clip.
function Gym.off(p, prop)
  for i, gate in ipairs(Gym.gates) do
    if gate.prop == prop then return Gym.state(p).open >= i end
  end
  return false
end

return Gym
