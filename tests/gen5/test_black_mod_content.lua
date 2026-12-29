-- Species, moves and items changed by a mod in the real Black game.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod content skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local Support=require("tests.support.ds_content")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local bytes=f:read("*a")
f:close()
local Cart=require("src.import.gen5.Cart")
local vanilla,cart=Cart.open(bytes),Cart.open(bytes)
Support.roundtrip(T,vanilla,{cart=vanilla,text=require("src.core.game5.Text").new(vanilla)},5)
T.eq(vanilla.edits,nil,"reading changes nothing")

Support.write("black","ZONE_170","53","203:10","story:44:0","{0100:0}","ZONE_96")
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
local data=game.battle.data
data:personal(155) data:move(33) data:item(17)
if not game.mods then require("src.mods.DSHost").start(game,"black") end
Support.check(T,game)

local Records=require("src.world.game5.Records")
local Inventory=require("src.core.game5.Inventory")
local Progression=require("src.core.game5.Progression")
local old=require("src.core.game5.battle.Data").new(vanilla)
T.eq(data:move(33).power,1,"a battle has the new move")
T.eq(data:move(33).name,"Nudge","with its name")
T.eq(data:move(33).pp,20,"and PP")
T.eq(data:move(10).ailment,4,"a borrowed effect brings its condition")
T.eq(data:move(10).chance,100,"at the wanted chance")
local id,name=Records.lookup(game,"move",33)
T.eq(id..name,"TACKLENudge","the ID stays")
T.eq(Inventory.info(cart,17).price,50,"the price")
T.eq(game.text:get(54,17),"Juice","and name of an item")
T.eq(data:personal(155).base[1],200,"the new base")
T.eq(data:personal(155).kind,10,"and type")
T.eq(old:personal(155).base[1],39,"another cartridge keeps its own")
local before,after=old:trainer(53),data:trainer(53)
T.eq(game.text:get(190,53),"Probe","a trainer's new name")
T.eq(#after.party,2,"and party")
T.eq(after.party[2].item,17,"with an item")
T.eq(after.party[2].moves[1].id,57,"and a move")
T.eq(after.prize,99,"the money")
T.eq(after.class,before.class,"the class stays")
T.eq(#data:trainer(1).party,#old:trainer(1).party,"other trainers stay")
local area=game.field:zone(game.field:mapName(170)).encounter
for season=1,4 do T.eq(data:rate(area,1,season),77,"the wild rate in season "..season) end
local id,level=data:wildSlot(1,area,1,1)
T.eq(id,25,"the new species")
T.eq(level,9,"at its level")
T.eq(cart:member("a/1/2/6",area+1),vanilla:member("a/1/2/6",area+1),"other places stay")
local p=game.player
local mon=game.battle:mon(155,7,0)
p.party={mon}
T.check(Inventory.learns(cart,155,422),"it can be taught Surf")
Progression.level(data,p,mon)
T.eq(mon.id,25,"it evolves into something else")
mon=game.battle:mon(155,6,0)
Progression.level(data,p,mon)
local surf
for _,move in ipairs(mon.moves) do surf=surf or move.id==57 end
T.check(surf,"it learns the added move")
T.eq(cart:member("a/0/1/6",152),vanilla:member("a/0/1/6",152),"other species stay")
T.eq(require("src.mods.DSArt").sprite(155,false,"battle"),"mods/probe/front.png","its picture")
-- A save from before the mod, one from it, and one after it is gone.
local Profile=require("src.core.game5.Profile")
local Serializer=require("src.core.SaveSerializer")
local Battle=require("src.core.game5.Battle")
local plainBattle=Battle.new(vanilla)
local function adventure(battle)
  local q=Profile.new()
  q.name,q.stage,q.starter="Test",6,495
  q.party={battle:mon(495,10,0),battle:mon(155,20,0)}
  q.boxes={{[4]=battle:mon(155,20,0)}}
  return q
end
local function open(q,battle) return Profile.restore(assert(Serializer.decode(Serializer.encode(q))),game.field,battle) end
local first,why=open(adventure(plainBattle),plainBattle)
T.check(first,"the save is good: "..tostring(why))
local modded=open(first or {},game.battle)
T.check(modded,"it opens with the mod")
T.eq(modded and modded.boxes[1][4].maxHp,data:stat(modded.boxes[1][4],1),"and follows it")
modded.contentEdited=true
local back=open(modded,plainBattle)
T.check(back,"and opens without it")
T.eq(back and back.boxes[1][4].maxHp,first.boxes[1][4].maxHp,"as it was")
T.eq(back and back.contentEdited,nil,"without a mark")
modded.contentEdited=nil
T.eq(open(modded,plainBattle),nil,"a save nobody changed is still checked")
-- Type matchups, growth, text and songs.
local Rules=require("src.core.game5.battle.Rules")
local squirtle=game.battle:mon(7,20,0)
local charmander=game.battle:mon(4,20,0)
local b={data=data,stages={[squirtle]={},[charmander]={}}}
T.eq(Rules.multiplier(b,{kind=9},squirtle),2,"Fire is good against Water")
T.eq(Rules.multiplier(b,{kind=11},squirtle),2,"other matchups stay")
T.eq(Rules.multiplier(b,{kind=0},charmander),0,"Normal can't touch Fire")
T.eq(game.text:get(203,10),"Zap 12","text with a word of the mod's own")
T.eq(game.text:get(44,0,true),"{0100:0} says 12","and in the story")
T.eq(data:personal(1).exp[50],50000,"experience by the mod's curve")
p.map=game.field:mapName(170)
T.eq(require("src.core.game5.Story").fieldMusic(game),1100,"a place has the mod's song")
Support.sound(T,game,require("src.core.game5.Audio"),96,require("src.core.game4.audio.Sequence"))
T.finish("gen5_mod_content")
