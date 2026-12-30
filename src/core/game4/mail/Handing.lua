-- What the party menu does with letters (party_menu.c, party_menu_items.c,
-- party_menu_list_items.c): giving one, which is written first, reading the
-- one a Pokémon holds and taking it away. It runs over a party menu, which
-- passes its keys here and draws this last while party.errand is set.
local Forms = require("src.core.game4.Forms")
local Inventory = require("src.core.game4.Inventory")
local Letter = require("src.core.game4.mail.Letter")
local Mail = require("src.core.game4.Mail")
local Screen = require("src.core.game4.mail.Screen")
local Handing = Screen.class()
local g = love and love.graphics
local bank = 300

function Handing:line(id, vars) return self.text:message(bank, id, vars) end

function Handing:say(id, vars)
  self:type(self:line(id, vars))
  self:wait()
  self.message = nil
end

function Handing:yes(id, vars)
  self:type(self:line(id, vars))
  local answer = self:ask(200, 80)
  self.message = nil
  return answer
end

function Handing:draw()
  if self.prompt then
    g.setColor(1, 1, 1, 0.5)
    g.rectangle("fill", 0, 0, 256, 192)
  end
  self:drawMessage(4)
  self:drawPrompt()
end

local function start(party, run, done)
  local self
  self = Screen.begin(Handing, party.game, {run=run, record=party.player.party[party.cursor], index=party.cursor},
    function(result)
      party.errand = nil
      party:refresh()
      if done then done(result) end
    end)
  self.dark = 0
  party.errand = self
  return self
end

local function named(self, record) return record.nickname or self.text:message(237, record.species) end

-- Taking a letter away: to the PC as it is, or into the Bag as blank paper.
local function take(self)
  local p, mon = self.player, self.record
  if self:yes(44) then
    self:say(Mail.send(self.cart, p, mon) and 47 or 51)
  elseif self:yes(48) then
    if Inventory.add(p, mon.item) then
      Mail.strip(mon)
      self:say(52)
    else self:say(84) end
  end
end

-- What the party menu lists for the item of a Pokémon with a letter.
Handing.menu, Handing.read, Handing.take = 131, 132, 133

function Handing.choose(party, action)
  if action == Handing.take then return start(party, take) end
  Letter.read(party.game, Mail.held(party.cart, party.player.party[party.cursor]))
end

local function write(self, item, index)
  local letter, over
  Letter.write(self.game, item, index, function(result) letter, over = result, true end)
  repeat coroutine.yield() until over
  return letter
end

-- The answer says whether the Pokémon got it. nil means the player gave up
-- while writing.
local function hand(self)
  local p, mon, id, old = self.player, self.record, self.item, self.record.item
  if Mail.is(old) then self:say(78); return false end
  if old then
    if not self:yes(79, {named(self, mon), Inventory.name(self.cart, old)}) then return false end
    -- The new one leaves the Bag before there has to be room for the old one.
    Inventory.remove(p, id)
    local room = Inventory.space(p, old) > 0
    Inventory.add(p, id)
    if not room then self:say(84); return false end
  end
  local letter
  if Mail.is(id) then
    letter = write(self, id, self.index)
    if not letter then return end
    -- The mailbox had the paper taken when the letter was done, and here the
    -- party menu takes one more. Only someone with two of a kind can tell.
    if self.twice then Inventory.remove(p, id) end
  end
  Inventory.remove(p, id)
  if old then Inventory.add(p, old) end
  mon.item, mon.mail = id, letter
  Forms.held(self.cart, mon)
  local item = Inventory.name(self.cart, id)
  self:say(old and 85 or 107, {named(self, mon), old and Inventory.name(self.cart, old) or item, item})
  return true
end

-- Whether giving this item to this Pokémon is up to this file.
function Handing.concerns(id, record) return Mail.is(id) or Mail.is(record.item) end

function Handing.give(party, id, done, twice)
  local errand = start(party, hand, done)
  errand.item, errand.twice = id, twice
end

-- From the mailbox to a Pokémon with empty hands (PartyMenu_
-- HandleAttachMailFromMailbox). done learns whether it got the letter.
function Handing.attach(party, slot, done)
  start(party, function(self)
    local free = not self.record.item
    if free then Mail.give(self.record, Mail.discard(self.cart, self.player, slot)); party:refresh() end
    self:say(free and 116 or 117)
    return free
  end, done)
end

return Handing
