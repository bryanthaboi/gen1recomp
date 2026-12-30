-- The town map that Fly opens, and the one on the walls of Pokémon Centers,
-- which has nothing to choose but lights up each place (fly_map.c, fly_map_gfx.c, pokegear_map_view.c
-- and pokegear_map_input.c). The map itself is on the lower screen, the name
-- and picture of a place on the upper one. A cell of the map is one land cell
-- of the world, with two rows above it.
local Actors = require("src.core.game4.Actors")
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Dialogue = require("src.core.game4.Dialogue")
local Font = require("src.core.game4.Font")
local Gear = require("src.core.game4.Gear")
local Input = require("src.core.Input")
local Maps = require("src.core.game4.Maps")
local Movement = require("src.core.game4.field.Movement")
local Preferences = require("src.core.game4.Preferences")
local Sound = require("src.core.game4.field.Sound")
local Widgets = require("src.core.game4.battle.Widgets")
local FlyMap = {}
FlyMap.__index = FlyMap
local g = love and love.graphics
local floor, min, max = math.floor, math.min, math.max
local path, buttons, bank = "a/1/4/4", "a/1/6/5", 273
local decide, cancel, touch = 2369, 2368, 2373
-- The part of the map on screen, in cells, and where it is, in pixels.
local columns, rows, left, top = 24, 17, 32, 8
-- How far the map goes east: without Kanto, to Indigo Plateau, and all of it.
local limits = {[0]=26, [1]=29, [2]=45}
local lowest = 17
local steps = {up={0,-1}, down={0,1}, left={-1,0}, right={1,0}}
local plateau, route26, cianwood = 58, 30, 75

-- Pokegear_RegionFromCoords, without the two extra rows.
local function region(x, y)
  if x <= 21 or x == 25 and y == 8 then return "johto" end
  if x == 28 and (y == 6 or y > 8 and y < 13) then return "indigo" end
  return "kanto"
end

local tables = setmetatable({}, {__mode="k"})
-- gear.fly: the map that names a town and the one Fly goes to, the number of
-- its flag, its square, and the patch of map that hides it until then.
-- gear.places: every named square, with its description and picture.
local function data(cart)
  if tables[cart] then return tables[cart] end
  local towns, places = {}, {}
  local r = Binary.reader(cart:table("gear.fly"))
  local function halves(at) return r.u8(at) % 16, floor(r.u8(at) / 16) end
  for i = 1, 27 do
    local at = (i-1) * 14
    local w, h = halves(at + 10)
    local pw, ph = halves(at + 11)
    local ox, oy = halves(at + 12)
    towns[i] = {name=r.u16(at), map=r.u16(at+2), flag=0x9B0 + r.u8(at+4), patch=r.u8(at+5) ~= 255,
      x=r.u8(at+6), y=r.u8(at+7), w=w, h=h, u=r.u8(at+8), v=r.u8(at+9), pw=pw, ph=ph, ox=ox, oy=oy}
  end
  local p = Binary.reader(cart:table("gear.places"))
  for i = 1, 100 do
    local at = (i-1) * 16
    places[i] = {map=p.u16(at), x=p.u8(at+2), y=p.u8(at+3), w=p.u8(at+4) % 16, h=floor(p.u8(at+4) / 16),
      text=p.u8(at+6), picture=p.u8(at+7), u=p.u8(at+12), v=p.u8(at+13), cols=p.u8(at+14), rows=p.u8(at+15)}
  end
  tables[cart] = {towns=towns, places=places}
  return tables[cart]
end

local function visited(self, town) return self.player.flags[tostring(town.flag)] == true end

-- The visited town on a square, or nil.
local function townAt(self, x, y)
  y = y - 2
  for _, town in ipairs(self.towns) do
    if x >= town.x and x < town.x + town.w and y >= town.y and y < town.y + town.h and visited(self, town) then
      return town
    end
  end
end

-- Fly doesn't cross between Johto and Kanto. Only the plateau joins them.
local function reachable(self, map, x, y)
  return map == plateau or map == route26 or self.region == "indigo" or region(x, y) == self.region
