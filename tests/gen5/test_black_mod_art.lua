-- Pictures, icons and levels that mods replace in the real Black game.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod art skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local DSHost=require("src.mods.DSHost")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Art","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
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
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then DSHost.start(game,"black") end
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
local mon=game.battle:mon(497,50,20)
game.player.party[1]=mon
local function sprite() game.battle:sprite(mon,10,10,1,0,true,true,nil,nil,nil,"battle") end
T.check(not shows(sprite),"the cartridge's picture")
local call=probe.calls["pokemon.sprite"]
T.eq(call[1],"black/pokemon/back/SERPERIOR","the vanilla name of a picture")
T.eq(call[2].species,"SERPERIOR","canonical species")
T.eq(call[2].side,"back","side")
T.eq(call[2].kind,"battle","kind")
T.eq(call[2].mon.level,50,"the live Pokemon as a record")
probe.force["pokemon.sprite"]="mods/probe/own.png"
T.check(shows(sprite),"another picture is drawn")

local function party() game.battle:drawParty(game.player,1,0) end
T.check(not shows(party),"the cartridge's icon")
T.eq(probe.calls["pokemon.icon"][1],"black/icons/SERPERIOR","the vanilla name of an icon")
T.eq(probe.calls["pokemon.level_visible"][2].where,"party","where the level is")
local count=#drawn
probe.force["pokemon.level_visible"]=false
party()
T.check(#drawn-count<=count,"false hides the level")
probe.force["pokemon.icon"]="mods/probe/own.png"
T.check(shows(party),"another icon is drawn")
probe.force["pokemon.icon"]=nil
drawn={}
T.eq(probe.ui.PokemonIcon.draw(game,{species="PIKACHU",hp=5,maxHp=10},0,0),true,"mod.ui.PokemonIcon")
T.check(#drawn==1 and probe.calls["pokemon.icon"][2].species=="PIKACHU","draws the cartridge's icon")
T.eq(probe.ui.PokemonIcon.draw(game,{species="NOBODY",hp=5,maxHp=10},0,0),false,"an unknown species is refused")
DSHost.close(game)
T.finish()
