-- Sprites, colors and letters of a mod in the real Black game.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod graphics skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Support=require("tests.support.ds_graphics")
Support.install()
love.graphics.newQuad=function() return {} end
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
local models,textures,taken=game.field.models,{},{}
local numbers={}
for number,texture in pairs(models) do if texture>0 then numbers[#numbers+1]=number end end
table.sort(numbers)
for _,number in ipairs(numbers) do
  if not taken[models[number]] then taken[models[number]]=true textures[#textures+1]=number end
end
local replaced,recolored,other=textures[1],textures[2],textures[3]
Support.write("black",tostring(replaced),tostring(recolored),tostring(("~"):byte()))
local Font=require("src.core.game5.Font")
local font=game.font
local tilde,letter=font:width("~"),font:width("A")
local Scene=require("src.core.game5.field.Scene")
local Art=require("src.core.game5.battle.Art")
local DSSprites=require("src.mods.DSSprites")
local function colors(species,shiny)
  local sprite=Art.new(cart):actor({id=species,shiny=shiny}).sprite
  local out={}
  for i,c in ipairs(sprite[shiny and "shiny" or "normal"].colors) do out[i]=c.r..","..c.g..","..c.b end
  return table.concat(out," ")
end
local function sprite(number)
  local image=setmetatable({cart=cart,sprites={}},Scene):sprite(models[number],"down",0)
  local out={}
  for i=0,image.w*image.h-1 do
    local p=image.p[i]
    out[#out+1]=p and p[1]..","..p[2]..","..p[3] or "-"
  end
  return table.concat(out," ")
end
local before={}
for _,species in ipairs({25,26}) do before[species]={[false]=colors(species,false),[true]=colors(species,true)} end
local native=sprite(recolored)
require("src.mods.DSHost").start(game,"black")
local p=game.player
p.stage,p.starter,p.name,p.season,p.townMap,p.gender=5,495,"Test",1,true,"boy"
p.party[1]=game.battle:mon(497,50,20)
game:scene("field")
game:place({map="zone:319",x=754,y=634,dir="up"})
require("src.core.game5.Lifecycle").enter(game,true)
Support.run(T,game,{map="ZONE_319",x=754,y=636,sprite=other,font=font,widthA=letter,widthTilde=tilde,
  object=function(id)
    for _,o in ipairs(game.field:actors(p)) do if o.id==id then return o end end
  end,
  scripted=function(id)
    return require("src.core.game5.field.Movement").new(game.field,p,{script=true,commands={}}):find(id)
  end,
  replaced=function() return DSSprites.picture(DSSprites.look(models[replaced]),"down",0) end,
  portrait=function(species,shiny) return before[species][shiny],colors(species,shiny) end,
  recolored=function() return native,sprite(recolored) end})
T.finish("Black mod graphics")