end

-- The town that A would fly to from the cursor.
function FlyMap:destination()
  local town = not self.wall and townAt(self, self.x, self.y)
  return town and reachable(self, town.map, self.x, self.y - 2) and town or nil
end

-- Kanto stays a secret, but for Mt. Silver.
local function named(self, place, x, y)
  if self.level == 0 and x >= 22 and not (x == 25 and y == 10) then return false end
  return place.map ~= 521 and place.map ~= 307
end

-- What the upper screen describes.
function FlyMap:place()
  local town = not self.wall and townAt(self, self.x, self.y)
  for _, place in ipairs(self.places) do
    if town and place.map == town.name then return place end
    if not town and self.x >= place.x and self.x < place.x + place.w
        and self.y >= place.y and self.y < place.y + place.h then
      return named(self, place, self.x, self.y) and place or nil
    end
  end
end

-- onDone gets the map to fly to, or nil.
function FlyMap.new(game, onDone, wall)
  local p = game.player
  local x, y = Gear.location(p)
  local self = setmetatable({game=game, cart=game.cart, player=p, onDone=onDone, wall=wall, time=0, tick=0,
    text=Dialogue.new(game.cart), font=Font.new(game.cart), bold=Font.new(game.cart, 4),
    level=p.mapUnlock or 0, x=x, y=y+2, home={x=x, y=y+2}, fade={tick=0}}, FlyMap)
  self.audio = game.audio
  local tables = data(game.cart)
  self.towns, self.places = tables.towns, tables.places
  self.region = region(x, y)
  self.right = limits[self.level]
  self.left = max(1, min(self.right, x - 11 + columns - 1) - columns + 1)
  self.top = max(1, min(lowest, y + 2 - 8 + rows - 1) - rows + 1)
  return self
end

local function close(self, map)
  self.menu, self.going = nil, map
  self.fade = {out=true, tick=0}
end

local function ask(self)
  local town = self:destination()
  if not town then return end
  Sound.effect(self, decide)
  -- The question names the place, and the menu stays off the square.
  local column = self.x - self.left
  self.menu = {choice=1, x=(column < 8 or column > 15) and 88 or 24, y=32, town=town}
end

-- Two updates of four pixels per cell. Near the edge the map moves instead.
local function step(self, dirs)
  local move = {left=2, x=0, y=0, u=0, v=0}
  for _, dir in ipairs(dirs) do
    local dx, dy = steps[dir][1], steps[dir][2]
    local x, y = self.x + dx, self.y + dy
    if dx ~= 0 and x >= 2 and x < self.right or dy ~= 0 and y >= 2 and y <= lowest then
      local column, row = self.x - self.left, self.y - self.top
      if dx < 0 and column <= 1 or dx > 0 and column >= 22 then move.u = dx
      else move.x = dx end
      if dy < 0 and row <= 1 or dy > 0 and row >= 16 then move.v = dy
      elseif dy ~= 0 then move.y = dy end
      if dx == 0 then move.goalY = y else move.goalX = x end
    end
  end
  if not (move.goalX or move.goalY) then return end
  self.move = move
end

