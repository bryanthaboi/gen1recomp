-- The machine at the gate that chooses and sorts the six areas
-- (safari_area_customizer.c). The six places are on the lower screen, and a
-- card with six of the twelve areas comes up from below to pick from. The
-- upper screen tells what stands in a place.
local Art = require("src.core.game4.UiArt")
local Clips = require("src.import.gen5.Animation")
local Panel = require("src.core.game4.safari.Panel")
local Widgets = require("src.core.game4.battle.Widgets")
local Zone = require("src.core.game4.safari.Zone")
local Customizer = setmetatable({}, {__index=Panel})
Customizer.__index = Customizer
local path, bank = "a/1/6/6", 429
local floor = math.floor
local yield = coroutine.yield
local select, turn, move, swap = 1500, 1505, 1509, 1692
local cancel, perPage = 6, 6
local CHANGE, SORT = 1, 2

local function spot(i) return 56+72*(i%3), 56+72*floor(i/3) end
local function card(i) return 48+80*(i%3), 56+72*floor(i/3) end
-- Six pictures and CANCEL, then the arrows of the card.
local places, cards = {}, {}
for i = 0, 5 do
  local x, y = spot(i)
  places[i+1] = {y-32, y+32, x-32, x+32}
  x, y = card(i)
  cards[i+1] = {y-32, y+32, x-32, x+32}
end
places[7] = {168, 192, 192, 256}
cards[7], cards[8], cards[9] = places[7], {6, 26, 64, 96}, {6, 26, 160, 192}
local header = {0, 24, 0, 256}
local corners = {[0]={12,2}, {21,2}, {10,2}, {12,9}, {21,9}, {10,9}} -- of the menu, in tiles

local function text(self, id, values) return self.game.dialogue:message(bank, id, values, true) end

-- ------- the scene

-- One step on the three by three places, the last row being CANCEL.
local function step(at, key)
  local column, row = at%3, floor(at/3)
  if row < 2 then
    if key == "right" then column = (column+1)%3 elseif key == "left" then column = (column+2)%3 end
  end
  if key == "up" then row = (row+2)%3 elseif key == "down" then row = (row+1)%3 end
  return column+3*row, row < 2 or key == "up" or key == "down"
end
local ways = {up=true, down=true, left=true, right=true}

-- The places go up and the card comes, or back again.
local function scroll(self, way)
  if way > 0 then self.cursor = 0 else self.dim = nil end
  self.moving = true
  yield()
  for _ = 1, 8 do
    self.scroll = self.scroll+24*way
    yield()
  end
  yield()
  self.moving, self.mode = false, way > 0 and "cards" or "places"
  self.prompt = way > 0 and 1 or 0
  if way < 0 then self.dim = nil end
  self:clear()
end

local function flip(self, way)
  self.turning, self.slide = way, 0
  if way > 0 then self.page = self.page+1 else self.page = self.page-1 end
  yield()
  for i = 1, 8 do
    self.slide = i
    yield()
  end
  self.turning = nil
  self.arrow = nil
  self:clear()
end

local function chosen(self) return self.page*perPage+self.cursor end

-- Another area takes the place with nothing on it. Where objects can be placed
-- the machine asks first, with the new one on the upper screen already.
local function put(self)
  self:effect(select)
  local area = chosen(self)
  if self.unlocked then
    self.dim, self.preview, self.prompt = self.cursor, area, 3
    local yes = self:ask(16)
    self.dim, self.preview, self.prompt = nil, nil, 1
    if not yes then return end
  end
  self.modified = true
  self.set[self.slot+1] = {area=area, objects={}}
  return true
end

