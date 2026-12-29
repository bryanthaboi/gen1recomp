-- Trainers a mod thinks for in HeartGold.
package.path="./?.lua;./?/init.lua;"..package.path
local version=require("tests.gen4.support.johto").version
local path=os.getenv(version:upper().."_ROM")
if not path then print("HeartGold mod trainer AI skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local Support=require("tests.support.ds_ai")
require("src.core.GameVersion").set(version)
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"),version)
f:close()
local stock=require("tests.support.ds_ai_stock").heartgold(cart)
Support.write(version,stock,"FULL_RESTORE")
local r=require("tests.gen4.support.field_run").new(cart,require("tests.gen4.support.goldenrod_save")(0,155))
local game=r.game
require("src.mods.DSHost").start(game,version)
local p=game.player
local Battle=require("src.core.game4.battle.Battle")
local Rules=require("src.core.game4.battle.Rules")
local Roster=require("src.core.game4.battle.Roster")
local b
Support.run(T,game,stock,{
  item=23,
  start=function(id)
    p.party={{species=155,level=30,moves={150},pid=0,gender=0,ivs={15,15,15,15,15,15},ot="Ethan",otId=1}}
    Roster.prepare(cart,p)
    b=Battle.trainer(cart,p,tonumber(id))
    b.game,game.battle=game,b
    return b.foe
  end,
  move=function()
    local move=Rules.enemy(b,b.foe)
    for slot,own in ipairs(b.foe.moves) do if own==move then return slot end end
  end,
  act=function()
    local action=b:_choice(b.foe)
    if action.kind=="call" then return {kind="switch",index=action.to} end
    if action.kind=="trainerItem" then return {kind="item",item=action.item} end
  end,
  hurt=function(mon) mon.status="burn" end,
  facility=function(id)
    local trainer=require("src.core.game4.battle.Trainer").load(cart,p,tonumber(id))
    trainer.flags=7
    b=Battle.trainer(cart,p,trainer)
    b.game,game.battle=game,b
  end,
  pair=function(id)
    p.party={}
    for i=1,2 do
      p.party[i]={species=155,level=30,moves={150},pid=0,gender=0,ivs={15,15,15,15,15,15},ot="Ethan",otId=1}
    end
    Roster.prepare(cart,p)
    b=Battle.trainer(cart,p,tonumber(id))
    b.game,game.battle=game,b
    T.eq(b.double and true,true,"a double battle")
    return function(first)
      local mon=b:monAt(2,first and 1 or 2)
      local move,target=Rules.enemy(b,mon)
      for slot,own in ipairs(mon.moves) do if own==move then return slot,b:position(target)==1 end end
    end
  end,
})
T.finish("gen4_mod_ai")
