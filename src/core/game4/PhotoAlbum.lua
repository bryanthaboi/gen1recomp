-- Photos: Cameron's camera, the album in the PC and the look at one picture.
-- A photo is no image. It holds the place, the time and who stood there, and
-- the scene is built again each time. Reference: pokeheartgold's photo_album.c,
-- field_take_photo.c, view_photo.c and photo_album_app.c.
local Actors = require("src.core.game4.Actors")
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Costume = require("src.core.game4.field.ops.Costume")
local Grass = require("src.core.game4.field.Grass")
local Ground = require("src.core.game4.field.Ground")
local Maps = require("src.core.game4.Maps")
local Profile = require("src.core.game4.Profile")
local Roster = require("src.core.game4.battle.Roster")
local Screen = require("src.core.game4.mail.Screen")
local Shiny = require("src.core.game4.battle.Shiny")
local Travel = require("src.core.game4.field.Travel")
local World = require("src.core.game4.World")
local PhotoAlbum = {capacity=36}
local g = love and love.graphics
local floor = math.floor
local inside = Screen.inside
local path = "a/1/7/1"
local PAGE, EXIT = 12, 12
local turning, shutter = 2336, 2335

function PhotoAlbum.photos(p) return Profile.get(p, "photos") end
function PhotoAlbum.count(p) return #PhotoAlbum.photos(p) end
function PhotoAlbum.full(p) return PhotoAlbum.count(p) >= PhotoAlbum.capacity end

-- ------- taking down what is in front of the camera
local function stamp(photo)
  local now = os.date("*t")
  photo.year, photo.month, photo.day, photo.hour, photo.min = now.year, now.month, now.day, now.hour, now.min
end

local function portrait(p, mon)
  -- An Egg keeps its place, but nobody stands there.
  if mon.egg then return {species=0} end
  return {species=mon.species, form=mon.form or 0, shiny=Shiny.of(p, mon), gender=mon.gender}
end

-- a/2/5/4 has 93 places. One with a person has only the first Pokémon that can
-- fight, otherwise the whole party comes.
function PhotoAlbum.record(game, id)
  local p, r = game.player, Binary.reader(game.cart:member("a/2/5/4", id))
  local lead = p.party[Roster.first(p) or 1]
  local photo = {map=r.u16(0), icon=r.u16(2), x=r.u16(4), z=r.u16(6), subject=r.u16(10),
    hide={r.u16(12), r.u16(14)}, state=Costume.worn(p) and 3 or Travel.state(p), mons={},
    nick=lead and (lead.nickname or game.dialogue:message(237, lead.species)) or ""}
  stamp(photo)
  if photo.subject > 0 then photo.mons[1] = lead and portrait(p, lead)
  else for i, mon in ipairs(p.party) do photo.mons[i] = portrait(p, mon) end end
  return photo
end

-- Where it was, who was on it and when, as printed below it.
function PhotoAlbum.caption(text, p, photo)
  local count = 0
  for _, mon in ipairs(photo.mons or {}) do if mon.species > 0 then count = count + 1 end end
  local row = Maps.all[photo.map]
  return text:message(0, count > 1 and 11 or 10, {p.name, row and text:message(279, row.section) or "",
    photo.nick or "", ("%04d"):format(photo.year or 2000), ("%02d"):format(photo.month or 1),
    ("%02d"):format(photo.day or 1)}, true)
end

-- ------- the scene
-- sCameraParam. It also looks past the player, one tile to the right and
-- three away.
local beside = 16.3125
Maps.cameras.photo = {angle=0xEE00, inv=1/666.922119, near=150, fov=0x230, z=-47, far=900}

-- PLAYER_STATE_* on foot, on the Bicycle, on the water and in the costume.
local looks = {[0]={0,97}, {21,98}, {178,179}, {258,259}}
local together = {{2,0}, {1,-1}, {-1,-1}, {3,-1}, {0,-2}, {2,-2}}
local withPerson = {{1,-1}}

