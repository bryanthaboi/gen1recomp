local ModScreens = {}

local function ink()
  local r,g,b=love.graphics.getColor()
  if r+g+b>0 and r+g+b<3 then return {color={r,g,b}} end
end

function ModScreens.width(game,text) return game.font:width(text) end
function ModScreens.wrap(game,text) return game.font:wrap(text,232) end
function ModScreens.text(game,text,x,y) game.font:draw(text,x,y-4,ink()) end
function ModScreens.window(game,x,y,w,h)
  require("src.core.game5.View").frame(game,x,y,w,h)
end
function ModScreens.sound(game) game.audio:effect(1356) end

function ModScreens.message(game,text,more,time)
  ModScreens.window(game,0,144,256,48)
  game.font:draw(text,12,152,{spacing=16})
  if more then
    love.graphics.setColor(1,1,1)
    love.graphics.draw(game.arrow,237,176+math.floor(1.5*math.sin(6*time)))
  end
end

function ModScreens.icon(game,species,x,y,time)
  game.battle:icon({id=species},x,y,math.floor(time*3)%2)
end

return ModScreens
