-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/ball_capsules_test.lua
-- The Ball Capsule editor played with its keys and the stylus, the seal shop
-- and the seals that come out of a Ball.
local T=require("tests.harness").suite("HeartGold Ball Capsules")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Ball=require("src.core.game4.battle.Ball")
local Capsules=require("src.core.game4.BallCapsules")
local Dialogue=require("src.core.game4.Dialogue")
local Editor=require("src.core.game4.BallCapsuleEditor")
local Identity=require("src.core.game4.Identity")
local Records=require("src.core.game4.Records")
local Run=require("tests.gen4.support.field_run")
local SaveCheck=require("src.core.game4.SaveCheck")
local Script=require("src.core.game4.field.Script")
local SealMart=require("src.core.game4.SealMart")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local check,eq=T.check,T.eq
local text=Dialogue.new(cart)

local r,p,e,heard,left
local function fresh()
  r=Run.new(cart,goldenrod(0,155))
  p=r.p
  p.party={}
  for i,species in ipairs({155,16,19}) do
    local mon=Identity.new(cart,species)
    mon.species,mon.level=species,10+i
    p.party[i]=mon
  end
  require("src.core.game4.battle.Roster").prepare(cart,p)
  heard={}
  r.game.audio.effect=function(_,id) heard[#heard+1]=id end
end
local function heardOnly(...)
  local want=table.concat({...}," ")
  eq(table.concat(heard," "),want,"sounds")
  heard={}
end
local function ticks(n) for _=1,n or 1 do e:update(1/30) end end
local function key(...) for _,k in ipairs({...}) do e:action(k);ticks() end end
local function press(x,y) e:pointer(x,y);ticks() end
local function start()
  left=false
  e=Editor.new(r.game,function() left=true end)
  ticks(8)
  heard={}
end
local function design(n)
  local list={}
  for i,seal in ipairs(p.seals.capsules[tostring(n)] or {}) do list[i]=seal.id..":"..seal.x..","..seal.y end
  return table.concat(list," ")
end
-- What A on an entry of the menu does, after its eight ticks of blinking.
local function menu(n)
  key("z")
  for _=2,n do key("down") end
  key("z")
  ticks(10)
end
-- Where the stylus is, or nil once it is lifted.
local pen
local function stylus() e.stylus=function() if pen then return pen[1],pen[2] end end end
local function drag(x,y,u,v)
  pen={x,y}
  press(x,y)
  pen={u,v}
  ticks()
  pen=nil
  ticks()
end

-- The rules of the case.
fresh()
Capsules.change(p,3,5)
Capsules.change(p,1,98)
Capsules.store(p,2,{{id=1,x=190,y=70}})
eq(Capsules.room(p,1),0,"99 of a kind with those on capsules")
check(not Capsules.change(p,1,1),"no more fit")
check(Capsules.change(p,1,-98) and p.seals.owned["1"]==nil,"given away")
eq(#Capsules.kinds(p),2,"one on a capsule still counts as a kind")
check(not Capsules.change(p,3,-6) and Capsules.owned(p,3)==5,"all or none")
check(not Capsules.change(p,81,1),"there are eighty kinds")

-- Decorating with the stylus.
fresh()
for _,id in ipairs({1,2,3,29,43}) do Capsules.change(p,id,id==43 and 1 or 4) end
start()
eq(text:message(11,e.prompt),"Choose a Capsule.","the question")
key("right")
eq(e.number,2,"to the right")
key("left","left")
eq(e.number,12,"and round to the last")
key("down")
eq(e.number,12,"but not down out of the rows")
key("right")
heardOnly(1500,1500,1500,1500)
press(40,24)
check(e.menu and #e.menu.items==3,"touching one asks what to do with it")
heardOnly(1500)
key("z")
ticks(22)
check(e.editing and e.active,"decorating")
stylus()
heard={}
pen={19,22}
press(19,24)
eq(e.message,"Heart Seal A","the name of the one in the hand")
eq(Capsules.owned(p,1),3,"out of the case")
pen={190,70}
ticks()
pen=nil
ticks()
eq(e.message,"","put down")
heardOnly(1515,1514)
drag(75,24,200,80)
drag(19,48,190,60)
drag(75,48,150,170)
eq(Capsules.owned(p,29),4,"beside the capsule it goes back")
drag(19,72,190,130)
eq(Capsules.owned(p,43),0,"exactly 60 pixels away is still on it")
heard={}
drag(19,72,190,70)
eq(text:message(11,e.message),"There are no Seals left.","none left")
heardOnly(1522)
-- The second one lies over the first and is first in the design after sorting.
drag(190,70,190,75)
e:action("z")
ticks()
eq(e.message,12,"finished")
check(Records.get(p,2)>0,"which scores")
ticks(40)
check(not e.editing and e.prompt==7,"back at the capsules")
eq(design(1),"1:190,75 2:200,80 3:190,60 43:190,130","where they were put")
key("right")
eq(design(1),"1:190,75 43:190,130 3:190,60 2:200,80","the front one comes first")
eq(design(2),"","the next is empty")
key("left")

-- Quit without changes, then after a change.
menu(2)
check(e.editing==true or e.black>0,"decorating again")
ticks(14)
stylus()
heard={}
key("x")
ticks(16)
check(not e.editing and not e.question,"nothing changed, so nobody asks")
heardOnly(1501)
menu(2)
ticks(14)
stylus()
drag(200,80,30,30)
eq(Capsules.owned(p,2),4,"one is off")
key("x")
ticks(6)
check(e.question,"changes: quit without them?")
key("down","z")
ticks(16)
check(e.editing and e.active and not e.question,"No goes on")
key("x")
ticks(6)
press(210,60)
ticks(16)
eq(e.message,12,"Yes says the same as OK")
ticks(40)
eq(design(1),"1:190,75 43:190,130 3:190,60 2:200,80","and all is as before")
eq(Capsules.owned(p,2),3,"in the case too")

-- The same with the pad alone.
fresh()
Capsules.change(p,1,9)
for id=10,18 do Capsules.change(p,id,9) end
start()
menu(1)
ticks(14)
stylus()
eq(e.pages,2,"ten kinds are two pages")
key("down")
check(e.focus.case==1,"the frame starts at the first seal")
key("z")
check(e.held and e.pad,"in the hand")
key("left","left","up","z")
check(not e.held and e.focus.slot,"put down")
heard={}
key("x")
ticks(6)
key("x")
ticks(40)
check(e.editing,"B at the question is No")
e.focus=nil
key("z")
ticks(40)
eq(design(1),"1:188,69","moved by a pixel each time")
menu(2)
ticks(14)
stylus()
key("down")
for _=1,8 do
  if e.focus.button==2 then break end
  key(e.focus.button==1 and "right" or "down")
end
eq(e.focus.button,2,"down to the button of the next page")
heard={}
key("z")
eq(e.page,1,"the next page")
eq(e:kind(1),17,"with the ninth kind")
heardOnly(1732)
ticks(8)
for i=0,6 do drag(19,24,180+i,70) end
local count=0
for i=1,8 do if e.slots[i] then count=count+1 end end
eq(count,8,"eight at most")
heard={}
drag(19,24,190,70)
eq(text:message(11,e.message),"There’s no more room!","no room for a ninth")
heardOnly(1522)

-- The preview.
heard={}
key("select")
ticks(6)
check(e.show and e.show.mon==p.party[1],"the first Pokémon shows them")
eq(e.dark,10,"the case goes dark")
local n=0
while e.show and n<600 do ticks();n=n+1 end
check(n>100 and n<400,"and goes back: "..n)
heardOnly(1501,1733)
ticks(6)
check(e.active and e.dark==0,"decorating goes on")
key("z")
ticks(40)

-- Onto a Pokémon.
menu(1)
ticks(12)
check(e.party,"the party asks who")
p.party[2].egg=true
key("right","z")
check(not e.party.buttons,"not an Egg")
key("left","z")
eq(#e.party.buttons,2,"Set or Quit")
key("z")
eq(e.party.notice,118,"set")
eq(p.party[1].capsule,1,"it wears the first")
key("z")
ticks(16)
check(not e.party and e.number==1 and not left,"and the capsules again")
key("z")
eq(e.menu.items[1],3,"now it can come off")
key("x")
key("right")
menu(1)
ticks(14)
stylus()
drag(19,24,190,70)
key("z")
ticks(40)
menu(1)
ticks(12)
key("z","z")
eq(e.party.notice,119,"two don't fit")
eq(p.party[1].capsule,1,"it keeps its own")
key("z")
ticks(16)

-- Changing places.
menu(3)
eq(e.prompt,10,"which other one?")
key("down","z")
eq(e.message,11,"switched")
key("z")
eq(e.number,6,"the cursor went along")
check(design(2)=="" and design(6)~="","the designs changed places")
key("up","left")
menu(3)
press(152,136)
eq(e.message,11,"a touch picks and confirms")
key("z")
eq(p.party[1].capsule,11,"the wearer keeps the design")
eq(e.number,11,"at the third row")
menu(3)
heard={}
key("x")
heardOnly(1501)
eq(e.prompt,7,"B leaves them")
menu(1)
eq(e.message,9,"taken off")
eq(p.party[1].capsule,nil,"for good")
press(5,5)
check(not e.message,"any touch goes on")

-- A capsule that loses its last seal comes off by itself.
p.party[1].capsule=11
menu(2)
ticks(14)
stylus()
for i=1,8 do local seal=e.slots[i];if seal then drag(seal.x,seal.y,20,180) end end
key("z")
ticks(40)
eq(p.party[1].capsule,nil,"nothing to wear")
eq(p.seals.capsules["11"],nil,"an empty one takes no room in the save")
key("x")
ticks(8)
check(left,"and out")

-- Continue brings all of it back.
fresh()
Capsules.change(p,5,3)
Capsules.store(p,4,{{id=5,x=200,y=60},{id=80,x=255,y=0}})
p.party[2].capsule=4
r.ev.thread=nil
eq(select(2,SaveCheck.check(cart,p,r.w)),nil,"a save that Continue takes")
check(r:continue(),"Save and Continue")
eq(r.p.party[2].capsule,4,"still worn")

-- The PC's own script: no entry without seals, then into the editor and out.
fresh()
local s=Script.new(r.game)
s.bank=40
local Index=require("src.core.game4.field.ops.Index")
Index.ops[572].run(s,0x8004)
eq(s:get(0x8004),0,"no seals, so the PC says no")
Capsules.change(p,1,1)
Index.ops[572].run(s,0x8004)
eq(s:get(0x8004),1,"with one it opens")
local thread=coroutine.create(Index.ops[156].run)
assert(coroutine.resume(thread,s))
check(r.game.pc and getmetatable(r.game.pc)==Editor,"the editor")
e=r.game.pc
ticks(8)
key("escape")
ticks(8)
eq(r.game.pc,nil,"closed")

-- The shop.
fresh()
p.money=1250
local shop
local closed
local function open(n) shop=SealMart.new(r.game,function() closed=true end,n) end
for n=0,6 do
  open(n)
  eq(#shop.items,7,"seven kinds")
end
open(0)
shop:keypressed("right");shop:keypressed("z")
shop:keypressed("down")
eq(shop.quantity,12,"as many as the money buys")
shop:keypressed("up");shop:keypressed("up")
heard={}
shop:keypressed("z");shop:keypressed("z")
eq(shop.notice,text:message(435,23,{text:message(16,8)}) ,"into the case")
heardOnly(1500,1603)
check(p.money==1050 and Capsules.owned(p,8)==2,"paid")
shop:keypressed("z")
Capsules.change(p,8,96)
shop:keypressed("z");shop:keypressed("up");shop:keypressed("z")
eq(shop.notice,text:message(435,24),"no room for two")
shop:keypressed("z")
p.money=99
shop:keypressed("z")
eq(shop.notice,text:message(435,11),"too poor")
shop:keypressed("z");shop:keypressed("x")
check(closed,"left")

-- In battle. Letters come together, others from the middle outwards.
local function first(show)
  for i,frame in ipairs(show.record) do if #frame.parts>0 then return i end end
end
local x,y=Ball.light(false)
local near=Capsules.show(cart,{{id=1,x=190,y=70}},x,y,10)
local far=Capsules.show(cart,{{id=1,x=190,y=130}},x,y,10)
local letter=Capsules.show(cart,{{id=0x32,x=190,y=70}},x,y,10)
eq(first(far)-first(near),20,"the outermost come 20 ticks later")
eq(far.length-near.length,20,"and last as long")
eq(first(letter)-first(near),8,"letters come after 8")
for id=1,80 do
  local show=Capsules.show(cart,{{id=id,x=190,y=70}},x,y,0)
  if show.length<10 or show.length>120 then check(false,"seal "..id.." lasts "..show.length) end
end
local b={cart=cart,player=p}
local a={length=30}
check(not Capsules.open(b,a,p.party[1],nil,22,false) and not a.seals,"no capsule, so the usual light")
Capsules.store(p,1,{{id=1,x=190,y=130}})
p.party[1].capsule=1
check(Capsules.open(b,a,p.party[1],nil,22,true) and #a.seals==1,"seals instead")
eq(a.length,22+far.length,"the battle waits for them")
p.settings=p.settings or {}
local setting=p.settings[2]
p.settings[2]=1
a={length=30}
check(Capsules.open(b,a,p.party[1],nil,22,true) and not a.seals,"not with battle scenes off")
p.settings[2]=setting
local foes=Capsules.trainer(cart,2)
eq(#foes,8,"a trainer's capsule")
check(Capsules.open(b,a,nil,{seals=foes},22,false) and #a.seals==1,"trainers have them too")
eq(Capsules.trainer(cart,0),nil,"most have none")
T.finish()
