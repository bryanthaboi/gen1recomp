-- The original title uses a 3D touch screen and a second display for
-- the Pokémon. On inspection both views sit above the two message areas.
local Machine = require("src.core.game4.starter.Machine")
local Portrait = require("src.core.game4.battle.Portrait")
local Art = require("src.core.game4.UiArt")
local Fade = require("src.core.game4.hall.Fade")
local Sound = require("src.core.game4.field.Sound")
local Roster = require("src.core.game4.battle.Roster")
local Graphics = require("src.import.gen5.Graphics")
local Starter = {}
Starter.__index = Starter
local path = "a/0/8/2"
local species = {152, 155, 158}
local ink = {3, 1, 2}
local character = "[%z\1-\127\194-\244][\128-\191]*"
local third = 2 * math.pi / 3

function Starter.new(cart)
  return setmetatable({cart=cart, messages={}}, Starter)
end

local function load(self, game)
  local g = love.graphics
  self.machine = Machine.new(self.cart)
  self.background = Art.screen(self.cart, path, 10, 11, 9)
  self.guide = Art.screen(self.cart, path, 13, 14, 12)
  self.glass = Art.screen(self.cart, path, 16, 17, 15)
  self.preview = g.newQuad(48, 16, 160, 160, 256, 192)
  self.strip = g.newQuad(0, 148, 256, 40, 256, 192)
  local palette = Graphics.nclr(self.cart:member(path, 8)).colors
  local function color(i)
    local c = palette[i+1]
    return {c.r/255,c.g/255,c.b/255}
  end
  self.colors = {}
  for i = 0, 3 do self.colors[i] = {color=color(1+i*2), shadow=color(2+i*2)} end
  for id = 0, 8 do
    self.messages[id] = assert(game.dialogue:message(190, id, nil, true))
  end
end

-- src/choose_starter_app.c:297
function Starter:open(game)
  self.game, self.state, self.left = game, "in", 0
  self.phase, self.rotation, self.turn, self.rock, self.rocking = "none", 0, 0, 0, false
  self.near, self.zoom, self.tilt, self.path = 0, 0, 0, nil
  self.small, self.opened, self.lights, self.message, self.chars = false, nil, 0, nil, nil
  self.shown, self.hint, self.fade = false, nil, Fade.new(6)
  game.choice = 1
end

local function say(self, id, slow)
  self.message, self.chars = id, slow and 1 or nil
end

-- src/choose_starter_app.c:1077
local function printing(self)
  return self.chars and self.chars < #self.game.dialogue:message(190, self.message, nil, true):gsub(character, ".")
end

local function inspect(self)
  self.rocking, self.phase, self.shown, self.hint = true, "inspect", true, 7
  say(self, self.game.choice+3)
  Sound.cry(self.game, species[self.game.choice])
end

-- src/choose_starter_app.c:1094
local function act(self, input)
  local game = self.game
  if input == "inspect" then inspect(self)
  elseif input == 1 or input == -1 then
    self.state, self.turn = "turn", input
    game:effect(1543,2^(-512/768))
  elseif input == "confirm" then
    self.state, self.hint, self.small, self.path = "near", nil, true, {0,1}
  elseif input == "back" then
    self.state, self.hint, self.small, self.path = "far", nil, false, {1,0}
    self.rocking, self.shown, self.phase = false, false, "none"
  elseif input == "take" then
    game:effect(1514)
    self.state = "open"
  end
end

-- src/choose_starter_app.c:307
local states = {}
states["in"] = function(self)
  if self.fade.done then self.fade, self.state = nil, "ask" end
end
function states.ask(self)
  if self.path then return end
  say(self, 0, true)
  self.state = "print"
end
function states.sure(self)
  say(self, self.game.choice, true)
  self.hint, self.state = 8, "print"
end
function states.print(self)
  if not printing(self) then self.chars, self.state = nil, "ready" end
end
function states.ready(self)
  local input = self.input
  self.input = nil
  if not self.path and input then act(self, input) end
end
function states.turn(self)
  self.rotation = self.rotation - self.turn * math.pi/16
  if math.abs(self.rotation) < third then return end
  self.game.choice = (self.game.choice-1+self.turn)%3 + 1
  self.rotation, self.state, self.rock = 0, "ready", 0
  inspect(self)
end
function states.near(self)
  self.tilt = self.tilt+1
  if self.tilt == 8 then self.state = "settle" end
end
function states.settle(self)
  if self.rock >= 80 then self.phase, self.state = "confirm", "sure" end
end
function states.far(self)
  self.tilt = self.tilt-1
  if self.tilt == 0 then self.state = "ask" end
end
function states.open(self)
  self.opened, self.path, self.state = 0, {1,0}, "white"
  self.cover = Fade.new(10,true,true)
  self.game:effect(1528)
end
function states.white(self)
  if self.cover.done then self.fade, self.state = Fade.new(16,true,true), "leave" end
end
function states.leave(self)
  if not self.fade.done then return end
  local game = self.game
  local p = game.player
  p.starter, game.choice, self.state = species[game.choice], nil, nil
  p.party[1] = require("src.core.game4.EventMons").starter(self.cart, p, p.starter)
  Roster.heal(self.cart, p)
end

