-- A type that a mod adds to the two Johto editions, through the public API.
package.path="./?.lua;./?/init.lua;"..package.path
local cart,bytes=require("tests.gen4.support.johto").open()
if not cart then print("Johto new types test skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local version=cart.version
local T=require("tests.modkit")
love.audio=nil
local Cart=require("src.import.gen4.Cart")
local DSHost=require("src.mods.DSHost")
local Estimate=require("src.core.game4.battle.Estimate")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local Runtime=require("src.mods.Runtime")
local TypeList=require("src.core.game4.TypeList")
local Types=require("src.core.game4.battle.Types")
require("src.core.GameVersion").set(version)

local MANIFEST="mods/fae/manifest.json"
love.filesystem.write("mods/fae/main.lua",[[
  local mod=...
  local out,c=mod.exports,mod.content.type_chart
  out.early={pcall(c.register,c,"FAIRY>DRAGON",{multiplier=20})}
  out.made=c:register("FAIRY",{name="FAIRY",category="special",index=18})
  c:register("FAIRY>DRAGON",{multiplier=20})
  c:register("FAIRY>STEEL",{multiplier=5})
  c:register("DRAGON>FAIRY",{multiplier=0})
  c:patch("GHOST>STEEL",{multiplier=10})
  for name,more in pairs({taken={"OTHER",18},twice={"FAIRY",19},small={"OTHER",17},large={"OTHER",32}}) do
    out[name]={pcall(c.register,c,more[1],{name="Other",index=more[2]})}
  end
  out.bare=c:register("SOUND",{category="special"}) and c:get("SOUND")
  mod.content.pokemon:patch("CLEFAIRY",{types={"FAIRY"}})
  mod.content.pokemon:patch("TOGETIC",{types={"FAIRY","FLYING"}})
  mod.content.moves:patch("MOONLIGHT",{type="FAIRY"})
  mod.content.moves:patch("SWIFT",{type="FAIRY"})
  out.fairy,out.pair=c:get("FAIRY"),c:get("FAIRY>DRAGON")
  out.clefairy=mod.content.pokemon:get("CLEFAIRY").types
  out.togetic=mod.content.pokemon:get("TOGETIC").types
  out.swift=mod.content.moves:get("SWIFT").type
  out.names={}
  for id in c:each() do out.names[id]=true end
]])
local function session(on)
  if on then
    love.filesystem.write(MANIFEST,[[{"id":"fae","name":"Fae","version":"1.0","api":3,"games":["]]..version
      ..[["],"entry":"main.lua"}]])
  else love.filesystem.remove(MANIFEST) end
  local game={version=version,cart=Cart.open(bytes,version),world={}}
  game.world.cart=game.cart
  DSHost.start(game,version)
  return game
end
local function close(game)
  if game.mods then Runtime.emit("session.ending",{game=game}) DSHost.close(game) end
end
local function versus(kind,mon) return Types.multiplier(kind,mon) end
local function both()
  local out={}
  for kind=0,17 do
    for t=0,17 do
      out[#out+1]=versus(kind,{primary=t,secondary=t,volatile={},ability=0}).."/"..Estimate.typed(kind,t,t)
    end
  end
  return table.concat(out," ")
end

-- ------- without a mod
local game=session(false)
local plain=both()
T.eq(TypeList.names[18],nil,"no mod: there is no type 18")
close(game)

-- ------- with it
game=session(true)
local out=game.mods.exports.fae
T.check(out,"the mod loads: "..table.concat(game.mods.errors or {},"; "))
T.check(not (out.early[1] and out.early[2]),"a matchup needs its type first")
T.check(out.made,"a new type")
for _,name in ipairs({"taken","twice","small","large"}) do T.check(not (out[name][1] and out[name][2]),name.." is refused") end
T.eq(out.names.OTHER,nil,"and leaves nothing behind")
T.eq(out.fairy.name.." "..out.fairy.index.." "..out.pair.multiplier,"FAIRY 18 20","it reads back")
T.eq(out.bare.name.." "..out.bare.index,"SOUND 19","a name and number of its own if it brings none")
T.eq(table.concat(out.clefairy," ").."/"..table.concat(out.togetic," ").."/"..out.swift,"FAIRY/FAIRY FLYING/FAIRY","Pokemon and moves have it")

local c=game.cart
local clefairy=Roster.mon(c,{species=35,level=30,pid=2})
local dratini=Roster.mon(c,{species=147,level=30,pid=2})
local steelix=Roster.mon(c,{species=208,level=30,pid=2})
T.eq(clefairy.primary.." "..clefairy.secondary,"18 18","in battle too")
T.eq(Rules.message(c,735,18),"FAIRY","its name")
T.eq(versus(18,dratini).." "..versus(18,steelix).." "..versus(16,clefairy).." "..versus(0,clefairy),"2 0.5 0 1","its matchups")
T.eq(Types.weigh(100,18,dratini).." "..Types.weigh(100,18,steelix).." "..Types.weigh(100,7,steelix),"200 50 100","in the damage")
T.eq(Estimate.typed(18,16,16).." "..Estimate.typed(16,18,18).." "..Estimate.typed(18,8,4),"80 0 20","and a trainer knows them")
T.eq(Estimate.typed(7,8,8).." "..versus(7,{primary=8,secondary=8,volatile={},ability=0}),"40 1","like those that a mod changes")
T.eq(Estimate.typed(7,0,0),0,"with the rest as it was")
local move=Rules.move(c,129,{})
T.eq(move.type,18,"the move is of the type")
close(game)

game=session(false)
T.eq(both(),plain,"without the mod all is as before")
T.eq(TypeList.names[18],nil,"and the type is gone")
close(game)

-- ------- a mod that stops after adding one
love.filesystem.write("mods/fae/main.lua",[[
  (...).content.type_chart:register("FAIRY",{index=18})
  error("stop")
]])
game=session(true)
T.eq(TypeList.names[18],nil,"a mod that stops leaves no type behind")
T.eq(both(),plain,"nor a matchup")
close(game)
T.finish("gen4 mod types")
