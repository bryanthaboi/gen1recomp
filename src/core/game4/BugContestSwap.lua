-- application/bug_contest_swap_mon.c: what was caught in the Bug-Catching
-- Contest, and whether to keep it when there is one already. The panels are on
-- the lower screen, the upper one only has a picture. Everything is in DS
-- pixels. Times are 30 Hz updates.
local Art = require("src.core.game4.UiArt")
local Graphics = require("src.import.gen5.Graphics")
local Input = require("src.core.Input")
local TextSpeed = require("src.core.game4.TextSpeed")
local Sound = require("src.core.game4.field.Sound")
local Widgets = require("src.core.game4.battle.Widgets")
local Swap = {}
Swap.__index = Swap
local path, fonts = "a/1/7/3", "a/0/1/6"
local floor = math.floor
local rate, fadeLength, blink = 30, 6, 8

-- caught is new, kept is the one the player has or nil. onClose(new) says
-- whether the new one stays.
function Swap.new(game, caught, kept, onClose)
  return setmetatable({game=game, onClose=onClose, time=0, ticks=0, phase="in", count=0,
    caught=caught, kept=kept, panels={}}, Swap)
end

local function species(self, mon) return self.ui.text:message(237, mon.species) end

local function load(self)
  local cart, g = self.game.cart, love.graphics
  self.ui = Widgets.new(cart)
  self.lower = Art.screen(cart, path, 1, 2, 0, {opaque=true})
  self.upper = Art.screen(cart, path, 1, 3, 0, {opaque=true})
  self.frame = Art.cell(cart, path, 6, 7, 0, 5, nil, 2)
  self.arrow = {}
  for i = 1, 3 do self.arrow[i] = Art.cell(cart, path, 6, 7, i, 5, 1, 2) end
  -- Three bars of nine tiles, from empty to full: green, yellow and red.
  self.bars, self.bar = Art.tiles(cart, path, 4, 0, 27, 1), {}
  for i = 0, 26 do self.bar[i] = g.newQuad(i * 8, 0, 8, 8, 216, 8) end
  -- 0 to 9, a stroke, and the level sign in two tiles.
  self.digits, self.digit = Art.tiles(cart, fonts, 5, 7, 13, 1), {}
  for i = 0, 12 do self.digit[i] = g.newQuad(i * 8, 0, 8, 8, 104, 8) end
  local colors = Graphics.nclr(Art.member(cart, fonts, 7)).colors
  local function ink(first, shadow)
    local a, b = colors[first+1], colors[shadow+1]
    return {color={a.r/255, a.g/255, a.b/255}, shadow={b.r/255, b.g/255, b.b/255}}
  end
  self.ink, self.male, self.female = ink(1, 2), ink(7, 8), ink(3, 4)
end

local function say(self, id, after)
  local names = {species(self, self.caught), self.kept and species(self, self.kept)}
  self.text, self.shown, self.fast = self.ui.text:message(29, id, names, true), 0, false
  self.phase, self.after = "print", after
end

-- One frame of a panel on its way. It stops a little short of its place, and
-- isn't moved any more once it is below the screen.
local function slide(panel)
  local distance = math.abs(panel.y - panel.target)
  local step = floor(distance / 4)
  if distance <= 1 or step == 0 then return true end
  if panel.y > panel.target then step = -step end
  panel.y = panel.y + step
  if panel.y < 232 then panel.drawn = panel.drawn + step end
end

