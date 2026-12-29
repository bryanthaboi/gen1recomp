local Pal = require("src.core.game3.pal_fade")

local ScreenFade = {}

local function begin(screen, from, to, done)
  local pal = Pal.new()
  pal:beginFade(Pal.ALL, 0, from, to, Pal.BLACK)
  screen._screenFade = { pal = pal, done = done }
end

function ScreenFade.enter(screen, done)
  begin(screen, 16, 0, done)
end

function ScreenFade.leave(screen, done)
  begin(screen, 0, 16, done)
end

function ScreenFade.active(screen)
  return screen._screenFade ~= nil
end

function ScreenFade.update(screen)
  local fade = screen._screenFade
  if not fade then return end
  fade.pal:updateFade()
  if fade.pal:fadeActive() then return end
  screen._screenFade = nil
  if fade.done then fade.done() end
end

function ScreenFade.draw(screen)
  local fade = screen._screenFade
  if fade then require("src.ui.game3.rse.scene_kit").drawFade(fade.pal, 0) end
end

return ScreenFade