local function pickArea(self)
  while true do
    local key, x, y = self:tick()
    local at = x and Panel.hit(cards, x, y)
    if at == 7 or at == 8 then
      local way = at == 7 and -1 or 1
      if self.page+way == 0 or self.page+way == 1 then
        self.cursor, self.arrow = way < 0 and 5 or 0, {at-7, self.ticks}
        self:effect(turn)
        flip(self, way)
      end
    elseif at == cancel or key == "x" or key == "z" and self.cursor == cancel then
      if at then self.cursor = cancel end
      self:effect(select)
      return
    elseif at or key == "z" then
      if at then self.cursor = at end
      if chosen(self) ~= self.set[self.slot+1].area and put(self) then return end
    elseif ways[key] then
      -- Left and right go on in the other row and then on the other page.
      local old = self.cursor
      local column, row, way = old%3, floor(old/3), nil
      if row < 2 and key == "right" and column == 2 then
        if row == 0 then self.cursor = 3 elseif self.page == 0 then self.cursor, way = 0, 1 end
      elseif row < 2 and key == "left" and column == 0 then
        if row == 1 then self.cursor = 2 elseif self.page == 1 then self.cursor, way = 5, -1 end
      else self.cursor = step(old, key) end
      if way then
        self:effect(turn)
        flip(self, way)
      elseif self.cursor ~= old then self:effect(move) end
    end
  end
end

-- Two places change over: up and down out of the picture, and back.
local function exchange(self, a, b)
  self:effect(swap)
  self.swapping, self.away = {[a]=true, [b]=true}, 0
  yield()
  for way = 1, -1, -2 do
    for _ = 1, 8 do
      self.away = self.away+12*way
      yield()
    end
    if way > 0 then
      self.modified = true
      self.set[a+1], self.set[b+1] = self.set[b+1], self.set[a+1]
    end
  end
  self.swapping = nil
  self:clear()
end

local function sort(self)
  self.mode, self.prompt, self.from = "move", 2, self.slot
  self.cursor = self.slot
  while true do
    local key, x, y = self:tick()
    local at = x and Panel.hit(places, x, y)
    if at then self.cursor, key = at, "z" end
    if key == "x" or key == "z" and (self.cursor == self.from or self.cursor >= cancel) then
      self:effect(select)
      break
    elseif key == "z" then
      exchange(self, self.from, self.cursor)
      self.slot = self.cursor
      break
    elseif ways[key] then
      local heard
      self.cursor, heard = step(self.cursor, key)
      if heard then self:effect(move) end
    end
  end
  self.mode, self.prompt, self.from = "places", 0, nil
end

local function play(self)
  while true do
    local key, x, y = self:tick()
    local at = x and Panel.hit(places, x, y)
    if x and not self.game.dualScreen and not at and Panel.hit({header}, x, y) then self.peek = true end
    if at then self.slot, key = at, "z" end
    if key == "x" or key == "z" and self.slot >= cancel then
      self:effect(select)
      return self.modified
    elseif key == "z" then
      self:effect(select)
      self.dim = self.slot
      local corner = corners[self.slot]
      local answer = self:choose({text(self, 7), text(self, 8), text(self, 6)}, corner[1], corner[2])
      if answer == CHANGE then
        scroll(self, 1)
        pickArea(self)
        scroll(self, -1)
      else
        self.dim = nil
        if answer == SORT then sort(self) end
      end
    elseif ways[key] then
      local heard
      self.slot, heard = step(self.slot, key)
      if heard then self:effect(move) end
    end
  end
end

-- done(true) if something was changed.
function Customizer.new(game, done)
  local self = Panel.open(Customizer, game, done, play)
  local state = Zone.state(game.cart, game.player)
  self.set, self.unlocked = state.sets[1], Zone.unlocked(game.player) > 0
  self.slot, self.cursor, self.page, self.scroll, self.away = 0, 0, 0, 0, 0
  self.mode, self.prompt, self.modified = "places", 0, false
  return self
end

-- ------- the pictures

