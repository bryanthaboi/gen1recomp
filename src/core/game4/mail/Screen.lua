-- What the letter, the word picker, the mailbox and the Berry Pots share. Each
-- is one application of the original: it owns both screens, and runs here as
-- one script that goes on once per pass of its main loop.
local Art = require("src.core.game4.UiArt")
local Animation = require("src.import.gen5.Animation")
local Font = require("src.core.game4.Font")
local Dialogue = require("src.core.game4.Dialogue")
local Hud = require("src.core.game4.Hud")
local Input = require("src.core.Input")
local TextSpeed = require("src.core.game4.TextSpeed")
local Preferences = require("src.core.game4.Preferences")
local Sound = require("src.core.game4.field.Sound")
local Widgets = require("src.core.game4.battle.Widgets")
local Screen = {}
Screen.__index = Screen
local g = love and love.graphics
local floor, min = math.floor, math.min
local rate = 30 -- src/main.c:95
Screen.pace = 2 -- src/sprite.c:154
Screen.inkFile = 8 -- src/font.c:178
Screen.select, Screen.decide, Screen.leave, Screen.button, Screen.refuse = 1500, 1501, 1507, 1508, 1522

function Screen.class()
  local class = setmetatable({}, Screen)
  class.__index = class
  return class
end

-- Readies one of these. It runs once per update, and finish gets what its
-- script returned.
function Screen.begin(class, game, fields, finish)
  local self = setmetatable(fields or {}, class)
  self.game, self.cart, self.player, self.audio = game, game.cart, game.player, game.audio
  self.tick, self.time, self.dark, self.held = 0, 0, 1, {}
  self.text = Dialogue.new(game.cart)
  self.fonts, self.art, self.hud = {}, {}, Hud.new(game.cart, game.font)
  self.script = coroutine.wrap(function()
    local result = self:run()
    self.closed = true
    finish(result)
  end)
  return self
end

-- Covers whatever the game shows until it is done, and then hands over what
-- the script returned.
function Screen.open(class, game, fields, done)
  local under = game.pc
  local self = Screen.begin(class, game, fields, function(result)
    game.pc = under
    if done then done(result) end
  end)
  game.pc = self
  return self
end

function Screen:effect(id) return Sound.effect(self, id) end

-- ------- input
local function normal(key)
  if key == "return" or key == "space" then return "z" elseif key == "backspace" then return "x" end
  return key
end
function Screen:action(key) self.nextKey = normal(key) end
function Screen:pointer(x, y) self.nextTouch = {x=x, y=y} end

-- Where the stylus rests now, in pixels of the lower screen.
function Screen:touching()
  local mouse = require("src.core.ds.Companion").mouse()
  if not (mouse and mouse.isDown(1)) then return end
  local x, y = mouse.getPosition()
  x, y = Preferences.touch(x, y, self.game.dualScreen)
  if x then return x / 2, y / 2 end
end

function Screen:update(dt)
  self.time = self.time + dt * rate
  while self.time + 1e-6 >= 1 and not self.closed do
    self.time, self.tick = self.time - 1, self.tick + self.pace
    self.key, self.touch, self.nextKey, self.nextTouch = self.nextKey, self.nextTouch, nil, nil
    -- A held direction counts again after 8 frames, and then every 4.
    self.again = self.key
    for _, key in ipairs({"up","down","left","right","l","r"}) do
      local count = Input:isDown(key) and (self.held[key] or 0) + 1 or 0
      self.held[key] = count
      if count > 8 and count % 4 == 1 and not self.again then self.again = key end
    end
    self.script()
  end
end

-- Lets a number of frames pass.
function Screen.frames(count) for _ = 1, count or 1 do coroutine.yield() end end

function Screen.inside(touch, left, top, width, height)
  return touch ~= nil and touch.x >= left and touch.x < left + width and touch.y >= top and touch.y < top + height
end

-- The menus take keys or the stylus, whichever came last, and the next one
-- goes on with that.
function Screen:byTouch()
  if self.key then self.game.stylus = false elseif self.touch then self.game.stylus = true end
  return self.game.stylus
end

