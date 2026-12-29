-- Sprites, colors and letters of a mod in the real HeartGold game.
package.path="./?.lua;./?/init.lua;"..package.path
local version=require("tests.gen4.support.johto").version
local path=os.getenv(version:upper().."_ROM")
if not path then print("HeartGold mod graphics skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set(version)
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"),version)
f:close()
local Support=require("tests.support.ds_graphics")
Support.install()
Support.write(version,"2","3",tostring(0x1c3))
local Font=require("src.core.game4.Font")
local font=Font.new(cart)
local tilde,letter=font:width("~"),font:width("A")
local Portrait=require("src.core.game4.battle.Portrait")
local Actors=require("src.core.game4.Actors")
local DSSprites=require("src.mods.DSSprites")
local p=require("tests.gen4.support.goldenrod_save")(0,155)
p.map,p.x,p.z,p.dir=185,8,13,"up"
local r=require("tests.gen4.support.field_run").new(cart,p)
local game=r.game
game.scene.height=function(_,...) return game.world:height(...) end
local before={}
for _,species in ipairs({25,26}) do
  before[species]={[false]=Portrait.decode(cart,species),[true]=Portrait.decode(cart,species,false,false,nil,nil,true)}
end
local native=Actors.new(cart):frame(3,"down",0).rgba
game.adopted={player=game.player}
require("src.mods.DSHost").start(game,version)
game.mods.modSave=game.player.modData
Support.run(T,game,{map="GOLDENROD_POKECENTER_1F",x=9,y=13,sprite=5,font=font,widthA=letter,widthTilde=tilde,
  object=function(id)
    for _,o in ipairs(game.world:objects(185)) do if o.id==id then return o end end
  end,
  replaced=function() return DSSprites.picture(2,"down",0) end,
  portrait=function(species,shiny)
    return before[species][shiny],(Portrait.decode(cart,species,false,false,nil,nil,shiny,DSSprites.monRamp(species,shiny)))
  end,
  recolored=function() return native,Actors.new(cart):frame(3,"down",0).rgba end})
T.finish("HeartGold mod graphics")