-- Everyone looks into the camera, two units lower than on the field.
function PhotoAlbum.cast(p, photo)
  local function stand(sprite, dx, dz, shiny)
    return {sprite=sprite, x=photo.x + dx, z=photo.z + dz, dir="down", frame=0, drop=2, shiny=shiny}
  end
  local look = looks[photo.state or 0] or looks[0]
  local cast = {stand(look[p.sprite == Actors.female and 2 or 1], 0, 0)}
  local person = (photo.subject or 0) > 0
  if person then cast[2] = stand(photo.subject, 2, 0) end
  for i, mon in ipairs(photo.mons or {}) do
    local at, sprite = (person and withPerson or together)[i], Actors.follower(mon.species, mon.form or 0)
    if at and sprite then cast[#cast+1] = stand(sprite, at[1], at[2], mon.shiny) end
  end
  return cast
end

-- The map as after a warp: a gym's puzzle isn't begun, and no script has put
-- anybody or anything anywhere. Only those in the photo are drawn at all.
local puzzles = {azaleaGym=true, ecruteakGym=true, blackthornGym=true, liftUp=true}
local function stage(world, photo)
  local player = world.player
  local here = setmetatable({}, {__index=World})
  for _, key in ipairs({"cart","random","matrices","permissions","encounters","terrain"}) do here[key] = world[key] end
  here.events = {}
  here.player = setmetatable({map=photo.map, x=photo.x, z=photo.z, dir="down"},
    {__index=function(_, key) if not puzzles[key] then return player[key] end end})
  here.quake = {x=beside, y=0}
  function here.objects() return {} end
  function here.camera() return "photo" end
  return here
end

-- What Scene needs to know besides: the time of the photo, and the models that
-- would be in the way.
local function set(game, photo)
  local world, hide = stage(game.world, photo), {}
  for _, id in ipairs(photo.hide or {}) do if id > 0 then hide[id] = true end end
  local hour = photo.hour or 12
  return {photo=photo, world=world, grass=Grass.new(game.cart, world), ground=Ground.new(game.cart, world),
    cast=PhotoAlbum.cast(game.player, photo),
    hour=hour, seconds=(hour*60 + (photo.min or 0)) * 60, hide=hide}
end

-- Draws it on the whole of the screen that is chosen. small leaves the frame
-- around it free.
function PhotoAlbum.draw(game, taken, tick, small)
  local scene = game.scene
  if not (scene and scene.draw) then return end
  local world, grass, ground, zoom = scene.world, scene.grass, scene.ground, scene.zoom
  scene.world, scene.grass, scene.ground, scene.photo = taken.world, taken.grass, taken.ground, taken
  -- NNS_G3dGlbSetViewPort(4,3,252,188)
  scene.zoom = small and 249/256 or 1
  g.push("all")
  g.origin()
  scene:draw(taken.photo.map, taken.photo.x, taken.photo.z, taken.cast, tick / 30)
  g.pop()
  scene.world, scene.grass, scene.ground, scene.zoom, scene.photo = world, grass, ground, zoom, nil
  if small then
    g.setColor(0, 0, 0)
    g.rectangle("fill", 0, 0, 256, 3)
    g.rectangle("fill", 0, 189, 256, 3)
    g.rectangle("fill", 0, 0, 4, 192)
    g.rectangle("fill", 253, 0, 3, 192)
    g.setColor(1, 1, 1)
  end
end

local function music(game, map)
  if not game.audio then return end
  game.audio.override = nil
  game.audio:play(map)
end

-- ------- the camera
local Camera = Screen.class()
Camera.pace = 1

function Camera:run()
  local photo = self.photo
  music(self.game, photo.map)
  self.set, self.above = set(self.game, photo), true
  -- Everyone takes their place in the dark, one after the other.
  Screen.frames(7 * (photo.subject > 0 and 2 or #photo.mons))
  self:fade(false, 6)
  Screen.frames(31)
  self:effect(shutter)
  for i = 1, 6 do self.closing = i / 6; coroutine.yield() end
  stamp(photo)
  local photos = PhotoAlbum.photos(self.player)
  photos[#photos+1] = photo
  Screen.frames(1)
  for i = 5, 0, -1 do self.closing = i / 6; coroutine.yield() end
  Screen.frames(32)
  self:fade(true, 6)
end

function Camera:drawUpper()
  PhotoAlbum.draw(self.game, self.set, self.tick)
  g.setColor(1, 1, 1)
  g.draw(self:picture("finder", Art.screen, "a/2/6/1", 1, 2, 0))
  -- The shutter meets in the middle.
  local high = 96 * (self.closing or 0)
  g.setColor(0, 0, 0)
  g.rectangle("fill", 0, 0, 256, high)
  g.rectangle("fill", 0, 192 - high, 256, high)
  g.setColor(1, 1, 1)
end

-- The page of the touch lists, with nothing to choose.
function Camera:drawLower()
  g.draw(self:picture("below", Art.screen, "a/2/3/7", 1, 9, 0, {opaque=true}))
end

-- With a full album nothing happens at all, and the script goes on.
function PhotoAlbum.take(game, id, done)
  if PhotoAlbum.full(game.player) then return false end
  Screen.open(Camera, game, {photo=PhotoAlbum.record(game, id)}, done)
  return true
end

-- ------- the album
local Album = Screen.class()
Album.pace = 1 -- src/application/photo_album_app.c:1406
-- An open book: the first six are on its left page.
local slots = {[0]=0,1,6,7,2,3,8,9,4,5,10,11}
local places = {[0]=0,1,4,5,8,9,2,3,6,7,10,11}
local columns, rows = {[0]=32,80,136,184}, {[0]=12,52,92}

function Album:last() return math.max(0, math.ceil(#self.photos / PAGE) - 1) end

local function goTo(self, index)
  if #self.photos == 0 then self.page, self.x, self.y = 0, 3, 3 return end
  local place = places[index % PAGE]
  self.page, self.x, self.y = floor(index / PAGE), place % 4, floor(place / 4)
end

-- The leaf in the middle gets narrow, and wide again on the other side with
-- what is on its back.
local function turn(self, by)
  local from, to = self.page, self.page + by
  self:effect(turning)
  self.turned = by
  local side = by < 0 and "left" or "right"
  self[side] = to
  self.leaf = {side=side, page=from}
  for i = 5, 1, -1 do self.leaf.wide = i / 5; coroutine.yield() end
  self.leaf = {side=by < 0 and "right" or "left", page=to, wide=0.2}
  for i = 2, 4 do self.leaf.wide = i / 5; coroutine.yield() end
  self.leaf, self.left, self.right, self.turned, self.page = nil, nil, nil, nil, to
  coroutine.yield()
end

-- The number of the photo that a touch or the keys chose, or nil for EXIT.
-- Pages are turned on the way. While a photo is moved the cursor goes over the
-- edge.
local function choose(self)
  while true do
    coroutine.yield()
    local key, picked = self.key, nil
    if self.touch then
      self.game.stylus = true
      for i = 0, PAGE - 1 do
        if inside(self.touch, columns[i % 4], rows[floor(i / 4)], 40, 32) then
          picked, self.x, self.y = i, i % 4, floor(i / 4)
          self:effect(Screen.select)
        end
      end
      if inside(self.touch, 194, 162, 60, 26) then picked = EXIT
      elseif inside(self.touch, 8, 48, 16, 32) then if self.page > 0 then turn(self, -1) end
      elseif inside(self.touch, 232, 48, 16, 32) then if self.page < self:last() then turn(self, 1) end end
    elseif key then
      self.game.stylus = false
      if key == "z" then picked = self.y == 3 and EXIT or self.y * 4 + self.x
      elseif key == "x" then picked = EXIT
      elseif key == "up" or key == "down" then
        self.y = (self.y + (key == "up" and 3 or 1)) % 4
        self:effect(Screen.select)
      elseif (key == "left" or key == "right") and self.y < 3 then
        local by = key == "left" and -1 or 1
        if self.x + by >= 0 and self.x + by < 4 then
          self.x = self.x + by
          self:effect(Screen.select)
        elseif self.page + by >= 0 and self.page + by <= self:last() then
          if self.moving then self.x = (self.x + by) % 4 end
          turn(self, by)
        end
      end
    end
    if picked == EXIT then return end
    local index = picked and slots[picked] + self.page * PAGE
    if index and index < #self.photos then return index end
  end
end

-- ------- one photo
-- Back to the album, or on to the one before or after it.
local function look(self, index)
  self.set, self.tapped = set(self.game, self.photos[index+1]), nil
  music(self.game, self.photos[index+1].map)
  self.above = true
  self:fade(false, 6)
  local by
  repeat
    coroutine.yield()
    local key, touch, dual = self.key, self.touch, self.game.dualScreen
    if touch then
      self.game.stylus = true
      -- With one screen its buttons are out of sight. The edges of the
      -- picture turn to the next, and the middle closes it.
      if dual and inside(touch, 80, 24, 16, 32) or not dual and touch.x < 64 then by = -1
      elseif dual and inside(touch, 160, 24, 16, 32) or not dual and touch.x >= 192 then by = 1
      elseif not dual or inside(touch, 194, 162, 60, 26) then by = 0 end
    elseif key then
      self.game.stylus = false
      by = (key == "z" or key == "x") and 0 or key == "left" and -1 or key == "right" and 1 or nil
    end
    if by and (index + by < 0 or index + by >= #self.photos) then by = nil end
  until by
  self:effect(by == 0 and Screen.decide or Screen.select)
  self.tapped, self.since = by, self.tick
  Screen.frames(by == 0 and 8 or 2)
  self:fade(true, 6)
  self.set, self.above = nil, nil
  return index + by, by == 0
end

local function view(self, index)
  local over
  repeat index, over = look(self, index) until over
  if self.game.audio then Travel.music(self.game) end
  goTo(self, index)
end

-- ------- what to do with it
local function swap(self, a, b)
  local photos = self.photos
  photos[a+1], photos[b+1] = photos[b+1], photos[a+1]
  self.blank = {[a]=true, [b]=true}
  Screen.frames(16)
  self.blank = nil
  local start = self.tick
  self:type(self.text:message(0, 8), 19)
  Screen.frames(math.max(1, 31 - (self.tick - start)))
  self:effect(Screen.select)
end

local function move(self, index)
  self.moving, self.cursor = true, true
  self:show(self.text:message(0, 7), 19)
  local other = choose(self)
  self.marked, self.shown, self.moving = nil, nil, nil
  self.cursor = not other or other == index
  if other then
    self:effect(Screen.select)
    if other ~= index then swap(self, index, other) end
    return
  end
  self:effect(Screen.select)
  self:show(self.text:message(0, 5), 19)
  self.leaving = self.tick
  Screen.frames(8)
  self.leaving = nil
end

local function remove(self, index)
  self:show(self.text:message(0, 9), 19)
  if not self:ask(200, 128, true) then return end
  table.remove(self.photos, index + 1)
  if index >= #self.photos then goTo(self, #self.photos - 1) end
end

function Album:run()
  self.photos, self.game.stylus = PhotoAlbum.photos(self.player), false
  goTo(self, 0)
  local labels = {}
  for i = 1, 4 do labels[i] = self.text:message(0, i) end
  while true do
    self.cursor = true
    self:show(self.text:message(0, 5), 19)
    if self.dark > 0 then self:fade(false, 6) end
    local index = choose(self)
    if not index then
      self:effect(Screen.select)
      self.leaving = self.tick
      return self:fade(true, 6)
    end
    self.cursor, self.shown = nil, self.photos[index+1]
    self.marked = {index=index, x=self.x, y=self.y}
    local picked = self:menu(labels, 24, 11, 6)
    if picked == 1 then
      self:fade(true, 6)
      self.marked, self.shown = nil, nil
      view(self, index)
    elseif picked == 2 then remove(self, index)
    elseif picked == 3 then move(self, index) end
    self.marked, self.shown = nil, nil
  end
end

-- ------- drawing
local sprites = {path=path, tiles=1, cells=2, anims=3, colors=0}

local function ink(self, bank, fore, back)
  local colors = self:colors(path, 4)
  return {color=colors[bank*16 + fore], shadow=colors[bank*16 + back]}
end

-- 0 is a place without a photo, and the rest come in the order of the icons.
local function icon(self, id, x, y)
  g.draw(self:picture("icon" .. id, Art.tiles, path, 5, 4, 5, 5, {first=64 + 25*id}), x, y)
end

local function button(self)
  local label, font = self.text:message(0, 0), self:font(4)
  local since = self.tapped == 0 and self.since or self.leaving
  if since and self.tick - since < 8 then self:sprite(sprites, 9, 224, 176, self.tick - since)
  else self:sprite(sprites, 8, 224, 176) end
  font:draw(label, 192 + floor((64 - font:width(label)) / 2), 168, ink(self, 1, 1, 5))
end

local function drawPage(self, side, page)
  local first = side == "left" and 0 or 2
  for y = 0, 2 do
    for x = first, first + 1 do
      local index = slots[y*4 + x] + page * PAGE
      local photo = not (self.blank and self.blank[index]) and self.photos[index+1]
      icon(self, photo and (photo.icon or 0) + 1 or 0, 8 * (x*6 + 4 + floor(x / 2)), 8 * (y*5 + 1))
    end
  end
  local numbers = self:picture("leaf", Art.screen, path, 5, 7, 4, {height=208})
  self.quads = self.quads or {}
  local at = page * 2 + (first == 0 and 1 or 2)
  self.quads[at] = self.quads[at] or g.newQuad(at * 8, 192, 8, 16, 256, 208)
  g.draw(numbers, self.quads[at], first == 0 and 24 or 224, 120)
end

function Album:drawBook()
  g.draw(self:picture("book", Art.screen, path, 5, 6, 4, {opaque=true}))
  drawPage(self, "left", self.left or self.page)
  drawPage(self, "right", self.right or self.page)
  local leaf = self.leaf
  if not leaf then return end
  local left = leaf.side == "left" and 0 or 128
  local paper = self:picture("leaf", Art.screen, path, 5, 7, 4, {height=208})
  self.halves = self.halves or {[0]=g.newQuad(0, 0, 128, 192, 256, 208), [128]=g.newQuad(128, 0, 128, 192, 256, 208)}
  g.push()
  g.translate(128, 0)
  g.scale(leaf.wide, 1)
  g.translate(-128, 0)
  g.draw(paper, self.halves[left], left, 0)
  drawPage(self, leaf.side, leaf.page)
  g.pop()
end

local function drawCaption(self, photo, x, y, paper)
  self:font(0):draw(PhotoAlbum.caption(self.text, self.player, photo), x, y, paper or ink(self, 10, 3, 2))
end

function Album:drawUpper()
  if self.set then return PhotoAlbum.draw(self.game, self.set, self.tick, true) end
  g.draw(self:picture("above", Art.screen, path, 9, 10, 4, {opaque=true}))
  if self.shown then
    icon(self, (self.shown.icon or 0) + 1, 108, 64)
    drawCaption(self, self.shown, 8, 120)
  end
end

local function arrows(self, y, left, right, back, on, tapped)
  self:sprite(sprites, tapped == -1 and 1 or back and 0 or 2, left, y)
  self:sprite(sprites, tapped == 1 and 4 or on and 3 or 5, right, y)
end

function Album:drawLower()
  if self.set then
    local index = 0
    for i, photo in ipairs(self.photos) do if photo == self.set.photo then index = i end end
    g.draw(self:picture("desk", Art.screen, path, 11, 12, 4, {opaque=true}))
    icon(self, (self.set.photo.icon or 0) + 1, 108, 16)
    drawCaption(self, self.set.photo, 8, 64)
    arrows(self, 40, 88, 168, index > 1, index < #self.photos, self.tapped)
    return button(self)
  end
  self:drawBook()
  arrows(self, 64, 16, 240, self.page > 0, self.page < self:last(), self.turned)
  if self.marked and not self.leaf and floor(self.marked.index / PAGE) == self.page then
    self:sprite(sprites, 7, self.marked.x*48 + 28 + floor(self.marked.x / 2)*8, self.marked.y*40 + 8)
  end
  if self.cursor and not self.leaf then
    local exit = self.y == 3
    self:sprite(sprites, 6, exit and 192 or self.x*48 + 28 + floor(self.x / 2)*8, exit and 160 or self.y*40 + 8,
      0, exit and 1 or 0)
  end
  button(self)
  -- One screen has no other place to say where the photo was taken.
  if self.shown and not self.game.dualScreen and not self.moving then
    local top = self.marked and self.marked.y == 0 and 68 or 0
    g.setColor(1, 1, 1)
    g.rectangle("fill", 4, top, 232, 68)
    g.setColor(0.35, 0.35, 0.35)
    g.rectangle("line", 4.5, top + 0.5, 231, 67)
    g.setColor(1, 1, 1)
    drawCaption(self, self.shown, 10, top + 2)
  end
  self:drawMessage(4)
  self:drawMenu()
  self:drawPrompt()
end

function PhotoAlbum.open(game, done) return Screen.open(Album, game, {}, done) end

return PhotoAlbum
