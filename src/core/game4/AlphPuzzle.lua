-- The stone panels of the Ruins of Alph (alph_puzzle.c). Sixteen tiles lie on
-- a board of six by six squares without its corners, and belong into the four
-- by four in the middle, all upright. The board is on the lower screen, a
-- picture and a hint on the upper one.
--
-- The original only knows the stylus: a tap turns a tile, holding it carries
-- it. For keys there is a cursor besides: A takes a tile up and puts it down,
-- which turns it if it hasn't moved, and B drops it where it was.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Dialogue = require("src.core.game4.Dialogue")
local Font = require("src.core.game4.Font")
local Hud = require("src.core.game4.Hud")
local Movement = require("src.core.game4.field.Movement")
local Preferences = require("src.core.game4.Preferences")
local Sound = require("src.core.game4.field.Sound")
local Unown = require("src.core.game4.Unown")
local Widgets = require("src.core.game4.battle.Widgets")
local AlphPuzzle = {}
AlphPuzzle.__index = AlphPuzzle
local g = love and love.graphics
local floor, max, min = math.floor, math.max, math.min
local path, bank = "a/1/7/2", 2
local tables = {[0]="alph.kabuto", "alph.aerodactyl", "alph.omanyte", "alph.hooh"}
local pick, turn, back, solved, answer = 2331, 2332, 1514, 2333, 1508
local steps = {up={0,-1}, down={0,1}, left={-1,0}, right={1,0}}
-- Letters a second for the three text speeds, as in Game4.
local speeds = {[0]=20, 40, 60}

-- A byte for each square: tile number, quarter turns and whether it is stuck.
-- Ho-Oh's table has one number twice. The later square counts.
local function tiles(cart, puzzle)
  local data, list = cart:table(tables[puzzle]), {}
  for i = 0, 35 do
    local b = data:byte(i+1)
    local n = b % 32
    if n >= 1 and n <= 16 then
      list[n] = {x=i%6, y=floor(i/6), turns=floor(b/32)%4, stuck=b>=128}
    end
  end
  return list
end

local function corner(x, y) return (x == 0 or x == 5) and (y == 0 or y == 5) end

-- onDone gets whether the panel was completed. The flag is set by then.
function AlphPuzzle.new(game, puzzle, onDone)
  return setmetatable({game=game, cart=game.cart, audio=game.audio, puzzle=puzzle, onDone=onDone,
    text=Dialogue.new(game.cart), font=Font.new(game.cart, 4), tiles=tiles(game.cart, puzzle),
    time=0, fade={tick=0},
    -- With one screen the upper picture comes first.
    hint=not game.dualScreen or nil}, AlphPuzzle)
end

function AlphPuzzle:complete()
  for i, t in ipairs(self.tiles) do
    if t.turns ~= 0 or t.x ~= (i-1)%4 + 1 or t.y ~= floor((i-1)/4) + 1 then return false end
  end
  return true
end

local function at(self, x, y, except)
  for i, t in ipairs(self.tiles) do
    if i ~= except and t.x == x and t.y == y then return i, t end
  end
end

-- Where a tile let go of here would come to lie, or 0,0 for back where it was.
local function landing(self, px, py)
  local x, y = floor((px - 32) / 32), floor(py / 32)
  if corner(x, y) or at(self, x, y, self.held.index) then return 0, 0 end
  return x, y
end

local function lift(self, i, by)
  local t = self.tiles[i]
  self.held = {index=i, tile=t, ticks=0, by=by, x=t.x*32 + 48, y=t.y*32 + 16}
  Sound.effect(self, pick)
end

local function carry(self, px, py)
  local held = self.held
  held.x, held.y = max(48, min(208, px)), max(16, min(176, py))
  held.toX, held.toY = landing(self, held.x, held.y)
end

local function settle(self)
  self.held = nil
  if self:complete() then
    self.clear = {tick=-1}
    Sound.effect(self, solved)
  end
end

local function drop(self)
  local held = self.held
  local x, y = held.toX, held.toY
  if x == 0 and y == 0 then Sound.effect(self, back)
  else
    Sound.effect(self, pick)
    held.tile.x, held.tile.y = x, y
  end
  settle(self)
end

local function rotate(self)
  self.held.toX, self.held.toY = nil, nil
  self.held.turning = 0
  Sound.effect(self, turn)
end

local function quit(self)
  Sound.effect(self, Sound.select)
  self.quit = {tick=0}
end

local function pointer(self)
  local mouse = love and love.mouse
  if not (mouse and mouse.isDown(1)) then return end
  local x, y = mouse.getPosition()
  x, y = Preferences.touch(x, y, self.game.dualScreen)
  -- Off the picture, the tile stays where it was last.
  if not x then return self.held.x, self.held.y end
  return floor(x / 2), floor(y / 2)
end

