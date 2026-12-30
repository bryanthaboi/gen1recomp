-- Saving from the menu (touch_save_app.c): the questions, the turning Poké
-- Ball while it is written, and what came of it. It runs over the field menu.
local Art = require("src.core.game4.UiArt")
local Screen = require("src.core.game4.mail.Screen")
local Saving = Screen.class()
Saving.inkFile = 7 -- src/touch_save_app.c:277
local g = love and love.graphics
local bank = 40
-- What there is to say, and SEQ_SE_DP_SAVE.
local ASK, OVERWRITE, BUSY, SAVED, FAILED = 81, 82, 15, 16, 18
local chime = 1562

local function say(self, id) self:type(self.text:message(bank, id, self.player.name, true)) end

function Saving:run()
  say(self, ASK)
  if not self:ask(208, 80) then return end
  if self.game.hasSave then
    self.overwrite = true
    say(self, OVERWRITE)
    if not self:ask(208, 80) then return end
  end
  say(self, BUSY)
  -- Writing stops everything, so the ball has to be on screen before.
  self.ball = self.tick
  Screen.frames(3)
  local ok, why, wait = self.game:write()
  self.ball = nil
  say(self, ok and SAVED or FAILED)
  if ok then
    self:effect(chime)
    Screen.frames(30)
  else self:wait() end
  return {ok=ok, why=why, wait=wait}
end

-- done gets nil when the player did not want to.
function Saving.open(game, done)
  local self = Screen.begin(Saving, game, nil, done)
  self.dark = 0
  return self
end

-- The turning Poké Ball in the corner of the message.
function Saving:drawBall()
  if not self.ball then return end
  local at = math.floor((self.tick - self.ball) / 16) % 8
  local frame = 26 + (self.player.settings and self.player.settings[6] or 0)
  g.setColor(1, 1, 1)
  g.draw(self:picture("ball"..at, Art.tiles, "a/0/3/8", 23, frame, 2, 2, {first=4*at}), 240, 168)
end

function Saving:draw()
  self:drawMessage(4)
  self:drawPrompt()
  self:drawBall()
end

return Saving
