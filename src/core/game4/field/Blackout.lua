-- What the player reads after losing with every Pokémon: dark letters on
-- white, over nothing. After pokeheartgold's blackout.c.
local Screen = require("src.core.game4.mail.Screen")
local Blackout = Screen.class()
local g = love and love.graphics
local home = 63
local quiet, steps = 20, 8

function Blackout:run()
  self.dark, self.shut = 1, 0
  if self.audio.fadeMusic then self.audio:fadeMusic(0, quiet) end
  self.frames(quiet)
  if self.audio.stopMusic then self.audio:stopMusic() end
  self.audio.held = nil
  self:fade(false, steps)
  self:wait()
  for i = 1, steps do
    self.shut = i/steps
    coroutine.yield()
  end
end

function Blackout.open(game, map, done)
  return Screen.open(Blackout, game, {
    words=game.dialogue:message(203, map == home and 4 or 3, game.player.name, true)}, done)
end

function Blackout:draw()
  local game = self.game
  if game.dualScreen then
    -- The lower screen has nothing to show behind its white.
    local white = self.shut == 0 and 1 or 0
    game:screen(2)
    g.setColor(white, white, white)
    g.rectangle("fill", 0, 0, 256, 192)
    game:screen(1)
  end
  g.setColor(1, 1, 1)
  g.rectangle("fill", 0, 0, 256, 192)
  local font, wide = self:font(0), 0
  for line in self.words:gmatch("[^\n]+") do wide = math.max(wide, font:width(line)) end
  -- The colors of the font itself, in the middle of a window of 200 by 120.
  g.setColor(1, 1, 1)
  local colors = self:colors("a/0/1/6", 7) -- src/blackout.c:79
  font:draw(self.words, 32 + math.floor((200 - wide)/2) - 4, 40, {color=colors[1], shadow=colors[2]})
  g.setColor(1, 1, 1, self.dark)
  g.rectangle("fill", 0, 0, 256, 192)
  g.setColor(0, 0, 0, self.shut)
  g.rectangle("fill", 0, 0, 256, 192)
  g.setColor(1, 1, 1)
end

return Blackout
