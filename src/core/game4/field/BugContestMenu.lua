-- The field menu during the Bug-Catching Contest (touchscreen_menu.c and
-- start_menu.c): Retire comes first, there is no Bag and no saving, and the
-- place below Options shows the Sport Balls and what was caught.
local Art = require("src.core.game4.UiArt")
local BugContest = require("src.core.game4.field.BugContest")
local Widgets = require("src.core.game4.battle.Widgets")
local Menu = {retire=9}
local centered = {color={1,1,1}, shadow={0.42,0.42,0.42}, align="center"}

-- By place: Retire, Pokédex, Pokémon, Pokégear, Trainer Card, Options. The
-- eighth is the port's own, which makes room for what was caught: the menu
-- shows it where the registered items are at other times. nil outside the
-- Contest.
local layout = {Menu.retire,1,2,4,5,7,[8]=8}
function Menu.layout(p)
  return BugContest.active(p) and layout or nil
end

-- Never dimmed, unlike the buttons.
function Menu.draw(menu, game)
  local contest, g = game.player.contest, love.graphics
  if not contest then return end
  if not menu.sport then
    menu.sport = Art.tiles(game.cart, "a/0/1/8", 731, 732, 4, 4)
    menu.icon = Widgets.new(game.cart)
  end
  local function text(id, value) return game.dialogue:message(196, id, {value}) end
  g.setColor(1, 1, 1)
  g.draw(menu.sport, 100, 104)
  game.font:draw(text(31, tostring(contest.balls)), 136, 112, centered)
  game.font:draw(text(32), 124, 128, centered)
  local mon = contest.caught
  if mon then
    g.setColor(1, 1, 1)
    menu.icon:icon({species=mon.species}, 104, 136, 0)
    game.font:draw(text(33, tostring(mon.level)), 124, 168, centered)
  end
  g.setColor(1, 1, 1)
end

return Menu
