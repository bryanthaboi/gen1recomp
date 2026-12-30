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
  g.input:init(true,true)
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
g:gamepadpressed(nil,"y");g:gamepadreleased(nil,"y");step(g)
T.same(used,{1},"Y of a controller")
Input:overlayPressed("y");Input:overlayReleased("y");step(g)
T.same(used,{1,1},"Y of the touch pad")
g:joystickpressed(nil,4);g:joystickreleased(nil,4);step(g)
T.same(used,{1,1,1},"Y of an unknown controller")
g:gamepadpressed(nil,"rightshoulder");step(g)
g:gamepadpressed(nil,"y");step(g)
T.same(used,{1,1,1,2},"with R the second item")
Registered.use=original

-- src/field/field_control.c:151, src/start_menu.c:576
local Field=require("src.core.game4.FieldMenu")
local open=Field.new
Field.new=function() return setmetatable({update=noop},Field) end
g=fresh()
Input:overlayPressed("x");Input:overlayReleased("x");step(g)
T.check(Field.isRoot(g.menu),"X opens the menu")
g:gamepadpressed(nil,"x");g:gamepadreleased(nil,"x");step(g)
T.check(not g.menu,"and closes it")
g.dialog,g.pages,g.textTime="Hello",{},math.huge
g:keypressed("c");g:keyreleased("c");step(g)
T.check(g.dialog and not g.menu,"but not over a message")
Field.new=open

local pc={}
g=fresh()
g.pc=setmetatable({keypressed=function(_,key) pc[#pc+1]=key end},{__index=require("src.core.game4.field.PC")})
g.pc.game=g
local Flow=require("src.core.game4.Flow")
local flow=Flow.update
Flow.update=noop
Input:overlayPressed("y");Input:overlayReleased("y");step(g);step(g);step(g)
Flow.update=flow
T.same(pc,{"y"},"Y reaches the PC once")

-- A player's own buttons come before the new ones.
Input:init(true,true)
Input:applyBindings({a={key="c",pad="x"},y={key="k",pad="leftstick"}})
T.eq(Input.keyBindings.c,"a","a key that was taken stays taken")
T.eq(Input.padBindings.x,"a","and a button")
T.eq(Input.keyBindings.k,"y","Y can move")
T.eq(Input.padBindings.leftstick,"y","on a controller too")
Input:init(true)
Input:applyBindings({y={key="k",pad="y"}})
T.check(not Input.keyBindings.c and not Input.keyBindings.y and not Input.keyBindings.k
  and not Input.padBindings.x and not Input.padBindings.y and not Input.joyBindings[3],"other games have neither")
local rows={}
for _,row in ipairs(require("src.ui.BindingsMenu").DS_BUTTONS) do rows[#rows+1]=row.id end
T.eq(table.concat(rows,","),"up,down,left,right,a,b,x,y,start,select,l,r,speedDown,speedUp","both are in CONTROLS")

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
