-- The UNOWN Report (unown_report.c): a notebook over both screens, with a
-- cover, the letters that were caught, fourteen to a spread, and what the
-- researchers have found out so far. The left page is on the upper screen, the
-- right one on the lower screen.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Dialogue = require("src.core.game4.Dialogue")
local Font = require("src.core.game4.Font")
local Movement = require("src.core.game4.field.Movement")
local Sound = require("src.core.game4.field.Sound")
local Unown = require("src.core.game4.Unown")
local Widgets = require("src.core.game4.battle.Widgets")
local Report = {}
Report.__index = Report
local g = love and love.graphics
local floor, ceil = math.floor, math.ceil
local path, bank = "a/2/3/9", 1
local levels = 0x403E -- VAR_UNOWN_REPORT_LEVEL
local spread = 14

-- For each spread of notes, the left and the right page: the first message,
-- how many are printed over each other, and the level that has them.
local notes = {
  {{6,1,1}, {7,1,1}}, {{8,1,2}, {9,1,3}}, {{10,1,4}, {11,1,4}},
  {{12,1,5}, {13,1,6}}, {{14,3,7}, {17,1,7}}, {{18,1,8}, {19,1,8}},
}

-- These three share a page and bring the height to start at along (control
-- code 0x0204, which Dialogue drops). All others start below the heading.
local heights = {[14]=24, [15]=72, [16]=120}
-- The one in the letters of Unown.
local signs = 15

