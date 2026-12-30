-- The field menu in the Safari Zone (touchscreen_menu.c and start_menu.c):
-- Retire comes first, there is no saving, and the place below Options shows
-- the Safari Balls that are left.
local Inventory = require("src.core.game4.Inventory")
local Zone = require("src.core.game4.safari.Zone")
local retire = require("src.core.game4.field.BugContestMenu").retire
-- items: registered ones stay. x and y: the port's own button goes between
-- them and Options, where the original has nothing.
local Menu = {exit=8806, items=true, x=158, y=22}
local centered = {color={1,1,1}, shadow={0.42,0.42,0.42}, align="center"}

local layout = {retire,1,2,3,4,5,7,8}
function Menu.layout(p) return Zone.active(p) and layout or nil end

function Menu.draw(menu, game)
  if not Zone.active(game.player) then return end
  local g, balls = love.graphics, tostring(Zone.balls(game.player))
  menu.safari = menu.safari or Inventory.icon(game.cart, Zone.ball)
  g.setColor(1, 1, 1)
  if menu.safari then g.draw(menu.safari, 100, 144) end
  game.font:draw(game.dialogue:message(196, 31, {balls}), 136, 152, centered)
  game.font:draw(game.dialogue:message(196, 32), 124, 168, centered)
  g.setColor(1, 1, 1)
end

return Menu
