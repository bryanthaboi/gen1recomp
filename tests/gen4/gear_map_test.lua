-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/gear_map_test.lua
-- The Map Card: what is on it, the roaming Pokémon, the cursor, the edges,
-- both sizes, pulling at the map and the places that stay hidden.
local T=require("tests.harness").suite("HeartGold Map Card")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local GearMap=require("src.core.game4.GearMap")
local Input=require("src.core.Input")
local Calls=require("src.core.game4.Calls")
Input:init(true)
local text=require("src.core.game4.Dialogue").new(cart)
local sounds={}
local p={map=60,flags={},sprite=0,contacts={},vars={},trainers={}}
local gear={cart=cart,player=p,text=text,contacts={},tuning=true,
  audio={effect=function(_,id) sounds[#sounds+1]=id end}}
local function open(x,y,level) p.mapUnlock=level; return GearMap.new(gear,x,y) end
local function ticks(m,n) for _=1,n do m:update(1/30) end end
local function press(m,key,n) for _=1,n or 1 do m:keypressed(key); ticks(m,2) end end

-- New Bark Town is at 21,12 in the world.
local m=open(21,12,0)
T.same({m.x,m.y,m.left,m.top},{21,14,3,1},"the view starts around the player and stops at the edge")
T.eq(m:name(),text:message(279,require("src.core.game4.Maps").all[60].section),"New Bark Town")
T.same({m:point(21,14)},{8+18*8+4,8+13*8+4},"the square of the player on the screen")
press(m,"right")
T.same({m.x,m.left},{22,3},"a step to the east")
T.eq(m:name(),nil,"Kanto is a secret at first")
press(m,"right",9)
T.same({m.x,m.left},{25,3},"and the map ends before it")
m.x,m.y=25,10
T.check(m:name(),"but for Mt. Silver")
press(m,"down",20)
T.eq(m.y,17,"the lowest row")
press(m,"up",30)
T.same({m.y,m.top},{2,1},"the highest row")

m=open(21,12,1)
press(m,"right",20)
T.same({m.x,m.left},{28,6},"as far as Indigo Plateau")
m=open(21,12,2)
T.same({m.left,m.top},{10,1},"with all of Kanto the player is in the middle")
press(m,"right",40)
T.same({m.x,m.left},{44,22},"to the far end of Kanto")
m.x,m.y=32,13
T.eq(m:name(),text:message(279,require("src.core.game4.Maps").all[49].section),"Pallet Town")
press(m,"left",50)
T.same({m.x,m.left},{2,1},"and all the way back")

-- A held key keeps going, two updates a square.
m=open(14,8,0)
Input:keypressed("right")
ticks(m,6)
Input:keyreleased("right")
T.eq(m.x,17,"three squares in six updates")
gear.tuning=nil
press(m,"right",2)
T.eq(m.x,17,"nothing moves outside the map")
gear.tuning=true

-- The big map.
sounds={}
m=open(14,8,0)
m:keypressed("select")
ticks(m,4)
T.same({m.zoom,m.left,m.top,m.turn},{2,9,6,nil},"twelve by eight squares around the cursor")
T.same({m:point(14,10)},{8+5*16+8,8+4*16+8},"twice the size")
press(m,"left",6)
T.same({m.x,m.left},{8,7},"it moves before the edge")
T.check(m:mousepressed(230,100),"the glass")
ticks(m,4)
T.same({m.zoom,m.left,m.top},{1,1,2-1},"and small again")
T.same(sounds,{2371,2377},"both sounds")

-- A touch puts the cursor there, and pulling moves the map under it.
m=open(21,12,2)
T.check(m:mousepressed(8+5*8+1,8+4*8+1),"a touch on the map")
T.same({m.x,m.y},{15,5},"the square under it")
m:pull(8+5*8+1-10,8+4*8+1)
T.eq(m.left,12,"ten pixels are two squares")
m:pull(8+5*8+1-200,8+4*8+1)
T.eq(m.left,14,"until the cursor is at the edge")
m.anchor=nil
T.check(not m:mousepressed(230,75) and not m:mousepressed(4,60),"nothing beside it")
T.same({m.x,m.y},{15,5},"the cursor stays")

-- Everybody who roams is on the map, wherever that is.
p.roamers={["0"]={active=true,map=16},["1"]={active=false,map=33},["2"]={active=true,map=9}}
m=open(21,12,2)
T.eq(#m.roamers,2,"only those still free")
T.same({m.roamers[1].id,m.roamers[1].place.map,m.roamers[2].id,m.roamers[2].place.map},{0,16,2,9},"Raikou and Latias")
for _,map in ipairs(require("src.core.game4.field.Roamer").ROUTES) do
  p.roamers={["3"]={active=true,map=map}}
  m=open(21,12,2)
  local r=m.roamers[1]
  T.check(r and r.id==3,"Latios is on the map on "..map)
end
p.roamers=nil

-- Two places that are only there while the player is.
m=open(25,14,2)
m.x,m.y=25,17
T.check(m:name()~=text:message(279,226),"no ship in the sea")
p.map=309
T.eq(m:name(),text:message(279,226),"but aboard")
p.map=521
m.x,m.y=20,3
T.eq(m:name(),text:message(279,231),"the Sinjoh Ruins")
p.map=60
T.check(m:name()~=text:message(279,231),"and gone")

-- A trainer who wants to battle again, or has something, is marked.
local id
for i=1,74 do local e=Calls.entry(cart,i); if e and e.type==0 and i~=16 then id=i; break end end
local at=Calls.entry(cart,id).map
gear.contacts={id}
T.check(not m:wanted(at),"nobody waits")
Calls.seek(p,id,true)
T.check(m:wanted(at) and not m:wanted(60),"a rematch at the place of the trainer")
Calls.seek(p,id,false)
Calls.setGift(p,id,4)
T.check(m:wanted(at),"or a gift")

-- In the Pokégear: the cards with the strip, A or a touch into the map, B out.
do
  local Gear=require("src.core.game4.Gear")
  local Strip=require("tests.gen4.support.gear")
  local closed
  p.map,p.x,p.z,p.mapCard,p.gear,p.mapUnlock,p.radioCard=60,694,398,true,true,2,nil
  local card=Gear.new(cart,p,function() closed=true end)
  card.audio=gear.audio
  Strip.to(card,"map")
  local on=card.map
  T.check(on and card.tuning,"the Map Card")
  T.same({on.x,on.y},{21,14},"at New Bark Town")
  for _=1,3 do card:keypressed("right"); card:update(1/30); card:update(1/30) end
  T.same({on.x,card.map==on},{24,true},"the arrows are for the map now")
  card:keypressed("x")
  T.check(not closed and card.map==on and not card.tuning,"B goes back to the cards")
  card:keypressed("right")
  T.same({card.map==on,card.picked},{true,"phone"},"and the arrows are for them again")
  card:keypressed("z")
  Strip.wait(card)
  T.eq(card.map,nil,"the phone")
  card:mousepressed(240,340,1)
  Strip.wait(card)
  T.check(card.map and card.map~=on,"a touch on the strip")
  card:mousepressed(100,100,1)
  T.check(card.tuning and card.map.anchor,"a touch on the map goes in")
  card.map.anchor=nil
  card:mousepressed(440,240,1)
  T.eq(card.map.zoom,2,"the glass")
  card:mousepressed(480,340,1)
  T.check(closed,"and out")
end
T.finish()