local function held(self)
  local function one(a, b)
    if Input:isDown(a) or self.pressed == a then return a end
    if Input:isDown(b) or self.pressed == b then return b end
  end
  local dirs = {one("up", "down")}
  dirs[#dirs+1] = one("left", "right")
  self.pressed = nil
  return dirs
end

-- Pulling at the map scrolls it, a cell for every five pixels. The cursor
-- stays on its square, and that stays in view.
local function drag(self)
  local mouse = require("src.core.ds.Companion").mouse()
  if not (mouse and mouse.isDown(1)) then self.anchor = nil; return end
  local x, y = mouse.getPosition()
  x, y = Preferences.touch(x, y, self.game.dualScreen)
  if not x then return end
  x, y = x / 2, y / 2
  local function cells(d) return d < 0 and math.ceil(d / 5) or floor(d / 5) end
  local dx, dy = cells(x - self.anchor[1]), cells(y - self.anchor[2])
  local l = max(1, self.x - 22, min(self.right - columns + 1, self.x - 1, self.left - dx))
  local t = max(1, self.y - 16, min(lowest - rows + 1, self.y - 1, self.top - dy))
  if dx ~= 0 and l ~= self.left then self.anchor[1], self.left = x, l end
  if dy ~= 0 and t ~= self.top then self.anchor[2], self.top = y, t end
end

local function advance(self)
  local fade = self.fade
  if fade then
    fade.tick = fade.tick + 1
    if fade.tick < 6 then return end
    if fade.out then return self.onDone(self.going) end
    self.fade = nil
  end
  local menu = self.menu
  if menu then
    if menu.flash then
      menu.flash = menu.flash - 1
      if menu.flash <= 0 then
        if menu.choice == 1 then return close(self, menu.town.map) end
        self.menu = nil
      end
    end
    return
  end
  if self.anchor then return drag(self) end
  if not self.move then step(self, held(self)) end
  local move = self.move
  if not move then return end
  move.left = move.left - 1
  if move.left == 0 then
    self.x, self.y = move.goalX or self.x, move.goalY or self.y
    self.left, self.top = self.left + move.u, self.top + move.v
    self.move = nil
  end
end

function FlyMap:update(dt)
  self.time = self.time + dt * Movement.rate
  while self.time + 1e-6 >= 1 do
    self.time, self.tick = self.time - 1, self.tick + 1
    advance(self)
    if self.game.menu ~= self then return end
  end
end

function FlyMap:keypressed(key)
  if key == "escape" or key == "backspace" then key = "x" elseif key == "return" or key == "space" then key = "z" end
  local menu = self.menu
  if self.fade or menu and menu.flash then return end
  if menu then
    if key == "x" then self.menu = nil
    elseif key == "z" then menu.flash = 9
    elseif key == "up" or key == "down" then menu.choice = 3 - menu.choice
    else return end
    return Sound.effect(self, Sound.select)
  end
  if steps[key] then self.pressed = key
  elseif self.move then return
  elseif key == "z" then ask(self)
  elseif key == "x" then
    Sound.effect(self, cancel)
    close(self)
  end
end

local function width(self)
  local w = max(self.bold:width(self.text:message(bank, 7)), self.bold:width(self.text:message(bank, 8)))
  return math.ceil(w / 8) * 8
end

function FlyMap:mousepressed(x, y, button)
  local menu = self.menu
  if button ~= 1 or self.fade or self.move or menu and menu.flash then return end
  x, y = x / 2, y / 2
  if menu then
    for i = 1, 2 do
      local at = menu.y + 8 + 24 * (i-1)
      if x >= menu.x + 8 and x < menu.x + 8 + width(self) and y >= at and y < at + 16 then
        menu.choice = i
        self:keypressed("z")
      end
    end
  elseif x >= 194 and x < 254 and y >= 152 and y < 184 then self:keypressed("x")
  elseif x >= 40 and x < 224 and y >= 16 and y < 144 then
    Sound.effect(self, touch)
    self.x = self.left + max(1, min(22, floor((x - left) / 8)))
    self.y = self.top + max(1, min(16, floor((y - top) / 8)))
    ask(self)
    if not self.menu then self.anchor = {x, y} end
  end
end

-- A picture made of pieces of the tilemaps in a/1/4/4, as the original copies
-- them into place. id is the tilemap whose header it keeps.
local function board(cart, id, w, h)
  local bytes = Art.member(cart, path, id)
  local entries = {}
  for i = 1, w * h do entries[i] = "\0\0" end
  local b = {}
  function b:copy(sheet, u, v, cols, lines, x, y)
    local src = Art.member(cart, path, sheet)
    local across = Binary.reader(src).u16(24) / 8
    for j = 0, lines - 1 do
      for i = 0, cols - 1 do
        local at = 36 + ((v+j) * across + u + i) * 2
        if x + i >= 0 and x + i < w and y + j >= 0 and y + j < h then
          entries[(y+j) * w + x + i + 1] = src:sub(at + 1, at + 2)
        end
      end
    end
  end
  local function word(n) return string.char(n % 256, floor(n / 256)) end
  function b:render(tiles, palette, opaque)
    local map = bytes:sub(1, 24) .. word(w*8) .. word(h*8) .. bytes:sub(29, 36) .. table.concat(entries)
    map = map .. bytes:sub(#map + 1)
    return Art.screen(cart, path, tiles, map, palette, {width=w*8, height=h*8, opaque=opaque})
  end
  return b
end

local function drawMap(self)
  local b = board(self.cart, 11, 48, 22)
  b:copy(11, 0, 0, 47, 20, 0, 0)
  if self.level == 0 then b:copy(11, 48, 0, 6, 20, 22, 0)
  elseif self.level == 1 then b:copy(11, 54, 0, 3, 20, 29, 0) end
  -- A town that hasn't been visited isn't on the map yet.
  for _, town in ipairs(self.towns) do
    if town.patch and town.name ~= cianwood and not visited(self, town)
        and (self.level == 2 or region(town.x, town.y) ~= "kanto") then
      b:copy(11, town.u, town.v, town.pw, town.ph, town.x - town.ox, town.y - town.oy + 2)
    elseif town.name == cianwood and not visited(self, town) then
      -- Cianwood and the Safari Zone beside it share one.
      b:copy(11, 48, 27, 5, 6, 1, 9)
    end
  end
  return b:render(10, 63, true)
end

local function overview(game)
  local tables, x, y = data(game.cart), Gear.location(game.player)
  return {cart=game.cart, player=game.player, towns=tables.towns, places=tables.places,
    level=game.player.mapUnlock or 0, x=x, y=y, region=region(x, y)}
end

function FlyMap.reaches(game, map)
  local self = overview(game)
  for _, town in ipairs(self.towns) do
    if town.map == map then return visited(self, town) and reachable(self, town.map, town.x, town.y) and true or false end
  end
  return false
end

local pictures = setmetatable({}, {__mode="k"})
function FlyMap.picture(game)
  local self = overview(game)
  local key = {self.level}
  for _, town in ipairs(self.towns) do key[#key+1] = visited(self, town) and "1" or "0" end
  key = table.concat(key)
  local kept = pictures[game]
  if not kept or kept.key ~= key then
    kept = {key=key, image=drawMap(self)}
    pictures[game] = kept
  end
  local width, height = limits[self.level] * 8, lowest * 8
  return kept.image, love.graphics.newQuad(8, 8, width, height, kept.image:getDimensions())
end

function FlyMap.rows(game)
  local self, list, towns = overview(game), {}, {}
  local width, height = limits[self.level] * 8, lowest * 8
  local function row(map, square, y)
    local out = {map=map, x=(square.x - 1) * 8 + square.w * 4, y=(y - 1) * 8 + square.h * 4, width=square.w * 8, height=square.h * 8,
      region=region(square.x, y - 2), current=self.x >= square.x and self.x < square.x + square.w
        and self.y + 2 >= y and self.y + 2 < y + square.h}
    if out.x < width and out.y < height then list[#list+1] = out end
    return out
  end
  for _, town in ipairs(self.towns) do
    towns[town.name] = true
    if named(self, {map=town.name}, town.x, town.y + 2) then
      local out = row(town.map, town, town.y + 2)
      out.section, out.visited = town.name, visited(self, town)
      out.fly = out.visited and reachable(self, town.map, town.x, town.y) and true or false
    end
  end
  for _, place in ipairs(self.places) do
    if Maps.all[place.map] and not towns[place.map] and named(self, place, place.x, place.y) then
      local out = row(place.map, place, place.y)
      out.section, out.fly = place.map, false
    end
  end
  return list, {width=width, height=height, x=(self.x - 1) * 8 + 4, y=(self.y + 1) * 8 + 4}
end

local function load(self)
  local cart = self.cart
  self.colors, self.upper = Widgets.colors(cart, path, 63), Widgets.colors(cart, path, 62)
  self.frame = Art.screen(cart, path, 66, 67, 63)
  if self.wall then self.lit = Art.screen(cart, path, 10, 11, 63, {width=512, height=512}) end
  self.world = drawMap(self)
  self.cells = {}
  for i = 0, 17 do self.cells[i] = Art.cell(cart, path, 1, 2, i, 0) end
  self.moves = assert(Animation.nanr(Art.member(cart, path, 3)))
  self.tiles, self.ink = Art.tiles(cart, buttons, 1, 0, 3, 9), Widgets.colors(cart, buttons, 0)
  self.quads = {}
  for i = 0, 26 do self.quads[i] = g.newQuad(i%3 * 8, floor(i/3) * 8, 8, 8, 24, 72) end
end

local function name(self, map)
  local row = Maps.all[map]
  return row and self.text:message(279, row.section) or ""
end

-- The place under the cursor is lit up, all of it.
local function light(self, x, y)
  local chosen = self:place()
  if not chosen then return end
  g.setColor(1, 1, 1, 10/16)
  for _, place in ipairs(self.places) do
    if place.map == chosen.map and place.cols > 0 then
      local out = place.cols * place.rows >= 9 and 1 or 0
      place.quad = place.quad or g.newQuad(place.u*8, place.v*8, place.cols*8, place.rows*8, self.lit:getDimensions())
      g.draw(self.lit, place.quad, x + (place.x - out)*8, y + (place.y - out)*8)
    end
  end
  g.setColor(1, 1, 1)
end

local function drawUpper(self)
  local c = self.upper
  local style = {color=c[17], shadow=c[18]}
  local place = self:place()
  self.back = self.back or Art.screen(self.cart, path, 64, 65, 62, {opaque=true})
  local land = self.text:message(bank, region(self.x, self.y - 2) == "johto" and 1 or 0)
  if self.wall then
    -- Only the names, further down.
    if not self.panel then
      local panel = board(self.cart, 69, 32, 24)
      panel:copy(69, 0, 8, 32, 6, 0, 8)
      panel:copy(69, 0, 0, 8, 7, 23, 11)
      self.panel = panel:render(68, 62)
    end
    g.draw(self.back)
    g.draw(self.panel, 0, 81)
    self.font:draw(land, 10, 149, style)
    if place then self.font:draw(name(self, place.map), 24, 170, style) end
    return
  end
  local key = place and place.map or 0
  if self.shown ~= key then
    local panel = board(self.cart, 69, 32, 24)
    panel:copy(69, 0, 8, 32, 16, 0, 8)
    local picture = place and place.picture > 0
    panel:copy(69, picture and 8 or 0, 0, 8, 7, 23, 11)
    self.panel, self.photo, self.shown = panel:render(68, 62), nil, key
    if place then
      local id = max(0, place.picture - 1)
      local photo = board(self.cart, 69, 32, 24)
      photo:copy(13, id%4 * 7, floor(id/4) * 7, 7, 7, 24, 11)
      self.photo = photo:render(12, 62)
    end
  end
  g.draw(self.back)
  if self.photo then g.draw(self.photo) end
  g.draw(self.panel)
  self.font:draw(land, 10, 68, style)
  if not place then return end
  self.font:draw(name(self, place.map), 24, 88, style)
  self.font:draw(self.text:message(bank, place.text, nil, true) or "", 8, 112, style)
end

local function drawMenu(self)
  local menu, c = self.menu, self.ink
  local w = width(self)
  local function line(y, tile)
    for x = 0, w + 8, 8 do
      g.draw(self.tiles, self.quads[tile + (x == 0 and 0 or x == w + 8 and 2 or 1)], menu.x + x, y)
    end
  end
  line(menu.y, menu.choice == 1 and 12 or 0)
  line(menu.y + 24, menu.choice == 1 and 18 or 24)
  line(menu.y + 48, menu.choice == 2 and 21 or 9)
  for i = 1, 2 do
    local y, active = menu.y + 24*i - 16, menu.choice == i
    for j = 0, 8, 8 do
      g.draw(self.tiles, self.quads[active and 15 or 3], menu.x, y + j)
      g.draw(self.tiles, self.quads[active and 17 or 5], menu.x + w + 8, y + j)
    end
    -- The chosen button blinks four times before it takes effect.
    local lit = active and menu.flash and floor(menu.flash / 2) % 2 == 0 and 3 or 0
    g.setColor(c[lit + 3])
    g.rectangle("fill", menu.x + 8, y, w, 16)
    g.setColor(1, 1, 1)
    self.bold:draw(self.text:message(bank, 6 + i), menu.x + 8 + w/2, y,
      {color=c[lit + 1], shadow=c[lit + 2], align="center"})
  end
end

function FlyMap:draw()
  if not self.world then load(self) end
  local dual = self.game.dualScreen
  local fade = self.fade
  local dark = fade and (fade.out and fade.tick or 6 - fade.tick) / 6 or 0
  local function shade()
    g.setColor(0, 0, 0, dark)
    g.rectangle("fill", 0, 0, 256, 192)
    g.setColor(1, 1, 1)
  end
  g.setColor(1, 1, 1)
  if dual then
    self.game:screen(1)
    drawUpper(self)
    shade()
    self.game:screen(2)
  end
  g.setColor(0, 0, 0)
  g.rectangle("fill", 0, 0, 256, 192)
  g.setColor(1, 1, 1)
  local move, done = self.move, self.move and 4 * (2 - self.move.left) or 0
  local x, y = self.left * 8 + (move and move.u * done or 0), self.top * 8 + (move and move.v * done or 0)
  local cx, cy = (self.x - self.left) * 8 + (move and move.x * done or 0),
    (self.y - self.top) * 8 + (move and move.y * done or 0)
  local sx, sy, sw, sh = g.getScissor()
  local ax, ay = g.transformPoint(left, top)
  local bx, by = g.transformPoint(left + columns*8, top + rows*8)
  g.setScissor(ax, ay, bx - ax, by - ay)
  g.draw(self.world, left - x, top - y)
  if self.wall then light(self, left - x, top - y) end
  local function sprite(id, u, v, tick)
    local frame = Animation.frame(self.moves, id, tick or self.tick)
    self.cells[frame.cell_id](u + frame.translate_x, v + frame.translate_y)
  end
  local chosen = self:destination()
  for _, town in ipairs(self.towns) do
    if not self.wall and visited(self, town) then
      local id = town == chosen and 11 or reachable(self, town.map, town.x, town.y) and 10 or 9
      sprite(id, left - x + (town.x) * 8 + town.w * 4, top - y + (town.y + 2) * 8 + town.h * 4)
    end
  end
  sprite(1, left - x + self.home.x * 8 + 4, top - y + self.home.y * 8 + 4, self.player.sprite == Actors.female and 1 or 0)
  sprite(0, left + cx + 4, top + cy + 4)
  if sx then g.setScissor(sx, sy, sw, sh) else g.setScissor() end
  g.draw(self.frame)
  local c = self.colors
  local message = self.menu and self.text:message(bank, 5, {name(self, self.menu.town.name)})
    or self.text:message(bank, 4)
  if not self.wall then self.font:draw(message, 8, 168, {color=c[163], shadow=c[162]}) end
  self.bold:draw(self.text:message(bank, 6), 224, 168, {color=c[163], shadow=c[161], align="center"})
  if not dual then
    local place = self:place()
    if place then
      local label = name(self, place.map)
      g.setColor(0.08, 0.17, 0.39, 0.85)
      g.rectangle("fill", 4, 4, self.font:width(label) + 20, 22, 4, 4)
      g.setColor(1, 1, 1)
      self.font:draw(label, 14, 7, {color={1,1,1}, shadow={0.48,0.48,0.48}})
    end
  end
  if self.menu then drawMenu(self) end
  shade()
end

return FlyMap
