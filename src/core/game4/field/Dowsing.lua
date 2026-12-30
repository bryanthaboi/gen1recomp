-- The Dowsing Machine (field/dowsing_mchn.c). It takes the place of the menu
-- on the touch screen, and the player walks on with it. While the stylus
-- rests in the circle four needles turn to the nearest hidden item.
-- With one screen it covers the field until it is put away. A pad moves a
-- point in the circle, and A is the stylus. With two screens the item's
-- button gives the pad to the machine in the same way.
local Art = require("src.core.game4.UiArt")
local Font = require("src.core.game4.Font")
local Input = require("src.core.Input")
local Movement = require("src.core.game4.field.Movement")
local Preferences = require("src.core.game4.Preferences")
local Sound = require("src.core.game4.field.Sound")
local Dowsing = {item=471}
Dowsing.__index = Dowsing
local floor, abs, min, max = math.floor, math.abs, math.min, math.max
local path = "a/2/5/1"
local beep = 2365
local cx, cy = 84, 100
-- By how near the item is, 0 for none and 4 for within 8 tiles: how far the
-- signal rises and how fast, how bright the tiles get, and in how many parts
-- a needle turns.
local caps, gains, glow, parts = {[0]=49,79,109,129,159}, {[0]=1,2,2,2,4}, {[0]=29,39,49,49}, {[0]=6,4,3,2,3}
-- What of the 15x15 tiles is outside the circle, on the left half of a row.
local cut = {[0]=5,3,2,1,1,0,0,0,0,0,1,1,2,3,5}
local function outside(x, y) return min(x, 14-x) < cut[y] end

function Dowsing.new(game)
  local self = setmetatable({game=game, cart=game.cart, audio=game.audio, time=0, signal=0, level=0,
    needles={{},{},{},{}}, grid={}, steps=0, beepAt=0, overField=true, tick=0,
    px=cx, py=cy, seen={map=game.player.map, x=game.player.x, z=game.player.z}}, Dowsing)
  for i = 1, 4 do self.needles[i].shown = 0 end
  for i = 0, 224 do self.grid[i] = 0 end
  return self
end

-- From the Bag and from its button. Nothing happens if it is out already,
-- except that the pad goes to it.
function Dowsing.start(game)
  local self = game.dowsing
  if not self then
    self = Dowsing.new(game)
    game.dowsing = self
    if game.dualScreen then
      -- The menu goes dark first.
      self.shade = {tick=0}
      game.menu, game.fieldPanel = nil, nil
      return
    end
  end
  self.pad = true
  game.menu, game.fieldPanel = self, true
end

local function silence(self)
  if self.audio and self.audio.stopEffect then self.audio:stopEffect(beep) end
end

function Dowsing:close(now)
  local game = self.game
  silence(self)
  if game.menu == self then game.menu, game.fieldPanel = nil, nil end
  self.pad = nil
  if now or not game.dualScreen then game.dowsing = nil
  elseif not self.shade then self.shade = {tick=0, out=true} end
end

-- Gives the pad back to the player, who goes on with the machine out.
local function letGo(self)
  local game = self.game
  if not game.dualScreen then return self:close() end
  self.pad, game.menu, game.fieldPanel = nil, nil, nil
end

-- Hidden items of this map up to 17 tiles away, nearest first by steps
-- (AllocAndFetchNearbyHiddenItems). Returns where it is from the player.
function Dowsing.nearest(game)
  local p = game.player
  local best, dx, dz
  for _, ev in ipairs(game.events:mapData(p.map).background) do
    if ev.kind == 2 and not p.flags[tostring(ev.id-7200)] then
      local x, z = ev.x-p.x, ev.z-p.z
      if abs(x) <= 17 and abs(z) <= 17 and (not best or abs(x)+abs(z) < best) then best, dx, dz = abs(x)+abs(z), x, z end
    end
  end
  return dx, dz
end

-- Whole degrees from the right and clockwise, as the original counts them.
local function degrees(x, y) return floor(math.deg(math.atan2(y, x)) % 360) end
-- It does so in unsigned words, so a sum below zero jumps before the division.
local function share(sum, n) return floor(sum % 2^32 / n) end

local function aim(self, _x, _y)
  local touch = degrees(self.x-cx, self.y-cy)
  local dx, dz = Dowsing.nearest(self.game)
  self.dx, self.dz = dx, dz
  if not dx then return 0, {touch, touch+300, touch+120, touch+216} end
  local item, far = degrees(dx, dz), max(abs(dx), abs(dz))
  if far <= 8 then
    local x, y = dx*8+cx-self.x, dz*8+cy-self.y
    return 4, {degrees(x, y), degrees(x+10, y+12), degrees(x-12, y-4), degrees(x-8, y-8)}
  elseif far <= 12 then
    return 3, {share(touch+item, 3), share(item+60+touch, 2), share(item-72+touch, 2), share(touch+90+item+45, 2)}
  elseif far <= 17 then
    return 2, {share(item+touch*2, 3), share(item+135+(touch+30)*2, 3), share(item-120+(touch-36)*2, 3),
      share(item+60+(touch+90)*2, 3)}
  end
