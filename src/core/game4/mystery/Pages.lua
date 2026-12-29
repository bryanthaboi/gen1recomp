-- What the pages of the Mystery Gift menu are drawn with: windows and lists on
-- the upper screen, and the present on the lower one. The original takes no
-- touch here. A tap on a line chooses it all the same, and elsewhere it is A
-- where any key goes on.
-- Reference: pokeheartgold's main_menu_util.c and mystery_gift_app.c.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Forms = require("src.core.game4.Forms")
local Inventory = require("src.core.game4.Inventory")
local Portrait = require("src.core.game4.battle.Portrait")
local Screen = require("src.core.game4.mail.Screen")
local Pages = Screen.class()
local g = love and love.graphics
local floor, abs = math.floor, math.abs

local path, frames, fonts = "a/1/1/3", "a/0/3/8", "a/0/1/6"
local backdrop = {12/31, 12/31, 1}
local received = {path=path, tiles=14, cells=13, anims=12, colors=11, stride=1}
local sparks = {path=path, tiles=43, cells=42, anims=41, colors=40, stride=1}
-- The paper behind a present, by its kind.
local papers = {[1]=1, [2]=1, [3]=2, [7]=0}
-- Those of the original's main menu, for a list that is longer than its window.
local arrows = {path=path, tiles=47, cells=46, anims=45, colors=44, stride=1}
local ITEM, EGG, eggs = 3, 7, 494
Pages.bank, Pages.path = 247, path

-- These apps run at half the rate of a screen of the field.
function Pages:update(dt)
  local before = self.tick
  Screen.update(self, dt / 2)
  for _ = before + 1, self.tick do
    if self.sparkle then self.sparkle:update() end
    -- Presents come down from the upper edge, once the big show is over.
    local gift = self.gift
    if gift and gift.y < 128 then gift.y = gift.y + 3 end
    if self.receiving then self.receiving = self.receiving + 2 end
  end
end

-- With the line breaks of the cartridge.
function Pages:words(id, slots) return self.text:message(self.bank, id, slots, true) end

-- ------- input
-- A tap on the upper of two screens is where the lines are. One on the lower
-- goes on where any key does.
function Pages:pointer(x, y, above)
  if self.game.dualScreen and not above then x, y = -1, -1 end
  Screen.pointer(self, x, y)
end
Pages.upper = true

function Pages:any()
  repeat coroutine.yield() until self.key or self.touch
end

-- How many rows of a list show, and the first of them so that the cursor does.
local function view(list)
  local rows = floor(list.h / 16)
  list.top = math.max(math.min(list.top or 1, list.at), list.at - rows + 1)
  return rows, list.top
end
-- Whether a tap is on the arrow for more above (-1) or below (1).
local function onArrow(list, touch, by)
  local rows, top = view(list)
  if by < 0 and top == 1 or by > 0 and top + rows > #list.items then return false end
  return Screen.inside(touch, list.x + list.w - 16, by < 0 and list.y - 8 or list.y + list.h - 16, 32, 24)
end

-- A list of a window, until one is chosen: its value, or nil for B. items are
-- {text, value}. It stays on the screen, and scrolls when it doesn't fit.
function Pages:choose(list)
  self.list, list.at = list, list.at or 1
  while true do
    local rows, top = view(list)
    if list.moved and list.told ~= list.at then
      list.told = list.at
      list.moved(list.items[list.at])
    end
    coroutine.yield()
    local key, touch = self.key, self.touch
    if self.again == "up" or self.again == "down" then key = self.again end
    if touch and onArrow(list, touch, -1) then list.at, key = top, "up"
    elseif touch and onArrow(list, touch, 1) then list.at, key = top + rows - 1, "down"
    elseif touch and Screen.inside(touch, list.x, list.y, list.w, list.h) then
      local row = floor((touch.y - list.y) / 16) + top
      if list.items[row] then list.at, key = row, "z" end
    elseif touch and touch.x >= 0 and list.outside then key = "x" end
    if key == "up" or key == "down" then
      local at = list.at + (key == "up" and -1 or 1)
      if list.items[at] then
        list.at = at
        self:effect(Screen.select)
      end
    elseif key == "z" or key == "x" then
      self:effect(Screen.select)
      if key == "x" then return nil end
      return list.items[list.at][2]
    end
  end
