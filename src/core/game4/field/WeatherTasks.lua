-- The weather of the field as weather_manager.c runs it, 30 times a second.
-- Positions are fx32: 4096 units to a screen pixel.
local bit = require("bit")
local band, bxor, rshift, lshift = bit.band, bit.bxor, bit.rshift, bit.lshift
local floor = math.floor
local Tasks = {}
Tasks.__index = Tasks

local one = 4096
local function round(n) return floor(n + 0.5) end
local function trunc(n) return n < 0 and -floor(-n) or floor(n) end
local function div(a, b) return round(a * one / b) end
local function mul(a, b) return round(a * b / one) end

-- src/math_util.c:87
local function twist(s, i, j, k)
  local y = bit.bor(band(s[i], 0x80000000), band(s[j], 0x7fffffff))
  s[i] = bxor(s[k], rshift(y, 1), band(y, 1) == 1 and 0x9908b0df or 0)
end
function Tasks:random(n)
  local s = self.mt
  if s.at >= 624 then
    for i = 0, 623 do twist(s, i, (i + 1) % 624, (i + 397) % 624) end
    s.at = 0
  end
  local y = s[s.at]
  s.at = s.at + 1
  y = bxor(y, rshift(y, 11))
  y = bxor(y, band(lshift(y, 7), 0x9d2c5680))
  y = bxor(y, band(lshift(y, 15), 0xefc60000))
  return bxor(y, rshift(y, 18)) % 2^32 % n
end

-- src/math_util.c:79
local function seeded(seed)
  local s = {[0] = bit.tobit(seed), at = 624}
  for i = 1, 623 do
    local x = bxor(s[i - 1], rshift(s[i - 1], 30)) % 2^32
    s[i] = bit.tobit((x % 65536 * 1812433253 + floor(x / 65536) * 1812433253 % 65536 * 65536 + i) % 2^32)
  end
  return s
end

-- src/field/weather_manager.c:434
local function place(o, x, y)
  if x > 319 * one then x = x % (319 * one) elseif x < -64 * one then x = x + 319 * one end
  if y > 256 * one then y = y % (256 * one) elseif y < -64 * one then y = y + 256 * one end
  o.x, o.y = x, y
end

