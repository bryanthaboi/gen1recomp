-- The Berry Pots on the lower screen (src/berry_pots_app*.c): laying mulch,
-- planting, watering and picking. The Bag is asked for what goes in.
local Art = require("src.core.game4.UiArt")
local BerryPots = require("src.core.game4.BerryPots")
local Inventory = require("src.core.game4.Inventory")
local Screen = require("src.core.game4.mail.Screen")
local Pots = Screen.class()
local g = love and love.graphics
local floor, abs = math.floor, math.abs
local path, bank = "a/2/1/6", 248
-- PlayFanfare(SEQ_ME_KINOMI), SEQ_SE_PL_EFF05, _GS_KP01 and _GS_MIZU.
local KINOMI, SPROUT, PLANTED, WATER = 1193, 1385, 2184, 2185
local ITEMS, BERRIES = 1, 5
-- What the pots say, from number 6 of the bank.
local TOUCH, NO_BERRIES, NO_MULCH, HELP, SOIL, MULCHED, SCATTERED, SOWN, WATERED, PICKED, STORED, FULL =
  0, 1, 2, 3, 4, 5, 11, 12, 13, 14, 15, 16
-- The menus, by the same bank.
local LEAVE, WATERING, PLANT, FERTILIZE, TAKE = 1, 2, 3, 4, 5

local function pot(self, index) return BerryPots.pot(self.player, index or self.at) end
local function left(index) return 27*index - 27 end

-- What is shown changes later than the pots do.
local function look(self, index)
  local it = pot(self, index)
  local stage = BerryPots.stage(it)
  self.plants[index] = {stage=stage, soil=stage == 0 and 2 or BerryPots.soil(it), berry=it and it.berry}
end

local function say(self, id)
  local it = pot(self)
  local mulch, item = BerryPots.mulched(it), BerryPots.stage(it) > 0 and BerryPots.item(it)
  local slots = {item and self.text:message(251, it.berry - 1) or "", tostring(it and it.yield or 0),
    mulch and Inventory.name(self.cart, mulch) or ""}
  self:show(self.text:message(bank, 6 + id, slots, true), id == TOUCH and 19 or 27)
end

-- Cursor and plants stand still while there is something to answer.
local function rest(self) self.still = true end
local function go(self)
  self.still = nil
  say(self, TOUCH)
end

-- Until A, B or a touch, or for a second.
local function wait(self)
  local count = 60
  repeat
    coroutine.yield()
    count = count - 1
  until count < 0 or self.touch or self.key == "z" or self.key == "x"
  self:effect(Screen.select)
end

local function touched(self)
  for i = 1, BerryPots.count do
    local small = self.plants[i].stage < BerryPots.growing
    if Screen.inside(self.touch, 28*i - 12, small and 88 or 72, 22, small and 24 or 32) then return i end
  end
end

local function step(self, key)
  local by = key == "left" and -1 or key == "right" and 1
  return by and (self.at - 1 + by) % BerryPots.count + 1
end

-- Everything that has got to another stage since the last look sparkles.
local function grow(self)
  if not BerryPots.pass(self.cart, self.player) then return end
  for i = 1, BerryPots.count do
    local it, plant = pot(self, i), self.plants[i]
    local stage = BerryPots.stage(it)
    if stage > 0 or plant.stage > 0 then plant.soil = BerryPots.soil(it) end
    if stage ~= plant.stage then
      self.sparkles[i] = 0
      self:effect(SPROUT)
    end
  end
end

local function sparkle(self)
  for i, count in pairs(self.sparkles) do
    if count == 15 then look(self, i) end
    self.sparkles[i] = count < 30 and count + 1 or nil
  end
end

-- True once a pot was chosen, and false for the way out.
local function select(self)
  while true do
    coroutine.yield()
    local key, act = self.key, nil
    if self.touch then
      self.game.stylus = true
      local index = touched(self)
      if Screen.inside(self.touch, 192, 160, 64, 32) then act = "leave"
      elseif index then self.at, act = index, "open" end
    elseif key then
      self.game.stylus = false
      local to = step(self, key)
      if to then
        self.at = to
        self:effect(Screen.select)
      elseif key == "z" then act = "open" elseif key == "x" then act = "leave" end
    end
    if act and next(self.sparkles) == nil then
      if act == "leave" then self:effect(Screen.select) end
      return act == "open"
    end
    grow(self)
  end
