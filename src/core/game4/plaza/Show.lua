-- src/wifi_plaza/wifi_plaza_models.c, src/wifi_plaza/wifi_plaza_event.c
local Art = require("src.core.game4.UiArt")
local Data = require("src.core.game4.plaza.Data")
local Props = require("src.core.game4.Props")
local Sound = require("src.core.game4.field.Sound")
local Show = {}
Show.__index = Show
local floor = math.floor

local ARCHIVE = "a/2/0/1"
local RATE, WARNING = 30, 300
local RIDE, AHEAD, BEHIND = 1200, 6, -8
local BLAST, SIREN, WOBBLE = 1460, 1461, 1478
local TOUCH, QUIET = 1468, 1472
local SMALL, LARGE = {length=8, angle=5, height=2, times=4}, {length=16, angle=10, height=4, times=2}

function Show.new(game, data, season, kind)
  local self = setmetatable({game=game, data=data, kind=kind, tracks={}, props={}, floats={}, shows={}, stages={}, bursts={},
    layout=Data.layout(game.cart, season, kind), ms=0, at={}, frame=0}, Show)
  self.files = {member=function(_, path, id) return Art.member(game.cart, path, id) end}
  self.bases = {}
  for i, base in ipairs(self.layout.bases) do
    local one = {model=base.model, own=true, x=0, y=0, z=0, visible=true, anims={}, speed=1}
    for slot, clip in ipairs(base.clips) do one.anims[slot] = {clip=clip, mode="loop", frame=0} end
    self.bases[i] = one
  end
  for _, row in ipairs(data.props) do
    local n = 0
    while true do
      local x, y = data.map:find(row.tag, n)
      if not x then break end
      self:place(row, x, y)
      n = n+1
    end
  end
  for i = 0, 8 do
    local float, layout = data.floats[i], self.layout.floats[data.floats[i].model]
    local one = {model=layout.model, skin=layout.skins[float.skin], start=float.start, large=i%3 == 2, x=656, y=0, z=40, visible=false,
      anims={}, speed=1, passed={[0]=0, 0, 0}, asked={}, nodes=layout.nodes, clips=layout}
    one.anims[1], one.anims[3] = {clip=layout[1], mode="loop", frame=0}, {clip=layout[3], mode="loop", frame=0, only=layout.nodes[2]}
    self.floats[i] = one
  end
  self.light = {lights={}, diffuse={0,0,0}, ambient={0,0,0}, specular={0,0,0}, emission={0,0,0}}
  self.light.lights[1] = {dir={-2043/4096,-3548/4096,110/4096}, color={0,0,0}}
  for i = 2, 4 do self.light.lights[i] = {dir={0,0,1}, color=i == 2 and {0,0,0} or {31,31,31}} end
  self.tints = {self.light.lights[1].color, self.light.diffuse, self.light.ambient, self.light.specular, self.light.emission}
  return self
end

