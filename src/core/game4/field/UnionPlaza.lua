local Protocol2 = require("src.online.Protocol2")
local UnionRoom = require("src.core.game4.field.UnionRoom")

local Plaza = {}

local Preferences = require("src.core.game4.Preferences")

local KEYS = { z = "a", x = "b", escape = "b", up = "up", down = "down", left = "left", right = "right",
  l = "l", r = "r", select = "select" }

function Plaza.close(game)
  local session = game.unionRoom
  if session then
    session:close()
    session.host:close()
  end
  game.unionRoom, game.unionUi = nil, nil
end

local function ready(game)
  local events = game.events
  return not (events.thread or events.checkFrame or game.fade or game.shade or game.motion)
end

function Plaza.step(game, dt)
  local p = game.player
  local session = game.unionRoom
  if not p or game.title or p.map ~= UnionRoom.map or session and session.player ~= p then
    if session then Plaza.close(game) end
    if not p or game.title or p.map ~= UnionRoom.map then return end
    session = nil
  end
  if not session then
    if Protocol2.XGEN_MAX_GEN[Protocol2.XGEN] < 4 or not ready(game) then return end
    local host = require("src.ui.union.ds.Host4").new(game)
    session = require("src.ui.union.ds.Session").new(game, host, Plaza.defaults)
    session.player, game.unionRoom = p, session
    host:open(session)
  end
  session:update()
  if game.unionUi then game.unionUi:update(dt) end
end

function Plaza.key(game, key)
  if KEYS[key] then game.unionUi:key(KEYS[key]) end
end

function Plaza.pointer(game, x, y)
  if game.dualScreen then
    local ux, uy = Preferences.touch(x, y, true, true)
    if ux then return game.unionUi:pointer(ux / 2, uy / 2, 1) end
  end
  x, y = Preferences.touch(x, y, game.dualScreen)
  if x then game.unionUi:pointer(x / 2, y / 2, game.dualScreen and 2 or nil) end
end

function Plaza.draw(game)
  local ui = game.unionUi
  if not ui then return end
  if not (game.dualScreen and ui:covers()) then return ui:draw(game.dualScreen and 1 or nil) end
  game:screen(1)
  ui:draw(1)
  game:screen(2)
  ui:draw(2)
end

return Plaza