-- onDone runs once the notebook has closed.
function Report.new(game, onDone)
  local p = game.player
  local self = setmetatable({game=game, cart=game.cart, audio=game.audio, player=p, onDone=onDone,
    text=Dialogue.new(game.cart), font=Font.new(game.cart), bold=Font.new(game.cart, 4),
    signs=Font.new(game.cart, 3), time=0, page=0, fade={tick=0}}, Report)
  self.level = p.vars[tostring(levels)] or 0
  local caught = Unown.caught(p)
  self.count, self.forms = #caught, {}
  if self.level >= 4 then
    -- By now the letters are in order. The two signs come last.
    for form = 0, 25 do self.forms[#self.forms+1] = form end
    for _, form in ipairs(caught) do if form >= 26 then self.forms[#self.forms+1] = form end end
  else for i, form in ipairs(caught) do self.forms[i] = form end end
  self.spreads = ceil(self.count / spread)
  self.notes = 0
  for _, row in ipairs(notes) do
    if row[1][3] > self.level then break end
    self.notes = self.notes + 1
  end
  self.pages = 1 + self.spreads + self.notes
  return self
end

-- What a spread shows: "cover", "letters" or "notes", and which of them.
function Report:content(page)
  page = page or self.page
  if page == 0 then return "cover", 0 end
  if page <= self.spreads then return "letters", page - 1 end
  return "notes", page - self.spreads - 1
end

local function finish(self)
  Sound.effect(self, 1501)
  self.closing = 0
end

-- With one screen the two pages of a spread follow each other.
local function go(self, by)
  local page, lower = self.page, self.lower
  if self.game.dualScreen then page = page + by
  elseif by > 0 then
    if lower then page = page + 1 end
    lower = not lower
  else
    if not lower then page = page - 1 end
    lower = not lower
  end
  if page < 0 or page >= self.pages then return end
  Sound.effect(self, Sound.select)
  self.turn = {tick=0, page=page, lower=lower, by=by}
end

-- One update of the original, thirty a second.
local function advance(self)
  self.tick = (self.tick or 0) + 1
  local fade, turn = self.fade, self.turn
  if self.closing and not fade then
    -- The little book blinks before everything goes dark.
    self.closing = self.closing + 1
    if self.closing >= 32 then self.fade = {out=true, tick=0} end
  elseif fade then
    fade.tick = fade.tick + 1
    if fade.tick < 6 then return end
    if fade.out then return self.onDone() end
    self.fade = nil
  elseif turn then
    turn.tick = turn.tick + 1
    if turn.tick == 7 then self.page, self.lower = turn.page, turn.lower end
    if turn.tick >= 13 then self.turn = nil end
  end
end

function Report:update(dt)
  self.time = self.time + dt * Movement.rate
  while self.time + 1e-6 >= 1 do
    self.time = self.time - 1
    advance(self)
    if self.game.menu ~= self then return end
  end
end

function Report:keypressed(key)
  if self.fade or self.turn or self.closing then return end
  if key == "x" or key == "escape" or key == "backspace" then finish(self)
  elseif key == "up" then go(self, -1)
  elseif key == "down" then go(self, 1) end
end

function Report:mousepressed(x, y, button)
  if button ~= 1 then return end
  x, y = x / 2, y / 2
  if x >= 192 and y >= 160 then return self:keypressed("x") end
  if x < 220 or x >= 244 then return end
  if y >= 16 and y < 37 then self:keypressed("up")
  elseif y >= 120 and y < 141 then self:keypressed("down") end
end

local function load(self)
  local cart = self.cart
  local function screen(id, lower, opaque)
    return Art.screen(cart, path, lower and 7 or 6, id, lower and 5 or 4, {opaque=opaque})
  end
  self.desk = {upper=screen(8, false, true), lower=screen(9, true, true)}
  self.paper = {
    cover={upper=screen(10), lower=screen(11, true)},
    letters={upper=screen(12), lower=screen(13, true)},
    notes={upper=screen(14), lower=screen(15, true)},
  }
  self.cells = {}
  for i = 0, 8 do self.cells[i] = Art.cell(cart, path, 1, 2, i, 0) end
  self.moves = assert(Animation.nanr(Art.member(cart, path, 3)))
  self.ink = Widgets.colors(cart, "a/0/1/6", 8)
  self.icons = {}
end

-- The picture of a letter is an icon of its own, but for A. All share colours.
local function letter(self, form, x, y)
  self.icons[form] = self.icons[form] or Art.tiles(self.cart, "a/0/2/0", form == 0 and 208 or 506 + form, 0, 4, 4,
    {palette=0, ramp=require("src.mods.DSSprites").monRamp(201)})
  g.draw(self.icons[form], x - 16, y - 16)
end

local function drawUpper(self)
  local kind, n = self:content()
  local c, font = self.ink, self.font
  local ink = {color=c[1], shadow=c[2]}
  local function say(message, x, y, vars) font:draw(self.text:message(bank, message, vars, true), x, y, ink) end
  g.draw(self.desk.upper)
  g.draw(self.paper[kind].upper)
  -- The page is 24 by 20 characters, from 2,3.
  if kind == "cover" then
    local title = self.text:message(bank, 1)
    font:draw(title, 16 + floor((192 - font:width(title)) / 2), 24 + 56, ink)
    font:draw(self.player.name, 16 + 176, 24 + 72, {color=c[1], shadow=c[2], align="right"})
  elseif kind == "letters" then
    for i = 0, 6 do
      local form = self.forms[n*spread + i + 1]
      if form and n*spread + i < self.count then
        letter(self, form, 40, 29 + 24*i)
        say(20 + form, 16 + 48, 24 + 24*i)
      end
    end
  else
    local row = notes[n+1][1]
    for message = row[1], row[1] + row[2] - 1 do
      if message == signs then
        self.signs:draw(self.text:message(bank, message, nil, true), 16 + 4, 24 + heights[message], ink)
      else say(message, 16 + 4, 24 + (heights[message] or 24)) end
    end
  end
end

local function drawColumn(self)
  local c, turn = self.ink, self.turn
  local function sprite(id, x, y, tick)
    self.cells[Animation.frame(self.moves, id, tick or 0).cell_id](x, y)
  end
  sprite(self.closing and 1 or 0, 224, 176, self.closing)
  local function arrow(by, y, first, stuck)
    sprite(first + (turn and turn.by == by and turn.tick < 7 and 1 or stuck and 2 or 0), 236, y)
  end
  local single = not self.game.dualScreen
  arrow(-1, 28, 2, self.page == 0 and not (single and self.lower))
  arrow(1, 132, 5, self.page == self.pages - 1 and not (single and not self.lower))
  self.bold:draw(self.text:message(bank, 0), 224, 168, {color=c[7], shadow=c[15], align="center"})
  local where = self.text:message(bank, 5, {self.page + 1, self.pages})
  self.font:draw(where, 224 + math.max(0, floor((24 - self.font:width(where)) / 2)), 72, {color=c[15], shadow=c[2]})
end

local function drawLower(self)
  local kind, n = self:content()
  local c, font = self.ink, self.font
  local ink = {color=c[1], shadow=c[2]}
  local function say(message, x, y, vars) font:draw(self.text:message(bank, message, vars, true), x, y, ink) end
  g.draw(self.desk.lower)
  g.draw(self.paper[kind].lower)
  -- The page is 24 by 20 characters, from 2,1.
  if kind == "cover" then
    local function centered(message, y, vars)
      local text = self.text:message(bank, message, vars, true)
      font:draw(text, 16 + 4 + floor((192 - font:width(text)) / 2), 8 + y, ink)
    end
    centered(3, 60)
    centered(4, 76, {("%2d"):format(self.count)})
  elseif kind == "letters" then
    for i = 0, 6 do
      local form = self.forms[n*spread + i + 8]
      if form and n*spread + i + 7 < self.count then
        letter(self, form, 40, 13 + 24*i)
        say(20 + form, 16 + 48, 8 + 24*i)
      end
    end
  else
    local row = notes[n+1][2]
    if row[3] <= self.level then say(row[1], 16 + 4, 8 + 24) end
  end
  drawColumn(self)
end

function Report:draw()
  if not self.desk then load(self) end
  local dual, fade, turn = self.game.dualScreen, self.fade, self.turn
  local dark = fade and (fade.out and fade.tick or 6 - fade.tick) / 6 or 0
  -- Turning a page, darkness comes from the outer edges to the fold.
  local cover = turn and (turn.tick <= 6 and turn.tick or 13 - turn.tick) * 32 or 0
  local function screen(draw, lower)
    g.setColor(1, 1, 1)
    draw(self)
    g.setColor(0, 0, 0)
    if cover > 0 then g.rectangle("fill", 0, lower and 192 - cover or 0, 256, cover) end
    g.setColor(0, 0, 0, dark)
    g.rectangle("fill", 0, 0, 256, 192)
    g.setColor(1, 1, 1)
  end
  if dual then
    self.game:screen(1)
    screen(drawUpper)
    self.game:screen(2)
    screen(drawLower, true)
  elseif self.lower then screen(drawLower, true)
  else screen(function() drawUpper(self); drawColumn(self) end) end
end

return Report