-- src/choose_starter_app.c:299, src/camera_translation.c:62
local function tick(self)
  self.lights = self.lights+1
  if self.path then
    self.near = self.near+1
    self.zoom = self.path[1] + (self.path[2]-self.path[1])*self.near/8
    if self.near == 8 then self.near, self.path = 0, nil end
  end
  for _, fade in pairs({self.fade or false, self.cover or false}) do if fade then fade:tick() end end
  states[self.state](self)
  if self.opened then
    self.opened = math.min(self.opened+1, self.machine and self.machine.opening.frames-1 or 159)
  elseif self.rocking then -- src/choose_starter_app.c:880
    self.rock = self.rock+1
    if self.small and self.rock == 40 then self.rock = 80 end
    if self.rock >= 160 then self.rock = self.small and 80 or 0 end
  else self.rock = 0 end
end

function Starter:update(dt)
  if not self.state then return end
  self.left = self.left + dt*60
  while self.left >= 1-1e-6 and self.state do
    self.left = self.left-1
    if self.chars then self.chars = self.chars+1 end
    self.half = not self.half
    if self.half then tick(self) end
  end
end

-- src/choose_starter_app.c:1094
function Starter:action(key)
  if self.state ~= "ready" or self.path then return end
  local phase = self.phase
  if key == "z" then
    self.input = phase == "confirm" and "take" or phase == "inspect" and "confirm" or "inspect"
  elseif key == "x" then
    if phase == "confirm" then self.input = "back" end
  elseif phase ~= "confirm" and (key == "left" or key == "right") then
    self.input = key == "left" and 1 or -1
  end
end

-- src/choose_starter_app.c:1139
function Starter:touch(x, y)
  if self.state ~= "ready" or self.path or x < 0 or y < 0 or x >= 256 or y >= 192 then return end
  local choice, confirm = self.game.choice, self.phase == "confirm"
  local id = Machine.hit(self:camera(), choice, confirm, x, y)
  if id == choice then return self:action("z") end
  if confirm then return self:action("x") end
  if id then self.input = id == choice%3+1 and 1 or -1 end
end

function Starter:camera()
  return Machine.camera(self.phase ~= "none", self.zoom, self.game.dualScreen)
end

local function preview(self, game)
  local g, font = love.graphics, game.hud.font
  g.setColor(1,1,1,1)
  g.draw(self.background, self.preview, 0, 0, 0, 0.65, 0.65)
  g.setColor(1,1,1,5/16)
  g.draw(self.glass, self.preview, 0, 0, 0, 0.65, 0.65)
  g.setColor(1,1,1,1)
  if self.shown then g.draw(Portrait.get(self.cart, species[game.choice]), 12, 12) end
  g.draw(self.guide, self.strip, 0, 104)
  if self.hint then font:draw(self.messages[self.hint], 8, self.hint == 8 and 108 or 116, self.colors[0]) end
end

local function drawMessage(self, game)
  local text = self.message and self.messages[self.message] or ""
  local whole = text
  if self.chars then
    local shown = {}
    for ch in text:gmatch(character) do
      if #shown == self.chars then break end
      shown[#shown+1] = ch
    end
    text = table.concat(shown)
  end
  game.hud:message(text)
  -- In bank 190 only the species name is capitalized and colorized.
  local prefix, name = whole:match("^(.-)(%u%u+)")
  if self.message ~= 0 and name and #text > #prefix then
    local font = game.hud.font
    font:draw(text:sub(#prefix+1, #prefix+#name), 16+font:width(prefix), 152, self.colors[ink[game.choice]])
  end
end

function Starter:draw(game)
  if not self.machine then load(self, game) end
  local g = love.graphics
  g.push("all")
  if game.dualScreen then game:screen(2) end
  g.clear(0,0,0,1,0,1)
  self.machine:draw(self:camera(), {choice=game.choice, rotation=self.rotation,
    tilt=math.rad(-30.76)*self.tilt/8, rock=self.rock, open=self.opened, lights=self.lights})
  if game.dualScreen then
    g.setColor(1,1,1)
    if self.hint then
      g.draw(self.guide,self.strip,0,148)
      game.hud.font:draw(self.messages[self.hint],8,152,self.colors[0]) -- src/choose_starter_app.c:1014
    end
    if self.fade then self.fade:draw(g) end
    game:screen(1)
    g.setColor(1,1,1)
    g.draw(self.background)
    g.setColor(1,1,1,5/16)
    g.draw(self.glass)
    g.setColor(1,1,1)
    if self.shown then g.draw(Portrait.get(self.cart,species[game.choice]),88,56) end
  elseif self.phase ~= "none" then preview(self, game) end
  drawMessage(self, game)
  local over = game.dualScreen and self.cover or self.fade
  if over then over:draw(g) end
  g.pop()
end

-- src/choose_starter.c:32
local Scene = {}
Scene.__index = Scene

function Starter.scene(game)
  return setmetatable({game=game, fade=Fade.new(6,true), left=0}, Scene)
end

function Scene:update(dt)
  self.left = self.left+dt*30
  while self.left >= 1-1e-6 do
    self.left = self.left-1
    self.fade:tick()
    self.game.shade = {cover=self.fade}
    if self.fade.done then
      if self.fade.out then
        self.fade, self.left = Fade.new(6), 0
        self.game.starterView:open(self.game)
        return false
      end
      self.game.shade = nil
      return true
    end
  end
  return false
end

return Starter