local function load(self)
  local cart, g = self.cart, love.graphics
  local art = {ui=Widgets.new(cart), pictures={}, small={}, cells={}}
  art.desk = Art.screen(cart, path, 6, 7, 5, {opaque=true})
  art.frames = Art.screen(cart, path, 6, 10, 5)
  art.strip = Art.screen(cart, path, 6, 8, 5)
  art.strips = {g.newQuad(0, 0, 192, 24, 256, 192), g.newQuad(0, 24, 192, 40, 256, 192)}
  art.shade = {Art.screen(cart, path, 6, 9, 5, {height=256}), Art.screen(cart, path, 6, 9, 0, {height=256})}
  art.sheet = Art.screen(cart, path, 1, self.unlocked and 2 or 3, 0, {opaque=true})
  art.upper = Art.screen(cart, path, 1, 4, 0)
  for i = 0, 9 do art.cells[i] = Art.cell(cart, path, 12, 13, i, 11, nil, 2) end
  art.moves = assert(Clips.nanr(Art.member(cart, path, 14)))
  art.lower, art.sub, art.obj = Widgets.colors(cart, path, 5), Widgets.colors(cart, path, 0), Widgets.colors(cart, path, 11)
  self.art = art
end

local function picture(self, area, x, y, upper)
  local list = upper and self.art.small or self.art.pictures
  list[area] = list[area] or Art.tiles(self.cart, path, 18+area, upper and 0 or 15, 8, 8)
  love.graphics.draw(list[area], x-32, y-32)
end

local function sprite(self, anim, x, y, since)
  self.art.cells[Clips.frame(self.art.moves, anim, since and 2*(self.ticks-since) or 0).cell_id](x, y)
end

local function fill(color, x, y, w, h)
  local g = love.graphics
  g.setColor(color)
  g.rectangle("fill", x, y, w, h)
  g.setColor(1, 1, 1)
end

-- Everything but one place gets dark: a quarter of the picture below shows
-- through. from and to are the rows of the shade that are drawn, in pixels.
local function shade(image, hole, holeX, holeY, y, from, to)
  local g = love.graphics
  local function cover()
    local function piece(x1, y1, x2, y2)
      if x2 > x1 and y2 > y1 then g.draw(image, g.newQuad(x1, y1, x2-x1, y2-y1, 256, 256), x1, y+y1) end
    end
    if not hole then return piece(0, from, 256, to) end
    local top, bottom = holeY-32, holeY+32
    piece(0, from, 256, top)
    piece(0, top, holeX-32, bottom)
    piece(holeX+32, top, 256, bottom)
    piece(0, bottom, 256, to)
  end
  g.setColor(0, 0, 0, 0.75)
  cover()
  g.setBlendMode("add")
  g.setColor(1, 1, 1)
  cover()
  g.setBlendMode("alpha")
end

local function cursor(self, at, x, y, anim)
  if at >= cancel then x, y, anim = 224, 180, 1 end
  sprite(self, anim, x, y)
end

