-- Move animations of a mod in the real HeartGold game.
package.path="./?.lua;./?/init.lua;"..package.path
local version=require("tests.gen4.support.johto").version
local path=os.getenv(version:upper().."_ROM")
if not path then print("HeartGold mod animations skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set(version)
local f=assert(io.open(path,"rb"))
local bytes=f:read("*a")
f:close()
local Cart=require("src.import.gen4.Cart")
local vanilla,cart=Cart.open(bytes,version),Cart.open(bytes,version)
local Support=require("tests.support.ds_battle_anims")
Support.roundtrip(T,vanilla)
Support.write(version,true)
local game=require("tests.gen4.support.field_run").new(cart,require("tests.gen4.support.goldenrod_save")(0,155)).game
require("src.mods.DSHost").start(game,version)
local probe=Support.check(T,game,{base="unknown move NOTHING",move="unknown move NOTHING",seq="seq[1].op",
  args="needs 1 args",ends="op 4"})
T.check(#probe.pound>5,"the rows of the cartridge: "..#probe.pound)
T.check(cart:member("a/0/1/0",45)==vanilla:member("a/0/1/0",43),"Growl looks like Leer")
T.check(cart:member("a/0/1/0",1)==vanilla:member("a/0/1/0",1),"Pound stays")
local script=assert(require("src.core.game4.battle.MoveScript").read(cart,33,false))
T.same({script.duration,script.sounds[1].id,script.sounds[1].at},{12,1500,12},"Tackle runs the mod's rows")
local info=require("src.core.game4.battle.Portrait")
local at=function(type,x,y) return {type=type,species=155,x=x,y=y,base=y,height=0,back=type==0,shadowHeight=0,info=info.timing(cart,155,false)} end
local record=require("src.core.game4.battle.anim.System").run(cart,"a/0/1/0",33,{battlers={[0]=at(0,64,112),[1]=at(1,192,50)},
  attacker=0,defender=1,variant=0,weather=0,length=function() return 1 end,cryLength=function() return 1 end})
T.check(record.length>=12 and record.length<20,"and so does the picture on the screen: "..record.length)
T.finish("HeartGold mod animations")
