-- The photo taken after a show and kept on the lobby wall.
local Scene=require("src.core.game5.activities.MusicalScene")
local Photo={}

function Photo.press(g,key)
  if key=="a" or key=="b" or key=="start" then return g:resume() end
end

function Photo.tap(g) return g:press("b") end

-- Bank 78 orders the date by month, day and year.
local function dated(g,photo)
  local values={[0]=photo.year%100,photo.month,photo.day}
  return (g.text:get(78,0):gsub("{%x+:(%d)}",function(i) return ("%02d"):format(values[tonumber(i)]) end))
end

function Photo.draw(g)
  local s,lg=g.service,love.graphics
  lg.setColor(1,1,1,1)
  s.scene:drawPhoto(s.cast)
  local white,shadow={1,1,1},{0,0,0}
  g.font:draw(s.title,8,8,{color=white,shadow=shadow})
  g.font:draw(s.date,192,176,{color=white,shadow=shadow})
  lg.setColor(1,1,1,1)
end

function Photo.release(s) s.scene:release() end

function Photo.open(g,photo)
  local trait=require("src.core.game5.activities.MusicalPerformance").trait
  local Judging=require("src.core.game5.activities.MusicalJudging")
  local cast={}
  for i,actor in ipairs(photo.cast) do
    local props={}
    for _,own in ipairs(actor.worn) do
      props[own.slot]={id=own.id,tip=own.angle and Judging.tip(own.angle)}
    end
    cast[i]={id=actor.id,form=actor.form,gender=actor.gender,shiny=actor.shiny,props=props,
      raised=actor.top and not trait(g.cart,actor.id,actor.form).grounded}
  end
  return require("src.core.game5.menu.Services").open(g,Photo,{cast=cast,date=dated(g,photo),
    title=require("src.core.game5.activities.Musical").title(g,photo.show),scene=Scene.curtain(g.cart)})
end

return Photo
