-- The PC's mailbox (src/application/mailbox_app*.c): ten name plates to a
-- page, and a letter from it is read, wiped or handed to a Pokémon.
local Art = require("src.core.game4.UiArt")
local Handing = require("src.core.game4.mail.Handing")
local Inventory = require("src.core.game4.Inventory")
local Letter = require("src.core.game4.mail.Letter")
local Mail = require("src.core.game4.Mail")
local Screen = require("src.core.game4.mail.Screen")
local Mailbox = Screen.class()
Mailbox.pace = 1 -- src/application/mailbox_app_sprites.c:91
local g = love and love.graphics
local floor, min = math.floor, math.min
local inside = Screen.inside
local path, bank = "a/2/5/0", 232
local PAGE, CANCEL = 10, 10
local directions = {up=true, down=true, left=true, right=true}

local function load(self)
  self.order = {}
  for slot = 0, Mail.slots - 1 do
    if Mail.at(self.cart, self.player, slot) then self.order[#self.order+1] = slot end
  end
  self.last = floor(math.max(0, #self.order - 1) / PAGE)
  if self.page > self.last then self.page, self.at = self.last, 0 end
end

local function letterAt(self, plate) return (Mail.at(self.cart, self.player, self.order[self.page*PAGE + plate + 1] or -1)) end

-- What was pressed or chosen is lit for four frames.
local function flash(self, what)
  self.lit = what
  Screen.frames(5)
  self.lit = nil
  Screen.frames(2)
end

local function turn(self, by)
  self.page = self.page + by
  self:effect(Screen.select)
  flash(self, by > 0 and "next" or "back")
end

-- Two columns, with the cancel button below the right one. Going up from
-- that returns to the column the player came from.
local function move(self, key)
  local at = self.at
  local to
  if at == CANCEL then to = key == "up" and (self.from or 9) or at
  elseif key == "up" then to = at < 2 and at or at - 2
  elseif key == "down" then to = min(CANCEL, at + 2)
  elseif key == "left" then to = at - at % 2
  else to = at - at % 2 + 1 end
  self.from = nil
  if to == at then return end
  if to == CANCEL then self.from = at end
  self.at = to
  self:effect(Screen.select)
  return true
end

-- The place of the letter that was picked, or nil to leave.
local function select(self)
  while true do
    coroutine.yield()
    local picked
    if self.touch then
      if self.last > 0 and inside(self.touch, 8, 160, 32, 32) then
        if self.page > 0 then turn(self, -1) end
      elseif self.last > 0 and inside(self.touch, 40, 160, 32, 32) then
        if self.page < self.last then turn(self, 1) end
      elseif inside(self.touch, 192, 160, 64, 32) then picked = CANCEL
      else
        for i = 0, PAGE - 1 do
          if inside(self.touch, i%2 == 0 and 8 or 136, 32*floor(i/2), i%2 == 0 and 112 or 109, 32) then picked = i end
        end
      end
      if picked then self.at, self.from, self.game.stylus = picked, nil, true end
    elseif self.game.stylus and self.key then
      -- After the stylus the first key only brings the cursor back.
      if directions[self.key] or self.key == "z" or self.key == "x" then
        self.game.stylus = false
        self:effect(Screen.select)
      end
    elseif not (directions[self.key] and move(self, self.key)) then
      if self.key == "z" then picked = self.at elseif self.key == "x" then picked = CANCEL
      elseif self.again == "right" and self.at < CANCEL and self.at % 2 == 1 and self.page < self.last then turn(self, 1)
      elseif self.again == "left" and self.at < CANCEL and self.at % 2 == 0 and self.page > 0 then turn(self, -1) end
    end
    if picked == CANCEL then
      self:effect(Screen.decide)
      return flash(self, "cancel")
    elseif picked and letterAt(self, picked) then
      self:effect(Screen.decide)
      flash(self, picked)
      return self.order[self.page*PAGE + picked + 1]
    end
  end
end

-- With one screen the button below the letter is out of sight, and any touch
-- closes it.
local function read(self)
  self.message, self.reading, self.above = nil, true, true
  repeat
    coroutine.yield()
    local touched = self.touch and (not self.game.dualScreen or inside(self.touch, 192, 160, 64, 32))
  until touched or self.key == "z" or self.key == "x"
  self:effect(Screen.decide)
  flash(self, "cancel")
  self.reading, self.above = nil, nil
end

-- Hands over to the party menu until its errand is done.
local function party(self, prompt, errand)
  self:fade(true, 6)
  local over
  local menu = require("src.core.game4.Party").new(self.cart, self.player, function() over = true end, nil, prompt)
  menu.audio, menu.game, menu.refuseEggs = self.audio, self.game, true
  menu.onTarget = function() errand(menu, function() over = true end) end
  self.party = menu
  self:fade(false, 6)
  repeat coroutine.yield() until over
  self:fade(true, 6)
  self.party, self.message = nil, nil
end

-- The paper of a wiped letter can carry a new one at once.
local function erase(self, slot)
  local p = self.player
  local item = Mail.item(self.letter)
  local bagged = Inventory.add(p, item)
  Mail.discard(self.cart, p, slot)
  load(self)
  self.plate = nil
  self:type(self.text:message(bank, 11))
  self:wait()
  self:effect(Screen.select)
  self:type(self.text:message(bank, 12))
  if self:ask(200, 80) then
    local given
    party(self, 32, function(menu, done)
      Handing.give(menu, item, function(result) given = result; done() end, true)
    end)
    self.dimmed = not given
    self:fade(false, 6)
    if given then return end
  end
  self:type(self.text:message(bank, bagged and 13 or 14))
  self:wait()
  self:effect(Screen.select)
end

function Mailbox:run()
  self.page, self.at, self.game.stylus = 0, 0, false
  load(self)
  self:fade(false, 6)
  while true do
    local slot = select(self)
    if not slot then return self:fade(true, 6) end
    self.letter = Mail.at(self.cart, self.player, slot)
    self.plate, self.dimmed = true, true
    self:type(self.text:message(bank, 9, self.letter.author))
    -- Without a party there is nobody to give it to.
    local ids = #self.player.party > 0 and {5,6,7,8} or {5,8}
    local labels = {}
    for i, id in ipairs(ids) do labels[i] = self.text:message(bank, id) end
    local picked = ids[self:menu(labels, 18, #ids == 4 and 5 or 11, 11) or #ids]
    if picked == 5 then read(self)
    elseif picked == 6 then
      self:type(self.text:message(bank, 10))
      if self:ask(200, 80) then erase(self, slot) end
    elseif picked == 7 then
      party(self, 32, function(menu, done) Handing.attach(menu, slot, done) end)
      load(self)
      self.plate, self.dimmed = nil, nil
      self:fade(false, 6)
    end
    self.message, self.plate, self.dimmed, self.letter = nil, nil, nil, nil
  end
end

-- ------- while the party menu is open
function Mailbox:action(key)
  if self.party then return self.party:keypressed(key) end
  Screen.action(self, key)
end
function Mailbox:pointer(x, y)
  if self.party then return self.party:mousepressed(2*x, 2*y, 1) end
  Screen.pointer(self, x, y)
end
function Mailbox:update(dt)
  if self.party then self.party:update(dt) end
  Screen.update(self, dt)
end
function Mailbox:draw()
  if not self.party then return Screen.draw(self) end
  self.party:draw()
  if self.game.dualScreen then
    self.game:screen(1)
    self:shade()
    self.game:screen(2)
  end
  self:shade()
end

-- ------- drawing
local buttons = {[false]={path=path, tiles=7, cells=8, anims=9, colors=10, palette=0},
  [true]={path=path, tiles=7, cells=8, anims=9, colors=10, palette=1}}

local function ink(colors, at, fore, back, alpha)
  local a, b = colors[at + fore], colors[at + back]
  return {color={a[1], a[2], a[3], alpha}, shadow={b[1], b[2], b[3], alpha}}
end
local function plain(self) return ink(self:colors("a/0/1/6", 7), 0, 1, 2) end

-- A letter from a boy is signed in another color than one from a girl.
local function drawPlate(self, letter, x, y, lit, alpha)
  g.setColor(1, 1, 1, alpha)
  g.draw(self:picture("plate" .. (lit and 1 or 0), Art.screen, path, 1, 3, 2, {bank=lit and -1 or 0}), x, y)
  local fore = letter.gender == 0 and 3 or 5
  self:font(4):draw(letter.author, x + 32, y + 8, ink(self:colors(path, 2), lit and 32 or 16, fore, fore - 1, alpha))
  g.setColor(1, 1, 1)
end

function Mailbox:drawUpper()
  g.draw(self:picture("above", Art.screen, path, 5, 4, 6, {opaque=true}))
  local title = self.text:message(bank, 0)
  local font = self:font(0)
  font:draw(title, 8 + 44 - floor(font:width(title) / 2), 8, plain(self))
  if self.reading then
    Letter.drawPaper(self, self.letter)
    Letter.drawText(self, self.letter)
    Letter.drawAuthor(self, self.letter)
  end
end

function Mailbox:closing()
  local font = self:font(4)
  local label = self.text:message(bank, self.reading and 4 or 3)
  local colors = self:colors("a/0/1/6", 7)
  font:draw(label, 200 + 24 - floor(font:width(label) / 2), 168, {color=colors[15], shadow=colors[1]})
  if self.reading or self.at == CANCEL and not self.dimmed then
    self:sprite(buttons[false], 4, 224, 176)
  end
end

function Mailbox:drawLower()
  g.draw(self:picture("below", Art.screen, path, 1, 0, 2, {opaque=true}))
  local alpha = self.dimmed and 0.25 or 1
  g.setColor(1, 1, 1, alpha)
  if self.page > 0 then self:sprite(buttons[self.lit == "back"], 0, 24, 176) end
  if self.page < self.last then self:sprite(buttons[self.lit == "next"], 1, 56, 176) end
  g.setColor(1, 1, 1)
  self:sprite(buttons[self.lit == "cancel"], 2, 224, 176)
  for i = 0, PAGE - 1 do
    local letter = letterAt(self, i)
    if letter then drawPlate(self, letter, 8 + 128*(i%2), 32*floor(i/2), self.lit == i, alpha) end
  end
  if self.plate then drawPlate(self, self.letter, 32, 56, false, 1) end
  local font, style = self:font(0), plain(self)
  local slash = self.text:message(bank, 2)
  local width = font:width(slash)
  local page = self.text:message(bank, 1, tostring(self.page + 1))
  font:draw(slash, 80 + 20 - floor(width / 2), 168, style)
  font:draw(page, 80 + 20 - floor(width / 2) - font:width(page), 168, style)
  font:draw(self.text:message(bank, 1, tostring(self.last + 1)), 80 + 20 + floor(width / 2), 168, style)
  if not self.dimmed and self.at < CANCEL then
    self:sprite(buttons[false], 5, 64 + 128*(self.at%2), 16 + 32*floor(self.at/2))
  end
  self:closing()
  self:drawMessage(4)
  self:drawMenu()
  self:drawPrompt()
end

function Mailbox.open(game, done) return Screen.open(Mailbox, game, {}, done) end

return Mailbox
