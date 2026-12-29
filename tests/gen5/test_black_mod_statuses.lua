-- Statuses of a mod in Black's battles.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod statuses skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local Support=require("tests.support.ds_statuses")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
Support.write("black")
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then require("src.mods.DSHost").start(game,"black") end
local Rules=require("src.core.game5.battle.Rules")
local b,p=game.battle,game.player
p.name,p.stage="Test",6
local log={}
local say=b.say
b.say=function(self,line,...) log[#log+1]=tostring(line) return say(self,line,...) end
local index={attack=2,defense=3,speed=4,spAtk=5,spDef=6}
local function settle()
  for _=1,160 do if b.mode~="message" then return end b:press("start") end
  error("the battle did not return to a selection")
end
local Status=require("src.mods.DSStatus")
local function hear(fn)
  log={}
  local co=coroutine.wrap(function() fn() return "over" end)
  for _=1,60 do if co()=="over" then break end end
  return table.concat(log,"|")
end
Support.run(T,game,{
  fresh=function()
    p.party={b:mon(501,30,31),b:mon(504,30,31)}
    for _,mon in ipairs(p.party) do mon.moves={{id=150,pp=40}} end
    b:heal(p)
    assert(b:begin(p,"wild",{species=143,level=40}))
    settle()
    b.foe.moves,b.foe.item={{id=150,pp=40}},nil
    return b.hero,b.foe
  end,
  use=function(user,target,id)
    return hear(function() b:attack(user,target,{id=id,pp=20}) end)
  end,
  turn=function(mon)
    return hear(function()
      b:attack(mon,mon==b.hero and b.foe or b.hero,{id=150,pp=20})
      Rules.residual(b,mon)
    end)
  end,
  stat=function(mon,stat) return Rules.stat(b,mon,index[stat]) end,
  odds=function() return require("src.core.game5.battle.Balls").chance(b,4) end,
  label=function(mon) return Status.label(Status.of(mon)) end,
  swap=function()
    for index=2,1,-1 do
      if b.mode~="commands" then b:press("b") end
      settle()
      b.cursor=3 b:press("a")
      T.eq(b.mode,"party","the party")
      b.cursor=index b:press("a") b:press("a")
      settle()
      T.eq(b.hero,p.party[index],"another one is out")
    end
    return b.hero
  end,
})
T.finish("gen5_mod_statuses")
