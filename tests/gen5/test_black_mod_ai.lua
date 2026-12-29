-- Trainers a mod thinks for in Black.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod trainer AI skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local Support=require("tests.support.ds_ai")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local stock=require("tests.support.ds_ai_stock").black(cart)
Support.write("black",stock,"FULL_RESTORE")
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then require("src.mods.DSHost").start(game,"black") end
local AI=require("src.core.game5.battle.TrainerAI")
local b,p=game.battle,game.player
p.name,p.stage="Test",6
Support.run(T,game,stock,{
  item=23,
  start=function(id)
    p.party={b:mon(501,30,31)}
    p.party[1].moves={{id=150,pp=40}}
    b:heal(p)
    assert(b:begin(p,"trainer",{trainerId=tonumber(id)}))
    return b.foe
  end,
  move=function()
    local move=b:enemyMove()
    for slot,own in ipairs(b.foe.moves) do if own==move then return slot end end
  end,
  act=function()
    local action=AI.act(b,b.opponent,b.foe,{b.foe})
    if not action then return end
    if action.item then return {kind="item",item=action.item} end
    for index,mon in ipairs(b.opponent.party) do if mon==action.switch then return {kind="switch",index=index} end end
  end,
  hurt=function(mon) mon.status=4 end,
  facility=function(id)
    b:heal(p)
    assert(b:begin(p,"trainer",{facilityTrainer=b.data:trainer(tonumber(id))}))
  end,
  pair=function(id)
    p.party={b:mon(501,30,31),b:mon(504,30,31)}
    b:heal(p)
    assert(b:begin(p,"trainer",{trainerId=tonumber(id)}))
    for _=1,160 do if b.mode~="message" then break end b:press("start") end
    T.eq(#b.enemies,2,"a double battle")
    local Formation=require("src.core.game5.battle.Formation")
    return function(first)
      local mon=b.enemies[first and 1 or 2]
      local move,target=AI.move(b,mon,function(row) return Formation.targets(b,mon,row) end,b.opponent)
      for slot,own in ipairs(mon.moves) do if own==move then return slot,b.used[target]==true end end
    end
  end,
})
T.finish("gen5_mod_ai")
