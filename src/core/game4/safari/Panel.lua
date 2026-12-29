-- What the two screens of the Safari Zone share: the scene is a coroutine with
-- one update for each of the 30 ticks a second, and there are lists and
-- questions to tap. Everything is in DS pixels.
local Art = require("src.core.game4.UiArt")
local Sound = require("src.core.game4.field.Sound")
local Panel = {}
Panel.__index = Panel
local floor = math.floor
local yield = coroutine.yield
local rate, menus = 30, "a/1/6/5"

-- class derives from Panel. script(self) plays the scene, and what it returns
-- goes to done once both screens are dark again.
function Panel.open(class, game, done, script)
  local self = setmetatable({game=game, cart=game.cart, done=done, queue={}, time=0, ticks=0, black=1,
    safari=true}, class)
  self.thread = coroutine.create(function()
    self:fade(1)
    local value = script(self)
    self:fade(-1)
    return value
  end)
  return self
end

function Panel:update(dt)
  self.time = self.time+dt
  while self.time+1e-8 >= 1/rate and self.thread do
    self.time, self.ticks = self.time-1/rate, self.ticks+1
    local ok, value = coroutine.resume(self.thread)
    if not ok then error(debug.traceback(self.thread, value), 0) end
    if coroutine.status(self.thread) == "dead" then
      self.thread = nil
      self.done(value)
    end
  end
end

function Panel:effect(id) Sound.effect(self.game, id) end

-- ------- input