function Show:place(row, x, y)
  local data, kind = self.data, row.kind
  local prop = {kind=kind, model=self.layout.props[kind].model, own=kind ~= 11 and kind ~= 12, x=16*x, y=0, z=16*y, cx=x, cy=y,
    visible=true, anims={}, speed=1, alpha=1, scale=1}
  self.props[#self.props+1] = prop
  if kind == 0 then for slot = 1, 3 do self:start(prop, slot, "loop") end
  elseif kind >= 6 and kind <= 8 then self:start(prop, 1, "loop")
  elseif kind >= 10 and kind <= 12 then self:start(prop, 1, "manual")
  elseif kind >= 13 then
    prop.visible = false
    if kind == 13 or kind == 14 then
      table.insert(kind == 13 and self.shows or self.stages, prop)
      if data.shift[row.tag] then prop.x, prop.z = prop.x+data.shift[row.tag], prop.z-10 end
    elseif kind == 16 then
      self.bursts[#self.bursts+1] = prop
      prop.x, prop.z = prop.x+8, prop.z+20
    end
  end
end

function Show:clip(id)
  self.tracks[id] = self.tracks[id] or Props.load(self.files, id, ARCHIVE)
  return self.tracks[id]
end

-- ------- animations

function Show:start(prop, slot, mode, over)
  local clip = self.layout.props[prop.kind][slot]
  if not clip then return end
  prop.anims[slot] = {clip=clip, mode=mode, over=over, frame=mode == "back" and self:clip(clip).frames or 0,
    delay=mode == "later" and math.random(0, 19) or 0}
end
local function stop(prop) prop.anims = {} end

function Show:animate(prop)
  for slot = 1, 4 do
    local anim = prop.anims[slot]
    if anim and anim.mode ~= "manual" then
      local count, done = self:clip(anim.clip).frames, false
      if anim.delay and anim.delay > 0 then anim.delay = anim.delay-1
      elseif anim.mode == "loop" or anim.mode == "later" then anim.frame = (anim.frame+prop.speed)%count
      elseif anim.mode == "once" then
        anim.frame = anim.frame+prop.speed
        done = anim.frame >= count
        if done then anim.frame = count-.5 end
      else
        anim.frame = anim.frame-prop.speed
        done = anim.frame <= 0
        if done then anim.frame = 0 end
      end
      if done then
        prop.anims[slot] = nil
        if anim.over then anim.over() end
      end
    end
  end
end

-- src/wifi_plaza/wifi_plaza_models.c:1331
function Show:pair(mode)
  self.open = mode == "open" or mode == "loop"
  for _, prop in ipairs(self.props) do
    if prop.kind == 11 or prop.kind == 12 then
      if mode == "open" then self:start(prop, 1, "once", function() self:start(prop, 2, "loop") end)
      elseif mode == "loop" then
        prop.anims[1] = nil
        self:start(prop, 2, "loop")
      else
        prop.anims[2] = nil
        self:start(prop, 1, "back", function() self:start(prop, 1, "manual") end)
      end
    end
  end
end

function Show:lit()
  for _, prop in ipairs(self.props) do if prop.kind >= 1 and prop.kind <= 4 then prop.mask = 1 end end
end

local function effects(self, on)
  if on then self:lit() end
  for _, prop in ipairs(self.props) do
    if prop.kind == 15 then
      prop.visible, prop.speed = on, .5
      if on then for slot = 1, 3 do self:start(prop, slot, "later") end else stop(prop) end
    end
  end
end

-- src/wifi_plaza/wifi_plaza_models.c:1251
local function near(prop, x, y)
  return prop.kind >= 1 and prop.kind <= 4 and prop.cy == y-1 and (prop.cx == x-1 or prop.cx == x)
end
function Show:touch(x, y)
  for _, prop in ipairs(self.props) do
    if near(prop, x, y) then
      local first = prop.anims[1]
      if not first or self.kind ~= 4 and first.frame > 2 then
        for slot = 1, 3 do self:start(prop, slot, "once") end
        self.game:effect(self.kind == 4 and QUIET or TOUCH)
      end
    end
  end
end

-- ------- what shines for a while: src/wifi_plaza/wifi_plaza_models.c:1485

local function hide(prop)
  stop(prop)
  prop.visible, prop.alpha, prop.scale = false, 1, 1
end
local function ask(prop, speed)
  if prop.state == "asked" or prop.state == "shown" then return end
  if prop.state then hide(prop) end
  prop.state, prop.pace = "asked", speed
end
local function away(prop)
  if prop.state == "asked" then prop.state = nil elseif prop.state == "shown" then prop.state = "hide" end
end
local function trigger(prop, speed)
  if prop.state ~= "asked" and prop.state ~= "shown" then prop.state, prop.pace = "asked", speed end
end

local function shine(self, prop, mode, slots)
  local state = prop.state
  if state == "asked" then
    prop.state, prop.visible, prop.speed = "shown", true, prop.pace
    for slot = 1, slots do self:start(prop, slot, mode) end
  elseif state == "shown" then
    if mode == "once" and not prop.anims[1] then prop.state = "hide" end
  elseif state == "hide" then prop.state, prop.fade = "fade", 0
  elseif state == "fade" then
    if prop.fade < 10 then
      prop.fade = prop.fade+1
      prop.speed = prop.pace*(1+prop.fade/10)
      prop.alpha = (31-floor(prop.fade*31/10))/31
      prop.scale = 1+.18*prop.fade/10
    else
      prop.state = nil
      hide(prop)
    end
  end
end

-- ------- the schedule

local function since(self, name, late)
  local at = self.at[name]
  return at and floor((self.ms-at)*RATE/1000)-(late or 0) or -1
end
function Show:lighting() return self.neon and floor((self.ms-self.neon)*RATE/1000) >= WARNING or false end
function Show:closing() return since(self, "CLOSE") >= 0 end
function Show:parade() return since(self, "PARADE", WARNING) >= 0 and not self:closing() end
function Show:fireworks() return since(self, "FIREWORKS_START", WARNING) >= 0 and since(self, "FIREWORKS_END", WARNING) < 0 end
-- The event that has been announced and isn't on yet: 0 lights, 1 fireworks, 2 the parade.
function Show:soon()
  if self.neon and self.ms >= self.neon and not self:lighting() then return 0 end
  for i, name in ipairs{"FIREWORKS_START", "PARADE"} do
    if since(self, name) >= 0 and since(self, name, WARNING) < 0 then return i end
  end
end

-- plan is that of the server, ms how long the room has been open.
function Show:schedule(plan, ms)
  self.plan, self.at, self.neon = plan, {}, nil
  for _, row in ipairs(plan) do
    self.at[row[2]] = row[1]
    if row[2]:sub(1,4) == "NEON" then self.neon = math.min(self.neon or row[1], row[1]) end
  end
  if math.abs(ms-self.ms) > 700 then self.ms = ms end
end

-- src/wifi_plaza/wifi_plaza_event.c:211
local function shades(self)
  local set, neon = 0, 0
  for _, row in ipairs(self.plan) do
    if row[1] <= self.ms then
      local kind, n = row[2]:match("^NEON_([AB])(%d)$")
      if kind == "A" then set = tonumber(n) elseif kind == "B" then neon = tonumber(n) end
    end
  end
  local target = {}
  for i = 1, 5 do target[i] = self.data.lights[set][i] end
  target[6] = self.data.neon[neon]
  return target, set*8+neon
end
local function fade(self, at_once)
  local target, key = shades(self)
  local tints = {unpack(self.tints)}
  tints[6] = self.light.lights[2].color
  if key ~= self.shade then
    self.shade, self.from, self.step = key, {}, at_once and 60 or 0
    for i, c in ipairs(tints) do self.from[i] = {c[1], c[2], c[3]} end
  end
  if self.step > 60 then return end
  for i, c in ipairs(tints) do
    for j = 1, 3 do
      local a, b = self.from[i][j], target[i][j]
      c[j] = a+(b-a >= 0 and 1 or -1)*floor(math.abs(b-a)*self.step/60)
    end
  end
  self.step = self.step+1
end

local function every(self, on, speed) for _, prop in ipairs(self.shows) do if on then ask(prop, speed or 1) else away(prop) end end end
local function group(self, n, on)
  for _, i in ipairs(self.data.sets[n]) do
    local prop = self.shows[i+1]
    if prop then if on then ask(prop, 1) else away(prop) end end
  end
end

-- src/wifi_plaza/wifi_plaza_event.c:414
local function begin(self, phase)
  self.phase, self.count, self.beat = phase, 0, 0
  if phase == 2 then every(self, true) else every(self, false) end
  if phase == 5 then
    self:quiet()
    effects(self, false)
  end
end
local function run(self)
  local n = self.count
  if self.phase == 3 and n%14 == 0 then
    local turn = self.data.groups[self.beat]
    for i = 0, #self.data.shown do
      local prop = self.shows[self.data.shown[i]+1]
      if prop and i%4 == turn[1] then ask(prop, 1) elseif prop and i%4 == turn[2] then away(prop) end
    end
    self.beat = (self.beat+1)%4
  elseif self.phase == 4 and n%6 == 0 then
    local turn = self.data.alternate[self.beat]
    group(self, turn[2], false)
    group(self, turn[1], true)
    self.beat = (self.beat+1)%7
  elseif self.phase == 5 then
    local step = self.data.finale[self.beat]
    if step and step[1] < n then
      for _, list in ipairs{self.stages, self.bursts} do for _, prop in ipairs(list) do trigger(prop, step[2]) end end
      self.game:effect(BLAST)
      self.beat = self.beat+1
    end
  end
  self.count = n+1
end

local function sky(self)
  local n = since(self, "FIREWORKS_START", WARNING)
  if n < 0 then return end
  local length = floor((self.at.FIREWORKS_END-self.at.FIREWORKS_START)*RATE/1000)
  local phase = 0
  if n < length then
    local part, sum = floor(n*256/length), 0
    for _, row in ipairs(self.data.phases) do
      sum = sum+row[2]
      if sum >= part then phase = row[1] break end
    end
    if not self.burning then
      self.burning = true
      effects(self, true)
      self:pair("close")
      self.siren = true
      self.game:effect(SIREN)
    end
  elseif n < length+120 and self.burning then phase = 5
  elseif not self.burning then return end
  if phase ~= self.phase then begin(self, phase) end
  if n >= length+120 then self.burning = false return end
  run(self)
end

function Show:quiet()
  if not self.siren then return end
  self.siren = nil
  local audio = self.game.audio
  if audio and audio.stopEffect then audio:stopEffect(SIREN) end
end

-- ------- the parade: src/wifi_plaza/wifi_plaza_event.c:700

-- The place on a float, 0 to 2, and how high it is.
function Show:seat(index, side)
  local float, front = self.floats[index], self.data.fronts[side]
  return float.x+front[1], 40+(float.lift or 0), float.z+front[2]
end

local function noise(self, index, id, cry)
  if self.riding and self.riding ~= index or not id or id == 65534 then return end
  if cry then Sound.cry(self.game, id) else self.game:effect(id) end
end

local function act(self, index, side)
  local float, sounds = self.floats[index], self.data.sounds[self.kind]
  local large = float.large and 1 or 0
  if side == 1 then
    if float.wobble then return end
    float.wobble = {n=0, kind=float.large and LARGE or SMALL, times=0}
    noise(self, index, WOBBLE)
  else
    local slot = side == 0 and 2 or 4
    if float.anims[slot] then return end
    float.anims[slot] = {clip=float.clips[slot], mode="once", frame=0, only=float.nodes[slot-1]}
    if side == 0 then noise(self, index, float.large and sounds.cryLarge or sounds.cry, true) end
    noise(self, index, sounds[side == 0 and large or 4+large])
  end
  float.asked[side] = nil
end

local function wobble(float)
  local w = float.wobble
  if not w then return end
  w.n = w.n+1
  if w.n >= w.kind.length then w.n, w.times = 0, w.times+1 end
  local sine = math.sin(2*math.pi*w.n/w.kind.length)
  float.turn, float.lift = math.rad(w.kind.angle)*sine, w.kind.height*sine
  if w.times >= w.kind.times then float.wobble, float.turn, float.lift = nil, nil, nil end
end

local function drive(self, silent)
  local n = since(self, "PARADE", WARNING)
  local from = 16*(Data.W+AHEAD)
  for i = 0, 8 do
    local float = self.floats[i]
    local at = n-float.start
    float.visible = n >= 0 and at >= 0 and at < RIDE
    if float.visible then
      float.x = from+(16*BEHIND-from)*at/RIDE
      for side = 0, 2 do
        local passed = 0
        for _, mark in ipairs(self.data.marks) do if mark+16 > float.x+self.data.fronts[side][1] then passed = passed+1 end end
        if passed > float.passed[side] and not silent then float.asked[side] = true end
        float.passed[side] = passed
        if float.asked[side] then act(self, i, side) end
      end
      self:animate(float)
      wobble(float)
    end
  end
end

-- The first float whose place hasn't gone past x yet.
function Show:next(x, side)
  local n = since(self, "PARADE", WARNING)
  for i = 0, 8 do
    local at = n-self.floats[i].start
    if at < 0 or at < RIDE and x+16 < self.floats[i].x+self.data.fronts[side][1] then return i end
  end
end
function Show:here(index, x, side)
  return self.floats[index].visible and x+16 >= self.floats[index].x+self.data.fronts[side][1]
end

-- What the room already looks like when somebody comes in.
function Show:enter()
  fade(self, true)
  if self:fireworks() then self:lit() elseif self:lighting() then self:pair("loop") end
  drive(self, true)
end

function Show:update()
  self.frame, self.ms = self.frame+1, self.ms+1000/RATE
  fade(self)
  if self:lighting() and not self.open and since(self, "FIREWORKS_START", WARNING) < 0 then self:pair("open") end
  sky(self)
  for _, prop in ipairs(self.shows) do shine(self, prop, "loop", 3) end
  for _, prop in ipairs(self.stages) do shine(self, prop, "once", 2) end
  for _, prop in ipairs(self.bursts) do shine(self, prop, "once", 3) end
  local base = self.bases[1]
  if self.layout.parade then
    if self:parade() then base.anims[4] = base.anims[4] or {clip=self.layout.parade, mode="loop", frame=0} else base.anims[4] = nil end
  end
  if self:closing() then
    local c = self.light.lights[3].color
    c[1], c[2], c[3] = 0, 0, 0
  end
  for _, one in ipairs(self.bases) do self:animate(one) end
  for _, prop in ipairs(self.props) do self:animate(prop) end
  drive(self)
end

Show.archive = ARCHIVE
return Show
