-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/ball_capsules_hooks_test.lua
-- Where the rest of the game meets a Ball Capsule: battles, the PC, trades,
-- the Day Care, evolution, the Bag and the save.
local T=require("tests.harness").suite("HeartGold Ball Capsules elsewhere")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Animation=require("src.core.game4.battle.Animation")
local Capsules=require("src.core.game4.BallCapsules")
local Commands=require("src.core.game4.field.Commands")
local Evolution=require("src.core.game4.Evolution")
local Identity=require("src.core.game4.Identity")
local Inventory=require("src.core.game4.Inventory")
local PC=require("src.core.game4.field.PC")
local Roster=require("src.core.game4.battle.Roster")
local Run=require("tests.gen4.support.field_run")
local SaveCheck=require("src.core.game4.SaveCheck")
local Script=require("src.core.game4.field.Script")
local Shiny=require("src.core.game4.battle.Shiny")
local Trainer=require("src.core.game4.battle.Trainer")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local check,eq=T.check,T.eq

local r=Run.new(cart,goldenrod(0,155))
local p=r.p
p.party={}
for i,species in ipairs({155,16,290}) do
  local mon=Identity.new(cart,species)
  mon.species,mon.level,mon.pid=species,20,0x12345678
  p.party[i]=mon
end
Roster.prepare(cart,p)
Capsules.store(p,1,{{id=1,x=190,y=130},{id=0x32,x=200,y=60}})

-- Battles. The only trainer with a capsule in the US version is number 728.
local seals=Trainer.load(cart,p,728).party[1].seals
eq(#seals,4,"the seals of trainer 728")
eq(Trainer.load(cart,p,20).party[1].seals,nil,"others have none")
local function send(record)
  local mon=Roster.mon(cart,record)
  local b={animated=true,cart=cart,player=p,ally=mon,active=1,activeSlots={1},time=0}
  Animation.send(b,mon)
  return b.anim
end
local plain=send(p.party[1])
p.party[1].capsule=1
local sealed=send(p.party[1])
check(#plain.clouds>0 and not plain.seals,"the usual light")
check(#sealed.clouds==0 and #sealed.seals==1,"seals in its place")
eq(sealed.seals[1].at,sealed.open,"as the Ball opens")
eq(sealed.entry,plain.entry,"the Pokémon comes out as before")
check(sealed.length>=sealed.open+sealed.seals[1].length,"and the battle waits for the last one")
p.party[1].pid=Shiny.personality(p.trainerId)
sealed=send(p.party[1])
check(sealed.sparkle.at>=sealed.sealed,"a shiny one sparkles after them")

-- The PC keeps no capsules.
local shown
r.game.audio.effect=function(_,id) shown=id end
local pc=PC.new(r.game,function() end,0)
require("tests.gen4.support.boxes").press(pc,"z","z")
eq(pc.words.low,r.game.dialogue:message(25,29),"it has to come off first")
eq(shown,1523,"with a sound")
eq(#p.party,3,"it stays in the party")

-- A trade and the Day Care ask.
local s=Script.new(r.game)
for _,op in ipairs({566,551}) do
  p.party[1].capsule=1
  local thread=coroutine.create(function() Commands.run(s,op,0) end)
  local function go(...) return select(2,assert(coroutine.resume(thread,...))) end
  eq(go(),"party","who?")
  local kind=go(0)
  eq(kind,"text","off with the capsule?")
  eq(go(false),"party","No goes back")
  go(0);go(true)
  check(coroutine.status(thread)=="dead" and s.selection==0 and not p.party[1].capsule,"Yes takes it off")
end
p.party[1].capsule=1
local thread=coroutine.create(function() Commands.run(s,349) end)
coroutine.resume(thread);coroutine.resume(thread,0)
check(coroutine.status(thread)=="dead" and p.party[1].capsule==1,"anywhere else it stays on")

-- The other one out of a Nincada has none.
p.party[3].capsule=2
Inventory.add(p,4,1)
Evolution.after(cart,p,p.party[3],13)
check(p.party[4].species==292 and not p.party[4].capsule and p.party[3].capsule==2,"Shedinja")
Capsules.tidy(p)
eq(p.party[3].capsule,nil,"an empty one comes off")
check(SaveCheck.check(cart,p,r.w),"can be saved")
p.party[2].capsule=13
check(not SaveCheck.check(cart,p,r.w),"there are only twelve")
T.finish()