local alias = {["return"]="z", space="z", escape="x", backspace="x", tab="select", l="select", r="select"}
function Panel:keypressed(key) self.queue[#self.queue+1] = {key=alias[key] or key} end

-- x and y are pixels of a picture twice as large.
function Panel:mousepressed(x, y, button)
  if button == 1 then self.queue[#self.queue+1] = {x=floor(x/2), y=floor(y/2)} end
end

-- The next update: a new key, or where a new touch is. One screen has no room
-- for the upper picture, so Select shows it until something else is pressed.
function Panel:tick()
  yield()
  local event = table.remove(self.queue, 1)
  if not event then return end
  if self.peek then
    self.peek = false
    return
  end
  self.touched = event.x ~= nil
  if event.key == "select" then
    self.peek = not self.game.dualScreen
    return
  end
  return event.key, event.x, event.y
end

-- What was pressed while something moved doesn't count.
function Panel:clear() self.queue = {} end

function Panel:fade(way)
  for i = 1, 6 do
    self.black = way > 0 and 1-i/6 or i/6
    yield()
  end
  self:clear()
end

-- Each box is {top, bottom, left, right}.
function Panel.hit(boxes, x, y)
  for i, b in ipairs(boxes) do
    if y >= b[1] and y < b[2] and x >= b[3] and x < b[4] then return i-1 end
  end
end

-- ------- TouchscreenListMenu

-- x and y are tiles. Answers with the line from 1, or nil after B.
function Panel:choose(items, x, y)
  local menu = {items=items, x=8*x, y=8*y, choice=1}
  self.menu = menu
  self:effect(Sound.select)
  local count, answer = #items, nil
  while true do
    local key, px, py = self:tick()
    if px and px >= menu.x+8 and px < menu.x+8+(menu.width or 48) then
      local row = floor((py-menu.y-8)/24)
      if row >= 0 and row < count and (py-menu.y-8)%24 < 16 then menu.choice, key = row+1, "z" end
    end
    if key == "x" then
      self:effect(Sound.select)
      break
    elseif key == "z" then
      self:effect(Sound.select)
      for left = 8, 1, -1 do
        menu.lit = floor((left+1)/2)%2 == 0
        yield()
      end
      answer = menu.choice
      break
    elseif key == "up" or key == "down" then
      self:effect(Sound.select)
      menu.choice = (menu.choice+(key == "up" and -2 or 0))%count+1
    end
  end
  self.menu = nil
  self:clear()
  return answer
end

-- The borders between two buttons have pictures of their own for a chosen one
-- above or below them.
function Panel:drawMenu(bold)
  local g, menu = love.graphics, self.menu
  if not self.box then
    local Widgets = require("src.core.game4.battle.Widgets")
    self.box, self.boxInk, self.boxQuad = Art.tiles(self.cart, menus, 1, 0, 3, 9), Widgets.colors(self.cart, menus, 0), {}
    for i = 0, 26 do self.boxQuad[i] = g.newQuad(i%3*8, floor(i/3)*8, 8, 8, 24, 72) end
  end
  if not menu.width then
    local wide = 0
    for _, item in ipairs(menu.items) do wide = math.max(wide, bold:width(item)) end
    menu.width = 8*math.ceil(wide/8)
  end
  local ink, w, count = self.boxInk, menu.width, #menu.items
  g.setColor(1, 1, 1)
  local function row(y, tile)
    for x = 0, w+8, 8 do
      g.draw(self.box, self.boxQuad[tile+(x == 0 and 0 or x == w+8 and 2 or 1)], menu.x+x, y)
    end
  end
  for i = 0, count do
    local above, below = menu.choice == i, menu.choice == i+1
    row(menu.y+24*i, i == 0 and (below and 12 or 0) or i == count and (above and 21 or 9)
      or above and 18 or below and 24 or 6)
  end
  for i, item in ipairs(menu.items) do
    local y, active = menu.y+24*i-16, menu.choice == i
    for j = 0, 8, 8 do
      g.draw(self.box, self.boxQuad[active and 15 or 3], menu.x, y+j)
      g.draw(self.box, self.boxQuad[active and 17 or 5], menu.x+w+8, y+j)
    end
    local first = active and menu.lit and 3 or 0
    g.setColor(ink[first+3])
    g.rectangle("fill", menu.x+8, y, w, 16)
    g.setColor(1, 1, 1)
    bold:draw(item, menu.x+8+w/2, y, {color=ink[first+1], shadow=ink[first+2], align="center"})
  end
end

-- ------- YesNoPrompt

-- y is the tile of Yes, at the right edge. Neither is lit after a touch.
function Panel:ask(y)
  local question = {y=8*y, no=false, plain=self.touched}
  self.question = question
  while true do
    local key, px, py = self:tick()
    if px then
      if px >= 208 and py >= question.y and py < question.y+64 then
        question.no = py >= question.y+32
        break
      end
    elseif question.plain and (key == "z" or key == "x" or key == "up" or key == "down") then question.plain = false
    elseif key == "z" then break
    elseif key == "x" then
      question.no = true
      break
    elseif key == "up" or key == "down" then
      question.no = not question.no
      self:effect(Sound.select)
    end
  end
  self:effect(Sound.prompt)
  question.plain = false
  yield()
  for i = 0, 7 do
    question.plain = floor(i/2)%2 == 1
    yield()
  end
  self.question = nil
  self:clear()
  return not question.no
end

function Panel:drawQuestion()
  local g, q = love.graphics, self.question
  if not q then return end
  g.push()
  g.translate(0, q.y-80)
  local no = q.no
  if q.plain then no = nil end
  self.game.hud:yesNo(no)
  g.pop()
end

-- ------- drawing

-- lower and upper draw one screen each. With a single screen it is the lower
-- one, or the upper one for as long as it is looked at.
function Panel:screens(lower, upper)
  local g = love.graphics
  local function screen(draw)
    g.setColor(1, 1, 1)
    draw(self)
    if self.black > 0 then
      g.setColor(0, 0, 0, self.black)
      g.rectangle("fill", 0, 0, 256, 192)
    end
    g.setColor(1, 1, 1)
  end
  if self.game.dualScreen then
    self.game:screen(1)
    screen(upper)
    self.game:screen(2)
    screen(lower)
  else screen(self.peek and upper or lower) end
end

-- A few words over the picture, for what only the upper screen would say.
function Panel.tag(font, text, x, y)
  local g, w = love.graphics, font:width(text)+6
  x = math.max(1, math.min(255-w, floor(x-w/2)))
  g.setColor(0.08, 0.17, 0.39, 0.85)
  g.rectangle("fill", x, y, w, 15, 3, 3)
  g.setColor(1, 1, 1)
  font:draw(text, x+3, y, {color={1,1,1}, shadow={0.48,0.48,0.48}})
end

return Panel
