local Input = require("src.core.Input")
local Protocol2 = require("src.online.Protocol2")
local UnionRoom = require("src.core.game5.field.UnionRoom")

local Plaza = {}

local KEYS = { "a", "b", "start", "select", "up", "down", "left", "right", "l", "r" }

function Plaza.close(g)
  local session = g.unionRoom
  if session then
    session:close()
    session.host:close()
  end
  g.unionRoom, g.unionUi = nil, nil
  if g.battle and g.battle.union then g.battle.union:restore() end
end

local function ready(g)
  return g.mode == "field" and not (g.script or g.motion or g.cover or g.reveal)
end

function Plaza.step(g, dt)
  local p, session = g.player, g.unionRoom
  local here = g.background == "field" and p and p.map == UnionRoom.map
  if session and (not here or session.player ~= p) then
    Plaza.close(g)
    session = nil
  end
  if not here then
    g.unionPad = nil
    return
  end
  if ready(g) and not (session and (session.open or session.activity)) and UnionRoom.pad(g) then return true end
  if not session then
    if Protocol2.XGEN_MAX_GEN[Protocol2.XGEN] < 5 or not ready(g) then return end
    session = require("src.ui.union.ds.Session").new(g, require("src.ui.union.ds.Host5").new(g), Plaza.defaults)
    session.player, g.unionRoom = p, session
    session.host:open(session)
  end
  session:update()
  local ui = g.unionUi
  if not ui or g.mode ~= "field" then return end
  for _, key in ipairs(KEYS) do
    if Input:wasPressed(key) then
      ui:key(key)
      break
    end
  end
  if g.unionUi == ui then ui:update(dt) end
  return true
end

function Plaza.pointer(g, x, y, upper)
  g.unionUi:pointer(x, y, g.dualScreen and (upper and 1 or 2) or nil)
end

function Plaza.draw(g, index)
  if g.mode ~= "field" or g.cover then return end
  if index ~= 2 then g.unionRoom:drawTags() end
  local ui = g.unionUi
  if ui and (index ~= 2 or ui:covers()) then ui:draw(index) end
end

return Plaza
