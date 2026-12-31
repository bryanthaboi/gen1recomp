-- Move animations of a mod in the real Black game.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod animations skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Support=require("tests.support.ds_battle_anims")
Support.write("black",false)
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then require("src.mods.DSHost").start(game,"black") end
Support.check(T,game,{base="unknown move NOTHING",move="unknown move NOTHING",seq="seq"})
local Timing=require("src.core.game5.battle.Timing")
local Sound=require("src.core.game5.battle.Sound")
local source,target={id=495,hp=1},{id=504,hp=1}
local battle=setmetatable({hero=source,foe=target,p={},cart=cart,format=0,stages={[source]={},[target]={}}},{__index=game.battle})
local function event(id)
  local e={kind="move",move=game.battle:move(id),source=source,target=target}
  e.scene=require("src.core.game5.battle.MoveScene").open(battle,e)
  return e
end
local growl,leer,pound=event(45),event(43),event(1)
T.eq(Timing.impact(growl),Timing.impact(leer),"Growl takes as long as Leer")
T.eq(growl.move.id,45,"and is still Growl")
T.eq(Timing.shown(pound),1,"Pound stays")
local function heard(e)
  local out={}
  local audio={effect=function() end}
  local players={sound=function(_,c) out[#out+1]=c.id end,slide=function() end,cry=function(_,id) out[#out+1]="cry"..id end}
  e.scene.audio={script=function() return players end}
  Sound.update({audio=audio,effect=e,p={}},0,5)
  return out
end
T.same(heard(growl),heard(leer),"with the same sounds")
T.finish("Black mod animations")
