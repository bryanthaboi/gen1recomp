-- Move effects of a mod in HeartGold's battles.
package.path="./?.lua;./?/init.lua;"..package.path
local version=require("tests.gen4.support.johto").version
local path=os.getenv(version:upper().."_ROM")
if not path then print("HeartGold mod effects skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local Support=require("tests.support.ds_effects")
require("src.core.GameVersion").set(version)
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"),version)
f:close()
Support.write(version)
local r=require("tests.gen4.support.field_run").new(cart,require("tests.gen4.support.goldenrod_save")(0,155))
local game=r.game
require("src.mods.DSHost").start(game,version)
local probe=Support.check(T,game)
local p=game.player
local Battle=require("src.core.game4.battle.Battle")
local Rules=require("src.core.game4.battle.Rules")
local Roster=require("src.core.game4.battle.Roster")
local b
local names={burn="BRN",poison="PSN",toxic="TOX",paralyze="PAR",sleep="SLP",freeze="FRZ"}
local function advance()
  for _=1,80 do
    if b.phase=="done" or b.phase=="choose" then return end
    b:keypressed("z")
    if b.anim or b.printer then b:update(3) end
  end
  error("the battle did not return to a selection")
end
Support.run(T,probe,{
  fresh=function()
    p.party={{species=155,level=30,moves={150},pid=0,gender=0,ivs={15,15,15,15,15,15},ot="Ethan",otId=1}}
    Roster.prepare(cart,p)
    b=Battle.new(cart,p,143,40)
    b.game,game.battle=game,b
    b.log={}
    local display=b._display
    b._display=function(self,line,...) b.log[#b.log+1]=tostring(line) return display(self,line,...) end
    b.random=function(n) return n and math.ceil(n/2) or 0.5 end
    b.foe.moves,b.foe.holds={Rules.move(cart,150,b.foe.pp)},nil
    advance()
    return b.ally,b.foe
  end,
  use=function(user,target,id)
    b.log={}
    user.moves[1]=Rules.move(cart,id,user.pp)
    user.pp[tostring(id)]=20
    b.actions={{user=user,move=user.moves[1],target=target},{kind="residual"}}
    b:_advance()
    advance()
    return table.concat(b.log,"|")
  end,
  stage=function(mon,stat) return mon.stages[({spAtk="specialAttack"})[stat] or stat] or 0 end,
  status=function(mon) return names[mon.status] end,
  hurt=function(mon) mon.status="burn" end,
  unlucky=function(fn)
    local old=b.random
    b.random=function(n) return n or 0.99 end
    fn()
    b.random=old
  end,
})
T.finish("gen4_mod_effects")
