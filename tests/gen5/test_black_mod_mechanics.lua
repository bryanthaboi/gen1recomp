-- Balls, item effects and evolution methods of a mod in the real Black game.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod mechanics skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local Support=require("tests.support.ds_mechanics")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local bytes=f:read("*a")
f:close()
local Cart=require("src.import.gen5.Cart")
local vanilla,cart=Cart.open(bytes),Cart.open(bytes)
Support.write("black")
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then require("src.mods.DSHost").start(game,"black") end
local probe=Support.check(T,game)
local b,p=game.battle,game.player
local Balls=require("src.core.game5.battle.Balls")
local Inventory=require("src.core.game5.Inventory")
local Progression=require("src.core.game5.Progression")

p.name,p.stage="Test",6
p.party={b:mon(501,30,31),b:mon(504,30,31)}
for _,mon in ipairs(p.party) do mon.moves={{id=150,pp=40}} end
p.inventory={}
for id,n in pairs({[2]=5,[3]=5,[88]=1,[89]=1,[90]=1,[92]=5}) do assert(Inventory.add(p,id,n)) end
p.balls,p.potions=3,1

local function settle()
  for _=1,120 do if b.mode~="message" then return end b:press("start") end
  error("the battle did not return to a selection")
end
local log={}
local function begin(kind,options)
  b:heal(p)
  assert(b:begin(p,kind,options))
  settle()
  b.foe.moves={{id=150,pp=40}}
end
local message=b.say
b.say=function(self,line,...) log[#log+1]=tostring(line) return message(self,line,...) end
local function said(line) return table.concat(log,"|"):find(line,1,true)~=nil end
begin("wild",{species=16,level=30})
T.eq(Balls.bonus(b,3),25.5,"a Ball has the mod's multiplier")
b.ballId=2
T.eq(Balls.throw(b),3,"another always catches")
T.eq(Balls.bonus(b,4),1,"the rest stay")

T.same({Balls.item(b)},{17,1,{17,88,89,92}},"the items for battle")
b:press("down") b:press("right")
b.cursor=2 b:press("a")
T.eq(b.mode,"bag","the Bag")
b.cursor=2 b:press("left")
T.eq((Balls.item(b)),92,"the other row turns")
local hp,turn=b.hero.hp,b.turn
b:press("a")
settle()
T.eq(b.hero.hp,hp-1,"a targeted item in battle")
T.eq(Inventory.count(p,92),4,"is used up")
T.eq(b.turn,turn+1,"for a turn")
local use=probe.used[#probe.used]
T.same({use.partySlot,use.itemId,use.battle==b},{1,"NUGGET",true},"it gets the battle")
probe.answer="none"
b.cursor=2 b:press("a") b.cursor=2 b:press("a")
settle()
T.eq(b.turn,turn+1,"no effect takes no turn")
T.eq(Inventory.count(p,92),4,"nor the item")
probe.answer=nil
if b.mode~="commands" then b:press("b") end
b.itemId=89
b.cursor=2 b:press("a") b.cursor=2 b:press("a")
settle()
T.eq(Inventory.count(p,89),0,"one without a target")
T.eq((Balls.item(b)),17,"the row goes back when it runs out")

local data=b.data
local rat=b:mon(19,20,0)
Progression.level(data,p,rat)
T.eq(rat.id,19,"the method says no")
local asked=probe.asked[#probe.asked]
T.same({asked.row.level,asked.row.species,asked.trigger.kind},{7,"MEW","levelup"},"with its row")
probe.full=true
rat.item=229
Progression.level(data,p,rat)
T.eq(rat.id,19,"an Everstone holds it back")
rat.item=0
Progression.level(data,p,rat)
T.eq(rat.id,151,"the method says yes")
T.eq(probe.evolved and probe.evolved.via,"level","a level did it")
probe.full=false
local rub=b:mon(19,20,0)
Progression.evolve(data,p,rub,{item=92})
T.eq(rub.id,25,"an item with a method of the mod")
local kadabra=b:mon(64,20,0)
Progression.level(data,p,kadabra)
T.eq(kadabra.id,65,"a method of the cartridge is replaced")
T.eq(probe.level.check(game,b:mon(495,17,0),{param=17},{kind="levelup"}),true,"and one is callable")
T.eq(probe.level.check(game,b:mon(495,16,0),{param=17},{kind="levelup"}),false,"by its own rule")

for id,want in pairs({[88]=true,[89]=false,[90]=true,[92]=true,[91]=false}) do
  T.eq(Inventory.usable(cart,id),want,"item "..id.." in the field")
end
T.eq(Inventory.usable(vanilla,17),true,"a Potion still is")
local Apps=require("src.core.game5.Apps")
local spoken={}
game.say=function(_,line) spoken[#spoken+1]=line end
local function pick(id,index)
  local co=coroutine.create(function() Apps.open(game,2,function() end) end)
  assert(coroutine.resume(co))
  assert(coroutine.resume(co,id))
  if index then assert(coroutine.resume(co,index)) end
  T.eq(coroutine.status(co),"dead","the Bag closes after item "..id)
end
p.inventory["89"]=1
pick(88)
T.eq(spoken[1],"Toot!","an effect runs from the Bag")
T.eq(Inventory.count(p,88),1,"and keeps the item")
pick(89)
T.eq(#spoken,1,"one only for battle does nothing here")
hp=p.party[2].hp
pick(92,2)
T.eq(p.party[2].hp,hp-1,"a targeted one asks who")
T.eq(Inventory.count(p,92),3,"and is used up")
T.finish("gen5_mod_mechanics")
