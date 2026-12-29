-- The certificates (certificates_app.c): 0 for the Johto Pokedex, 1 for the
-- National one, and 2 for the shiny leaves, with the player and the lead
-- Pokémon. It appears on the upper screen and slides down to the lower one
-- after a second. With one screen it simply stays in view for as long.
local Actors = require("src.core.game4.Actors")
local Art = require("src.core.game4.UiArt")
local Dialogue = require("src.core.game4.Dialogue")
local Font = require("src.core.game4.Font")
local Movement = require("src.core.game4.field.Movement")
local Nitro = require("src.core.game4.Nitro")
local Roster = require("src.core.game4.battle.Roster")
local Shiny = require("src.core.game4.battle.Shiny")
local Certificate = {}
Certificate.__index = Certificate
local path, actors, bank = "a/1/2/6", "a/0/8/1", 4
local fading, pause, slide, height = 6, 60, 4, 192
local leaves = 2

-- The files of each kind follow one another: the tiles, palettes and maps of
-- the paper, then those of what is behind it.
local paper, behind = {tiles=0, palette=6, map=12}, {tiles=3, palette=9, map=15}
-- MMODEL_HERO, MMODEL_HEROINE and the first partner's, whose sprite is 428.
local hero, heroine, partners, firstSprite = 69, 70, 297, 428
-- Partners with a picture of their own for females. The other extra pictures
-- are forms.
local females = {}
for _, id in ipairs({3,25,154,202,208,214,415,443,444,445,449,450}) do females[id] = true end

-- onDone is called when it has been put away.
function Certificate.new(game, id, onDone)
  local p = game.player
  local self = setmetatable({game=game, cart=game.cart, player=p, id=id, onDone=onDone,
    text=Dialogue.new(game.cart), font=Font.new(game.cart),
    state="in", time=0, tick=0, scroll=0, lines={}}, Certificate)
  local function line(message, x, y, names, align)
    self.lines[#self.lines+1] = {self.text:message(bank, message, names, true), x, y, align}
  end
  if id == leaves then
    self.lead = p.party[Roster.first(p) or 1]
    local name = self.lead.nickname or self.text:message(237, self.lead.species)
    line(4, 128, 36, {p.name, name}, "center")
    line(5, 128, 56, nil, "center")
  else
    line(0, 48, 32, {p.name})
    line(id == 0 and 1 or 2, 64, 64)
    line(3, 138, 144)
  end
  return self
end

local function enter(self, state) self.state, self.tick = state, 0 end

local function advance(self)
  local state = self.state
  self.tick = self.tick + 1
  if state == "in" then
    if self.tick >= fading then enter(self, "shown") end
  elseif state == "shown" then
    if self.tick > pause then enter(self, "slide") end
  elseif state == "slide" then
    if self.scroll < height then self.scroll = self.scroll + slide else enter(self, "wait") end
  elseif state == "wait" then
    if self.pressed then enter(self, "out") end
  elseif self.tick >= fading then
    self.state = nil
    self.onDone()
  end
  -- A button counts only at the moment it is pressed.
  self.pressed = nil
end

function Certificate:update(dt)
  self.time = self.time + dt * Movement.rate
  while self.state and self.time + 1e-6 >= 1 do
    self.time = self.time - 1
    advance(self)
  end
end

function Certificate:keypressed(key)
  if key == "z" or key == "x" or key == "return" or key == "space" or key == "escape" or key == "backspace" then
    self.pressed = true
  end
end

function Certificate:mousepressed(_, _, button)
  if button == 1 then self.pressed = true end
end

-- ------- pictures

-- Which picture of the partner's species the lead has, counted from the first.
function Certificate.variant(cart, mon)
  local species = mon.species
  if females[species] then
    return require("src.core.game4.Identity").gender(cart, species, mon.pid or 0) == 1 and 1 or 0
  end
  local form, from, after = mon.form or 0, Actors.follower(species), Actors.follower(species + 1)
  return after and form < after - from and form or 0
end

-- One picture out of a person's file, in the order they are stored there.
function Certificate.pose(cart, member, picture, size, colors)
  local set = Nitro.textures(cart:member(actors, member))
  local first
  for _, tex in pairs(set.textureByIndex) do first = first and tex.offset < first.offset and tex or first or tex end
  local tex = {offset=first.offset + picture * size * size / 2, width=size, height=size, format=3, clear=true}
  return Nitro.pixels(set, tex, set.paletteByIndex[colors])
end

local function sprite(size, pixels)
  local data = love.image.newImageData(size, size, "rgba8", pixels)
  local image = love.graphics.newImage(data)
  image:setFilter("nearest", "nearest")
  data:release()
  return image
end

function Certificate.follower(cart, player, mon)
  local species = mon.species
  local size = cart:member("a/1/4/1", Actors.follower(species) - firstSprite):byte(2) ~= 0 and 64 or 32
  return partners + Actors.follower(species) - firstSprite + Certificate.variant(cart, mon), size,
    Shiny.of(player, mon) and 1 or 0
end

local function load(self)
  local function screen(set, rows)
    return Art.screen(self.cart, path, set.tiles + self.id, set.map + self.id, set.palette + self.id, {height=rows})
  end
  self.back, self.front = screen(behind, height), screen(paper, height)
  if self.id == leaves then
    local person = self.player.sprite == Actors.female and heroine or hero
    self.person = sprite(32, Certificate.pose(self.cart, person, 21, 32, 0))
    local member, size, colors = Certificate.follower(self.cart, self.player, self.lead)
    self.partner, self.partnerSize = sprite(size, Certificate.pose(self.cart, member, 2, size, colors)), size
  end
end

-- top is where the paper's upper edge is on this screen.
local function draw(self, top, dark)
  local g = love.graphics
  g.setColor(1, 1, 1)
  g.draw(self.back)
  if top > -height and top < height then
    g.draw(self.front, 0, top)
    if self.person then
      g.draw(self.partner, 140 - self.partnerSize/2, top + 180 - self.partnerSize)
      g.draw(self.person, 116 - 16, top + 180 - 32)
    end
    for _, line in ipairs(self.lines) do self.font:draw(line[1], line[2], top + line[3], {align=line[4]}) end
  end
  g.setColor(0, 0, 0, dark)
  g.rectangle("fill", 0, 0, 256, height)
  g.setColor(1, 1, 1)
end

function Certificate:draw()
  if not self.back then load(self) end
  local state = self.state
  local dark = state == "in" and 1 - self.tick/fading or state == "out" and self.tick/fading or state and 0 or 1
  if self.game.dualScreen then
    self.game:screen(1)
    draw(self, self.scroll, dark)
    self.game:screen(2)
    draw(self, self.scroll - height, dark)
  else draw(self, 0, dark) end
end

return Certificate