end

local function turn(self, needle)
  if self.level == 4 then needle.next = floor((needle.shown+needle.target*2)/3)
  else
    local n = parts[self.level]
    needle.next = floor((needle.target+needle.shown*(n-1))/n)
  end
end

local function search(self)
  local targets
  self.level, targets = aim(self)
  self.steps = parts[self.level]
  for i, needle in ipairs(self.needles) do
    needle.target = targets[i]
    if not self.ready then needle.shown, needle.next = targets[i], targets[i]
    else
      needle.target, needle.shown = needle.target%360, needle.shown%360
      if abs(needle.target-needle.shown) >= 180 then
        if needle.target > needle.shown then needle.shown = needle.shown+360 else needle.target = needle.target+360 end
      end
      turn(self, needle)
    end
  end
  if not self.ready then self.ready, self.steps = true, 1 end
end

local function light(self, on)
  local tx, ty
  if on then tx, ty = floor(self.x/8)-3, floor(self.y/8)-5 end
  for y = 0, 14 do
    for x = 0, 14 do
      if not outside(x, y) then
        local at = y*15+x
        local had = self.grid[at]
        if on and abs(tx-x) <= 3 and abs(ty-y) <= 3 and abs(tx-x)+abs(ty-y) <= 4 then
          local goal = glow[self.level]
          if self.level == 4 then
            goal = max(5, min(16, 16-(abs(self.dx+7-x)+abs(self.dz+7-y))))*10-1
          end
          self.grid[at] = min(goal, had+10)
        else self.grid[at] = max(0, had-2) end
      end
    end
  end
end

local function look(self)
  self.signal = min(self.signal, caps[self.level])
  return floor(self.signal/10)%2, floor(self.signal/20)
end

-- Every 11 updates, higher the better the signal is.
local function sound(self)
  local blink, bank = look(self)
  if self.beepAt == 0 then
    local units = (blink+2*bank)*64-960
    if self.level == 4 then
      units = units+(16-(abs(self.dx+7-floor(self.x/8)+3)+abs(self.dz+7-floor(self.y/8)+5)))*64
    end
    Sound.effect(self, beep, 2^(units/768))
  end
  self.beepAt = (self.beepAt+1)%11
end

local function within(x, y) return (x-cx)^2+(y-cy)^2 <= 72*72 end

local function stylus(self)
  local mouse = require("src.core.ds.Companion").mouse()
  if mouse and mouse.isDown and mouse.isDown(1) then
    local x, y = mouse.getPosition()
    x, y = Preferences.touch(x, y, self.game.dualScreen)
    if x then return floor(x/2), floor(y/2) end
  end
end

local function busy(game)
  return game.dialog or game.fade or game.unlock or game.events and game.events.thread
end

-- One update of the field, thirty a second.
local function advance(self)
  local game, on = self.game, nil
  self.tick = self.tick+1
  local shade = self.shade
  if shade then
    shade.tick = shade.tick+1
    if shade.tick >= 5 then
      self.shade = nil
      if shade.out then game.dowsing = nil end
    end
  end
  if self.pad then
    local dx = (Input:isDown("right") and 1 or 0)-(Input:isDown("left") and 1 or 0)
    local dy = (Input:isDown("down") and 1 or 0)-(Input:isDown("up") and 1 or 0)
    if within(self.px+dx*2, self.py+dy*2) then self.px, self.py = self.px+dx*2, self.py+dy*2 end
    -- A still down from the menu before this doesn't count.
    if not Input:isDown("a") then self.free = true
    elseif self.free then on, self.x, self.y = true, self.px, self.py end
  end
  if not on and self.active then
    local x, y = stylus(self)
    if x and within(x, y) then on, self.x, self.y, self.px, self.py = true, x, y, x, y end
  end
  if on and not busy(game) then
    search(self)
    self.signal = min(self.signal+gains[self.level], caps[self.level])
    light(self, true)
    sound(self)
  else
    if self.signal > 0 then self.signal = self.signal-1 end
    light(self)
    self.ready, self.active, self.beepAt = nil, nil, 0
    silence(self)
  end
  if self.steps > 0 then
    self.steps = self.steps-1
    for _, needle in ipairs(self.needles) do
      if self.steps == 0 then needle.shown = needle.target
      else
        needle.shown = needle.next
        turn(self, needle)
      end
    end
  end
end

