-- Move effects of a mod in Black's battles.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod effects skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local Support=require("tests.support.ds_effects")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
Support.write("black")
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then require("src.mods.DSHost").start(game,"black") end
local probe=Support.check(T,game)
local Random=require("src.core.game5.battle.Random")
local b,p=game.battle,game.player
p.name,p.stage="Test",6
local log={}
local say=b.say
b.say=function(self,line,...) log[#log+1]=tostring(line) return say(self,line,...) end
local names={"PAR","SLP","FRZ","BRN","PSN"}
local index={attack=2,defense=3,speed=4,spAtk=5,spDef=6}
local function settle()
  for _=1,160 do if b.mode~="message" then return end b:press("start") end
  error("the battle did not return to a selection")
end
Support.run(T,probe,{
  fresh=function()
    p.party={b:mon(501,30,31)}
    p.party[1].moves={{id=150,pp=40}}
    b:heal(p)
    assert(b:begin(p,"wild",{species=143,level=40}))
    settle()
    b.foe.moves={{id=150,pp=40}}
    return b.hero,b.foe
  end,
  use=function(user,target,id)
    log={}
    local co=coroutine.wrap(function() b:attack(user,target,{id=id,pp=20}) return "over" end)
    for _=1,60 do if co()=="over" then break end end
    return table.concat(log,"|")
  end,
  stage=function(mon,stat) return b.stages[mon][index[stat]] or 0 end,
  status=function(mon) return names[mon.status] end,
  hurt=function(mon) mon.status=4 end,
  unlucky=function(fn)
    local old=Random.dice
    Random.dice=function(low,high) return high or low end
    fn()
    Random.dice=old
  end,
})
local DSBattle=require("src.mods.DSBattle")
local own
for id=1,559 do if DSBattle.effect(b,{id=id}) then own=id end end
T.check(own,"a move with an effect of the mod")
b.duel={}
T.check(not DSBattle.effect(b,{id=own}),"not against another player")
b.duel=nil
T.finish("gen5_mod_effects")