function Screen:fade(out, count)
  for i = 1, count do
    self.dark = out and i / count or 1 - i / count
    coroutine.yield()
  end
end

-- The two touch buttons (yes_no_prompt.c), with their left top corner here.
-- The answer blinks four times.
function Screen:ask(x, y, no)
  local prompt = {x=x, y=y, no=no == true, lit=true}
  self.prompt = prompt
  local answer
  repeat
    coroutine.yield()
    for i = 0, 1 do
      if Screen.inside(self.touch, x, y + 32*i, 48, 32) then answer, self.game.stylus = i == 0, true end
    end
    local key = self.key
    if answer == nil and key then
      self.game.stylus = false
      if key == "z" then answer = not prompt.no
      elseif key == "x" then answer = false
      elseif key == "up" or key == "down" then
        prompt.no = not prompt.no
        self:effect(Screen.select)
      end
    end
  until answer ~= nil
  self:effect(Screen.button)
  prompt.no = not answer
  for i = 0, 8 do
    prompt.lit = floor(i / 2) % 2 == 0
    coroutine.yield()
  end
  self.prompt = nil
  return answer
end

-- A column of buttons (touchscreen_list_menu.c), with its place and width in
-- tiles. Answers with the number of one, or nil for B.
function Screen:menu(items, x, y, width)
  local menu = {items=items, x=8*x, y=8*y, width=8*width, at=1}
  self.list = menu
  self:effect(Screen.select)
  local picked
  repeat
    coroutine.yield()
    for i = 1, #items do
      if Screen.inside(self.touch, menu.x + 8, menu.y + 24*i - 16, menu.width, 16) then
        menu.at, picked, self.game.stylus = i, i, true
      end
    end
    local key = self.key
    if not picked and key then
      self.game.stylus = false
      if key == "x" then
        self:effect(Screen.select)
        self.list = nil
        return
      elseif key == "z" then picked = menu.at
      elseif key == "up" or key == "down" then
        menu.at = (menu.at - 1 + (key == "up" and -1 or 1)) % #items + 1
        self:effect(Screen.select)
      end
    end
  until picked
  self:effect(Screen.select)
  for i = 0, 8 do
    menu.lit = floor(i / 2) % 2 == 0
    coroutine.yield()
  end
  self.list = nil
  return picked
end

-- The message window, which is up to 27 tiles wide. Its text shows at once.
function Screen:show(text, width)
  self.message = text and {text=table.concat(self:font(1):wrap(text, (width or 27) * 8), "\n"), width=width}
end