-- Whatever leaves the field or puts something else on the touch screen ends it.
local function gone(self)
  local game, p, seen = self.game, self.game.player, self.seen
  if not p or game.battle or game.pc or game.namingScreen or game.prompt or game.list or game.choice or game.title
    or game.menu and game.menu ~= self or game.motion and game.motion.dest and game.motion.dest.warp then return true end
  local far = seen.map ~= p.map and abs(seen.x-p.x)+abs(seen.z-p.z) > 2
  seen.map, seen.x, seen.z = p.map, p.x, p.z
  return far
end

function Dowsing:update(dt)
  -- As the menu it would run twice.
  if self.ran == self.game.time then return end
  self.ran = self.game.time
  if gone(self) then return self:close(true) end
  self.time = self.time+dt*Movement.rate
  while self.time+1e-6 >= 1 and self.game.dowsing == self do
    self.time = self.time-1
    advance(self)
  end
end

-- ------- input
function Dowsing:keypressed(key)
  if key == "x" or key == "escape" or key == "backspace" then
    Sound.effect(self, Sound.cancel)
    letGo(self)
  end
end

-- True when the touch was meant for the machine. The two other buttons do
-- what they do in the menu.
function Dowsing:touch(x, y)
  if within(x, y) then
    self.active = true
    return true
  elseif x >= 192 and y >= 8 and y <= 39 then
    self.pressed = self.tick
    self:close()
    return true
  end
end
function Dowsing:mousepressed(x, y) self:touch(x/2, y/2) end

-- ------- pictures
local white = {color={1,1,1}, shadow={0.42,0.42,0.42}}
local function build(self)
  local cart = self.cart
  local tiles, screen = Art.member(cart, path, 2), Art.member(cart, path, 3)
  local art = {back=Art.screen(cart, path, tiles, 1, screen), front=Art.screen(cart, path, tiles, 0, screen),
    under=Art.tiles(cart, path, tiles, screen, 1, 1, {first=0, opaque=true}), font=Font.new(cart, 4), cells={}, needles={}}
  -- Seventeen looks of a tile: dark, then brighter and brighter.
  art.tiles = {[-1]=Art.tiles(cart, path, tiles, screen, 1, 1, {first=1, palette=1})}
  for i = 0, 15 do
    art.tiles[i] = Art.tiles(cart, path, tiles, screen, 1, 1, {first=0x6D+i, palette=i == 0 and 3 or 2})
  end
  for blink = 0, 1 do
    for bank = 1, 8 do art.needles[blink*10+bank] = Art.cell(cart, path, 4, 5, blink, 7, bank) end
  end
  for _, i in ipairs({2, 3, 4, 5, 6, 12}) do art.cells[i] = Art.cell(cart, "a/0/1/4", 70, 68, i, 7) end
  return art
end

-- label is what A does now, or nil on one screen, where the field is covered.
function Dowsing:draw(label)
  local g, game = love.graphics, self.game
  local art = self.art
  if not art then
    art = build(self)
    self.art = art
  end
  if type(label) ~= "string" then label = nil end
  g.setColor(1, 1, 1)
  g.draw(art.under, 0, 0, 0, 32, 24)
  g.draw(art.back)
  for y = 0, 14 do
    for x = 0, 14 do
      if not outside(x, y) then
        local at = self.grid[y*15+x]
        g.draw(art.tiles[at == 0 and -1 or floor(at/10)], (x+3)*8, (y+5)*8)
      end
    end
  end
  if self.signal > 0 then
    local blink, bank = look(self)
    for _, needle in ipairs(self.needles) do
      local a = math.rad(needle.shown)
      g.push()
      g.translate(floor(cx+68*math.cos(a)), floor(cy+68*math.sin(a)))
      g.rotate(a)
      art.needles[blink*10+bank+1](0, 0)
      g.pop()
    end
  end
  g.draw(art.front)
  if self.pad then
    g.setColor(0, 0, 0)
    g.rectangle("fill", self.px-4, self.py-1, 9, 3)
    g.rectangle("fill", self.px-1, self.py-4, 3, 9)
    g.setColor(1, 1, 1)
    g.rectangle("fill", self.px-3, self.py, 7, 1)
    g.rectangle("fill", self.px, self.py-3, 1, 7)
  end
  if label then
    art.cells[6](168, 144)
    art.font:draw(label, 192, 160, white)
    local p = game.player
    if p.shoes and not require("src.core.game4.field.Travel").riding(p) and not busy(game) then
      art.cells[p.run and 5 or 4](184, 86)
      if not p.run then art.cells[12](210, 94) end
    end
  end
  if not busy(game) then
    art.cells[2](200, 8)
    art.font:draw(game.dialogue:message(196, 21), 208, 16, white)
  end
end

-- How dark the touch screen is while the two take turns, and whose it is.
function Dowsing:veil()
  local shade = self.shade
  if not shade then return true, 0 end
  local mine = shade.tick >= 2
  if shade.out then mine = not mine end
  return mine, ({[0]=0.5,1,1,0.5,0})[shade.tick] or 0
end

return Dowsing
