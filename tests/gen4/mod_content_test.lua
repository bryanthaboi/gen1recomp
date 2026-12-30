-- Species, moves and items changed by a mod in the two Johto editions.
package.path="./?.lua;./?/init.lua;"..package.path
local cart,bytes=require("tests.gen4.support.johto").open()
if not cart then print("Johto mod test skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local version=cart.version
local T=require("tests.modkit")
love.audio=nil
local Support=require("tests.support.ds_content")
require("src.core.GameVersion").set(version)
local Cart=require("src.import.gen4.Cart")
local vanilla=Cart.open(bytes,version)
-- The cartridge has one learnset out of order.
Support.unsorted="BANETTE.level1Moves BANETTE.learnset"
Support.roundtrip(T,vanilla,{cart=vanilla},4)
T.eq(vanilla.edits,nil,"reading changes nothing")

Support.write(version,"BELL_TOWER_2F","20","750:10","373:9","{0}","BELL_TOWER_10F")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local function save(...)
  local p=goldenrod(...)
  p.version=version
  return p
end
local r=require("tests.gen4.support.field_run").new(cart,save(0,155))
local game=r.game
require("src.mods.DSHost").start(game,version)
Support.check(T,game)

local Rules=require("src.core.game4.battle.Rules")
local Roster=require("src.core.game4.battle.Roster")
local Inventory=require("src.core.game4.Inventory")
local Evolution=require("src.core.game4.Evolution")
local Records=require("src.mods.gen4.Records")
T.eq(Rules.message(cart,750,33),"Nudge","menus show the new name")
T.eq(Rules.message(vanilla,750,33)~="Nudge",true,"another cartridge keeps its own")
T.eq(Records.name(game,"move",33),"TACKLE","the ID stays")
T.eq(Inventory.price(cart,17),50,"the price")
T.eq(Inventory.name(cart,17),"Juice","and name of an item")
local Trainer=require("src.core.game4.battle.Trainer")
local before,after=Trainer.load(vanilla,game.player,20),Trainer.load(cart,game.player,20)
T.eq(after.name,"Probe","a trainer's new name")
T.eq(#after.party,2,"and party")
T.eq(after.party[2].item,17,"with an item")
T.eq(after.party[2].moves[1].id,57,"and a move")
T.eq(#after.party[2].moves,1,"alone")
T.check(#after.party[1].moves>0,"the other keeps the moves of its level")
T.eq(after.prize,12*4*99,"the money")
T.eq(after.class,before.class,"the class stays")
T.eq(Trainer.load(cart,game.player,1).name,Trainer.load(vanilla,game.player,1).name,"other trainers stay")
local Wild=require("src.core.game4.battle.Wild")
local bank=require("src.core.game4.Maps").all[require("src.mods.gen4.Ids").mapNumber("BELL_TOWER_2F")].land
for hour,name in pairs({[6]="morning",[12]="day",[22]="night"}) do
  local out={}
  T.eq(Wild.slots(Wild.table(cart,bank),false,hour,out),77,"the wild rate in the "..name)
  T.check((out[25] or 0)>=20,"and the new species")
end
T.eq(Wild.table(cart,bank).u8(8),9,"at its level")
local wild=Cart.encounterArchive(cart)
local other=version=="soulsilver" and "a/0/3/7" or "a/1/3/6"
T.eq(cart:member(wild,bank+1),vanilla:member(wild,bank+1),"other places stay")
T.eq(cart:member(other,bank),vanilla:member(other,bank),"the other edition's encounters stay")
local p=game.player
local record={species=155,level=20,moves={33,52},ivs={0,0,0,0,0,0}}
local new,old=Roster.mon(cart,record),Roster.mon(vanilla,record)
T.eq(new.maxHp-old.maxHp,math.floor((400+0)*20/100)-math.floor(78*20/100),"HP follows the new base")
T.eq(new.moves[1].power,1,"a battle has the new move")
T.eq(new.moves[1].maxPP,20,"with its PP")
T.eq(new.primary,11,"and the new type")
record={species=155,level=8,moves={33}}
T.eq((Evolution.target(cart,p,record)),25,"it evolves into something else")
T.eq((Evolution.target(vanilla,p,record)),nil,"which the cartridge doesn't do")
local learned=Roster.newMoves(cart,{species=155,level=7,moves={33}})
T.eq(type(learned)=="table" and learned[1],57,"it learns the added move")
T.eq(cart:eggMoves(155)[1],150,"its egg move")
T.eq(#cart:eggMoves(155),1,"alone")
T.eq(#cart:eggMoves(152),#vanilla:eggMoves(152),"other egg moves stay")
T.eq(cart:member("a/0/0/2",152),vanilla:member("a/0/0/2",152),"other species too")
local shown=require("src.mods.DSArt").sprite(155,false,"battle")
T.eq(shown,"mods/probe/front.png","its picture")
T.eq(require("src.mods.DSArt").sprite(152,false,"battle"),nil,"others keep theirs")
-- A save from before the mod, one from it, and one after it is gone.
local SaveCheck=require("src.core.game4.SaveCheck")
local Serializer=require("src.core.SaveSerializer")
local function open(from,bytes)
  local out=assert(Serializer.decode(bytes))
  SaveCheck.prepare(from,out)
  return out
end
local plain=save(0,155)
plain.party={{species=155,level=20,moves={33,52},isStarter=true}}
plain.box={{species=155,level=20,moves={33}}}
SaveCheck.prepare(vanilla,plain)
plain.box[1].hp,plain.box[1].maxHp,plain.box[1].pp=20,Roster.mon(vanilla,plain.box[1]).maxHp,{["33"]=35}
plain=open(vanilla,Serializer.encode(plain))
T.eq(plain.contentEdited,nil,"a save without mods has no mark")
local modded=open(cart,Serializer.encode(plain))
T.eq(modded.box[1].maxHp,Roster.mon(cart,modded.box[1]).maxHp,"a boxed Pokemon follows the mod")
T.eq(modded.box[1].pp["33"],20,"and so does its PP")
T.eq(modded.contentEdited,true,"which the save remembers")
T.eq(select(2,SaveCheck.check(cart,modded)),nil,"it can be saved with the mod")
local back=open(vanilla,Serializer.encode(modded))
T.check(modded.box[1].maxHp>plain.box[1].maxHp,"with more HP")
T.eq(back.box[1].maxHp,plain.box[1].maxHp,"and without it")
T.eq(back.contentEdited,nil,"the mark goes")
T.eq(select(2,SaveCheck.check(vanilla,back)),nil,"and that save is good too")
-- Type matchups, growth, text and songs.
local Types=require("src.core.game4.battle.Types")
local function wet(primary,secondary) return {primary=primary,secondary=secondary or primary,volatile={},ability=0} end
T.eq(Types.multiplier(10,wet(11)),2,"Fire is good against Water")
T.eq(Types.multiplier(0,wet(10)),0,"Normal can't touch Fire")
T.eq(Types.multiplier(11,wet(10)),2,"other matchups stay")
T.eq(Types.weigh(100,10,wet(11)),200,"the damage follows")
T.eq(Types.weigh(100,0,wet(10,11)),1,"also for a new matchup")
T.eq(Rules.message(cart,750,10),"Zap 12","text with a word of the mod's own")
T.eq(game.dialogue and game.dialogue:message(373,9,"Ann") or require("src.core.game4.Dialogue").new(cart):message(373,9,"Ann"),"Ann says 12","and with a name")
T.eq(cart:member("a/0/0/3",3):byte(4*50+1)+cart:member("a/0/0/3",3):byte(4*50+2)*256,50000,"experience by the mod's curve")
local Audio=require("src.core.game4.Audio")
local audio=setmetatable({musicGain=0},Audio)
local before=game.audio
game.audio=audio
local map=require("src.mods.gen4.Ids").mapNumber("BELL_TOWER_2F")
audio:play(map)
T.eq(audio.id,1100,"a place has the mod's song")
audio:play(60)
T.eq(audio.id,require("src.core.game4.Maps").all[60].music,"another keeps its own")
game.audio=before
Support.sound(T,game,Audio,require("src.mods.gen4.Ids").mapNumber("BELL_TOWER_10F"),require("src.core.game4.audio.Sequence"))
T.finish("gen4_mod_content")