local function tick(self)
  self.ticks = self.ticks + 1
  if self.phase == "in" then
    self.count = self.count + 1
    if self.count < fadeLength then return end
    local function panel(mon, y) self.panels[#self.panels+1] = {mon=mon, y=y, drawn=y} end
    if self.kept then
      panel(self.caught, 32)
      panel(self.kept, 112)
      self.pointing = self.ticks
      say(self, 1, "ask")
    else
      panel(self.caught, 72)
      self.new = true
      say(self, 0, "wait")
    end
  elseif self.phase == "blink" then
    self.count = self.count + 1
    if self.count <= blink then return end
    self.phase, self.pointing = "slide", nil
    self.panels[1].target = self.new and 72 or -50
    self.panels[2].target = self.new and 242 or 72
  elseif self.phase == "slide" then
    local one, two = slide(self.panels[1]), slide(self.panels[2])
    if one and two then say(self, self.new and 2 or 3, "wait") end
  elseif self.phase == "out" then
    self.count = self.count + 1
    if self.count < fadeLength then return end
    self.phase = "closed"
    self.onClose(self.new)
  end
end

function Swap:update(dt)
  if not self.ui then load(self) end
  if self.phase == "print" then
    local settings = self.game.player.settings
    local held = Input.state and (Input:isDown("a") or Input:isDown("b"))
    local speed = (self.fast or held) and 180
      or TextSpeed(settings)
    self.shown = self.shown + dt * speed
    if self.shown >= #self.text then
      self.phase, self.no, self.count = self.after, false, 0
    end
  end
  self.time = self.time + dt
  while self.time + 1e-8 >= 1 / rate and self.phase ~= "closed" do
    self.time = self.time - 1 / rate
    tick(self)
  end
end

local function answer(self, no)
  self.game:effect(Sound.prompt)
  self.no, self.new, self.phase, self.count = no, not no, "blink", 0
end

local function close(self)
  self.game:effect(1500)
  self.phase, self.count = "out", 0
end

function Swap:keypressed(key)
  local confirm = key == "z" or key == "return" or key == "space"
  if self.phase == "ask" then
    if confirm then answer(self, self.no)
    elseif key == "x" or key == "backspace" then answer(self, true)
    elseif key == "up" or key == "down" then
      self.no = not self.no
      self.game:effect(1500)
    end
  elseif self.phase == "wait" and confirm then close(self) end
end

-- x and y are pixels of a picture twice as large.
function Swap:mousepressed(x, y, button)
  if button ~= 1 then return end
  x, y = x / 2, y / 2
  if self.phase == "print" then self.fast = true
  elseif self.phase == "wait" then close(self)
  elseif self.phase == "ask" and x >= 200 and x < 248 and y >= 80 and y < 144 then
    answer(self, y >= 112)
  end
end

-- Right-aligned in three places, after a sign of the font or without one.
local function number(self, value, x, y, sign)
  local g = love.graphics
  if sign then
    g.draw(self.digits, self.digit[sign], x, y)
    if sign == 11 then g.draw(self.digits, self.digit[12], x + 8, y) end
    x = x + 16
  end
  local text = tostring(value)
  for i = 1, #text do
    g.draw(self.digits, self.digit[text:byte(i) - 48], x + (3 - #text + i - 1) * 8, y)
  end
end

local function hpBar(self, mon, x, y)
  local pixels = mon.maxHp > 0 and floor(mon.hp * 48 / mon.maxHp) or 0
  if mon.hp > 0 then pixels = math.max(1, pixels) end
  local first = pixels > 24 and 0 or pixels > 9 and 9 or 18
  for i = 0, 5 do
    love.graphics.draw(self.bars, self.bar[first + math.min(8, pixels)], x + i * 8, y)
    pixels = math.max(0, pixels - 8)
  end
end

local function drawPanel(self, panel)
  local mon, x, y, ui = panel.mon, 128, panel.drawn, self.ui
  love.graphics.setColor(1, 1, 1)
  self.frame(x, y)
  ui:icon({species=mon.species}, x - 60, y - 24, self.ticks / rate)
  ui.normal:draw(species(self, mon), x - 12, y - 15, self.ink)
  local female = mon.gender == 1
  ui.normal:draw(ui.text:message(29, female and 6 or mon.gender == 0 and 5 or 7), x + 48, y - 15,
    female and self.female or self.male)
  love.graphics.setColor(1, 1, 1)
  number(self, mon.level, x - 64, y + 8, 11)
  number(self, mon.hp, x - 16, y + 8)
  number(self, mon.maxHp, x + 8, y + 8, 10)
  hpBar(self, mon, x, y)
end

function Swap:draw()
  local g, game = love.graphics, self.game
  if not self.ui then load(self) end
  local dark = self.phase == "in" and 1 - self.count / fadeLength
    or self.phase == "out" and self.count / fadeLength or self.phase == "closed" and 1 or 0
  local function shade()
    if dark <= 0 then return end
    g.setColor(0, 0, 0, dark)
    g.rectangle("fill", 0, 0, 256, 192)
  end
  g.setColor(1, 1, 1)
  if game.dualScreen then
    game:screen(1)
    g.draw(self.upper)
    shade()
    game:screen(2)
    g.setColor(1, 1, 1)
  end
  g.draw(self.lower)
  for _, panel in ipairs(self.panels) do drawPanel(self, panel) end
  g.setColor(1, 1, 1)
  if self.pointing then self.arrow[floor((self.ticks - self.pointing) / 8) % 3 + 1](128, 72) end
  if self.text and self.phase ~= "in" then
    local count = #self.text
    if self.phase == "print" then
      count = math.min(count, floor(self.shown))
      -- Only whole UTF-8 characters.
      while count > 0 and (self.text:byte(count + 1) or 0) >= 128 and self.text:byte(count + 1) < 192 do
        count = count - 1
      end
    end
    local settings = game.player.settings
    game.hud:message(self.text:sub(1, count), settings and settings[6] or 0)
  end
  if self.phase == "ask" or self.phase == "blink" then
    g.push()
    g.translate(-8, 0) -- a tile further left than in the field
    local no = self.no
    -- Not chosen for two frames, chosen for the next two.
    if self.phase == "blink" and floor(self.count / 2) % 2 == 1 then no = nil end
    game.hud:yesNo(no)
    g.pop()
  end
  shade()
  g.setColor(1, 1, 1)
end

return Swap