local function drawLower(self)
  local g, art, ink = love.graphics, self.art, self.art.lower
  local normal, up = art.ui.normal, -self.scroll
  g.draw(art.desk)
  -- What lies below the places: the card.
  fill(ink[12*16+2], 104, 0, 48, 16)
  normal:draw(text(self, 9, {tostring(self.page+1)}), 104+floor((48-normal:width(text(self, 9, {"1"})))/2), 0,
    {color=ink[12*16+3], shadow=ink[12*16+1]})
  for i = 0, 5 do
    local x, y = card(i)
    if self.turning then
      local dx = -32*self.slide*self.turning
      picture(self, (self.page-self.turning)*perPage+i, x+dx, y)
      picture(self, self.page*perPage+i, x+dx+256*self.turning, y)
    else picture(self, self.page*perPage+i, x, y) end
  end
  -- Its cursor is there from the first step up to the first step back.
  if not self.turning and (self.mode == "cards") ~= (self.moving or false) then
    local x, y = card(self.cursor)
    cursor(self, self.cursor, x, y, 0)
  end
  local pressed = self.arrow
  sprite(self, self.page == 0 and not (pressed and pressed[1] == 0) and 6 or 4, 80, 16, pressed and pressed[1] == 0 and pressed[2])
  sprite(self, self.page == 1 and not (pressed and pressed[1] == 1) and 7 or 5, 176, 16, pressed and pressed[1] == 1 and pressed[2])
  local word = text(self, 4)
  normal:draw(word, 200+floor((48-normal:width(word))/2), 172, {color=art.obj[11], shadow=art.obj[6]})
  -- The six places.
  g.draw(art.frames, 0, up)
  if self.scroll < 192 then
    local x, y = spot(self.slot)
    local function show(i)
      local px, py = spot(i)
      if self.swapping and self.swapping[i] then py = py+self.away*(i < 3 and -1 or 1) end
      picture(self, self.set[i+1].area, px, py+up)
    end
    for i = 0, 5 do if not (self.swapping and self.swapping[i]) then show(i) end end
    if self.mode ~= "move" then cursor(self, self.slot, x, y+up, 0) end
    if self.dim and self.mode ~= "cards" then
      shade(art.shade[1], true, x, y, up, 0, self.moving and 168 or 192)
    end
    if self.swapping then for i in pairs(self.swapping) do show(i) end end
    if self.mode == "move" then
      x, y = spot(self.from)
      sprite(self, 2, x, y)
      x, y = spot(self.cursor)
      cursor(self, self.cursor, x, y, 3)
    end
  elseif self.dim and not self.moving and self.preview then
    local x, y = card(self.dim)
    shade(art.shade[1], true, x, y, 0, 0, 192)
  end
  -- What there is to do.
  local long = self.prompt == 3
  local top = long and 152 or 168
  g.draw(art.strip, art.strips[long and 2 or 1], 0, top)
  fill(ink[4*16+14], 8, top, 176, 192-top)
  fill(ink[4*16+6], 8, top, 176, 2)
  fill(ink[4*16+6], 8, 190, 176, 2)
  normal:draw(text(self, self.prompt), 8, top+4, {color=ink[4*16+13], shadow=ink[4*16+12]})
  if not self.game.dualScreen and not self.moving and not self.turning then
    local at = self.mode == "places" and self.slot or self.cursor
    if at < cancel and not self.menu and not self.swapping then
      local cards = self.mode == "cards"
      local x, y = (cards and card or spot)(at)
      Panel.tag(normal, text(self, 16+(cards and chosen(self) or self.set[at+1].area)), x, y+18)
      if self.unlocked and not cards then
        Panel.tag(normal, #self.set[at+1].objects.."/"..Zone.full, 232, 2)
      end
    end
  end
  if self.menu then self:drawMenu(art.ui.bold) end
  self:drawQuestion()
end

local function drawUpper(self)
  local g, art, ink = love.graphics, self.art, self.art.sub
  local normal, down = art.ui.normal, 192-self.scroll
  g.draw(art.sheet)
  local cards = self.mode == "cards"
  local place = self.set[(self.mode == "move" and self.from or self.slot)+1]
  if self.unlocked then
    local count = place and Zone.count(self.cart, place)
    for i = 0, 4 do
      local first = 5*16
      local colors = {color=ink[first+11], shadow=ink[first+10]}
      normal:draw(text(self, 10+i), 8, 8+32*i, colors)
      if count then
        normal:draw(text(self, 15, {("%2d"):format(count[(i+1)%5])}), 208, 8+32*i+(i < 4 and 8 or 0), colors)
      end
    end
  end
  fill(ink[5*16+12], 8, 168, 240, 24)
  local colors = {color=ink[5*16+8], shadow=ink[5*16+11]}
  local function name(area, x, w)
    local word = text(self, 16+area)
    normal:draw(word, x+floor((w-normal:width(word))/2), 172, colors)
  end
  if cards and not self.moving then
    name(place.area, 8, 96)
    if self.cursor < cancel and not self.turning then name(chosen(self), 8+144, 96) end
  elseif not self.moving and place then name(place.area, 8, 240) end
  if self.scroll == 0 then return end
  -- The six places come from below, with the one that is changed lit.
  g.draw(art.upper, 0, down)
  local x, y = spot(self.slot)
  sprite(self, 0, x, y+down)
  for i = 0, 5 do
    local px, py = spot(i)
    picture(self, self.preview and i == self.slot and self.preview or self.set[i+1].area, px, py+down, true)
  end
  shade(art.shade[2], true, x, y, down, 0, 168)
  g.draw(art.shade[2], g.newQuad(0, 192, 256, 24, 256, 256), 0, down+168)
end

function Customizer:draw()
  if not self.art then load(self) end
  self:screens(drawLower, drawUpper)
end

return Customizer