end

-- What the player took out of the Bag for the pot.
local function fetch(self, pocket)
  self:fade(true, 6)
  local over, item
  local bag = require("src.core.game4.Bag").new(self.cart, self.player, function() over = true end)
  bag.audio, bag.game = self.audio, self.game
  -- The places are remembered for as long as the pots are open.
  self.places = self.places or {}
  bag.places = self.places
  bag:pick(pocket, function(id) item, over = id, true end)
  self.bag = bag
  self:fade(false, 6)
  repeat coroutine.yield() until over
  self:fade(true, 6)
  self.bag = nil
  return item
end

local function fill(self, mulching)
  local p, index = self.player, self.at
  local item = fetch(self, mulching and ITEMS or BERRIES)
  if item then
    if mulching then BerryPots.spread(p, index, item) else BerryPots.plant(self.cart, p, index, item) end
    Inventory.remove(p, item)
    say(self, mulching and SCATTERED or SOWN)
  else go(self) end
  BerryPots.pass(self.cart, p)
  for i = 1, BerryPots.count do look(self, i) end
  self:fade(false, 6)
  if item then
    self:effect(PLANTED)
    wait(self)
    go(self)
  end
end

local function sprinkle(self, index)
  BerryPots.water(self.player, index)
  self.plants[index].soil = 2
end

-- The can stays with a pot for half a second, and in that time the next one is
-- chosen. It waters those it passes.
local function water(self)
  say(self, HELP)
  local here, can = self.at, {tick=0, pour=false}
  can.x = left(here) + 31
  coroutine.yield()
  self.can = can
  Screen.frames(16)
  self:effect(WATER)
  can.tick, can.pour, self.lively = 0, true, true
  while true do
    sprinkle(self, here)
    local to
    for _ = 1, 30 do
      coroutine.yield()
      if not to then
        local index = self.touch and touched(self)
        to = index and index ~= self.at and index or step(self, self.key)
        if to then self.at, self.lively = to, nil end
      end
    end
    if not to then break end
    local by, last = to > here and 1 or -1, here
    for _ = 1, floor(abs(to - here) * 27 / 4) do
      can.x = can.x + 4*by
      local over = floor((can.x - 31) / 27) + 1
      if over ~= last and over ~= to and over >= 1 and over <= BerryPots.count then
        sprinkle(self, over)
        last = over
      end
      coroutine.yield()
    end
    can.x, here, self.lively = left(to) + 31, to, true
  end
  if self.audio and self.audio.stopEffect then self.audio:stopEffect(WATER) end
  can.tick, can.pour = 0, false
  Screen.frames(16)
  self.can, self.lively = nil, nil
  say(self, WATERED)
  wait(self)
end

local function take(self)
  local p, it = self.player, pot(self)
  if Inventory.space(p, BerryPots.item(it)) < it.yield then
    say(self, FULL)
    return wait(self)
  end
  self.picking, self.icons = true, {}
  local count, at = it.yield, 0
  repeat
    for i = #self.icons, 1, -1 do
      local icon = self.icons[i]
      icon.x, icon.y, icon.age = icon.x + 2, icon.y - 2, icon.age + 1
      if icon.age > 9 then table.remove(self.icons, i) end
    end
    if at % 8 == 0 and count > 0 then
      count = count - 1
      table.insert(self.icons, {x=left(self.at) + 35, y=80, age=0})
      self:effect(Screen.decide)
    end
    at = at + 1
    coroutine.yield()
  until count == 0 and #self.icons == 0
  say(self, PICKED)
  local audio = self.audio
  if audio and audio.fanfare then
    audio:fanfare(KINOMI)
    repeat coroutine.yield() until not audio:fanfarePlaying()
  end
  say(self, STORED)
  wait(self)
  BerryPots.harvest(p, self.at)
  look(self, self.at)
  self.picking = nil
end

local function has(self, first, last)
  for id = first, last do if Inventory.count(self.player, id) > 0 then return true end end
end