-- One update of the original, thirty a second.
local function advance(self)
  local fade = self.fade
  if fade then
    fade.tick = fade.tick + 1
    if fade.tick < 6 then return end
    if fade.out then return self.onDone(self.done == true) end
    self.fade = nil
    return
  end
  local clear, held, ask = self.clear, self.held, self.quit
  if clear then
    -- Brighter for sixteen updates, and back.
    clear.tick = clear.tick + 1
    if clear.tick > 32 then
      self.done, self.fade = true, {out=true, tick=0}
      Unown.solve(self.game.player, self.puzzle)
    end
  elseif held and held.turning then
    held.turning = held.turning + 1
    if held.turning > 8 then
      held.tile.turns = (held.tile.turns + 1) % 4
      settle(self)
    end
  elseif held and held.by == "touch" then
    local x, y = pointer(self)
    if not x then
      if held.toX then return drop(self) end
      return rotate(self)
    end
    held.ticks = held.ticks + 1
    if held.ticks == 3 then held.toX, held.toY = held.tile.x, held.tile.y
    elseif held.ticks > 3 then carry(self, x, y) end
  elseif ask then
    ask.tick = ask.tick + 1
    if ask.flash then
      ask.flash = ask.flash + 1
      if ask.flash > 8 then
        self.quit = nil
        if not ask.no then self.fade = {out=true, tick=0} end
      end
    -- The button blinks first. Then the question is written.
    elseif not ask.words then
      if ask.tick >= 8 then ask.words, ask.shown = self.text:message(bank, 5), 0 end
    elseif ask.no == nil then
      ask.shown = ask.shown + speeds[self.game.player.settings[1]] / Movement.rate
      if ask.shown >= #ask.words then ask.no = true end
    end
  end
end

function AlphPuzzle:update(dt)
  self.time = self.time + dt * Movement.rate
  while self.time + 1e-6 >= 1 do
    self.time = self.time - 1
    advance(self)
    if self.game.menu ~= self then return end
  end
end

local function decide(self, no)
  local ask = self.quit
  ask.no, ask.flash = no, 0
  Sound.effect(self, answer)
end

-- The cursor of the keys. The square under the QUIT button stands for it.
local function move(self, dir)
  local d, cursor, held = steps[dir], self.cursor, self.held
  local x, y = cursor.x + d[1], cursor.y + d[2]
  if x < 0 or x > 5 or y < 0 or y > 5 or corner(x, y) and (held or x ~= 5 or y ~= 5) then return end
  cursor.x, cursor.y = x, y
  Sound.effect(self, Sound.select)
  if held then
    held.moved = true
    carry(self, x*32 + 48, y*32 + 16)
  end
end

function AlphPuzzle:keypressed(key)
  if key == "escape" or key == "backspace" then key = "x" elseif key == "return" or key == "space" then key = "z"
  elseif key == "tab" then key = "select" end
  local ask, held = self.quit, self.held
  if self.fade or self.clear then return end
  if self.hint and not self.game.dualScreen then
    self.hint = nil
    return Sound.effect(self, Sound.select)
  end
  if ask then
    if ask.flash then return end
    if ask.no == nil then
      -- A or B writes the rest at once.
      if ask.words and (key == "z" or key == "x") then ask.shown = #ask.words end
    elseif key == "z" then decide(self, ask.no)
    elseif key == "x" then decide(self, true)
    elseif key == "up" or key == "down" then
      ask.no = not ask.no
      Sound.effect(self, Sound.select)
    end
    return
  end
  if held and (held.by == "touch" or held.turning) then return end
  if key == "select" then
    if not held and not self.game.dualScreen then
      self.hint = true
      Sound.effect(self, Sound.select)
    end
  elseif steps[key] or key == "z" and not self.cursor then
    if not self.cursor then self.cursor = {x=1, y=1}; return Sound.effect(self, Sound.select) end
    move(self, key)
  elseif key == "x" then
    if held then held.toX, held.toY = 0, 0; return drop(self) end
    quit(self)
  elseif key == "z" then
    local cursor = self.cursor
    if held then
      if held.moved then return drop(self) end
      return rotate(self)
    end
    if cursor.x == 5 and cursor.y == 5 then return quit(self) end
    local i, t = at(self, cursor.x, cursor.y)
    if i and not t.stuck then
      lift(self, i, "keys")
      held = self.held
      held.toX, held.toY = t.x, t.y
    end
  end
end

function AlphPuzzle:mousepressed(x, y, button)
  if button ~= 1 or self.fade or self.clear or self.held then return end
  if self.hint and not self.game.dualScreen then return self:keypressed("z") end
  x, y = floor(x / 2), floor(y / 2)
  local ask = self.quit
  if ask then
    if ask.no ~= nil and not ask.flash and x >= 200 and x < 248 and y >= 80 and y < 144 then
      decide(self, y >= 112)
    end
    return
  end
  self.cursor = nil
  if x >= 209 and x <= 255 and y >= 169 and y <= 191 then return quit(self) end
  if x < 32 then return self:keypressed("select") end
  if x >= 224 then return end
  local i, t = at(self, floor((x - 32) / 32), floor(y / 32))
  if i and not t.stuck then lift(self, i, "touch") end
end

