-- MYSTERY GIFT of the main menu. Friends with a DS, Pokémon Ranger games, shops
-- and the server gave gifts out this way. All of that is over, so every search
-- asks our own server which gifts are on. It ends in a list of those that this
-- save never had, and what follows is the original again.
-- Reference: pokeheartgold's mystery_gift_app.c.
local GiftFeed = require("src.online.GiftFeed")
local Album = require("src.core.game4.mystery.Album")
local MysteryGift = require("src.core.game4.MysteryGift")
local Pages = require("src.core.game4.mystery.Pages")
local Screen = require("src.core.game4.mail.Screen")
local Show = require("src.core.game4.mystery.Show")
local App = setmetatable({}, {__index=Pages})
App.__index = App

local music, arrived, saved = 1150, 1571, 1562
-- How a line of the menu asks, and how long it searches. No friend is ever near
-- with a gift to share, so once the Rangers have nothing left either it searches
-- for as long as the original.
local alone = 7200
local routes = {
  friend={ask=2, frames=90},
  wireless={ask=79, frames=90},
  wfc={ask=80, frames=90},
}

-- Opens over the title with its save. done gets whether something came: the
-- game starts over then, as the DS does.
function App.open(game, save, done)
  local self = Screen.open(App, game, {}, done)
  self.player = save
  game.audio:play(music, true)
  return self
end

-- The adventure isn't running, so its save is written as it is.
function App:write()
  local ok, wrote = pcall(require("src.core.SaveData").save, self.player)
  return ok and wrote ~= false
end

function App:pause(id) self:show(self:words(id)) end

-- The gifts of a route, with a word about the one under the cursor. So many
-- rows fit above that.
local rows = 8
local function pick(self, offers)
  local items = {}
  for i, gift in ipairs(offers) do items[i] = {gift.title, gift} end
  items[#items+1] = {self:words(17), false}
  local list = {x=24, y=8, w=208, h=16*math.min(rows, #items), items=items}
  function list.moved(item) self:show(item[2] and item[2].about or self:words(5)) end
  local gift = self:choose(list)
  self.list = nil
  return gift or nil
end

-- Until one is found, and nil if none is.
local function search(self, route)
  self:pause(3)
  self.waiting = true
  local ver = self.game.version or self.player.version or "heartgold"
  local job, offers = GiftFeed.fetch(ver), {}
  local frames, answer = 0, "pending"
  local stopped, gifts
  repeat
    coroutine.yield()
    frames = frames + 1
    stopped = self.key == "x" or self.touch
    if answer == "pending" then
      answer, gifts = GiftFeed.poll(job)
      if answer == "ok" then offers = MysteryGift.offers(self.player, route, gifts) end
    end
  until stopped or answer ~= "pending" and frames >= (route == "friend" and not offers[1] and alone or routes[route].frames)
  GiftFeed.cancel(job)
  self.waiting = nil
  if stopped or not offers[1] then return end
  return true, pick(self, offers)
end

local function lost(self, before)
  MysteryGift.restore(self.player, before)
  self.waiting, self.receiving = nil, nil
  self:spell(27)
end

-- Receives and saves one. Answers with the slot of its card, or 0 for none.
local function take(self, route, gift)
  local before = MysteryGift.keep(self.player)
  local special = route == "wireless" and MysteryGift.special(gift)
  if route ~= "wireless" then
    self:pause(6)
    coroutine.yield()
  end
  self:pause(7)
  self.waiting, self.receiving = true, 0
  if special then
    self.receiving, self.title = nil, nil
    self.sparkle = Show.new(function(id) self:effect(id) end)
  else self:showGift(gift) end
  if route == "wfc" then Screen.frames(60) end
  local slot = MysteryGift.receive(self.player, gift)
  coroutine.yield()
  if not self:write() then
    self.sparkle = nil
    return lost(self, before)
  end
  if not special then self:effect(saved) end -- the show has its own
  self.waiting, self.receiving = nil, nil
  if special then
    self.message = nil
    self:showGift(gift)
    self.sparkle.ready = true
    repeat coroutine.yield() until self.sparkle:over()
    self.sparkle = nil
  else
    if route == "wireless" then self.title, self.message = nil, nil end
    self:effect(arrived)
  end
  self:spell(8)
  return slot
end

-- One way of receiving, from its question on. Answers with what the menu says
-- next, "routes" to choose another way, or "over" when the game starts over.
local function receive(self, route)
  self:pause(routes[route].ask)
  local yes = self:yesNo(184, 80, 18, 19)
  self.list = nil
  if not yes then return "routes" end
  local found, gift = search(self, route)
  if not found then
    self:pause(24)
    self:any()
    return "menu"
  end
  if not gift then return "routes" end
  self.title = gift.title
  self:pause(4)
  yes = self:yesNo(184, 80, 18, 19)
  self.list = nil
  if not yes then
    self.title = nil
    return "routes"
  end
  local refusal = MysteryGift.refusal(self.player, gift)
  if refusal then
    self:spell(refusal)
    self:any()
    self.title = nil
    return "menu"
  end
  local slot = take(self, route, gift)
  self:any()
  self:effect(Screen.select)
  if slot and slot > 0 then
    self:fade(true, 6)
    self.title, self.message, self.gift = nil, nil, nil
    Album.show(self, slot)
    self:fade(false, 6)
    self:any()
    self:effect(Screen.select)
  end
  return "over"
end

local function chooseRoute(self)
  self:pause(1)
  local route = self:choose({x=120, y=72, w=128, h=64, items={
    {self:words(15), "friend"}, {self:words(20), "wireless"}, {self:words(16), "wfc"}, {self:words(17), false}}})
  return route or nil
end

function App:run()
  while true do
    local items = {{self:words(12), "receive"}}
    if MysteryGift.hasCard(self.player) then items[2] = {self:words(13), "cards"} end
    items[#items+1] = {self:words(14), "exit"}
    self:pause(0)
    self.list = {x=48, y=56, w=160, h=16*#items, items=items}
    if self.dark > 0 then
      self.list.at = 1
      self:fade(false, 6)
    end
    local choice = self:choose(self.list)
    if choice == "receive" then
      local next
      repeat
        local route = chooseRoute(self)
        next = route and receive(self, route) or "menu"
      until next ~= "routes"
      if next == "over" then
        self.pale = true
        self:fade(true, 6)
        return true
      end
    elseif choice == "cards" then
      self:fade(true, 6)
      self.list, self.message = nil, nil
      Album.run(self)
    else
      self.pale = true
      self:fade(true, 6)
      return false
    end
  end
end

return App
