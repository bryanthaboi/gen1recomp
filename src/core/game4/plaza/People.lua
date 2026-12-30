-- src/wifi_plaza/wifi_plaza_obj.c, src/field2d/field2d_object.c
local People = {}
People.__index = People
local floor = math.floor

local NORTH, SOUTH, WEST, EAST = 0, 1, 2, 3
local WAY = {[0]={0,-1}, {0,1}, {-1,0}, {1,0}}
local NAMES = {[0]="up", "down", "left", "right"}
local LENGTH = {turn=2, walk=8, run=4, bump=16}
local WARP = 1614
local HIGH, FLY = 500, 24
local WAITS = {32,64,128,144}
local SPIN = {[0]=SOUTH, WEST, NORTH, EAST}
local OWN = 4

People.NORTH, People.SOUTH, People.WEST, People.EAST, People.NAMES = NORTH, SOUTH, WEST, EAST, NAMES

function People.new(game, map) return setmetatable({game=game, map=map, list={}}, People) end

local Person = {}
Person.__index = Person

function People:add(sprite, x, y, dir, slot)
  local who = setmetatable({all=self, sprite=sprite, cx=x, cy=y, fx=x, fy=y, dir=dir, slot=slot, high=0, pace=0}, Person)
  self.list[#self.list+1] = who
  return who
end
function People:remove(who)
  for i, one in ipairs(self.list) do if one == who then return table.remove(self.list, i) end end
end
function People:at(x, y)
  for _, who in ipairs(self.list) do if who.cx == x and who.cy == y and not who.ride then return who end end
end
function People:of(slot) for _, who in ipairs(self.list) do if who.slot == slot then return who end end end

function Person:ahead() return self.cx+WAY[self.dir][1], self.cy+WAY[self.dir][2] end
function Person:busy() return self.action ~= nil or self.flight ~= nil end

function Person:turn(dir) self.dir, self.action, self.n = dir, "turn", 0 end
function Person:step(dir, run)
  self.dir, self.n = dir, 0
  local x, y = self:ahead()
  if self.all.map:blocked(x, y) or self.all:at(x, y) then
    self.action = "bump"
    return false
  end
  self.fx, self.fy, self.cx, self.cy, self.action = self.cx, self.cy, x, y, run and "run" or "walk"
  return true
end

function Person:arrive()
  self.flight, self.n, self.high = "down", 0, HIGH
  self.all.game:effect(WARP)
end
function Person:depart(over) self.flight, self.n, self.over = "wait", 0, over end

-- src/wifi_plaza/wifi_plaza_obj.c:664
function Person:wander(on) self.stroll = on and {wait=WAITS[math.random(4)]} or nil end
local function stroll(self)
  local w = self.stroll
  if w.go then
    local go = w.go
    w.go, w.wait = nil, WAITS[math.random(4)]
    return self:step(go)
  end
  w.wait = w.wait-1
  if w.wait > 0 then return end
  local dir = math.random(0, 3)
  w.wait = WAITS[math.random(4)]
  if self.all.map:tag(self.cx+WAY[dir][1], self.cy+WAY[dir][2]) ~= self.slot+OWN then return self:turn(dir) end
  if dir == self.dir then self:step(dir) else
    self:turn(dir)
    w.go = dir
  end
end

local function fly(self)
  self.n = self.n+1
  if self.flight == "down" then
    self.high = HIGH*(1-self.n/FLY)
    if self.n >= FLY then self.high, self.flight, self.n = 0, "land", 0 end
  elseif self.flight == "land" then
    if self.n >= 32 then self.flight = nil end
  elseif self.flight == "wait" then
    if self.n >= 32 then
      self.flight, self.n = "up", 0
      self.all.game:effect(WARP)
    end
  else
    self.high = HIGH*self.n/FLY
    if self.n >= FLY then
      self.flight, self.gone = nil, true
      if self.over then self.over() end
    end
  end
end

-- src/wifi_plaza/wifi_plaza_obj.c:895
local function hop(self)
  self.beat = (self.beat or 0)-1
  if self.beat < 0 then self.beat = 28 end
  local phase, high = self.beat-16, 0
  if phase > 0 then high = math.sin(math.pi*(phase%6)/6) end
  self.lift, self.sway = 10*high, -2*high
end

function Person:update()
  if self.flight then return fly(self) end
  if self.hops then hop(self) else self.lift, self.sway = nil, nil end
  if self.action then
    self.n = self.n+1
    if self.n >= LENGTH[self.action] then
      if self.action == "walk" or self.action == "bump" then self.pace = self.pace+4
      elseif self.action == "run" then self.pace = self.pace+8 end
      self.action, self.n, self.fx, self.fy = nil, 0, self.cx, self.cy
      if self.stroll and self.stroll.go then stroll(self) end
    end
  elseif self.stroll then stroll(self) end
end

-- Where the middle of the lower edge of somebody's picture is.
function Person:place()
  local part = (self.action == "walk" or self.action == "run") and self.n/LENGTH[self.action] or 1
  local x, z = 16*(self.fx+(self.cx-self.fx)*part), 16*(self.fy+(self.cy-self.fy)*part)+16
  if self.ride then return self.ride[1], self.ride[2], self.ride[3] end
  return x, self.high+(self.lift or 0), z+(self.sway or 0)
end

function Person:view(actors)
  local dir, frame, tick = self.dir, 0, nil
  if self.flight or self.spin then dir = SPIN[floor((self.flight and self.n or self.all.ticks)/4)%4]
  elseif self.action and self.action ~= "turn" then
    local ticks = self.pace+floor((self.n+1)*(self.action == "run" and 8 or 4)/LENGTH[self.action])
    if self.action == "run" then tick = ticks end
    local step = floor(ticks/4)%4
    frame = step == 1 and 1 or step == 3 and 2 or 0
  elseif self.plays then frame = floor(self.plays/4)%2 end
  local x, y, z = self:place()
  local pose = actors:image(self.sprite, NAMES[dir], frame, tick)
  return {x=x, y=y, z=z, image=pose and pose.image, shadow=y <= 0 and not self.ride, mask=self.ride and 8 or nil}
end

function People:update()
  self.ticks = (self.ticks or 0)+1
  for _, who in ipairs(self.list) do who:update() end
end
function People:views(actors)
  local out = {}
  for i, who in ipairs(self.list) do out[i] = who:view(actors) end
  return out
end

return People