-- Letters come one by one at the speed the player chose, faster with A or B.
-- The first ones may be there already, up to from.
function Screen:type(text, width, from)
  self:show(text, width)
  text, self.message.shown = self.message.text, from or 0
  local speed = TextSpeed(self.player.settings) / rate
  while self.message.shown < #text do
    local quick = self.key == "z" or self.key == "x" or self.touch or Input:isDown("a") or Input:isDown("b")
    self.message.shown = min(#text, self.message.shown + (quick and 6 or speed))
    coroutine.yield()
  end
end

-- Until a key or a touch.
function Screen:wait()
  repeat coroutine.yield() until self.key == "z" or self.key == "x" or self.touch
end

-- ------- drawing
function Screen:font(id)
  self.fonts[id] = self.fonts[id] or Font.new(self.cart, id)
  return self.fonts[id]
end

function Screen:colors(path, id)
  local key = path .. "/" .. id
  self.art[key] = self.art[key] or Widgets.colors(self.cart, path, id)
  return self.art[key]
end

-- Makes a picture once.
function Screen:picture(key, make, ...)
  if not self.art[key] then self.art[key] = make(self.cart, ...) end
  return self.art[key]
end

-- One pose of an animated sprite. art says which files of path it is made of.
-- With still it is that frame, from 0, and not the one of the moment.
function Screen:sprite(art, sequence, x, y, tick, still)
  if not art.moves then
    art.moves = assert(Animation.nanr(Art.member(self.cart, art.path, art.anims)))
    art.poses = {}
  end
  local frame = still and art.moves.animations[sequence+1].frames[still+1]
    or Animation.frame(art.moves, sequence, tick or self.tick)
  local id = frame.cell_id
  art.poses[id] = art.poses[id]
    or Art.cell(self.cart, art.path, art.tiles, art.cells, id, art.colors, art.palette, art.stride)
  art.poses[id](x + (frame.translate_x or 0), y + (frame.translate_y or 0))
end

-- rows is how high the window is, at the bottom of the screen in the player's
-- frame.
function Screen:drawMessage(rows, ink)
  local message = self.message
  if not message then return end
  self.ui = self.ui or Widgets.new(self.cart)
  local count = min(#message.text, floor(message.shown or #message.text))
  while count > 0 and (message.text:byte(count + 1) or 0) >= 128 and message.text:byte(count + 1) < 192 do
    count = count - 1
  end
  self.hud.frameId = self.player.settings and self.player.settings[6] or 0
  if not ink then
    local colors = self:colors("a/0/1/6", self.inkFile)
    ink = {color=colors[1], shadow=colors[2]}
  end
  love.graphics.setColor(1, 1, 1) -- the box is filled with it
  self.ui:partyMessage(message.text:sub(1, count), self.hud.frameId, message.width or 27, rows or 4, ink)
end

function Screen:drawPrompt()
  local prompt = self.prompt
  if not prompt then return end
  g.setColor(1, 1, 1)
  for i = 0, 1 do
    local lit = prompt.lit and (i == 1) == prompt.no
    local id = 2 + 2*i + (lit and 1 or 0)
    g.draw(self:picture("yesno" .. id, Art.screen, "a/1/5/2", 1, id, 0, {bank=-i}), prompt.x, prompt.y + 32*i)
  end
end

local buttons = "a/1/6/5"
-- Of the 9 rows of tiles, the edge between two buttons has one each for none
-- of them chosen, the upper and the lower.
function Screen:drawMenu()
  local menu = self.list
  if not menu then return end
  local tiles = self:picture("menu", Art.tiles, buttons, 1, 0, 3, 9)
  local colors, font, width = self:colors(buttons, 0), self:font(4), menu.width
  self.menuQuads = self.menuQuads or {}
  local function edge(first, y)
    for x = 0, width + 8, 8 do
      local tile = first + (x == 0 and 0 or x == width + 8 and 2 or 1)
      self.menuQuads[tile] = self.menuQuads[tile] or g.newQuad(tile % 3 * 8, floor(tile / 3) * 8, 8, 8, 24, 72)
      g.draw(tiles, self.menuQuads[tile], menu.x + x, menu.y + y)
    end
  end
  g.setColor(1, 1, 1)
  for i, text in ipairs(menu.items) do
    local chosen, top = menu.at == i, 24*i - 24
    edge(i == 1 and (chosen and 12 or 0) or chosen and 24 or menu.at == i - 1 and 18 or 6, top)
    edge(chosen and 15 or 3, top + 8)
    edge(chosen and 15 or 3, top + 16)
    local ink = chosen and menu.lit and 4 or 1
    g.setColor(colors[ink + 2])
    g.rectangle("fill", menu.x + 8, menu.y + top + 8, width, 16)
    font:draw(text, menu.x + 8 + floor((width - font:width(text)) / 2), menu.y + top + 8,
      {color=colors[ink], shadow=colors[ink + 1]})
    g.setColor(1, 1, 1)
  end
  edge(menu.at == #menu.items and 21 or 9, 24 * #menu.items)
end

function Screen:shade()
  g.setColor(0, 0, 0, min(1, self.dark))
  g.rectangle("fill", 0, 0, 256, 192)
  g.setColor(1, 1, 1)
end

-- With one screen only the one with something to do is shown.
function Screen:draw()
  g.setColor(1, 1, 1)
  local dual = self.game.dualScreen
  local lit = self.dark < 1
  if dual then
    self.game:screen(1)
    if lit then self:drawUpper() end
    self:shade()
    self.game:screen(2)
  end
  g.setColor(1, 1, 1)
  if lit then if dual or not self.above then self:drawLower() else self:drawUpper() end end
  self:shade()
end

return Screen