local function open(self)
  local it = pot(self)
  local stage = BerryPots.stage(it)
  local ids = stage == BerryPots.ripe and {TAKE,LEAVE} or stage > 0 and {WATERING,LEAVE}
    or BerryPots.mulched(it) and {PLANT,LEAVE} or {FERTILIZE,PLANT,LEAVE}
  rest(self)
  say(self, stage > 0 and MULCHED + stage or BerryPots.mulched(it) and MULCHED or SOIL)
  local labels = {}
  for i, id in ipairs(ids) do labels[i] = self.text:message(bank, id) end
  local picked = ids[self:menu(labels, 15, 16 - 3*#ids, 14) or #ids]
  if picked == WATERING then water(self)
  elseif picked == TAKE then take(self)
  elseif picked == FERTILIZE or picked == PLANT then
    local mulching = picked == FERTILIZE
    if mulching and has(self, 95, 98) or not mulching and has(self, 149, 212) then return fill(self, mulching) end
    say(self, mulching and NO_MULCH or NO_BERRIES)
    wait(self)
  end
  go(self)
end

function Pots:run()
  self.at, self.plants, self.sparkles, self.moved = 1, {}, {}, 0
  BerryPots.pass(self.cart, self.player)
  for i = 1, BerryPots.count do look(self, i) end
  go(self)
  self:fade(false, 6)
  while select(self) do open(self) end
  self.pressed = true
  self:fade(true, 6)
end

-- ------- while the Bag is open
function Pots:action(key)
  if self.bag then return self.bag:keypressed(key) end
  Screen.action(self, key)
end
function Pots:pointer(x, y)
  if self.bag then return self.bag:mousepressed(2*x, 2*y, 1) end
  Screen.pointer(self, x, y)
end
function Pots:update(dt)
  if self.bag then self.bag:update(dt) end
  local before = self.tick
  Screen.update(self, dt)
  for _ = before + 2, self.tick, 2 do
    if self.sparkles then sparkle(self) end
    if not self.still then self.moved = (self.moved or 0) + 2 end
    if not self.still or self.lively then self.cursor = (self.cursor or 0) + 2 end
    if self.can then self.can.tick = self.can.tick + 2 end
  end
end
function Pots:draw()
  if not self.bag then return Screen.draw(self) end
  self.bag:draw()
  if self.game.dualScreen then
    self.game:screen(1)
    self:shade()
    self.game:screen(2)
  end
  self:shade()
end

-- ------- drawing
local common = {path=path, tiles=7, cells=8, anims=9, colors=6, stride=1}
local grown = {}
for berry = 1, 64 do grown[berry] = {path=path, tiles=75 + berry, cells=10, anims=11, colors=11 + berry, stride=1} end

function Pots:drawUpper() g.draw(self:picture("above", Art.screen, path, 1, 2, 0, {opaque=true})) end

function Pots:drawLower()
  g.draw(self:picture("below", Art.screen, path, 4, 5, 3, {opaque=true}))
  -- What was picked flies up behind the plants.
  for _, icon in ipairs(self.picking and self.icons or {}) do
    local image = Inventory.icon(self.cart, BerryPots.item(pot(self)))
    if image then g.draw(image, icon.x - 16, icon.y - 16) end
  end
  self:sprite(common, self.pressed and 1 or 0, 224, 176)
  for i, plant in ipairs(self.plants) do
    self:sprite(common, 4, left(i) + 27, 99, 0, plant.soil)
  end
  for i, plant in ipairs(self.plants) do
    local x = left(i) + 27
    if plant.stage == 1 then self:sprite(common, 5, x, 96, 0, plant.soil)
    elseif plant.stage == 2 then self:sprite(common, 6, x, 96, self.moved)
    elseif plant.stage > 2 then self:sprite(grown[plant.berry], plant.stage - 3, x, 96, self.moved) end
  end
  for i, count in pairs(self.sparkles) do self:sprite(common, 7, left(i) + 27, 88, 2*count) end
  if self.can then self:sprite(common, self.can.pour and 9 or 8, self.can.x, 56, self.can.tick) end
  if not self.picking then
    self:sprite(common, self.plants[self.at].stage > 3 and 3 or 2, 27*self.at, 96, self.cursor)
  end
  local font, colors, label = self:font(4), self:colors(path, 3), self.text:message(bank, 0)
  font:draw(label, 200 + floor((48 - font:width(label)) / 2), 168, {color=colors[145], shadow=colors[146]})
  self:drawMessage(4)
  self:drawMenu()
end

function Pots.open(game, done) return Screen.open(Pots, game, {}, done) end

return Pots
