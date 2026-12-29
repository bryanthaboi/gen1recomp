-- The Pal Pad (application/palpad). Friends are only made over the Nintendo
-- Wi-Fi Connection, which is gone, so the roster stays empty, there is never
-- a Friend Code of one's own, and nobody can be registered. What is left is
-- what a cartridge that was never online shows.
local Art = require("src.core.game4.UiArt")
local Screen = require("src.core.game4.mail.Screen")
local Widgets = require("src.core.game4.battle.Widgets")
local Pad = Screen.class()
local g = love and love.graphics
local yield, inside = coroutine.yield, Screen.inside
local bank, path = 779, "a/0/8/5"
local sprites = {path=path, tiles=1, cells=2, anims=3, colors=0, stride=4} -- 128K mapping
local decide, move, turn = 1501, 1509, 1505
local entries = {1, 2, 3, 4}


-- A picture of the backgrounds, made again after each change.
local function layer(self, name, paint)
  local map = Widgets.map(self.cart, path, 10)
  paint(map)
  self.layers[name] = map:render(7, 5)
end

local function title(self, id)
  self.title = {text=self.text:message(bank, id, {self.player.name}), from=self.tick}
end

-- Tabs and the RETURN button are on the background itself.
local function backdrop(self, page, lit)
  layer(self, "back", function(map)
    map:copy(10, 0, 0, 32, 24, 0, 0)
    if page then
      map:copy(17, 3, 0, 14, 4, 17, 20, lit and 9)
      map:copy(17, 0, 4, 16, 4, 16, 0)
      map:copy(17, page*4, 8, 4, 4, page*4+16, 0)
    end
  end)
end

local function menuPanel(self, chosen)
  layer(self, "panel", function(map)
    map:copy(11, 0, 0, 32, 24, 0, 0)
    for i = 0, 3 do map:copy(11, 2, 4+5*i, 28, 4, 2, 4+5*i, i == chosen and 9 or 2) end
  end)
end

function Pad:menu()
  title(self, 0)
  self.panel = "menu"
  menuPanel(self)
  while true do
    yield()
    local picked
    for i = 0, 3 do if inside(self.touch, 18, 34+40*i, 220, 28) then self.at, picked = i, true end end
    if self.key == "z" then picked = true
    elseif self.key == "x" then self.at, picked = 3, true
    elseif self.again == "up" or self.again == "down" then
      self.at = (self.at+(self.again == "up" and 3 or 1))%4
      self:effect(move)
    end
    if picked then
      self:effect(decide)
      if self.key ~= "x" then menuPanel(self, self.at) end
      self.frames(3)
      return self.at
    end
  end
end

local function slot(at) return at < 4 and 2 or 16, 4+at%4*4 end

local function rosterPanel(self)
  layer(self, "panel", function(map)
    map:copy(16, 0, 0, 32, 24, 0, 0)
    for i = 0, 7 do
      local x, y = slot(i)
      map:copy(17, 0, 0, 3, 4, x, y)
    end
  end)
end

-- Four pages of eight empty places. 8 is RETURN.
function Pad:roster()
  local page, at, before = 0, 0, 0
  title(self, 5)
  self.panel, self.arrows, self.spot = "roster", {self.tick, self.tick}, 0
  backdrop(self, 0)
  rosterPanel(self)
  local paging = (self.player.settings or {})[5] ~= 1
  local function goTo(to, right)
    self.arrows.pressed, self.arrows[right and 2 or 1] = right and 2 or 1, self.tick
    self:effect(turn)
    self.spot = nil
    local from = page
    page = to%4
    for i = 0, 7 do
      self.scroll = (right and -1 or 1)*32*i
      if i == 3 then backdrop(self, page) elseif i == 1 then backdrop(self, from) end
      yield()
    end
    self.scroll, self.spot, self.arrows.pressed = nil, at, nil
  end
  while true do
    yield()
    local key, again, old = self.key, self.again, at
    local leave
    if self.touch then
      for i = 0, 7 do
        local x, y = i < 4 and 16 or 128, 32+i%4*32
        if inside(self.touch, x, y, 112, 32) then at = i end
      end
      if inside(self.touch, 136, 160, 112, 32) then at, leave = 8, true end
      if at ~= old then self:effect(move) end
      if inside(self.touch, 0, 88, 16, 16) then goTo(page-1, false)
      elseif inside(self.touch, 240, 88, 16, 16) then goTo(page+1, true) end
      for i = 0, 3 do
        if inside(self.touch, 128+32*i, 0, 32, 32) and i ~= page then goTo(i, i > page) end
      end
    elseif key == "z" then leave = at == 8
    elseif key == "x" then at, leave = 8, true
    elseif at == 8 then if again == "up" then at = before end
    elseif again == "up" then if at%4 > 0 then at = at-1 end
    elseif again == "down" then at = at%4 == 3 and 8 or at+1
    elseif again == "left" or again == "right" then
      at = (at+4)%8
      if again == "left" and old < 4 then goTo(page-1, false)
      elseif again == "right" and old > 3 then goTo(page+1, true) end
    elseif paging and again == "l" then goTo(page-1, false)
    elseif paging and again == "r" then goTo(page+1, true) end
    if at ~= old then
      before = old
      if not self.touch and not leave then self:effect(move) end
    end
    self.spot = at
    if leave then
      self:effect(decide)
      backdrop(self, page, true)
      yield()
      break
    end
  end
  self.arrows, self.spot = nil, nil
  backdrop(self)
