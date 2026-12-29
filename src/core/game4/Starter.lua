-- The original title uses a 3D touch screen and a second display for
-- the Pokémon. On inspection both views sit above the two message areas.
local Machine = require("src.core.game4.starter.Machine")
local Portrait = require("src.core.game4.battle.Portrait")
local Art = require("src.core.game4.UiArt")
local Graphics = require("src.import.gen5.Graphics")
local Starter = {}
Starter.__index = Starter
local path = "a/0/8/2"
local species = {152, 155, 158}
local ink = {3, 1, 2}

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
    local text = assert(game.dialogue:message(190, id))
    -- The field reader normalizes whitespace. These widths reproduce
    -- bank 190's original line breaks for the US dialogue and touch strip.
    self.messages[id] = table.concat(game.hud.font:wrap(text, id < 7 and 210 or 232), "\n")
  end
end

function Starter:hit(x, y, game)
  if x < 0 or y < 0 or x >= 256 or y >= 192 then return nil end
  local confirm = game.confirmChoice
  local inspect = game.inspectChoice or confirm
  if inspect and self.turn and self.turn ~= 0 and game.time-self.started < 11/60 then return nil end
  if confirm and self.zoom and game.time-self.zoom < 8/60 then return nil end
  local camera = Machine.camera(inspect, confirm and 1 or 0, game.dualScreen)
  local id = Machine.hit(camera, game.choice, confirm, x, y)
  if id == game.choice then return "z" end
  if confirm then return "x" end
  return id
end

local function preview(self, game)
  local g, font = love.graphics, game.hud.font
  g.setColor(1,1,1,1)
  g.draw(self.background, self.preview, 0, 0, 0, 0.65, 0.65)
  g.setColor(1,1,1,5/16)
  g.draw(self.glass, self.preview, 0, 0, 0, 0.65, 0.65)
  g.setColor(1,1,1,1)
  g.draw(Portrait.get(self.cart, species[game.choice]), 12, 12)
  g.draw(self.guide, self.strip, 0, 104)
  local instruction = self.messages[game.confirmChoice and 8 or 7]
  font:draw(instruction, 8, game.confirmChoice and 108 or 116, self.colors[0])
end

function Starter:draw(game)
  if not self.machine then load(self, game) end
  local g, choice, now = love.graphics, game.choice, game.time
  local inspect, confirm = game.inspectChoice or game.confirmChoice, game.confirmChoice
  if self.choice ~= choice then
    self.turn = self.choice and ((choice-self.choice)%3 == 1 and -1 or 1) or 0
    self.choice, self.started = choice, now
  end
  if not inspect then self.started, self.turn = now, 0 end
  if confirm ~= self.confirm then self.confirm, self.zoom = confirm, now end
  local zoom = confirm and math.min(1, (now-self.zoom)*60/8) or 0
  local age = now - self.started
  local rotation = self.turn * math.max(0, math.pi*2/3 - age*60*math.pi/16)
  g.push("all")
  if game.dualScreen then game:screen(2) end
  g.clear(0,0,0,1,0,1)
  self.machine:draw(Machine.camera(inspect, zoom, game.dualScreen), choice, rotation, now, inspect and age or 0, confirm)
  if game.dualScreen then
    g.setColor(1,1,1)
    if inspect then
      g.draw(self.guide,self.strip,0,148)
      game.hud.font:draw(self.messages[confirm and 8 or 7],8,152,self.colors[0]) -- src/choose_starter_app.c:1014
    end
    game:screen(1)
    g.setColor(1,1,1)
    g.draw(self.background)
    g.setColor(1,1,1,5/16)
    g.draw(self.glass)
    g.setColor(1,1,1)
    if inspect then g.draw(Portrait.get(self.cart,species[choice]),88,56) end
  elseif inspect then preview(self, game) end
  local msg = self.messages[confirm and choice or inspect and choice+3 or 0]
  game.hud:message(msg)
  if inspect then
    -- In bank 190 only the species name is capitalized and colorized.
    local prefix, name = msg:match("^(.-)(%u%u+)")
    if name then
      local font = game.hud.font
      font:draw(name, 16+font:width(prefix), 152, self.colors[ink[choice]])
    end
  end
  g.pop()
end

return Starter
