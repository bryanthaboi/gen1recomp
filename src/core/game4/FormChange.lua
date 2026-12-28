-- The party menu while a Giratina gets or loses a Griseous Orb and a Shaymin
-- smells a Gracidea (party_menu.c, overlay_94.c): sparks around the small
-- picture, which changes in the middle of them, and a cry. Like letters it
-- runs over a party menu, as its party.errand.
local Forms = require("src.core.game4.Forms")
local Inventory = require("src.core.game4.Inventory")
local Mail = require("src.core.game4.Mail")
local Particles = require("src.core.game4.battle.Particles")
local Roster = require("src.core.game4.battle.Roster")
local Screen = require("src.core.game4.mail.Screen")
local Seen = require("src.core.game4.dex.Seen")
local Sound = require("src.core.game4.field.Sound")
local Spl = require("src.core.game4.battle.anim.Spl")
local Change = Screen.class()
local g = love and love.graphics
local abs = math.abs
local bank, effects = 300, "a/2/0/6"
local yield = coroutine.yield

-- The particles, how many kinds of them, the sound and when the picture changes.
local scenes = {[487]={0, 3, 1380, 65}, [492]={1, 2, 1381, 35}}
-- Where the six pictures are for the camera (sPartyMonSpritePositions).
local places = {{-16500,12000}, {5000,11500}, {-16500,5000}, {5000,3500}, {-16500,-3000}, {5000,-4500}}

function Change:draw()
  if self.sparks then self:drawSparks() end
  if self.prompt then
    g.setColor(1, 1, 1, 0.5)
    g.rectangle("fill", 0, 0, 256, 192)
    g.setColor(1, 1, 1)
  end
  self:drawMessage(4)
  self:drawPrompt()
end

function Change:drawSparks()
  local list = self.sparks
  self.set = self.set or Particles.decode(self.cart:member(effects, list.id))
  self.transform = self.transform or love.math.newTransform()
  for i = 1, #list, Spl.FIELDS do
    local tex = Particles.texture(g, self.set, list[i])
    if tex and list[i+9] > 0 then
      local s, t = list[i+7], list[i+8]
      local w, h = tex.width*abs(s), tex.height*abs(t)
      local key = s*64+t
      tex.quads[key] = tex.quads[key] or g.newQuad(0, 0, w, h, tex.width, tex.height)
      local ax, ay, bx, by = list[i+3], list[i+4], list[i+5], list[i+6]
      local x, y = list[i+1]-ax+bx, list[i+2]-ay+by
      if s < 0 then x, y, ax, ay = x+2*ax, y+2*ay, -ax, -ay end
      if t < 0 then x, y, bx, by = x-2*bx, y-2*by, -bx, -by end
      self.transform:setMatrix(2*ax/w, -2*bx/h, 0, x, 2*ay/w, -2*by/h, 0, y, 0, 0, 1, 0, 0, 0, 0, 1)
      g.setColor(list[i+10]/31, list[i+11]/31, list[i+12]/31, list[i+9]/31)
      g.draw(tex.image, tex.quads[key], self.transform)
    end
  end
  g.setColor(1, 1, 1)
end

function Change:say(id, vars)
  self:type(self.text:message(bank, id, vars))
  self:wait()
  self.message = nil
end

local function named(self) return self.record.nickname or self.text:message(237, self.record.species) end

-- The record is in its new form already. The menu only shows it halfway.
local function scene(self)
  local record, row = self.record, scenes[self.record.species]
  Seen.catch(self.player, record)
  Roster.sync(self.player)
  self.frames(3)
  local system = Spl.new(self.cart, effects, row[1], Spl.random(self.index*7919+record.species))
  local place = places[self.index]
  for i = 0, row[2]-1 do
    local m = system:emit(i)
    if m then m.x, m.y = place[1]+m.res.x, place[2]+m.res.y end
  end
  Sound.effect(self, row[3])
  yield()
  local time = 0
  repeat
    time = time+1
    if time == row[4] then self.party:refresh() end
    self.sparks = system:list()
    system:update()
    yield()
  until time > row[4] and #system.emitters == 0
  self.sparks = nil
  yield()
  Sound.cry(self, record)
  repeat yield() until not (self.audio and self.audio.cryPlaying and self.audio:cryPlaying())
  self:say(188, {named(self)})
end

local function start(party, run, done)
  local self
  self = Screen.begin(Change, party.game, {run=run, party=party, index=party.cursor,
    record=party.player.party[party.cursor]}, function(result)
    party.errand = nil
    party:refresh()
    if done then done(result) end
  end)
  self.dark = 0
  party.errand = self
  return self
end

-- Whether giving this item, or taking one away, is up to this file. Nobody
-- but Giratina can hold a Griseous Orb. A letter has to be written: Handing.
function Change.concerns(id, record)
  if Mail.is(id) then return false end
  return id == Forms.GRISEOUS_ORB or record ~= nil and record.item == Forms.GRISEOUS_ORB
end

local UNION = 2
function Change.give(party, id, done)
  start(party, function(self)
    local p, record = self.player, self.record
    local item = Inventory.name(self.cart, id)
    if id == Forms.GRISEOUS_ORB and record.species ~= 487 then
      self:say(189, {named(self), item})
      return false
    elseif id == Forms.GRISEOUS_ORB and p.map == UNION then
      self:say(190, {item})
      return false
    end
    local old = record.item
    if Mail.is(old) then self:say(78); return false end
    if old and old ~= 0 then
      self:type(self.text:message(bank, 79, {named(self), Inventory.name(self.cart, old)}))
      local yes = self:ask(200, 80)
      self.message = nil
      if not yes then return false end
      if Inventory.space(p, old) < 1 then self:say(84); return false end
      Inventory.add(p, old)
    end
    Inventory.remove(p, id)
    record.item = id
    local changed = Forms.held(self.cart, record)
    self:say(old and 85 or 107, {named(self), old and Inventory.name(self.cart, old) or item, item})
    if changed then scene(self) end
    return true
  end, done)
end

function Change.take(party, done)
  start(party, function(self)
    local p, record = self.player, self.record
    local id = record.item
    if not Inventory.add(p, id) then self:say(84); return false end
    record.item = nil
    local changed = Forms.held(self.cart, record)
    self:say(83, {named(self), Inventory.name(self.cart, id)})
    if changed then scene(self) end
    return true
  end, done)
end

-- Shaymin takes to the sky. False when the flower does nothing.
function Change.bloom(party, done)
  local record = party.player.party[party.cursor]
  if not Forms.blooms(record) then return false end
  start(party, function(self)
    Forms.set(self.cart, record, 1)
    scene(self)
    return true
  end, done)
  return true
end

-- The flower from its button: the party menu for one Pokémon, which closes
-- when it has done something or not.
function Change.flower(game, close)
  local party
  party = require("src.core.game4.Party").new(game.cart, game.player, close, function()
    if Change.bloom(party, close) then return end
    start(party, function(self) self:say(102) end, close)
  end)
  party.game, party.audio = game, game.audio
  return party
end

return Change