local function load(self)
  local cart = self.cart
  local function screen(id, opaque) return Art.screen(cart, path, 11, id, 10, {opaque=opaque}) end
  self.board, self.marks = screen(12, true), screen(13)
  self.picture = {screen(14, true), screen(15)}
  self.ink = Widgets.colors(cart, path, 10)
  self.markQuads = {}
  for i = 1, 3 do self.markQuads[i] = g.newQuad((i-1)*32, 0, 32, 32, self.marks) end
  -- The sixteen tiles are strips of four by four characters below each other.
  self.sheet = Art.tiles(cart, path, 4 + self.puzzle, 0, 4, 64, {palette=2})
  self.quads = {}
  for i = 1, 16 do self.quads[i] = g.newQuad(0, (i-1)*32, 32, 32, self.sheet) end
  self.buttons = {}
  for i = 0, 3 do self.buttons[i] = Art.cell(cart, path, 1, 2, i, 0) end
  self.moves = assert(Animation.nanr(Art.member(cart, path, 3)))
  self.hud = Hud.new(cart)
end

-- Five of the tiles' colours glow when the panel is complete.
local function glow(self)
  if not self.light then
    self.light = {}
    for i = 1, 5 do
      self.light[i] = Art.tiles(self.cart, path, 4 + self.puzzle, 0, 4, 64, {palette=2, mask=42 + i})
    end
  end
end

local function drawTile(self, i, sheet)
  local t, held = self.tiles[i], self.held
  local x, y, angle = t.x*32 + 48, t.y*32 + 16, t.turns
  if held and held.index == i then
    x, y = held.x - 2, held.y - 2
    if held.turning then angle = angle + min(7, max(0, held.turning - 1)) / 8 end
  end
  g.draw(sheet, self.quads[i], x, y, angle * math.pi/2, 1, 1, 16, 16)
end

local function drawBoard(self)
  local held, cursor, ask, c = self.held, self.cursor, self.quit, self.ink
  g.draw(self.board)
  local function mark(n, x, y) g.draw(self.marks, self.markQuads[n], x*32 + 32, y*32) end
  if held and held.toX then
    local home = held.toX == held.tile.x and held.toY == held.tile.y
    mark(home and 3 or 2, held.tile.x, held.tile.y)
    if not home and (held.toX ~= 0 or held.toY ~= 0) then mark(1, held.toX, held.toY) end
  end
  local pressed = held and 2 or 0
  local cell = pressed
  if ask and not ask.words then
    pressed, cell = 1, Animation.frame(self.moves, 1, ask.tick).cell_id
  end
  self.buttons[cell](208, 168)
  self.font:draw(self.text:message(bank, 0), 232, 172,
    {color=c[49 + pressed*2], shadow=c[50 + pressed*2], align="center"})
  for i = 1, 16 do if not held or held.index ~= i then drawTile(self, i, self.sheet) end end
  if self.clear and self.clear.tick >= 0 then
    glow(self)
    local tick = self.clear.tick
    g.setColor(1, 1, 1, min(16, tick <= 15 and tick or 32 - tick) / 16)
    for _, sheet in ipairs(self.light) do for i = 1, 16 do drawTile(self, i, sheet) end end
    g.setColor(1, 1, 1)
  end
  if held then
    self.buttons[3](held.x, held.y)
    drawTile(self, held.index, self.sheet)
  elseif cursor and not ask and not self.clear then
    if cursor.x == 5 and cursor.y == 5 then
      g.setColor(c[49 + 2])
      g.rectangle("line", 209.5, 169.5, 45, 21)
      g.setColor(1, 1, 1)
    else mark(1, cursor.x, cursor.y) end
  end
  if ask and ask.words then
    self.hud:message(ask.words:sub(1, floor(ask.shown)), self.game.player.settings[6])
    if ask.no ~= nil then
      -- The chosen button blinks before it takes effect.
      local no = ask.no
      if ask.flash and floor(ask.flash / 2) % 2 == 1 then no = nil end
      g.push()
      g.translate(-8, 0)
      self.hud:yesNo(no)
      g.pop()
    end
  end
end

local function drawPicture(self)
  g.draw(self.picture[1])
  g.draw(self.picture[2])
  local c = self.ink
  self.font:draw(self.text:message(bank, 1 + self.puzzle, nil, true), 32, 120, {color=c[50], shadow=c[49]})
end

function AlphPuzzle:draw()
  if not self.board then load(self) end
  local dual, fade = self.game.dualScreen, self.fade
  local dark = fade and (fade.out and fade.tick or 6 - fade.tick) / 6 or 0
  local function screen(draw)
    g.setColor(1, 1, 1)
    draw(self)
    g.setColor(0, 0, 0, dark)
    g.rectangle("fill", 0, 0, 256, 192)
    g.setColor(1, 1, 1)
  end
  if dual then
    self.game:screen(1)
    screen(drawPicture)
    self.game:screen(2)
    screen(drawBoard)
  else screen(self.hint and drawPicture or drawBoard) end
end

return AlphPuzzle
