-- Balls, item effects and evolution methods of a mod in the real HeartGold game.
package.path="./?.lua;./?/init.lua;"..package.path
local version=require("tests.gen4.support.johto").version
local path=os.getenv(version:upper().."_ROM")
if not path then print("HeartGold mod mechanics skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local Support=require("tests.support.ds_mechanics")
require("src.core.GameVersion").set(version)
local f=assert(io.open(path,"rb"))
local bytes=f:read("*a")
f:close()
local Cart=require("src.import.gen4.Cart")
local vanilla,cart=Cart.open(bytes,version),Cart.open(bytes,version)
Support.write(version)
local r=require("tests.gen4.support.field_run").new(cart,require("tests.gen4.support.goldenrod_save")(0,155))
local game=r.game
require("src.mods.DSHost").start(game,version)
local probe=Support.check(T,game)
local p=game.player

local Capture=require("src.core.game4.battle.Capture")
local function wild(id)
  local b={cart=cart,game=game,turns=3,terrain=2,tile=2,player=p,random=function(n) return n and n or 0.99 end,
    foe={species=19,catchRate=45,level=20,hp=50,maxHp=100,primary=0,secondary=0,gender=0,weight=35,volatile={}},
    ally={species=16,level=20,gender=0,volatile={}}}
  return Capture.chance(b,id)
end
T.check(wild(3)>wild(2) or wild(3)>wild(4)*3,"a Ball has the mod's multiplier")
T.eq(wild(2),wild(1),"another always catches")

local Evolution=require("src.core.game4.Evolution")
local rat={species=19,level=20,moves={33},pid=0}
T.eq((Evolution.target(cart,p,rat)),nil,"the method says no")
T.eq(#probe.asked,1,"it was asked")
T.same({probe.asked[1].row.level,probe.asked[1].row.species,probe.asked[1].trigger.kind},{7,"MEW","levelup"},"with its row")
probe.full=true
local target,method=Evolution.target(cart,p,rat)
T.eq(target,151,"the method says yes")
T.eq(Evolution.trigger(method),"level","a level did it")
probe.full=false
T.eq((Evolution.target(vanilla,p,rat)),20,"another cartridge keeps its own")
T.eq((Evolution.target(cart,p,{species=64,level=20,moves={33},pid=0})),65,"a method of the cartridge is replaced")
T.eq(probe.level.check(game,{species=155,level=14,moves={33},pid=0},{param=14},{kind="levelup"}),true,"and one is callable")
T.eq(probe.level.check(game,{species=155,level=13,moves={33},pid=0},{param=14},{kind="levelup"}),false,"by its own rule")

local Medicine=require("src.core.game4.battle.Medicine")
T.eq(Medicine.listed(cart,92,1),true,"a targeted item is with the medicine")
T.eq(Medicine.listed(cart,88,4),true,"another with the battle items")
T.eq(Medicine.listed(cart,88,1),false,"alone")
for i=1,4 do T.check(not Medicine.listed(cart,90,i),"one not for battle is in none") end

local Inventory=require("src.core.game4.Inventory")
local Treat=require("src.core.game4.field.Treat")
local Roster=require("src.core.game4.battle.Roster")
local bare=require("tests.gen4.support.bag")
local text=require("src.core.game4.Dialogue").new(cart)
local function bag(id)
  local out=bare({cart=cart,player=p,messages=text,game=game,audio=game.audio,items={id},
    pocket=Inventory.pocket(id),onClose=function() end})
  p.inventory=p.inventory or {}
  p.inventory[tostring(id)]=2
  out:keypressed("z") out:keypressed("z")
  return out
end
local open=bag(88)
T.check(tostring(open.notice):find("Toot!",1,true),"USE runs an effect in the Bag: "..tostring(open.notice))
T.eq(Inventory.count(p,88),2,"which keeps the item")
T.eq(probe.used[#probe.used].itemId,"PEARL","it gets the item")
T.eq(probe.used[#probe.used].battle,nil,"outside a battle")
open=bag(89)
T.check(not tostring(open.notice):find("Charge",1,true),"one only for battle does nothing here")
T.eq(Inventory.count(p,89),2,"and stays")
open=bag(92)
T.check(open.party,"a targeted one opens the party")
local mon=p.party[1]
Roster.store(mon,Roster.mon(cart,mon))
local hp=mon.hp
open.party.cursor=1
open:keypressed("z")
for _=1,2000 do
  if not (open.party and open.party.errand) then break end
  open:update(1/30)
  open:keypressed("z")
  if Inventory.count(p,92)==1 then break end
end
T.eq(mon.hp,hp-1,"the Pokemon has it")
T.eq(Inventory.count(p,92),1,"and one is gone")
T.eq(probe.used[#probe.used].partySlot,1,"its place in the party")
T.check(Treat~=nil,"the party screen ran it")

-- In battle, from the pocket to the end of the turn.
local Battle=require("src.core.game4.battle.Battle")
local Rules=require("src.core.game4.battle.Rules")
p.party={{species=155,level=30,moves={150},pid=0,gender=0,ivs={15,15,15,15,15,15},ot="Ethan",otId=1},
  {species=19,level=30,moves={150},pid=0,gender=0,ivs={15,15,15,15,15,15},ot="Ethan",otId=1}}
Roster.prepare(cart,p)
local function advance(b)
  for _=1,60 do
    if b.phase=="done" or b.phase=="choose" then return b end
    b:keypressed("z")
    if b.anim or b.printer then b:update(3) end
  end
  error("the battle did not return to a selection")
end
local function start()
  local b=Battle.new(cart,p,16,30)
  b.game,game.battle=game,b
  b.log={}
  local display=b._display
  b._display=function(self,line,...) b.log[#b.log+1]=tostring(line) return display(self,line,...) end
  b.random=function(n) return math.ceil(n/2) end
  b.foe.moves={Rules.move(cart,150,b.foe.pp)}
  return advance(b)
end
local function said(b,line) return table.concat(b.log,"|"):find(line,1,true)~=nil end
p.inventory={["88"]=1,["89"]=1,["90"]=1,["92"]=3}
local b=start()
b.ally.hp=b.ally.hp-5
b:_save()
local before,turns=b.ally.hp,b.turns
T.check(b:useItem(92,1),"a targeted item in battle")
advance(b)
T.eq(b.ally.hp,before-1,"changes the one that is out")
T.eq(Inventory.count(p,92),2,"and is used up")
T.eq(b.turns,turns+1,"for a turn")
T.check(said(b,"It tastes odd."),"with its words")
T.check(probe.used[#probe.used].battle~=nil,"it gets the battle")
local reserve=p.party[2].hp
T.check(b:useItem(92,2),"or one that waits")
advance(b)
T.eq(p.party[2].hp,reserve-1,"which has it")
probe.answer="none"
T.eq(b:useItem(92,1),false,"no effect takes no turn")
T.eq(Inventory.count(p,92),1,"nor the item")
probe.answer,probe.fail=nil,true
T.eq(b:useItem(92,1),false,"an error neither")
probe.fail=nil
b:keypressed("z") b:keypressed("left") b:keypressed("z")
b.panel:_go("bag",4)
b:keypressed("z")
local listed={}
for _,id in ipairs(b.panel.items) do listed[id]=true end
T.check(listed[88] and listed[89] and not listed[90] and not listed[92],"the pocket for battle items")
for i,id in ipairs(b.panel.items) do if id==89 then b.panel.cursor=i end end
b:keypressed("z") b:keypressed("z")
advance(b)
T.check(said(b,"Charge!"),"one without a target needs no party")
T.eq(Inventory.count(p,89),0,"it is gone")
T.finish("gen4_mod_mechanics")
