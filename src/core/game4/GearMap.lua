-- The Pokégear's Map Card (pokegear_map.c, pokegear_map_view.c and
-- pokegear_map_input.c): Johto and, once it has been seen, Kanto, with the
-- roaming Pokémon on them. As on the DS, A or a touch goes into the map and B
-- back to the cards. GearMarks.lua puts marks and words on a place.
local Actors = require("src.core.game4.Actors")
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Calls = require("src.core.game4.Calls")
local Input = require("src.core.Input")
local Marks = require("src.core.game4.GearMarks")
local Maps = require("src.core.game4.Maps")
local Movement = require("src.core.game4.field.Movement")
local Phone = require("src.core.game4.field.Phone")
local Preferences = require("src.core.game4.Preferences")
local Settings = require("src.core.game4.GearSettings")
local Sound = require("src.core.game4.field.Sound")
local Widgets = require("src.core.game4.battle.Widgets")
local GearMap = {}
GearMap.__index = GearMap
local floor, min, max = math.floor, math.min, math.max

local path, bank = "a/1/4/4", 273
local touch, enlarge, reduce = 2373, 2371, 2377
local steps = {up={0,-1}, down={0,1}, left={-1,0}, right={1,0}}
-- How far the map goes east: without Kanto, to Indigo Plateau, and all of it.
local limits = {[0]=26, [1]=29, [2]=45}
local lowest, edge = 17, 8
-- The cells on the screen, how much of a pull moves one of them, and the
-- outermost ones that the cursor goes to.
local views = {{cols=24,rows=17,pull=5,x=22,y=16}, {cols=12,rows=8,pull=9,x=10,y=7}}
local cianwood, plateau, sinjoh, ship = 75, 58, 521, 307

