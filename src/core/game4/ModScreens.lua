local Sound = require("src.core.game4.field.Sound")
local ModScreens = {}

local function ink()
  local r,g,b=love.graphics.getColor()
  if r+g+b>0 and r+g+b<3 then return {color={r,g,b}} end
end

function ModScreens.width(game,text) return game.font:width(text) end
function ModScreens.wrap(game,text) return game.hud.font:wrap(text,216) end
function ModScreens.text(game,text,x,y) game.font:draw(text,x,y-4,ink()) end
function ModScreens.window(game,x,y,w,h) game.hud:window(x+8,y+8,w-16,h-16) end
function ModScreens.sound(game) Sound.effect(game,Sound.select) end

function ModScreens.message(game,text,more,time)
  local settings=game.player and game.player.settings
  local frame=settings and settings[6] or 0
  game.hud:message(text,frame)
  if more then game.hud:arrow(time,frame) end
end

function ModScreens.icon(game,species,x,y,time)
  game.modIcons=game.modIcons or require("src.core.game4.battle.Widgets").new(game.cart)
  game.modIcons:icon({species=species},x,y,time)
end

return ModScreens
