-- Species that a mod adds to Black and White, through the public API.
package.path="./?.lua;./?/init.lua;"..package.path
love=setmetatable({},{__index=require("tests.love_stub")})
local Unova=require("tests.gen5._unova")
local version=Unova.version
require("src.core.GameVersion").set(version)
local T=require("tests.modkit")
local vanilla=Unova.cart()
if not vanilla then print("[skip] set BLACK_ROM") T.finish(Unova.label.." new species") return end
love.audio=nil
local Art=require("src.core.game5.battle.Art")
local DSHost=require("src.mods.DSHost")
local Icons=require("src.core.game5.Icons")
local Identity=require("src.core.game5.Identity")
local Info=require("src.core.game5.menu.DexInfo")
local Party=require("src.core.game5.Party")
local Persistence=require("src.core.game5.Persistence")
local Profile=require("src.core.game5.Profile")
local Progression=require("src.core.game5.Progression")
local Runtime=require("src.mods.Runtime")
local SaveData=require("src.core.SaveData")
local Species=require("src.core.game5.Species")

local plainText=require("src.core.game5.Text").new(vanilla)
local MANIFEST="mods/dex/manifest.json"
love.filesystem.write("mods/dex/main.lua",[[
  local mod=...
  local out,c=mod.exports,mod.content.pokemon
  local function record(index,more)
    local r={base="SNIVY",index=index,dex=701,name="Sprout",types={"GRASS"},catchRate=45,baseExp=62,growthRate="MEDIUM_SLOW",
      baseStats={hp=45,attack=45,defense=55,speed=63,specialAttack=45,specialDefense=55},
      level1Moves={"TACKLE"},learnset={{level=5,move="VINE_WHIP"}},evolutions={},tmhm={},eggMoves={"SPLASH"}}
    for k,v in pairs(more or {}) do r[k]=v end
    return r
  end
  out.first={c:register("MOD_SPROUT",record(765,{abilities={65,71},friendship=90,
    dexEntry={kind="Bud",text="It naps\nin pots.",height=10,weight=545}}))}
  out.second={c:register("MOD_SHRUB",record(766,{dex=702,name="MOD_SHRUB",types={"GRASS","STEEL"}}))}
  out.form={c:register("PATRAT_MOD",record(2047,{base="PATRAT",dex=504,name="Patrat"}))}
  for name,more in pairs({taken={765},low={711},high={2048},baseless={800,{base="NOTHING"}},stacked={801,{base="MOD_SPROUT"}},
      half={802,{catchRate=300}}}) do
    out[name]={pcall(c.register,c,"MOD_"..name:upper(),record(more[1],more[2]))}
  end
  out.evolves=c:patch("MOD_SPROUT",{evolutions={{method="LEVEL",level=17,species="MOD_SHRUB"}}})
  out.dex=tostring(select(2,c:patch("SNIVY",{dex=5})))
  out.sprout,out.snivy=c:get("MOD_SPROUT"),c:get("SNIVY")
  out.listed=0
  for _ in c:each() do out.listed=out.listed+1 end
  mod.content.encounters:patch("ZONE_170",{grass={rate=77}})
]])
local function session(on)
  if on then
    love.filesystem.write(MANIFEST,'{"id":"dex","name":"Dex","version":"1.0","api":3,"games":["'..version..'"],"entry":"main.lua"}')
  else love.filesystem.remove(MANIFEST) end
  local game=require("src.core.Game5").new()
  game:init(Unova.cart(),{blackMusicVol=0,blackSfxVol=0})
  if not game.mods then DSHost.start(game,version) end
  return game
end
local function close(game)
  if game.mods then Runtime.emit("session.ending",{game=game}) DSHost.close(game) end
end

-- ------- without a mod
local game=session(false)
local plain,archives=true,{["a/0/1/6"]=668,["a/0/1/8"]=667,["a/0/1/9"]=667,["a/0/2/0"]=649,["a/1/2/3"]=649,["a/0/0/7"]=700}
for path,last in pairs(archives) do
  for index=0,last,7 do plain=plain and vanilla:member(path,index)==game.cart:member(path,index) end
end
T.check(plain,"no mod: the cartridge's own files")
T.eq(pcall(game.battle.data.mon,game.battle.data,765,5),false,"and nothing at 765")
close(game)

-- ------- with it
game=session(true)
local out=game.mods and game.mods.exports.dex
T.check(out,"the mod loads: "..table.concat(game.mods and game.mods.errors or {},"; "))
T.check(out.first[1] and out.second[1] and out.form[1],"two species and a form: "..tostring(out.first[2]))
for _,name in ipairs({"taken","low","high","baseless","stacked","half"}) do
  T.check(not (out[name][1] and out[name][2]),name.." is refused")
end
T.eq(out.listed,652,"a refused one leaves nothing behind")
T.check(out.evolves and out.dex:find("unsupported"),"the cartridge's species keep their National number")
local s=out.sprout
T.eq(table.concat({s.index,s.dex,s.name,s.types[1],s.baseStats.speed,s.abilities[1],s.abilities[2],s.friendship,s.learnset[1].move,
  s.eggMoves[1],s.evolutions[1].species}," "),"765 701 Sprout GRASS 63 65 71 90 VINE_WHIP SPLASH MOD_SHRUB","it reads back")
