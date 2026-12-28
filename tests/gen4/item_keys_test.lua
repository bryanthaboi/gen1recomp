-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/item_keys_test.lua
-- The buttons for registered items, and what else changes with the summary.
local T=require("tests.harness").suite("HeartGold item buttons")
local Game=require("src.core.Game4")
local Input=require("src.core.Input")
local Registered=require("src.core.game4.field.Registered")
local used={}
local original=Registered.use
function Registered.use(_,slot) used[#used+1]=slot;return true end
local function noop() end
local function fresh()
  used={}
  local g=Game.new()
  g.player={map=60,x=1,z=1,dir="down",party={},flags={},settings={1,0,0,0,0,0}}
  g.audio=setmetatable({},{__index=function() return noop end})
  g.input:init(true)
  g.player.playtime,g.scene=0,{lifting=noop,update=noop}
  g.events={update=noop,step=noop}
  g.world={step=noop,tile=function() return 0 end,objects=function() return {} end}
  return g
end
local function step(g) g:step(1/60) end

for key,slot in pairs({y=1,u=2}) do
  local g=fresh()
  g:keypressed(key)
  step(g)
  T.same(used,{slot},"the key "..key.." is item "..slot)
  step(g)
  T.eq(#used,1,"once")
end
local g=fresh()
g.battle={update=noop,keypressed=noop}
g:keypressed("y")
step(g)
g.battle=nil
step(g)
T.eq(#used,0,"a press in battle isn't kept")
g=fresh()
local got={}
g.menu,g.fieldPanel={allKeys=true,update=noop,keypressed=function(_,key) got[#got+1]=key end},true
for _,key in ipairs({"y","c"}) do g:keypressed(key);step(g) end
T.same(got,{"y","c"},"the Pokédex hears Y and X")
T.eq(#used,0,"and no item is used")
-- L and R turn the pockets, in the Bag itself and in one opened from a Mart
-- or from the party.
T.check(require("src.core.game4.Bag").allKeys,"the Bag wants L and R")
for _,where in ipairs({"menu","mart","party"}) do
  g=fresh()
  got={}
  local bag={allKeys=true}
  local menu={update=noop,keypressed=function(_,key) got[#got+1]=key end}
  if where=="menu" then menu.allKeys=true else menu.bag=bag end
  if where=="mart" then g.menu,g.fieldPanel=menu,true
  else g.menu={panel=menu,update=noop,action=function(_,_,key) menu:keypressed(key) end} end
  for _,key in ipairs({"q","e"}) do g:keypressed(key);step(g);g:keyreleased(key);step(g) end
  T.same(got,{"l","r"},"L and R reach the Bag of the "..where)
end
g=fresh()
g:face("y")
T.eq(g.extraKey,"y","Y of a controller")
local down=Input.isDown
Input.isDown=function(_,key) return key=="r" end
g:face("y")
T.eq(g.extraKey,"u","with R the second item")
Input.isDown=down
Registered.use=original

g=fresh()
g.hud={font={wrap=function(_,line) return {line} end}}
g:say("Coins: 5")
g.loose=true
g:advance("left")
T.check(g.dialog,"not while it is written")
g.textTime=math.huge
g:advance("left")
T.check(not g.dialog,"a direction puts an item's message away")
g:say("Hello")
g.textTime=math.huge
g:advance("left")
T.check(g.dialog,"but no other")

-- Where and when each kind of Pokémon joined.
local rom=os.getenv("HEARTGOLD_ROM")
if rom and rom~="" then
  local file=assert(io.open(rom,"rb"))
  local cart=require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  local Roster=require("src.core.game4.battle.Roster")
  local Egg=require("src.core.game4.field.Egg")
  local Loan=require("src.core.game4.field.Loan")
  local Maps=require("src.core.game4.Maps")
  local dialogue=require("src.core.game4.Dialogue").new(cart)
  local p={map=60,name="ETHAN",trainerId=1,sprite=0,flags={},party={{species=155,level=5,isStarter=true}},starter=155,box={},inventory={}}
  Roster.prepare(cart,p)
  local foe=Roster.mon(cart,{species=16,level=4,moves={33},gender=1})
  local record=Roster.catch(p,foe,4)
  record=type(record)=="table" and record or p.party[2]
  T.same({record.metLocation,record.metLevel},{Maps[60].section,4},"caught here")
  T.check(record.metDate,"today")
  T.same(p.seenGenders["16"],{1},"and its sex is in the Pokédex")
  local traded=Loan.record(cart,dialogue,0,9)
  T.same({traded.metLocation,traded.metLevel},{2001,9},"a trade counts as a link trade")
  T.check(Egg.receive,"Eggs are given")
end
T.finish()
