-- What comes with an event's Pokémon: sparkles gather into a box, which falls
-- to the lower screen and opens. One update is a frame of the app, 30 a second.
-- Reference: pokeheartgold's mystery_gift_app.c, MysteryGiftAnim_Task.
local Show = {}
Show.__index = Show
local floor, sqrt, sin, cos, rad = math.floor, math.sqrt, math.sin, math.cos, math.rad

local box, second, sub = 1562, 128, 128
local gather = {[0]=1,30,60,90,90,120,120,120,150,150,150,150,180,180,180,180,210,210,210,210,210}
local late = {{50,260},{40,250},{30,240},{25,230},{20,220}}
local count = 80

local function particle(fields)
  fields.phase, fields.frames, fields.angle, fields.state, fields.time = 0, 0, 0, fields.state or 0, 0
  fields.rx, fields.ry = fields.amplitude, fields.amplitude
  return fields
end

-- One step to its middle, or false when that is closer than a step.
local function towards(it, least)
  local dx, dy = it.toX - it.x, it.toY - it.y
  local far = sqrt(dx * dx + dy * dy)
  if far < it.speed or least > far or far == 0 then return false end
  it.x, it.y = it.x + dx * it.speed / far, it.y + dy * it.speed / far
  return true
end

local function move(it)
  if it.delay > 0 then it.delay = it.delay - 1; return end
  it.shown = true
  if it.state == 0 then
    if towards(it, it.least) then return end
    -- The angle is a 65536th of a circle here, and degrees from then on.
    it.angle = floor(math.atan2(it.toY - it.y, it.toX - it.x) * 32768 / math.pi) % 65536
    it.state = 1
    return
  end
  if it.frames < 20 then it.frames = it.frames + 1 else it.done = true end
  it.angle = it.angle + 8
  local kind = it.kind
  if kind > 5 then
    it.frames, it.speed = 10, it.speed + 0.5
    if not towards(it, 0) then it.done = true end
  else
    if kind < 4 then
      it.phase = (it.phase + 8) % 360
      if kind == 0 or kind == 3 then it.rx = floor(cos(rad(it.phase)) * it.amplitude)
      else it.ry = floor(sin(rad(it.phase)) * it.amplitude) end
    else
      if it.amplitude < 96 then it.amplitude = it.amplitude + it.grow end
      it.rx, it.ry = it.amplitude, it.amplitude
    end
    local side = (kind == 2 or kind == 3 or kind == 5) and -1 or 1
    it.x = it.toX + side * sin(rad(it.angle)) * it.rx
    it.y = it.toY + side * cos(rad(it.angle)) * it.ry
  end
  it.angle = it.angle % 360
end

-- effect plays a sound. The save has to be through before the box comes:
-- then ready is set.
function Show.new(effect, random)
  random = random or math.random
  local self = setmetatable({state=1, main=0, below=0, effect=effect, random=random, sparkles={}, ribbons={},
    box={x=128, y=96, sequence=2, time=0}}, Show)
  for i = 0, count - 1 do
    local delay = gather[i]
    for _, row in ipairs(late) do
      if not delay and i > row[1] then delay = i + row[2] + random(0, 4) end
    end
    self.sparkles[i+1] = particle({x=random(0, 223) + 16, y=0, toX=128, toY=96, speed=floor(i / 10) + 4, least=5,
      kind=i % 4, amplitude=15, delay=floor(0.7 * floor((delay + 1) / 2)) + 1, sequence=1})
  end
  return self
end

-- The box flies apart into sparkles that are drawn back to its place. These go
-- for it at once.
local function again(self)
  self.sparkles = {}
  for i = 1, 20 do
    local angle, radius = rad(self.random(0, 359)), self.random(0, 31) + 64
    self.sparkles[i] = particle({x=128 + sin(angle) * radius, y=96 + cos(angle) * radius, toX=128, toY=96, speed=12,
      least=1, kind=255, amplitude=15, delay=0, sequence=1, state=1})
  end
end

local waits = {{60,70,9},{50,60,9},{40,50,4},{30,40,9},{20,30,9},{10,20,4},{-1,10,4}}
local function burst(self)
  for i = 0, count - 1 do
    local delay
    for _, row in ipairs(waits) do
      if not delay and i > row[1] then delay = row[2] + self.random(0, row[3]) end
    end
    self.ribbons[i+1] = particle({x=second, y=sub, toX=second, toY=sub, speed=floor(i / 30) + 4, least=5,
      kind=i % 2 + 4, amplitude=5, grow=self.random(2, 5), delay=delay, sequence=5, shown=true})
  end
end

local function finished(list)
  local done = 0
  for _, it in ipairs(list) do if it.done then done = done + 1 end end
  return done, done == #list
end

local function step(value, to, by)
  if value < to then return math.min(to, value + by) end
  return math.max(to, value - by)
end
-- Both screens' backgrounds go to -16, black, or 16, white.
local function both(self, to, by)
  self.main, self.below = step(self.main, to, by), step(self.below, to, by)
  return self.main == to and self.below == to
end
local function upper(self, to)
  self.main = step(self.main, to, 2)
  return self.main == to
end

local function sequence(it, id)
  if it.sequence ~= id then it.sequence, it.time = id, 0 end
end

local states = {
  function(self) if both(self, -16, 2) then return 2 end end,
  function(self)
    local done, all = finished(self.sparkles)
    if done > 50 then sequence(self.box, 4)
    elseif done > 30 then sequence(self.box, 3)
    elseif done > 7 then self.box.shown = true end
    if all or done == count - 1 then
      self.sparkles = {}
      return 3
    end
  end,
  function(self)
    if not self.ready then return end
    again(self)
    self.bare = true -- no backdrop behind the box
    return 4
  end,
  function(self)
    local done, all = finished(self.sparkles)
    upper(self, 16)
    if all or done == 19 then
      self.effect(box)
      self.sparkles = {}
      self.lower = {x=128, y=0, sequence=4, time=0}
      return 5
    end
  end,
  function(self)
    if upper(self, 16) then
      upper(self, -16)
      return 6
    end
  end,
  function(self)
    if not upper(self, -16) then return end
    local above, under = self.box, self.lower
    if above.y < 224 then above.y = above.y + 8 end
    if above.y <= 192 then return end
    if under.y < 128 then
      under.y, under.shown = under.y + 8, true
      return
    end
    self.box, self.bare = nil, false
    burst(self)
    return 7
  end,
  function(self)
    local done, all = finished(self.ribbons)
    if done > 7 then both(self, 16, 1) end
    if done > 50 then self.lower.shown = false
    elseif done > 30 then sequence(self.lower, 2)
    elseif done > 7 then sequence(self.lower, 3) end
    if all then
      self.ribbons, self.lower = {}, nil
      return 8
    end
  end,
  function(self) if both(self, 16, 1) then return 9 end end,
  function(self) if both(self, 0, 2) then return 10 end end,
}

function Show:update()
  if self.state >= 10 then return end
  self.state = states[self.state](self) or self.state
  for _, list in ipairs({self.sparkles, self.ribbons}) do
    for _, it in ipairs(list) do
      move(it)
      it.time = it.delay > 0 and 0 or it.time + 2
    end
  end
  for _, it in ipairs({self.box or false, self.lower or false}) do
    if it then it.time = it.time + 2 end
  end
end

function Show:over() return self.state >= 10 end
-- With one screen, the one where something goes on.
function Show:isBelow() return self.state >= 7 or self.lower ~= nil and self.lower.shown == true end

return Show