end

function Pages:yesNo(x, y, yes, no, at)
  return self:choose({x=x, y=y, w=48, h=32, at=at, items={{self:words(yes), true}, {self:words(no), false}}}) == true
end

-- Two letters a frame. Each further page waits for a key.
function Pages:spell(id)
  local text = self.text:message(self.bank, id, nil, true)
  local page = {}
  for part in (text .. "\r"):gmatch("(.-)\r") do page[#page+1] = part end
  for i, part in ipairs(page) do
    self:show(part)
    self.message.shown = 0
    while self.message.shown < #self.message.text do
      self.message.shown = self.message.shown + 2
      coroutine.yield()
    end
    if page[i+1] then
      self.arrow = true
      repeat coroutine.yield() until self.key == "z" or self.key == "x" or self.touch
      self.arrow = nil
      self:effect(Screen.select)
    end
  end
end

-- ------- drawing
function Pages:ink(light)
  local colors = self:colors(fonts, 7)
  return {color=colors[light and 15 or 1], shadow=colors[2]}
end

-- A white window with the frame of the main menu.
function Pages:window(x, y, w, h, frame)
  local border = self:picture("border" .. (frame or 1), Art.tiles, frames, frame or 1, 25, 3, 3)
  if not self.edges then
    self.edges = {}
    for i = 0, 8 do self.edges[i] = g.newQuad(i % 3 * 8, floor(i / 3) * 8, 8, 8, 24, 24) end
  end
  g.setColor(self:colors(fonts, 7)[15])
  g.rectangle("fill", x, y, w, h)
  g.setColor(1, 1, 1)
  for row = -8, h, 8 do
    local first = row < 0 and 0 or row == h and 6 or 3
    for col = -8, w, 8 do
      local tile = first + (col < 0 and 0 or col == w and 2 or 1)
      if tile ~= 4 then g.draw(border, self.edges[tile], x + col, y + row) end
    end
  end
end

function Pages:drawList(list)
  self:window(list.x, list.y, list.w, list.h)
  local font, ink = self:font(0), self:ink()
  if not list.at then list.at = 1 end
  local rows, top = view(list)
  for i = top, math.min(#list.items, top + rows - 1) do
    local y = list.y + 16*(i - top)
    if i == list.at then font:draw("‣", list.x, y, ink) end
    font:draw(list.items[i][1], list.x + 12, y, ink)
  end
  if #list.items <= rows then return end
  g.setColor(1, 1, 1)
  local x = list.x + list.w + 4
  self:sprite(arrows, top > 1 and 2 or 0, x, list.y + 4)
  self:sprite(arrows, top + rows <= #list.items and 3 or 1, x, list.y + list.h - 4)
end

function Pages:drawBackdrop()
  g.setColor(backdrop)
  g.rectangle("fill", 0, 0, 256, 192)
  g.setColor(1, 1, 1)
  g.draw(self:picture("backdrop", Art.screen, path, 1, 2, 0), 0, 0)
end

-- Brighter to white or darker to black over the backgrounds alone.
function Pages:dim(value)
  if value == 0 then return end
  local light = value > 0 and 1 or 0
  g.setColor(light, light, light, abs(value) / 16)
  g.rectangle("fill", 0, 0, 256, 192)
  g.setColor(1, 1, 1)
end

function Pages:drawMessages()
  self:drawMessage(4, self:ink())
  if not self.message then return end
  local frame = self.player.settings and self.player.settings[6] or 0
  if self.waiting then
    local index = floor(self.tick / 8) % 8
    g.draw(self:picture("waiting" .. frame .. "/" .. index, Art.tiles, frames, 23, 26 + frame, 2, 2, {first=4*index}), 240, 168)
  elseif self.arrow then self.hud:arrow(self.tick / 30, frame) end
end

-- The Egg of the Rangers takes its time: 120 frames.
function Pages:showGift(gift) self.gift = {row=gift, y=gift.kind == EGG and -360 or 0} end

function Pages:drawGift(up)
  local gift = self.gift
  local paper = papers[gift.row.kind]
  g.setColor(1, 1, 1)
  local picture = self:picture("paper" .. paper, Art.screen, path, 34, 35, 33, {blocks=true, bank=-paper})
  -- Its last row of tiles fills what a shift leaves open.
  for shift = 0, up, 8 do g.draw(picture, 0, -shift) end
end

function Pages:drawPresent()
  local gift = self.gift
  g.setColor(1, 1, 1)
  if gift.row.kind == ITEM then return g.draw(Inventory.icon(self.cart, gift.row.item), 112, gift.y - 16) end
  local look = gift.row.kind == EGG and Forms.look(eggs, 1) or gift.row.species
  g.draw(Portrait.get(self.cart, look, false, 1, false, gift.row.shiny), 88, gift.y - 40)
end

-- Its sprites grow and shrink with their animation.
function Pages:drawSparks(list)
  if not sparks.moves then
    sparks.moves = assert(Animation.nanr(Art.member(self.cart, path, sparks.anims)))
  end
  self.sparkPoses = self.sparkPoses or {}
  g.setColor(1, 1, 1)
  for i = #list, 1, -1 do
    local it = list[i]
    if it.shown then
      local frame = Animation.frame(sparks.moves, it.sequence, it.time)
      local id = frame.cell_id
      self.sparkPoses[id] = self.sparkPoses[id] or Art.cell(self.cart, path, sparks.tiles, sparks.cells, id, sparks.colors)
      g.push()
      g.translate(floor(it.x), floor(it.y))
      g.scale((frame.scale_x or 4096) / 4096, (frame.scale_y or 4096) / 4096)
      self.sparkPoses[id](0, 0)
      g.pop()
    end
  end
end

-- The windows and what is behind them.
function Pages:drawMain(behind)
  local show = self.sparkle
  if show and show.bare then
    g.setColor(0, 0, 0)
    g.rectangle("fill", 0, 0, 256, 192)
  elseif not behind then
    self:drawBackdrop()
  end
  if show then
    self:dim(show.main)
    self:drawSparks(show.sparkles)
    if show.box then self:drawSparks({show.box}) end
  end
  if self.card then return self:drawCard(self.card) end
  if self.title then
    self:window(24, 16, 208, 32)
    self:font(0):draw(self.title, 24, 16, self:ink())
  end
  if self.list then self:drawList(self.list) end
  self:drawMessages()
  if self.receiving then self:sprite(received, 1, 128, 100, self.receiving) end
end

-- up makes room for the window below it, where there is only one screen.
function Pages:drawSub(up)
  up = up or 0
  if self.gift then self:drawGift(up) else self:drawBackdrop() end
  local show = self.sparkle
  if show then self:dim(show.below) end
  g.push()
  g.translate(0, -up)
  if self.gift and not (show and not show:over()) then self:drawPresent() end
  if show then
    self:drawSparks(show.ribbons)
    if show.lower then self:drawSparks({show.lower}) end
  end
  g.pop()
end

function Pages:shade()
  if self.dark <= 0 then return end
  local light = self.pale and 1 or 0
  g.setColor(light, light, light, self.dark)
  g.rectangle("fill", 0, 0, 256, 192)
  g.setColor(1, 1, 1)
end

-- One screen shows the present behind the windows once it is there.
function Pages:draw()
  g.setColor(1, 1, 1)
  if self.game.dualScreen then
    self.game:screen(1)
    self:drawMain()
    self:shade()
    self.game:screen(2)
    self:drawSub()
    self:shade()
    return
  end
  local show = self.sparkle
  if self.card then self:drawMain()
  elseif show and not show:over() then
    if show:isBelow() then self:drawSub(24) else self:drawMain() end
  elseif self.gift then
    self:drawSub(24)
    self:drawMain(true)
  else self:drawMain() end
  self:shade()
end

return Pages
