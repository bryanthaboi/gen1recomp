-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/den_quiz_test.lua
-- The Master's questions on a running game: the list opens by itself beside
-- the question, B is no answer, and a tap or click on a line is one. The
-- Dragon's Den is opened for this test.
local T=require("tests.harness").suite("HeartGold Dragon's Den questions")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
Maps[288]=Maps.all[288]
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Game=require("src.core.Game4")
local Preferences=require("src.core.game4.Preferences")
local Profile=require("src.core.game4.Profile")
local World=require("src.core.game4.World")
local check,eq=T.check,T.eq
local function noop() end

local p=Profile.new(0,"Ethan")
p.party,p.box={{species=155,level=20,moves={33,43},isStarter=true}},{}
p.starter,p.map,p.x,p.z,p.dir=155,288,6,18,"up"
local game=Game.new()
game.input:init(true)
game.audio=setmetatable({},{__index=function() return noop end})
game.scene={lifting=noop,update=noop,height=function() return 0 end}
game.cart,game.world,game.strict=cart,World.new(cart,function() return 100 end),true
game.world:setPlayer(p)
game.dialogue=require("src.core.game4.Dialogue").new(cart)
game.font=require("src.core.game4.Font").new(cart)
game.hud=require("src.core.game4.Hud").new(cart,game.font)
local said
function game.onMessage(_,bank,id) said=bank.."/"..id end
game.player=p
Profile.prepare(p)
game:place()

-- Reads on without touching the question itself.
local function question(id)
  for _=1,6000 do
    if game.list then break end
    game:update(1/60)
    if said~="130/"..id and game.dialog and not game:isPrinting() then
      game.input:keypressed("z");game:update(1/60);game.input:keyreleased("z")
    end
  end
  check(game.list and said=="130/"..id and game.list.question and not game.dialog,"question "..id.." opens its list and stays")
  return game.list
end

local list=question(1)
for _,key in ipairs({"x","escape"}) do game:action(key);check(game.list==list,key.." is no answer") end
game:action("up");eq(list.cursor,3,"round to the last line");game:action("down");eq(list.cursor,1,"and back")
game:action("z")
-- Pressed at every update until the list is there, which it must not answer.
for _=1,2000 do
  if game.list then break end
  if game.dialog then game.input:keypressed("z");game.input:keyreleased("z") end
  game:update(1/60)
end
game:update(1/60)
check(game.list and said=="130/2","a button in a hurry doesn't answer")
list=question(2)
-- Both mouse and touch arrive in the pixels of the picture.
Preferences.touch=function(x,y) return x,y end
game:pointer(20,20)
check(game.list==list,"a tap beside the list is no answer")
game:pointer((list.left+20)*2,(list.top+16+8)*2)
check(not game.list,"a tap on the second line answers")
list=question(3)
game:touchpressed(1,(list.left+20)*2,(list.top+8)*2)
check(not game.list,"so does a finger")
question(3)
check(p.flags[tostring(0xDB)]==true,"the first line of the third is refused and asked again")

T.finish()