-- src/field/weather_manager.c:1650
local limit = 64
local function add(self)
  for i = 1, limit do
    if not self.slots[i] then
      local o = {slot = i, x = 0, y = 0, frame = 0}
      self.slots[i] = o
      self.list[#self.list + 1] = o
      return o
    end
  end
end

local Rain, Snow, Dust = {}, {}, {}

-- src/field/weather_manager.c:1778
function Rain.spawn(self, count)
  for _ = 1, count do
    local o = add(self)
    if not o then return end
    local r = self:random(2^32)
    local frame, jitter = r % 3, r % 20
    o.frame, o.timer, o.state, o.duration = frame, 0, 0, 1 + r % 3
    o.vy = 10 * (frame + 1) + jitter + (frame == 2 and 10 or 0)
    o.vx = -5 * (frame + 1) - floor(jitter / 5) - (frame == 2 and 5 or 0)
    place(o, (15 * frame + r % 270) * one, -96 * one)
  end
end

-- src/field/weather_manager.c:1815
function Rain.move(self, o)
  if o.state == 0 then
    local x, y = o.x, o.y
    for _ = 1, 2 do
      x, y = x + o.vx * one, y + o.vy * one
      o.timer = o.timer + 1
      if o.timer - 1 > o.duration then
        if self:random(10) < 7 then o.state = 2 else o.state, o.timer, o.frame = 1, 4, 3 end
      end
    end
    place(o, x, y)
  elseif o.state == 1 then
    o.timer = o.timer - 1
    if o.timer + 1 <= 0 then o.state = 2 end
  else return true end
end

-- src/field/weather_manager.c:1941
local slowdown = {[0] = 16, 32, 16, 10}
function Snow.spawn(self, count)
  for _ = 1, count do
    local o = add(self)
    if not o then return end
    self.flakes = (self.flakes + 1) % 800
    o.slow, o.timer, o.state = slowdown[floor(self.flakes / 200)], 0, 0
    o.duration = 4 + self:random(42)
    o.frame = floor((o.duration - 4) / 15)
    o.vx, o.vy = -(o.frame + 1), 2 * (o.frame + 1)
    place(o, (-20 + o.frame * 20 + self:random(420)) * one, -8 * one)
  end
end

-- src/field/weather_manager.c:1987
function Snow.move(_, o)
  if o.state == 1 then return true end
  local x, y = o.x + o.vx * one, o.y + o.vy * one
  o.timer = o.timer + 1
  if o.timer - 1 > o.duration then o.state = 1 end
  if o.timer % o.slow == 0 then
    o.vx = o.vx - 1
    if o.vy > 1 then o.vy = o.vy - 1 end
  end
  place(o, x, y)
end

-- src/field/weather_manager.c:2099
function Dust.spawn(self, count)
  for _ = 1, count do
    local o = add(self)
    if not o then return end
    o.timer, o.duration = 0, 7 + self:random(5)
    self:random(1000)
    self:random(6)
    self:random(5)
    local frame = self:random(20)
    local x, y = -64 + self:random(384), -8 + self:random(256)
    place(o, x * one, y * one)
    local start, range = 50 - trunc(x / 3), 206 - trunc(x / 3)
    local stop = start + self:random(range)
    if start <= y and stop >= y then o.duration = o.duration * 2
    else frame = self:random(4) end
    o.frame = frame
  end
end

-- src/field/weather_manager.c:2155
function Dust.move(_, o)
  o.timer = o.timer + 1
  return o.timer >= o.duration
end

-- ramp: count, interval, their goals, the step of the interval, how many
-- groups go by before the count changes, and by how much. leave: the goals
-- and steps on the way out, and how long the fog waits.
Rain.ramp, Rain.leave, Rain.warm = {1, 8, 20, 1, -1, 1, 2}, {0, 8, 1, -2, 0}, {20, 10, 1}
Rain.fog, Rain.hold, Rain.pace, Rain.sound = {3, 0x726F, {26, 26, 26}}, 0, 1, 1592
Rain.set = 0
Snow.ramp, Snow.leave, Snow.warm = {1, 30, 6, 3, -5, 2, 1}, {0, 30, 5, -3, 0}, {20, 2, 3}
Snow.fog, Snow.hold, Snow.pace = {3, 0x726F, {24, 24, 24}}, 8, 2
Snow.set = 1
Dust.ramp, Dust.leave, Dust.warm = {2, 16, 20, 2, -2, 4, 2}, {0, 16, 6, -10, 20}, {20, 10, 1}
Dust.fog, Dust.hold, Dust.pace = {3, 0x716F, {26, 26, 26}}, 0, 1
Dust.set = 4
-- src/field/weather_manager.c:2403
local Dim = {fog = {1, 0x4B6F, {1, 1, 1}}, hold = 0, pace = 0}
local kinds = {Rain, Rain, Rain, Snow, Snow, Snow, [8] = Dust, [13] = Dim}
Tasks.kinds = kinds

-- src/field/weather_manager.c:1419
local function ramp(self)
  local q, done = self.flow, true
  local slow = q.step == 0 or q.step > 0 and q.interval >= q.goal or q.step < 0 and q.interval <= q.goal
  if slow and q.step ~= 0 then q.interval = q.goal end
  local full = q.add == 0 or q.add > 0 and q.count >= q.target or q.add < 0 and q.count <= q.target
  if full and q.add ~= 0 then q.count = q.target end
  done = slow and full
  q.timer = q.timer - 1
  if q.timer <= 0 then
    self.kind.spawn(self, q.count)
    q.timer = q.interval
    if not slow then q.interval = q.interval + q.step end
    if not full then
      q.turn = q.turn + 1
      if q.turn >= q.every then q.turn, q.count = 0, q.count + q.add end
    end
  end
  return done
end

-- src/field/weather_manager.c:1603
local function table32(fog)
  local steps = fog.dir < 0 and 127 - fog.left or fog.left
  local least = floor(steps / 4)
  for i = 31, least + 1, -1 do fog[i] = (i - least) * 4 end
end
local function fadeFog(fog, pace, dir)
  fog.left, fog.wait, fog.pace, fog.dir = 127, 0, pace, dir
end
-- src/field/weather_manager.c:1577
local function stepFog(fog)
  if fog.left <= 0 then return true end
  fog.wait = fog.wait + 1
  if fog.wait >= fog.pace then
    fog.wait = 0
    table32(fog)
    fog.left = fog.left - 1
  end
  return fog.left <= 0
end
local function setFog(self)
  local shift, offset, color = unpack(self.kind.fog)
  local fog = {on = true, step = 0x400 / 2^shift, offset = offset, color = color}
  for i = 0, 31 do fog[i] = 0 end
  self.fog = fog
  return fog
end

local function each(self, list)
  for _, o in ipairs(list) do
    if self.kind.move(self, o) then
      self.slots[o.slot] = nil
      o.gone = true
    end
  end
end
local function sweep(self)
  local kept = {}
  for _, o in ipairs(self.list) do if not o.gone then kept[#kept + 1] = o end end
  self.list = kept
end

-- src/field/weather_manager.c:1620
local function warm(self, count, group, step)
  self.kind.spawn(self, count)
  local moves = 0
  for i = 1, math.min(count, #self.list) do
    local o = self.list[i]
    for _ = 1, moves do
      if self.kind.move(self, o) then
        self.slots[o.slot], o.gone = nil, true
        break
      end
    end
    if i > group and (i - 1) % group == 0 then moves = moves + step end
  end
  sweep(self)
end

-- src/field/weather_manager.c:1303, with the size of the view from
-- src/geometry_math.c:69
local function follow(self, x, z)
  local from, view = self.camera, self.view
  local dx, dz = x - from.x, z - from.z
  local w = div(view.width, 256 * one)
  local h = div(view.height, dz <= 0 and 0xbe8d0 or 0xbe811)
  dx = dx < 0 and -div(-dx, w) or div(dx, w)
  dz = dz < 0 and -div(-dz, h) or div(dz, h)
  if dx + dz ~= 0 then from.x, from.z = x, z end
  for _, o in ipairs(self.list) do place(o, o.x - dx, o.y - dz) end
end

function Tasks.view(camera, zoom)
  local distance = round(one * (camera.inv > 0 and 1 / camera.inv or camera.ortho.distance))
  local angle = floor((camera.view or camera.fov or 0x5C1) / 16) * math.pi / 2048
  local height = mul(mul(distance, div(round(math.sin(angle) * one), round(math.cos(angle) * one))), 2 * one)
  height = round(height / (zoom or 1))
  return {height = height, width = mul(height, div(4 * one, 3 * one))}
end

local function start(self, id, full)
  local kind = kinds[id]
  self.weather, self.kind, self.phase, self.stop = id, kind, full and "full" or "init", nil
  self.list, self.slots, self.flakes = {}, {}, 0
  self.camera = {x = self.x, z = self.z}
end

-- src/field/weather_manager.c:1686, 1849 and 2016 differ in their numbers only.
local function run(self)
  local kind, phase = self.kind, self.phase
  if not kind then
    -- src/field/weather_manager.c:1659
    if phase == "init" then self.phase = "in"
    elseif phase == "in" or phase == "full" then self.phase = "main"
    elseif phase == "main" then if self.stop then self.phase = "out" end
    elseif phase == "out" then self.phase = "end"
    else self.phase = nil end
    return
  end
  local q = kind.ramp
  if phase == "init" then
    if q then self.flow = {count = q[1], interval = q[2], target = q[3], goal = q[4], step = q[5], every = q[6], add = q[7], timer = 0, turn = 0} end
    fadeFog(setFog(self), kind.pace, 1)
    self.hold, self.quiet, self.phase = kind.hold, kind.sound and 30, "in"
  elseif phase == "in" then
    local done = not q or ramp(self)
    if self.hold > 0 then self.hold = self.hold - 1
    elseif stepFog(self.fog) and done then self.phase = "main" end
  elseif phase == "full" then
    if q then self.flow = {count = q[3], interval = q[4], target = q[3], goal = q[4], step = q[5], every = q[6], add = q[7], timer = 0, turn = 0} end
    local fog = setFog(self)
    fog.left, fog.wait, fog.pace, fog.dir = 1, 0, 0, 1
    table32(fog)
    if q then warm(self, unpack(kind.warm)) end
    self.quiet, self.phase = kind.sound and 30, "main"
  elseif phase == "main" then
    if q then
      self.flow.timer = self.flow.timer - 1
      if self.flow.timer + 1 <= 0 then
        kind.spawn(self, self.flow.count)
        self.flow.timer = self.flow.interval
      end
    end
    if self.stop then
      local l = kind.leave
      if l then self.flow.target, self.flow.goal, self.flow.step, self.flow.add = l[1], l[2], l[3], l[4] end
      fadeFog(self.fog, l and 1 or 0, -1)
      self.hold, self.phase, self.sound = l and l[5] or 0, "out", nil
    end
  elseif phase == "out" then
    local done = not q or ramp(self)
    if self.hold > 0 then self.hold = self.hold - 1
    elseif stepFog(self.fog) and done and #self.list == 0 then self.phase = "end" end
  else
    self.fog.on, self.phase = false, nil
    return
  end
  if q and self.phase ~= "end" then
    each(self, self.list)
    sweep(self)
    follow(self, self.x, self.z)
  end
end

-- src/field/weather_manager.c:293
local loading = 9
local function manage(self)
  local s = self.change
  if s == "stop" then self.stop, self.change = true, "unload"
  elseif s == "unload" then
    if not self.phase then self.kind, self.fog, self.quiet, self.sound, self.change = nil, nil, nil, nil, "load" end
  elseif s == "load" then self.load, self.change = 0, "wait"
  elseif s == "wait" then if self.load >= loading then self.change = "start" end
  elseif s == "start" then
    start(self, self.next, false)
    self.fresh, self.change = true, "finish"
  elseif s == "finish" then
    self.change = nil
    local queued = self.queued
    self.queued = nil
    if queued then self:turn(queued) end
  end
end

-- One update. x and z are where the camera looks, in units of the field.
function Tasks:tick(x, z, view)
  self.x, self.z, self.view = round(x * one), round(z * one), view or self.view
  local waited = self.change == "wait"
  manage(self)
  if waited and self.load then self.load = self.load + 1 end
  if self.phase and not self.fresh then run(self)
    if self.quiet and not self.sounding then self.sounding = true
    elseif self.quiet then
      self.quiet = self.quiet - 1
      if self.quiet <= 0 then self.quiet, self.sounding, self.sound = nil, nil, self.kind.sound end
    end
  end
  self.fresh = nil
end

-- src/field/weather_manager.c:263
function Tasks:turn(id)
  if self.change then self.queued = id
  elseif self.weather ~= id then self.next, self.change = id, "stop" end
end

-- src/field/weather_manager.c:251, on a field that has just been made.
function Tasks.new(id, x, z, view, seed)
  local self = setmetatable({mt = seeded(seed), x = round(x * one), z = round(z * one), view = view}, Tasks)
  start(self, id, true)
  return self
end

return Tasks