end

function Pad:ownCode()
  title(self, 50)
  self.panel = "code"
  local function paint(lit)
    layer(self, "panel", function(map)
      map:copy(14, 0, 0, 32, 24, 0, 0)
      if lit then map:copy(14, 17, 20, 14, 4, 17, 20, 9) end
    end)
  end
  paint()
  repeat yield() until self.key == "z" or self.key == "x" or inside(self.touch, 136, 160, 112, 32)
  self:effect(decide)
  paint(true)
  self.frames(4)
end

function Pad:run()
  self.layers, self.at = {}, 0
  backdrop(self)
  menuPanel(self)
  self.panel = "menu"
  title(self, 0)
  self:fade(false, 6)
  while true do
    local at = self:menu()
    if at == 3 then break end
    if at == 1 then
      -- The cartridge asks for a name and twelve digits here.
      self:type(self.text:message(bank, 54))
      self:wait()
      self.message = nil
    else
      self.panel, self.title = nil, nil
      self.frames(4)
      if at == 0 then self:roster() else self:ownCode() end
      self.panel, self.title = nil, nil
      self.frames(4)
    end
  end
  self:fade(true, 6)
end

function Pad:drawUpper()
  g.draw(self:picture("upper", Art.screen, path, 6, 8, 4, {opaque=true}))
end

function Pad:drawLower()
  local colors = self:colors("a/0/1/6", 8)
  local dark, light = {color=colors[1], shadow=colors[2]}, {color=colors[15], shadow=colors[2]}
  local caption = {color=colors[1], shadow=colors[15], align="center"}
  g.draw(self.layers.back)
  if self.panel then g.draw(self.layers.panel, self.scroll or 0, 0) end
  if self.scroll then g.draw(self.layers.panel, self.scroll+(self.scroll > 0 and -256 or 256), 0) end
  if self.title then
    self:font(1):draw(self.title.text:sub(1, math.floor((self.tick-self.title.from)/2)+1), 8, 4, light)
  end
  if self.panel == "menu" then
    self:sprite(sprites, 0, 128, 48+40*self.at)
    for i, id in ipairs(entries) do
      self:font(4):draw(self.text:message(bank, id, {self.player.name}), 128, 40*i, caption)
    end
  elseif self.panel then
    self:font(4):draw(self.text:message(bank, self.panel == "code" and 51 or 7), 168, 168,
      {color=colors[1], shadow=colors[15]})
  end
  if self.panel == "roster" then
    if self.spot then
      local x, y = slot(self.spot)
      if self.spot == 8 then x, y = 17, 20 end
      self:sprite(sprites, 1, (x+7)*8, (y+2)*8)
    end
    for i = 1, 2 do
      self:sprite(sprites, 3+2*i+(self.arrows.pressed == i and 1 or 0), i == 1 and 8 or 248, 98, self.tick-self.arrows[i])
    end
  elseif self.panel == "code" then
    local lines = self:font(0):wrap(self.text:message(bank, 54, nil, true), 192)
    local width = 0
    for _, line in ipairs(lines) do width = math.max(width, self:font(0):width(line)) end
    for i, line in ipairs(lines) do
      self:font(0):draw(line, 32+math.floor((192-width)/2), 72+16*i, dark)
    end
  end
  self:drawMessage(4)
end

function Pad.open(game, done) return Screen.open(Pad, game, {}, done) end
return Pad
