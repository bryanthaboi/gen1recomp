-- The Wonder Cards of a save: one at a time, up to three, with both sides.
-- Sharing one again needs a friend's DS, so that line is left out, as it is on
-- a card that may not be shared.
-- Reference: pokeheartgold's wonder_card_album.c.
local Art = require("src.core.game4.UiArt")
local MysteryGift = require("src.core.game4.MysteryGift")
local Screen = require("src.core.game4.mail.Screen")
local Pages = require("src.core.game4.mystery.Pages")
local Widgets = require("src.core.game4.battle.Widgets")
local Album = {}
local g = love and love.graphics

local flip = 1535
-- Card slots with one: the next in a direction, around the end, or the same.
local function after(p, slot, by)
  for i = 1, MysteryGift.cards do
    local other = (slot - 1 + by * i) % MysteryGift.cards + 1
    if select(2, MysteryGift.card(p, other)) then return other end
  end
end

-- What a card shows. fresh is a card that just came.
local function view(self, slot)
  local kept, gift = MysteryGift.card(self.player, slot)
  local year, month, day = (kept.date or ""):match("(%d+)-(%d+)-(%d+)")
  return {slot=slot, gift=gift, page=0, stretch=1,
    status=MysteryGift.waiting(self.player, slot) and 38 or 39,
    -- Day, month and year go into the message in the cartridge's order.
    date=year and self:words(50, {year, self.text:message(239, tonumber(month) - 1), ("%02d"):format(tonumber(day))})}
end

-- The card is squeezed flat around its middle, faster and faster, and comes
-- back with its other side.
local function turn(self, card, page)
  self:effect(flip)
  local speed, by = 1, 102 / 4096
  repeat
    speed, by = speed + by, by * 2
    card.stretch = 1 / speed
    coroutine.yield()
  until speed > 1000
  card.page = page
  speed, by = 1800, 900
  repeat
    speed, by = speed - by, by / 2
    card.stretch = 1 / math.max(1, speed)
    coroutine.yield()
  until by < 0.25
  card.stretch = 1
end

local function heading(self, id) self.message = {text=self:words(id)} end

-- Throws the card away. Nil if it stays.
local function trash(self, card)
  heading(self, MysteryGift.waiting(self.player, card.slot) and 63 or 62)
  local yes = self:yesNo(192, 104, 65, 66, 2)
  self.list = nil
  if not yes then return heading(self, 37) end
  heading(self, 64)
  self.waiting = true
  coroutine.yield()
  -- The card is only gone if the save is.
  local before = MysteryGift.keep(self.player)
  MysteryGift.trash(self.player, card.slot)
  if not self:write() then MysteryGift.restore(self.player, before) end
  self.waiting = nil
  return true
end

-- The menu of a card. Answers with "gone" when it was thrown away.
local function options(self, card)
  heading(self, 37)
  local list = {x=144, y=88, w=96, h=48, outside=true,
    items={{self:words(43), "turn"}, {self:words(45), "trash"}, {self:words(46), "exit"}}}
  while true do
    local choice = self:choose(list)
    if choice == "turn" then
      self.list, self.message = nil, nil
      turn(self, card, 1)
      repeat coroutine.yield() until self.key == "z" or self.key == "x" or self.touch
      turn(self, card, 0)
      heading(self, 37)
    elseif choice == "trash" then
      if trash(self, card) then
        self.message = nil
        return "gone"
      end
    else
      self.list, self.message = nil, nil
      return
    end
  end
end

-- From black to black.
function Album.run(self)
  local slot = after(self.player, MysteryGift.cards, 1)
  self.card = view(self, slot)
  self:fade(false, 6)
  local open
  while true do
    if open then
      open = nil
      if options(self, self.card) == "gone" then
        slot = after(self.player, slot, 1)
        if not slot then break end
        self.card, open = view(self, slot), true
      end
    else
      coroutine.yield()
      local key, touch = self.key, self.touch
      if touch and touch.y >= 0 then key = touch.y < 32 and "up" or touch.y >= 160 and "down" or "z" end
      if key == "up" or key == "down" then
        local other = after(self.player, slot, key == "up" and -1 or 1)
        if other ~= slot then
          self:effect(flip)
          slot = other
          self.card = view(self, slot)
        end
      elseif key == "x" then
        self:effect(Screen.select)
        break
      elseif key == "z" then
        self:effect(Screen.select)
        open = true
      end
    end
  end
  self:fade(true, 6)
  self.card = nil
end

-- A card that has just been received, for the menu to show.
function Album.show(self, slot) self.card = view(self, slot) end

-- ------- drawing
local function sheet(self, page)
  return self:picture("card" .. page, Art.screen, Pages.path, 6, 4 + page, 3)
end

local function side(self, card)
  g.setColor(1, 1, 1)
  g.draw(sheet(self, card.page), 0, 0)
  local font, dark, light = self:font(1), self:ink(), self:ink(true)
  if card.page == 1 then return font:draw(card.gift.text, 16, 24, dark) end
  font:draw(self:words(37), 16, 16, dark)
  font:draw(card.gift.title, 16, 48, light)
  font:draw(self:words(card.status), 16, 72, dark)
  font:draw(self:words(41), 48, 136, light)
  if card.date then font:draw(card.date, 144, 136, dark) end
end

function Pages:drawCard(card)
  g.push()
  g.translate(0, 84 - 84 * card.stretch)
  g.scale(1, card.stretch)
  side(self, card)
  g.pop()
  if card.page == 0 and card.stretch == 1 then
    self.icons = self.icons or Widgets.new(self.cart)
    g.setColor(1, 1, 1)
    for i, species in ipairs(card.gift.icons or {card.gift.species}) do
      self.icons:icon({species=species}, 178 + 25 * (i - 1) - 16, 0, 0)
    end
  end
  if self.list then self:drawList(self.list) end
  self:drawMessages()
end

return Album
