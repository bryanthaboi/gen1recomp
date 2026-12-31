-- Moves that a mod adds to the two Johto editions, through the public API.
package.path="./?.lua;./?/init.lua;"..package.path
local cart,bytes=require("tests.gen4.support.johto").open()
if not cart then print("Johto new moves test skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local version=cart.version
local T=require("tests.modkit")
love.audio=nil
local Cart=require("src.import.gen4.Cart")
local DSHost=require("src.mods.DSHost")
local MoveList=require("src.core.game4.MoveList")
local MoveScript=require("src.core.game4.battle.MoveScript")
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local Runtime=require("src.mods.Runtime")
local SaveCheck=require("src.core.game4.SaveCheck")
local SaveData=require("src.core.SaveData")
require("src.core.GameVersion").set(version)

local MANIFEST="mods/kicks/manifest.json"
love.filesystem.write("mods/kicks/main.lua",[[
  local mod=...
  local out,c=mod.exports,mod.content.moves
  local function record(index,more)
    local r={base="TACKLE",index=index,name="Mod Kick",type="FIGHTING",power=70,accuracy=95,pp=15}
    for k,v in pairs(more or {}) do r[k]=v end
    return r
  end
  out.low={c:register("MOD_KICK",record(468,{description="A kick.",category="special",priority=1}))}
  out.high={c:register("MOD_BLAZE",record(9999,{base="EMBER",name="Mod Blaze",type="FIRE"}))}
  for name,more in pairs({taken={468},small={467},baseless={900,{base="NOTHING"}},stacked={901,{base="MOD_KICK"}},bad={902,{power=999}}}) do
    out[name]={pcall(c.register,c,"MOD_"..name:upper(),record(more[1],more[2]))}
  end
  out.listed=0
  for _ in c:each() do out.listed=out.listed+1 end
  out.kick,out.blaze=c:get("MOD_KICK"),c:get("MOD_BLAZE")
  mod.content.pokemon:patch("CYNDAQUIL",{level1Moves={"TACKLE","MOD_BLAZE"},eggMoves={"MOD_KICK"},
    learnset={{level=5,move="MOD_KICK"},{level=9,move="EMBER"}}})
  out.cyndaquil=mod.content.pokemon:get("CYNDAQUIL")
]])
local world={canStand=function() return true end,setPlayer=function() end,resetObjects=function() end,restore=function() end}
local function session(on)
  if on then
    love.filesystem.write(MANIFEST,[[{"id":"kicks","name":"Kicks","version":"1.0","api":3,"games":["]]..version
      ..[["],"entry":"main.lua"}]])
  else love.filesystem.remove(MANIFEST) end
  local game={version=version,cart=Cart.open(bytes,version),world=world}
  world.cart=game.cart
  DSHost.start(game,version)
  return game
end
local function close(game)
  if game.mods then Runtime.emit("session.ending",{game=game}) DSHost.close(game) end
end
local function moves(mon)
  local ids={}
  for i,move in ipairs(mon.moves) do ids[i]=type(move)=="table" and move.id or move end
  return table.concat(ids," ")
end

-- ------- without a mod
local game=session(false)
local same=true
for species=1,493 do
  local data,at=cart:member("a/0/3/3",species),1
  for _,row in ipairs(MoveList.learned(game.cart,species)) do
    same=same and data:byte(at)+data:byte(at+1)*256==row[1]*512+row[2]
    at=at+2
  end
  same=same and data:byte(at)==255 and data:byte(at+1)==255
end
T.check(same,"no mod: every level-up list reads as before")
T.eq(pcall(SaveCheck.record,game.cart,{species=155,level=5,moves={468}}) and MoveList.known(468),false,"and 468 is no move")
close(game)

-- ------- with it
game=session(true)
local out=game.mods.exports.kicks
T.check(out,"the mod loads: "..table.concat(game.mods.errors or {},"; "))
T.check(out.low[1] and out.high[1],"two moves")
for _,name in ipairs({"taken","small","baseless","stacked","bad"}) do T.check(not (out[name][1] and out[name][2]),name.." is refused") end
T.eq(out.listed,469,"a refused one leaves nothing behind")
local k=out.kick
T.eq(table.concat({k.index,k.name,k.description,k.type,k.power,k.accuracy,k.pp,k.category,k.priority}," "),
  "468 Mod Kick A kick. FIGHTING 70 95 15 special 1","it reads back")
T.eq(out.blaze.effect,"BURN_SIDE_EFFECT1","what it leaves out is its base's")
T.eq(out.blaze.category,"special","all of it")
T.eq(out.cyndaquil.level1Moves[2].." "..out.cyndaquil.learnset[1].move,"MOD_BLAZE MOD_KICK","a species learns them")
T.eq(out.cyndaquil.eggMoves[1],"MOD_KICK","and inherits one")

local move=Rules.move(game.cart,468,{})
T.eq(table.concat({move.name,move.power,move.maxPP,move.type}," "),"Mod Kick 70 15 1","it has its values in battle")
T.eq(MoveScript.read(game.cart,468,false),MoveScript.read(game.cart,33,false),"and the animation of its base")
T.eq(MoveScript.read(game.cart,9999,true),MoveScript.read(game.cart,52,true),"on both sides")
T.eq(moves(Roster.mon(game.cart,{species=155,level=9,pid=2})),"33 9999 468 52","by level, 9 bits or more")
T.eq(moves({moves=require("src.core.game4.MoveRelearner").moves(game.cart,{species=155,level=9,moves={33,52}})}),"9999 468",
  "the Move Relearner has them")
T.eq(game.cart:eggMoves(155)[1],468,"an Egg can have it")
local called={}
require("src.core.game4.battle.Moves").metronome({moves={}},function(n) called[1]=n return n end)
T.eq(called[1],469,"Metronome can call them")

-- ------- in the save
local function stored(ids)
  local r={species=155,level=12,pid=2,moves=ids,pp={}}
  local b=Roster.mon(game.cart,r)
  r.hp,r.maxHp,r.experience,r.pp=b.maxHp,b.maxHp,b.experience,{}
  for _,m in ipairs(b.moves) do r.pp[m.key]=m.maxPP end
  return r
end
local p=Profile.new(0,"Test",version)
Profile.prepare(p)
p.party,p.box={stored({33,468}),stored({468,9999})},{stored({9999,52})}
p.map,p.x,p.z=64,6,6
SaveCheck.prepare(game.cart,p)
SaveData.setActiveSlot(version,SaveData.createSlot(version))
T.eq(SaveData.save(p),true,"it saves")
local function continue(from)
  return (assert(Profile.open(world,function(q) SaveCheck.prepare(from.cart,q) end,version)))
end
local q=continue(game)
T.eq(moves(q.party[1]).."/"..moves(q.party[2]).."/"..moves(q.box[1]),"33 468/468 9999/9999 52","CONTINUE has them")
T.eq(q.party[1].pp["468"],15,"with their PP")
close(game)

game=session(false)
q=continue(game)
T.eq(moves(q.party[1]).."/"..moves(q.party[2]).."/"..moves(q.box[1]),"33/33/52","without the mod they are gone, as in the other games")
T.eq(q.party[1].pp["468"],nil,"with their PP")
T.eq(q.orphaned,nil,"and every Pokemon stays")
close(game)
T.finish("gen4 mod moves")
