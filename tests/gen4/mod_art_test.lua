-- Pictures, icons and levels that mods replace in the real HeartGold game.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("HEARTGOLD_ROM")
if not path then print("HeartGold mod art skipped (set HEARTGOLD_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local DSHost=require("src.mods.DSHost")
require("src.core.GameVersion").set("heartgold")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Art","version":"1.0",
  "api":3,"games":["heartgold"],"entry":"main.lua"}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  local out=mod.exports
  out.ui=mod.ui
  out.calls,out.force={}, {}
  for _,name in ipairs({"pokemon.sprite","pokemon.icon","pokemon.level_visible"}) do
    mod.hooks:wrap(name,function(nextLink,value,ctx)
      out.calls[name]={value,ctx}
      if out.force[name]~=nil then return out.force[name] end
      return nextLink(value,ctx)
    end)
  end
]])
local r=require("tests.gen4.support.field_run").new(cart,require("tests.gen4.support.goldenrod_save")(0,155))
local game=r.game
DSHost.start(game,"heartgold")
local probe=assert(game.mods and game.mods.exports.probe)
local drawn={}
local function thing(tag)
  return setmetatable({tag=tag,getDimensions=function() return 32,64 end,getPixel=function() return 0,0,0,0 end},
    {__index=function() return function() end end})
end
love.image={newImageData=function(a) return thing(a) end}
for _,name in ipairs({"newQuad","newCanvas"}) do love.graphics[name]=thing end
love.graphics.newImage=function(source) return thing(type(source)=="string" and source or "rom") end
love.graphics.draw=function(image) drawn[#drawn+1]=type(image)=="table" and image.tag end
local function shows(fn)
  drawn={}
  fn()
  for _,tag in ipairs(drawn) do if tag=="mods/probe/own.png" then return true end end
  return false
end
local Portrait=require("src.core.game4.battle.Portrait")
local Widgets=require("src.core.game4.battle.Widgets")
local mon=game.player.party[1]
local native=Portrait.get(cart,25,true,1,false,false,"battle",mon)
local call=probe.calls["pokemon.sprite"]
T.eq(call[1],"heartgold/pokemon/back/PIKACHU","the vanilla name of a picture")
T.eq(call[2].species,"PIKACHU","canonical species")
T.eq(call[2].side,"back","side")
T.eq(call[2].kind,"battle","kind")
T.eq(call[2].mon.species,"CYNDAQUIL","the live Pokemon as a record")
probe.force["pokemon.sprite"]="mods/probe/own.png"
T.check(Portrait.get(cart,25,true,1,false,false,"battle",mon)~=native,"another picture is used")
probe.force["pokemon.sprite"]=nil
T.eq(Portrait.get(cart,25,true,1,false,false,"battle",mon),native,"and the cartridge's comes back")

local ui=Widgets.new(cart)
T.check(not shows(function() ui:icon(mon,0,0,0) end),"the cartridge's icon")
T.eq(probe.calls["pokemon.icon"][1],"heartgold/icons/CYNDAQUIL","the vanilla name of an icon")
T.eq(probe.calls["pokemon.icon"][2].kind,"icon","icon kind")
probe.force["pokemon.icon"]="mods/probe/own.png"
T.check(shows(function() ui:icon(mon,0,0,0) end),"another icon is drawn")
probe.force["pokemon.icon"]=false
drawn={}
ui:icon(mon,0,0,0)
T.eq(#drawn,0,"false draws no icon")

ui:level(mon,0,0,"battle.enemy")
T.eq(probe.calls["pokemon.level_visible"][2].where,"battle.enemy","where the level is")
T.eq(probe.calls["pokemon.level_visible"][1].level,mon.level,"whose level it is")
T.check(#drawn>0,"the level is drawn")
probe.force["pokemon.level_visible"]=false
drawn={}
ui:level(mon,0,0,"battle.enemy")
T.eq(#drawn,0,"false hides the level")
local party=require("src.core.game4.Party").new(cart,game.player)
party:draw()
T.eq(probe.calls["pokemon.level_visible"][2].where,"party","the party asks too")
probe.force["pokemon.icon"]=nil
drawn={}
T.eq(probe.ui.PokemonIcon.draw(game,{species="PIKACHU",hp=5,maxHp=10},0,0),true,"mod.ui.PokemonIcon")
T.check(#drawn==1 and probe.calls["pokemon.icon"][2].species=="PIKACHU","draws the cartridge's icon")
T.eq(probe.ui.PokemonIcon.draw(game,{species="NOBODY",hp=5,maxHp=10},0,0),false,"an unknown species is refused")
DSHost.close(game)
T.finish()
