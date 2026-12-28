-- Windows that a script puts up beside its messages: the coins and points of
-- PointsBox_Update, the picture of a Pokémon and what a save would hold. They
-- belong to the script that opened them and are gone when it ends.
local Profile = require("src.core.game4.Profile")
local Maps = require("src.core.game4.Maps")
local Movement = require("src.core.game4.field.Movement")
local Boxes = {}
local red = {color={29/31,4/31,2/31},shadow={1,21/31,23/31}}

local function open(game)
  local thread=game.events and game.events.thread
  if not thread then return end
  if not game.boxes or game.boxes.thread~=thread then game.boxes={thread=thread} end
  return game.boxes
end

-- A kind is "points", "picture" or "stats". Without a value its window closes.
function Boxes.set(game,kind,value)
  local boxes=open(game)
  if boxes then boxes[kind]=value end
end

function Boxes.get(game,kind)
  local boxes=game.boxes
  if boxes and game.events and boxes.thread==game.events.thread then return boxes[kind] end
end

-- 0 is the Coin Case, 1 Battle Points, anything else athlete points: the
-- message in bank 191 and the count.
function Boxes.count(p,kind)
  if kind==0 then return 193,Profile.get(p,"coins") end
  if kind==1 then return 220,Profile.get(p,"frontier").points end
  return 223,Profile.get(p,"pokeathlon").points
end

-- BufferIntegerAsString, as the save window asks for it.
local function number(n) return (n<10 and "%2d" or "%3d"):format(n) end
-- The place, then the labels and values of the lines below it.
function Boxes.stats(p,text)
  local caught=0
  for _ in pairs(p.dex and p.caught or {}) do caught=caught+1 end
  local minutes=math.floor((p.playtime or 0)/60)
  local words={text:message(279,Maps[p.map].section),p.name,tostring(p.badges),number(caught),
    number(math.floor(minutes/60)),("%02d"):format(minutes%60)}
  local lines={}
  for i=1,4 do lines[i]={text:message(423,4+i),text:message(423,12+i,words)} end
  return words[1],lines
end

-- Where a picture is in its movement, the second sequence of its file: the
-- step, from zero, and the half of the picture that shows.
function Boxes.frame(game,picture)
  if not picture.moves then return 0,0 end
  local tick=math.floor((game.time-picture.at)*Movement.rate+1e-6)
  local step=0
  for _,frame in ipairs(picture.moves.animations[2].frames) do
    if tick<frame.duration or step==6 then return step,frame.cell_id end
    tick,step=tick-frame.duration,step+1
  end
end

function Boxes.draw(hud,game)
  local view=Boxes.get(game,"view") -- a message without a button, see Notice
  if view then view:draw(hud,game) end
  local font,text=hud.regular,game.dialogue
  local points=Boxes.get(game,"points")
  if points then
    local id,count=Boxes.count(game.player,points.kind)
    local y=points.y*8
    -- A long list would cover it. The two are on different screens on the DS.
    if game.list and not game.dualScreen and game.list.top<y+32 then y=160 end
    hud:window(points.x*8,y,80,16)
    font:draw(text:message(191,id,{("%5d"):format(count)}),points.x*8+80,y,{align="right"})
  end
  local picture=Boxes.get(game,"picture")
  if picture then
    -- Ten tiles square, at tile (10,5).
    hud:window(80,40,80,80)
    love.graphics.setColor(1,1,1)
    love.graphics.draw(require("src.core.game4.battle.Portrait").get(game.cart,picture.species,false,
      select(2,Boxes.frame(game,picture))+1,picture.female,picture.shiny),80,40)
  end
  if Boxes.get(game,"stats") then
    hud:window(8,8,104,80)
    local place,lines=Boxes.stats(game.player,text)
    font:draw(place,8,8,red)
    for i,line in ipairs(lines) do
      font:draw(line[1],8,8+16*i)
      font:draw(line[2],112,8+16*i,{align="right"})
    end
  end
  love.graphics.setColor(1,1,1)
end

return Boxes
