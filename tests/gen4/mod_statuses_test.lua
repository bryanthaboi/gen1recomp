-- Statuses of a mod in HeartGold's battles.
package.path="./?.lua;./?/init.lua;"..package.path
local version=require("tests.gen4.support.johto").version
local path=os.getenv(version:upper().."_ROM")
if not path then print("HeartGold mod statuses skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local Support=require("tests.support.ds_statuses")
require("src.core.GameVersion").set(version)
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"),version)
f:close()
Support.write(version)
local r=require("tests.gen4.support.field_run").new(cart,require("tests.gen4.support.goldenrod_save")(0,155))
local game=r.game
require("src.mods.DSHost").start(game,version)
local p=game.player
local Battle=require("src.core.game4.battle.Battle")
local Rules=require("src.core.game4.battle.Rules")
local Roster=require("src.core.game4.battle.Roster")
local b
local function advance()
  for _=1,80 do
    if b.phase=="done" or b.phase=="choose" then return end
    b:keypressed("z")
    if b.anim or b.printer then b:update(3) end
  end
  error("the battle did not return to a selection")
end
Support.run(T,game,{
  fresh=function()
    p.party={}
    for i,species in ipairs({155,19}) do
      p.party[i]={species=species,level=30,moves={150},pid=0,gender=0,ivs={15,15,15,15,15,15},ot="Ethan",otId=1}
    end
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
    b.actions={{user=user,move=user.moves[1],target=target}}
    b:_advance()
    advance()
    return table.concat(b.log,"|")
  end,
  turn=function(mon)
    b.log={}
    mon.moves[1]=Rules.move(cart,150,mon.pp)
    mon.pp["150"]=20
    b.actions={{user=mon,move=mon.moves[1],target=mon},{kind="residual"}}
    b:_advance()
    advance()
    return table.concat(b.log,"|")
  end,
  stat=function(mon,stat)
    if stat=="speed" then return b:_speed(mon) end
    local a={user=mon,target=mon,special=stat~="defense"}
    require("src.core.game4.battle.Damage").basis(a)
    return a.defense
  end,
  odds=function() return require("src.core.game4.battle.Capture").chance(b,4) end,
  label=function(mon)
    return require("src.mods.DSStatus").label(require("src.core.game4.battle.Animation").status(b,mon))
  end,
  swap=function()
    for _,index in ipairs({2,1}) do
      local sent,old=b:_callIn(b.ally,index)
      b:_arrive(sent,sent,old,"switch")
    end
    return b.ally
  end,
})
T.finish("gen4_mod_statuses")
