-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/title_card_test.lua
local T = require("tests.harness").suite("HeartGold title cards")
local Card = require("src.core.game4.field.TitleCard")
local Maps = require("src.core.game4.Maps")
local Input = require("src.core.Input")

local function day(map)
  local list = {}
  for i, hour in ipairs({3,4,12,17,20}) do list[i] = Card.picture(map,hour) end
  return table.concat(list,",")
end
T.eq(day(110),"8,6,7,7,8","Sprout Tower keeps its day picture in the evening")
T.eq(day(117),"21,18,19,20,21","Ilex Forest has one for the evening")
T.eq(Card.picture(74,12),nil,"none for a town")
local count, seen = 0, {}
for id, row in pairs(Maps.all) do
  local picture = Card.picture(id,5)
  if picture then count = count+1; seen[picture] = true end
  Maps[id] = row
end
T.eq(count,25,"every place with a picture is a real map")

local finished, pressed, ticks = 0, false, 0
local cart = {}
local game = {cart=cart, finishWarp=function() finished = finished+1 end}
local function run(card)
  local most = 0
  finished, ticks = 0, 0
  while finished==0 and ticks<200 do
    card:update(game,1/30)
    ticks = ticks+1
    if card.opacity==0 and most==0 then most = ticks end
  end
  return ticks, most
end
local was = Input.wasPressed
Input.wasPressed = function(_,key) return pressed and key=="a" end
T.eq(Card.new(game,99,{map=99},"up"),nil,"no card inside a cave")
T.eq(Card.new(game,38,{map=36},"up"),nil,"no card in the open")
local card = Card.new(game,38,{map=99},"up")
T.eq(card.opacity,1,"starts under the blackout")
local all, shown = run(card)
T.check(all>=108 and all<=109 and shown==16,"in, wait and out ("..all..")")
pressed = true
all = run(Card.new(game,38,{map=99},"up"))
T.check(all>=48 and all<=50,"A skips the wait but not the fades ("..all..")")
pressed = false
local fall = Card.new(game,74,{map=114,stairs=62},"up")
local scene = {world={player={map=114,sprite=0}},height=function() return 8 end}
local hero = {x=1,z=1,dir="down",sprite=0}
fall:position(hero,scene)
T.check(hero.y==40 and hero.sprite==248,"the player hangs on the ladder")
for _ = 1, 100 do fall:update(game,1/30) end
hero = {x=1,z=1,dir="down",sprite=0}
fall:position(hero,scene)
T.check(hero.y==nil and hero.sprite==0,"and is down before the picture is gone")
Input.wasPressed = was

local rom = os.getenv("HEARTGOLD_ROM")
if rom and rom~="" then
  local f = assert(io.open(rom,"rb"))
  local real = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local original, sizes = love, {}
  local image = {setFilter=function() end,release=function(self) self.gone = true end}
  love = {image={newImageData=function(w,h,_,bytes) sizes[#sizes+1] = w.."x"..h.."/"..#bytes; return {release=function() end} end},
    graphics={newImage=function() return image end,setColor=function(_,_,_,a) sizes.a = sizes.a or a end,draw=function() end}}
  game.cart = real
  for first in pairs(seen) do
    local c = Card.new(game,38,{map=99},"up")
    c.picture = first
    c:draw()
  end
  T.check(#sizes==23 and sizes[1]=="256x192/196608","all pictures decode")
  love = original
end
T.finish()