local tables = setmetatable({}, {__mode="k"})
local function data(cart)
  if tables[cart] then return tables[cart] end
  local places, towns = {}, {}
  local r = Binary.reader(cart:table("gear.places"))
  local function halves(at) return r.u8(at)%16, floor(r.u8(at)/16) end
  for i = 1, r.size/16 do
    local at = (i-1)*16
    local place = {map=r.u16(at), x=r.u8(at+2), y=r.u8(at+3), text=r.u8(at+6), picture=r.u8(at+7),
      u=r.u8(at+12), v=r.u8(at+13), cols=r.u8(at+14), rows=r.u8(at+15)}
    place.w, place.h = halves(at+4)
    place.dx, place.dy = halves(at+5)
    places[i] = place
  end
  r = Binary.reader(cart:table("gear.fly"))
  for i = 1, r.size/14 do
    local at = (i-1)*14
    local town = {map=r.u16(at), flag=0x9B0+r.u8(at+4), u=r.u8(at+8), v=r.u8(at+9)}
    town.cols, town.rows = halves(at+11)
    local dx, dy = halves(at+12)
    town.x, town.y, town.east = r.u8(at+6)-dx, r.u8(at+7)-dy+2, r.u8(at+6)
    -- Cianwood and the Safari Zone beside it share one.
    if town.map == cianwood then town.u, town.v, town.cols, town.rows, town.x, town.y = 48,27,5,6,1,9 end
    if r.u8(at+5) ~= 255 then towns[#towns+1] = town end
  end
  tables[cart] = {places=places, towns=towns}
  return tables[cart]
end

-- The Sinjoh Ruins and the S.S. Aqua are on the map while the player is there.
local function hidden(self, map)
  local here = Maps.all[self.player.map]
  return (map == sinjoh or map == ship) and not (here and here.section == Maps.all[map].section)
end

function GearMap:place()
  if self.level == 0 and self.x >= 22 and not (self.x == 25 and self.y == 10) then return end
  for _, place in ipairs(self.places) do
    if self.x >= place.x and self.x < place.x+place.w and self.y >= place.y and self.y < place.y+place.h then
      return not hidden(self, place.map) and place or nil
    end
  end
end

local function look(self)
  local view = views[self.zoom]
  self.left = max(1, min(limits[self.level]-view.cols+1, self.x - (self.zoom == 1 and 11 or 5)))
  self.top = max(1, min(lowest-view.rows+1, self.y - (self.zoom == 1 and 8 or 4)))
end

-- x and y are the player's square in the world.
function GearMap.new(gear, x, y)
  local tables = data(gear.cart)
  local self = setmetatable({gear=gear, cart=gear.cart, player=gear.player, places=tables.places, towns=tables.towns,
    x=x, y=y+2, home={x=x,y=y+2}, zoom=1, tick=0, time=0,
    level=min(2, gear.player.mapUnlock or 0), roamers={}}, GearMap)
  look(self)
  for id = 0, 3 do
    local r = (self.player.roamers or {})[tostring(id)]
    if type(r) == "table" and r.active then
      for _, place in ipairs(self.places) do
        if place.map == r.map then self.roamers[#self.roamers+1] = {id=id, place=place}; break end
      end
    end
  end
  return self
end

-- The middle of a square, on the screen.
function GearMap:point(x, y, dx, dy)
  local size = 8*self.zoom
  return edge + (x-self.left)*size + size/2 + (dx or 0)*self.zoom, edge + (y-self.top)*size + size/2 + (dy or 0)*self.zoom
end

-- ------- moving

-- Two updates of half a cell. Near the edge the map moves instead.
local function step(self, dirs)
  local view = views[self.zoom]
  local move = {left=2, x=0, y=0, u=0, v=0}
  local column, row = self.x-self.left, self.y-self.top
  local moved
  for _, dir in ipairs(dirs) do
    local dx, dy = steps[dir][1], steps[dir][2]
    local x, y = self.x+dx, self.y+dy
    if dx ~= 0 and x >= 2 and x < limits[self.level] then
      if dx < 0 and column <= 1 or dx > 0 and column >= view.x then move.u = dx else move.x = dx end
      self.x, moved = x, true
    elseif dy ~= 0 and y >= 2 and y <= lowest then
      if dy < 0 and row <= 1 or dy > 0 and row >= view.y then move.v = dy else move.y = dy end
      self.y, moved = y, true
    end
  end
  if moved then self.move = move end
end

local function change(self)
  local from = {left=self.left, top=self.top, zoom=self.zoom}
  self.zoom = 3-self.zoom
  look(self)
  self.turn = {left=4, from=from}
  Sound.effect(self.gear, self.zoom == 2 and enlarge or reduce)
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

-- Pulling scrolls the map. The cursor stays on its square and in view.
local function drag(self)
  local mouse = require("src.core.ds.Companion").mouse()
  if not (mouse and mouse.isDown(1)) then self.anchor = nil; return end
  local x, y = mouse.getPosition()
  local game = self.gear.game
  x, y = Preferences.touch(x, y, game and game.dualScreen)
  if not x then return end
  self:pull(x/2, y/2)
end

function GearMap:pull(x, y)
  local view, anchor = views[self.zoom], self.anchor
  local function cells(d)
    d = d/view.pull
    return d < 0 and math.ceil(d) or floor(d)
  end
  local dx, dy = cells(x-anchor[1]), cells(y-anchor[2])
  local left = max(1, self.x-view.x, min(limits[self.level]-view.cols+1, self.x-1, self.left-dx))
  local top = max(1, self.y-view.y, min(lowest-view.rows+1, self.y-1, self.top-dy))
  if left ~= self.left then anchor[1], self.left = x, left end
  if top ~= self.top then anchor[2], self.top = y, top end
end

local function advance(self)
  if self.turn then
    self.turn.left = self.turn.left-1
    if self.turn.left == 0 then self.turn = nil end
    return
  end
  if self.anchor then return drag(self) end
  if not self.move and self.gear.tuning then step(self, held(self)) end
  local move = self.move
  if not move then return end
  move.left = move.left-1
  if move.left == 0 then self.left, self.top, self.move = self.left+move.u, self.top+move.v, nil end
end

-- Y on the DS, which has nothing to do with A here.
local function mark(self, stylus)
  local place = self:place()
  if self.move or self.turn or not Marks.allowed(place) or not self.gear.game then return end
  self.marks = Marks.new(self.gear.game, place, self:name(), stylus, function() self.marks = nil end)
end

function GearMap:update(dt)
  if self.marks then return self.marks:update(dt) end
  self.time = self.time + dt*Movement.rate
  while self.time+1e-6 >= 1 do
    self.time, self.tick = self.time-1, self.tick+1
    advance(self)
  end
end

-- Only while the player is in the map. The Pokégear itself has B. Select
-- stands for X, and A for Y.
function GearMap:keypressed(key)
  if steps[key] then self.pressed = key
  elseif key == "select" and not self.move and not self.turn then change(self)
  elseif key == "z" or key == "return" or key == "space" then mark(self, false) end
end

-- In pixels of the DS. Says whether the touch was for the map.
function GearMap:mousepressed(x, y)
  if self.move or self.turn then return false end
  if x >= 216 and x < 248 and y >= 88 and y < 152 then
    change(self)
    return true
  elseif x >= 216 and x < 248 and y >= 16 and y < 64 then
    mark(self, true)
    return true
  end
  if x < 8 or x >= 200 or y < 8 or y >= 144 then return false end
  local view = views[self.zoom]
  Sound.effect(self.gear, touch)
  self.x = self.left + max(1, min(view.x, floor((x-edge)/(8*self.zoom))))
  self.y = self.top + max(1, min(view.y, floor((y-edge)/(8*self.zoom))))
  self.anchor = {x, y}
  return true
end

-- ------- drawing

function GearMap:name()
  local place = self:place()
  -- The Ruins of Alph are listed with a map that is not used (8).
  local row = place and (Maps.all[place.map] or Maps.all[113])
  return row and self.gear.text:message(279, row.section)
end

-- PokegearMap_MapHasPhoneRematchOrGift
function GearMap:wanted(map)
  local p = self.player
  for _, id in ipairs(self.gear.contacts) do
    local entry = Calls.entry(self.cart, id)
    if entry.map == map and entry.type == 0 and (Calls.gift(p, id) > 0
        or Phone.rematch(self.cart, p, id) > 0 and not (id == 16 and Calls.time(os.date("*t").hour) ~= 1)) then
      return true
    end
  end
  return false
end

local function load(self)
  local cart, skin = self.cart, Settings.skin(self.player)
  self.sheet = Art.screen(cart, path, 10, 11, 20+skin, {width=512, height=512, opaque=true})
  self.lit = Art.screen(cart, path, 10, 11, 20+skin, {width=512, height=512})
  self.frame = Art.screen(cart, path, 26+skin, 32+skin, 20+skin, {height=320})
  self.panel = Art.screen(cart, path, 50+skin, 56+skin, 14+skin)
  self.photos = Art.screen(cart, path, 12, 13, 14+skin, {width=512, height=512, opaque=true})
  self.colors = Widgets.colors(cart, path, 14+skin)
  self.cells = {}
  for _, i in ipairs {0, 1, 2, 3, 7, 8, 9, 10} do self.cells[i] = Art.cell(cart, path, 1, 2, i, 0) end
  self.battle = Art.cell(cart, path, 4, 5, 8, 0)
  self.moves = assert(Animation.nanr(Art.member(cart, path, 3)))
  self.quads = {}
end

-- A piece of a picture, in tiles.
local function piece(self, image, u, v, cols, rows, x, y)
  local quads = self.quads[image] or {}
  self.quads[image] = quads
  local id = ((u*64+v)*64+cols)*64+rows
  quads[id] = quads[id] or love.graphics.newQuad(u*8, v*8, cols*8, rows*8, image:getDimensions())
  love.graphics.draw(image, quads[id], x*8, y*8)
end

local function land(self)
  local g = love.graphics
  piece(self, self.sheet, 0, 0, 47, 20, 0, 0)
  if self.level == 0 then piece(self, self.sheet, 48, 0, 6, 20, 22, 0)
  elseif self.level == 1 then piece(self, self.sheet, 54, 0, 3, 20, 29, 0) end
  -- A town that hasn't been visited isn't on the map yet.
  for _, town in ipairs(self.towns) do
    if not self.player.flags[tostring(town.flag)] and (self.level == 2 or town.east <= 21 or town.map == plateau) then
      piece(self, self.sheet, town.u, town.v, town.cols, town.rows, town.x, town.y)
    end
  end
  if not hidden(self, sinjoh) then piece(self, self.sheet, 55, 20, 3, 4, 19, 1) end
  if not hidden(self, ship) then piece(self, self.sheet, 55, 24, 3, 3, 24, 15) end
  local chosen = self:place()
  if not chosen then return end
  g.setColor(1, 1, 1, 10/16)
  for _, place in ipairs(self.places) do
    if place.map == chosen.map and place.cols > 0 then
      local out = place.cols*place.rows >= 9 and 1 or 0
      piece(self, self.lit, place.u, place.v, place.cols, place.rows, place.x-out, place.y-out)
    end
  end
  g.setColor(1, 1, 1)
end

function GearMap:draw()
  if not self.sheet then load(self) end
  local g = love.graphics
  local move, turn = self.move, self.turn
  local size = 8*self.zoom
  local done = move and (2-move.left)*size/2 or 0
  -- From the old view to the new one, the squares go straight there.
  local part = turn and turn.left/4 or 0
  local scale = self.zoom + (turn and (turn.from.zoom-self.zoom)*part or 0)
  local function at(x, y, dx, dy)
    local px, py = self:point(x, y, dx, dy)
    if move then px, py = px-move.u*done, py-move.v*done end
    if turn then
      local ox, oy = GearMap.point(turn.from, x, y, dx, dy)
      px, py = floor(px+(ox-px)*part), floor(py+(oy-py)*part)
    end
    return px, py
  end
  g.setColor(0, 0, 0)
  g.rectangle("fill", 0, 0, 256, 160)
  g.setColor(1, 1, 1)
  local sx, sy, sw, sh = g.getScissor()
  local ax, ay = g.transformPoint(8, 8)
  local bx, by = g.transformPoint(200, 152)
  g.setScissor(ax, ay, bx-ax, by-ay)
  g.push()
  local ox, oy = at(self.x, self.y)
  g.translate(ox-(self.x*8+4)*scale, oy-(self.y*8+4)*scale)
  g.scale(scale)
  land(self)
  g.pop()
  local function sprite(id, x, y, tick)
    local frame = Animation.frame(self.moves, id, tick)
    self.cells[frame.cell_id](x+frame.translate_x, y+frame.translate_y)
  end
  Marks.drawSigns(self, at)
  for i = #self.roamers, 1, -1 do
    local roamer = self.roamers[i]
    local x, y = at(roamer.place.x, roamer.place.y, roamer.place.dx, roamer.place.dy)
    sprite(2, x, y, roamer.id)
  end
  local x, y = at(self.home.x, self.home.y)
  sprite(1, x, y, self.player.sprite == Actors.female and 1 or 0)
  if self.gear.tuning then
    -- It is on its way, or stands still while the map goes past.
    if move then ox, oy = ox-(move.x+move.u)*(size-done), oy-(move.y+move.v)*(size-done) end
    g.push()
    g.translate(ox, oy)
    g.scale(scale)
    sprite(0, 0, 0, 2*self.tick)
    g.pop()
  end
  if sx then g.setScissor(sx, sy, sw, sh) else g.setScissor() end
  piece(self, self.frame, 0, 0, 32, 20, 0, 0)
  -- PokegearMap_SetButtonState: whether marks can go there, and the size.
  piece(self, self.frame, 6*(self.marks and 1 or Marks.allowed(self:place()) and 0 or 2), 21, 6, 7, 26, 2)
  piece(self, self.frame, 18+6*(self.zoom-1), 21, 6, 9, 26, 11)
end

-- The upper screen, below the clock.
local function panel(self)
  local gear, c = self.gear, self.colors
  local style = {color=c[17], shadow=c[18]}
  local place = self:place()
  if place then
    local picture = max(0, place.picture-1)
    piece(self, self.photos, picture%4*7, floor(picture/4)*7, 7, 7, 24, 11)
  end
  piece(self, self.panel, 0, 7, 32, 17, 0, 7)
  piece(self, self.panel, place and place.picture > 0 and 8 or 0, 0, 8, 7, 23, 11)
  local y = self.y-2
  local johto = self.x <= 21 or self.x == 25 and y == 8
  gear.font:draw(gear.text:message(bank, johto and 1 or 0), 10, 68, style)
  if not place then return end
  gear.font:draw(self:name(), 24, 96, style)
  gear.font:draw(gear.text:message(bank, place.text, nil, true) or "", 8, 112, style)
  if self:wanted(place.map) then self.battle(16, 104) end
  Marks.drawPanel(self, place, c)
end
function GearMap:drawPanel()
  if not self.sheet then load(self) end
  local g, marks = love.graphics, self.marks
  if not marks then return panel(self) end
  -- It sinks out of the screen while the marks are chosen.
  if marks.sunk < 128 then
    g.push("all")
    local ax, ay = g.transformPoint(0, marks.sunk > 0 and 64 or 0)
    local bx, by = g.transformPoint(256, 192)
    g.intersectScissor(ax, ay, bx-ax, by-ay)
    g.translate(0, marks.sunk)
    panel(self)
    g.pop()
  end
  if marks.both then marks:shade() end
end

return GearMap