T.eq(table.concat({game.text:get(260,765),game.text:get(236,765),game.text:get(245,765),game.text:get(268,765)},"|"),
  "Bud|It naps\nin pots.|3'03\"|120.1 lbs.","its Pokédex page")
T.eq(out.snivy.friendship..game.text:get(260,495),70 ..plainText:get(260,495),"its base stays")
local data,p=game.battle.data,game.player
local mon=Identity.wild(game.battle,p,765,10,nil,{lead={}})
T.eq(game.battle:name(765).." "..#mon.moves,"Sprout 2","its name and moves")
T.eq(game.battle:name(766),"MOD_SHRUB","also when it is the ID")
T.eq((Art.spriteIndex(game.cart,mon)).." "..(Art.spriteIndex(game.cart,{id=2047})),"495 504","the pictures of their base")
T.eq(Icons.find(game.cart,mon),Icons.find(game.cart,{id=495}),"and the icons")
T.check(Icons.key({id=2047})~=Icons.key({id=47,form=2}),"each with a key of its own")
local grown=Progression.target(data,p,Identity.wild(game.battle,p,765,17,nil,{lead={}}),{level=true})
T.eq(grown and grown.id,766,"it evolves")

-- An Egg is the first stage, also with a parent of the cartridge.
local Breeding=require("src.core.game5.Breeding")
local ditto=data:mon(Breeding.ditto,20)
T.eq(Breeding.create(data,data:mon(766,20),ditto,p).id,765,"an Egg hatches the first stage")
T.eq(Breeding.create(data,data:mon(2047,20),ditto,p).id,2047,"and a form itself")

-- ------- in the save
p=Profile.new(version)
game.player=p
p.name,p.gender,p.trainerId,p.secretId,p.stage,p.starter="Hilda","girl",12345,54321,5,495
p.returnPoint,p.vars=3,{[0x4081]=2,[0x4085]=1,[0x4078]=1,[0x4079]=1,[0x407c]=1}
p.map,p.x,p.y,p.dir="town",772,736,"down"
p.services={visited={},claimed={},objects={},care={}}
p.nationalDex=true
local function stored(id,level) return Identity.wild(game.battle,p,id,level,nil,{lead={}}) end
p.party={stored(497,50),stored(765,12)}
p.boxes={[2]={[5]=stored(766,20),[6]=stored(2047,9)}}
p.services.care[1]={mon=stored(765,8),level=8}
for _,one in ipairs({p.party[1],p.party[2],p.boxes[2][5],p.boxes[2][6]}) do Party.register(p,one) end
p.services.fame={at=1,party={497,765}}
T.eq(p.caught["765"] and p.caught["504"] and not p.caught["2047"],true,"a form counts for its base")
game.battle.p=p
T.eq(game.battle:owned(2047),true,"and is owned with it")
T.eq(Info.shown(game,765),0,"the Pokédex shows it")
T.eq(Species.national(766).." "..Species.unova(game.cart,766),"702 999","its numbers")
local Apps,Dex=require("src.core.game5.Apps"),require("src.core.game5.Dex")
local Services=require("src.core.game5.menu.Services")
game:scene("field")
local function run(f,...)
  game.script=coroutine.create(f)
  local fine,trouble=coroutine.resume(game.script,...)
  T.check(fine,"it runs: "..tostring(trouble))
end
run(Apps.open,game,3,function() end)
T.eq(game.service and game.service.screen,Dex,"the Pokédex opens")
T.eq(#game.regional.." "..game.regional[650].." "..game.regional[651],"651 765 766","with a line for each, forms on their base's")
local function press(...)
  for _,key in ipairs({...}) do
    Apps.press(game,key)
    for _=1,60 do game.time=game.time+1/60 Services.update(game,1/60) end
  end
end
for _=1,95 do Apps.press(game,"right") end
press("down","a","right","right","right","left","down","up","b","b")
T.eq(game.battle:begin(p,"wild",{species=766,level=22}),true,"a wild one appears")
T.eq(game.battle.foe.id,766,"in battle")
game.battle.state=nil
local ok,why=Persistence.write(game)
T.eq(ok,true,"it saves: "..tostring(why))
local function places(q)
  local boxed=0
  for _,box in pairs(q.boxes) do for _ in pairs(box) do boxed=boxed+1 end end
  return #q.party.." "..boxed.." "..#q.services.care.." "..#(q.orphaned and q.orphaned.mons or {})
end
local q,_,_,err=Persistence.read(game)
T.check(q,"CONTINUE opens it: "..tostring(err))
T.eq(q and places(q),"2 2 1 0","with everyone where they were")
close(game)

game=session(false)
q,_,_,err=Persistence.read(game)
T.check(q,"without the mod too: "..tostring(err))
T.eq(q and places(q),"1 0 0 4","the added ones wait in orphaned")
T.eq(game.text:get(70,q.services.fame.party[2]),vanilla and game.text:get(70,0),"a board has a blank name")
game.player=q
ok,why=Persistence.write(game)
T.eq(ok,true,"it saves: "..tostring(why))
-- One team with nobody else.
p.party={p.party[2]}
p.boxes={[1]={[3]=q.party[1]}}
Profile.reclaim(p)
T.eq(p.party[1].id,497,"somebody from a Box steps in for a team that is gone")
close(game)

game=session(true)
q=Persistence.read(game)
T.eq(q and places(q),"1 4 0 0","with the mod they are in the Boxes")
close(game)
T.finish(Unova.label.." new species")
