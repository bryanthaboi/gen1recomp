-- src/code_entry.c, for the twelve digits of a Friend Code
local Art = require("src.core.game4.UiArt")
local Screen = require("src.core.game4.mail.Screen")
local Code = Screen.class()
local g = love and love.graphics
local yield, floor = coroutine.yield, math.floor
local path, bank = "a/1/9/0", 38
local digits = {path=path, tiles=0, cells=2, anims=3, colors=1, stride=2}
local marks = {path=path, tiles=4, cells=6, anims=7, colors=5, stride=2}
local boxes = {path=path, tiles=8, cells=10, anims=11, colors=9, stride=2}
local wide, total, BACK, OK = 4, 12, 10, 11
local BUTTON, MOVE, DONE = 1509, 1504, 1506
local starts = {[0]=20, 8, 8, 56}

local function group(at) return floor((at-1)/wide) end

-- src/code_entry_gfx.c:370
function Code.layout(at)
  local now = group(at)
  local x, out, dashes = starts[now], {}, {}
  for i = 1, total do
    local open = group(i) == now
    x = x+((i == 1 or open and group(i-1) ~= now) and 20 or open and 32 or 8)
    out[i] = x
    if i%wide == 0 and i < total then
      x = x+(open and 20 or 8)
      dashes[#dashes+1] = x
    end
  end
  return out, dashes
end

-- src/code_entry_states.c:59
local function spot(key)
  if key >= BACK then return key == BACK and 64 or 192, 176, 60, 12 end
  return 32+48*(key%5), 80+48*floor(key/5), 20, 20
end

local function beside(key, way)
  if way == "left" or way == "right" then
    if key >= BACK then return key == BACK and OK or BACK end
    return key-key%5+(key%5+(way == "left" and -1 or 1))%5
  end
  local col, row = key%5, floor(key/5)
  if key >= BACK then col, row = key == BACK and 0 or 3, 2 end
  row = (row+(way == "up" and -1 or 1))%3
  return row == 2 and (col < 3 and BACK or OK) or row*5+col
end

function Code:go(at)
  local x, dashes = Code.layout(at)
  if group(at) ~= group(self.at) then
    local was, before = self.x, self.dashes
    self.sliding, self.x, self.dashes = true, {}, {}
    for i = 1, total do self.x[i] = (was[i]+x[i])/2 end
    for i = 1, #dashes do self.dashes[i] = (before[i]+dashes[i])/2 end
    yield()
    self.sliding = nil
  end
  self.at, self.x, self.dashes = at, x, dashes
end

function Code:press(key)
  self.hit, self.since = key, self.tick
  self:effect(key == OK and DONE or BUTTON)
  if key < BACK then
    if self.at > total then return end
    self.digits[self.at] = key
    self:go(self.at+1)
    if self.at > total then self.on = OK end
  elseif key == BACK then
    if self.at > total then return self:go(total) end
    if self.at == 1 and not self.digits[1] then return false end
    self.digits[self.at] = nil
    if self.at > 1 then self:go(self.at-1) end
  else
    for i = 1, total do self.digits[i] = self.digits[i] or 0 end
    return table.concat(self.digits)
  end
end

function Code:run()
  self.at, self.digits, self.on = 1, {}, 0
  self.x, self.dashes = Code.layout(1)
  self:fade(false, 6)
  local out
  repeat
    yield()
    if self.hit and self.tick-self.since > 16 then self.hit = nil end
    local key, again, hit = self.key, self.again, nil
    if self.touch then
      self:byTouch()
      for i = 1, total do
        local open = group(i) == group(self.at)
        local dx, dy = open and 16 or 4, open and 16 or 8
        if Screen.inside(self.touch, self.x[i]-dx, 24-dy, 2*dx, 2*dy) then
          self:effect(BUTTON)
          self:go(i)
          break
        end
      end
      for i = 0, OK do
        local x, y, dx, dy = spot(i)
        if Screen.inside(self.touch, x-dx, y-dy, 2*dx, 2*dy) then hit = i end
      end
    elseif key == "x" then hit = BACK
    elseif again == "l" or again == "r" then
      self:effect(MOVE)
      self:go((math.min(self.at, total)-1+(again == "l" and -1 or 1))%total+1)
    elseif key or again then
      local shown = not self.game.stylus
      self.game.stylus = false
      if shown and key == "z" then hit = self.on
      elseif shown and again and again ~= "z" and again ~= "select" and again ~= "escape" then
        self.on = beside(self.on, again)
        self:effect(MOVE)
      end
    end
    if hit then out = self:press(hit) end
  until out ~= nil
  self:fade(true, 6)
  return out or nil
end

function Code:drawUpper()
  g.draw(self:picture("upper", Art.screen, path, 15, 17, 16, {opaque=true}))
  self.message = {text=self.text:message(bank, 0)}
  self:drawMessage(2)
end

function Code:drawLower()
  g.draw(self:picture("lower", Art.screen, path, 12, 14, 13, {opaque=true}))
  local now = group(self.at)
  for i = 1, total do
    self:sprite(digits, (self.digits[i] and self.digits[i]+1 or 0)+(group(i) == now and 0 or 11), floor(self.x[i]), 24)
  end
  for _, x in ipairs(self.dashes) do self:sprite(digits, 22, floor(x), 24) end
  local ink = {color={1, 1, 1}, shadow={.35, .35, .35}, align="center"}
  for key = BACK, OK do
    local x, y = spot(key)
    local lit = self.hit == key
    self:sprite(boxes, lit and 2 or 0, x, y)
    self:font(4):draw(self.text:message(bank, 2+key-BACK), x, y-7-(lit and 1 or 0), ink)
  end
  if self.at <= total and not self.sliding then self:sprite(marks, 0, self.x[self.at], 40) end
  if self.hit and self.hit < BACK then
    local x, y = spot(self.hit)
    self:sprite(marks, 3, x, y, self.tick-self.since)
  elseif not self.game.stylus then
    local x, y = spot(self.on)
    self:sprite(marks, self.on >= BACK and 2 or 1, x, y)
  end
end

-- done gets the digits, or nothing when the player goes back.
function Code.open(game, done) return Screen.open(Code, game, {}, done) end
return Code
