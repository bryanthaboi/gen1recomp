-- Species that a mod adds to the two Johto editions, through the public API.
package.path="./?.lua;./?/init.lua;"..package.path
local cart,bytes=require("tests.gen4.support.johto").open()
if not cart then print("Johto species test skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local version=cart.version
local T=require("tests.modkit")
love.audio=nil
local Cart=require("src.import.gen4.Cart")
local DSHost=require("src.mods.DSHost")
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")
local Runtime=require("src.mods.Runtime")
local SaveCheck=require("src.core.game4.SaveCheck")
local SaveData=require("src.core.SaveData")
require("src.core.GameVersion").set(version)

local MANIFEST="mods/dex/manifest.json"
local manifest=[[{"id":"dex","name":"Dex","version":"1.0","api":3,"games":["]]..version..[["],"entry":"main.lua"}]]
love.filesystem.write("mods/dex/main.lua",[[
  local mod=...
  local out,c=mod.exports,mod.content.pokemon
  local function record(name,index,dex,more)
    local r={base="CHIKORITA",index=index,dex=dex,name=name,types={"GRASS"},catchRate=45,baseExp=62,growthRate="MEDIUM_SLOW",
      baseStats={hp=45,attack=45,defense=55,speed=63,specialAttack=45,specialDefense=55},abilities={65},friendship=71,
      level1Moves={"TACKLE"},learnset={{level=7,move="VINE_WHIP"}},evolutions={},tmhm={"SURF"},eggMoves={"SPLASH"}}
    for k,v in pairs(more or {}) do r[k]=v end
    return r
  end
  out.first={c:register("MOD_SPROUT",record("Sprout",901,701))}
  out.second={c:register("MOD_SHRUB",record("Shrub",902,702))}
  out.evolves={c:patch("MOD_SPROUT",{evolutions={{method="LEVEL",species="MOD_SHRUB",level=17}}})}
  -- regional forms, of a species of the cartridge and of a mod's
  out.forms={c:register("CHIKORITA_MOD",record("Chikorita",1524,152)),c:register("MOD_SPROUT_MOD",record("Sprout",9999,701))}
  out.taken={pcall(c.register,c,"MOD_TAKEN",record("Taken",901,703))}
  out.low={pcall(c.register,c,"MOD_LOW",record("Low",300,703))}
  out.half={pcall(c.register,c,"MOD_HALF",record("Half",903,703,{types={"NO_SUCH_TYPE"}}))}
  out.baseless={pcall(c.register,c,"MOD_BASELESS",record("Baseless",904,703,{base="NOBODY"}))}
  out.listed=0
  for id in c:each() do out.listed=out.listed+1 end
  out.sprout=c:get("MOD_SPROUT")
  out.dex={c:patch("CHIKORITA",{dex=900})}
]])

local world={canStand=function() return true end,setPlayer=function() end,resetObjects=function() end,restore=function() end}
local function session(on)
  if on then love.filesystem.write(MANIFEST,manifest) else love.filesystem.remove(MANIFEST) end
  local game={version=version,cart=Cart.open(bytes,version),world=world}
  world.cart=game.cart
  DSHost.start(game,version)
  return game
end
local function close(game)
  if game.mods then Runtime.emit("session.ending",{game=game}) DSHost.close(game) end
end

-- ------- without a mod
local vanilla=session(false)
local archives={["a/0/0/2"]=493,["a/0/3/3"]=493,["a/0/3/4"]=493,["a/0/0/4"]=2963,["a/0/2/0"]=500}
local plain=true
for path,last in pairs(archives) do
  for index=0,last,7 do plain=plain and vanilla.cart:member(path,index)==cart:member(path,index) end
end
T.check(plain,"no mod: the cartridge's own files")
T.eq(#require("src.core.game4.dex.Data").new(vanilla.cart,{caught={},seen={}}):order(11),493,"no mod: 493 in the Pokédex")
T.eq(pcall(Roster.mon,vanilla.cart,{species=901,level=5}),false,"no mod: nothing at 901")
close(vanilla)

-- ------- with it
local game=session(true)
local out=game.mods.exports.dex
T.check(out,"the mod loads: "..table.concat(game.mods.errors or {},"; "))
T.check(out.first[1] and out.second[1] and out.evolves[1],"two species and an evolution")
for _,name in ipairs({"taken","low","half","baseless"}) do
  T.check(not (out[name][1] and out[name][2]),name.." is refused")
end
T.eq(out.dex[1],nil,"the cartridge's species keep their National number")
T.eq(out.listed,497,"a refused one leaves nothing behind")
local s=out.sprout
T.eq(table.concat({s.index,s.dex,s.name,s.types[1],s.baseStats.speed,s.abilities[1],s.friendship,s.learnset[1].move,s.eggMoves[1],
  s.evolutions[1].species}," "),"901 701 Sprout GRASS 63 65 71 VINE_WHIP SPLASH MOD_SHRUB","it reads back")
local mon=Roster.mon(game.cart,{species=901,level=10,pid=2})
T.eq(mon.name,"Sprout","its name in battle")
T.eq(#mon.moves,2,"its moves")
T.eq((require("src.core.game4.Evolution").target(game.cart,{},{species=901,level=17,moves={33}})),902,"it evolves")
T.eq(game.cart:baby(902).." "..game.cart:baby(1524),"901 1524","an Egg hatches the first stage")
T.eq(Roster.mon(game.cart,{species=152,level=10,pid=2}).name,Roster.mon(cart,{species=152,level=10,pid=2}).name,"its base stays")

-- ------- forms share the page of their base
local Species,Seen=require("src.core.game4.Species"),require("src.core.game4.dex.Seen")
T.eq(#out.forms,2,"numbers to 9999")
T.eq(Species.page(1524).." "..Species.page(9999).." "..Species.page(902),"152 901 902","whose page they have")
local met={}
Seen.catch(met,{species=1524})
Seen.catch(met,{species=9999})
local keys={}
for key in pairs(met.caught) do keys[#keys+1]=key end
table.sort(keys)
T.eq(table.concat(keys," "),"152 901","a form counts for its base")
local pages=require("src.core.game4.dex.Data").new(game.cart,met)
T.eq(#pages:order(11),495,"and has no line of its own")
T.eq(pages:caught(1524) and pages:caught(9999) and not pages:caught(902),true,"both are caught there")
local Portrait=require("src.core.game4.battle.Portrait")
T.eq((Portrait.decode(game.cart,Portrait.of({species=9999}),false)),(Portrait.decode(cart,152,false)),"with the picture of its base")
T.eq((Portrait.decode(game.cart,Portrait.of({species=479,form=2}),false))==(Portrait.decode(cart,479,false)),false,"the cartridge's forms keep theirs")
local Records=require("src.core.game4.pokeathlon.Save")
T.eq(table.concat({Records.unpacked(Records.packed({species=9999}))}," ").." "..table.concat({Records.unpacked(Records.packed({species=479,form=2}))}," "),
  "9999 0 479 2","and fits a Pokéathlon record")

-- ------- where the cartridge's tables end with its own species
do
  local LinkRules=require("src.core.game4.field.LinkRules")
  local function cup(index,species)
    return pcall(LinkRules.check,game.cart,index,{{species=species,level=20},{species=16,level=20},{species=25,level=20}})
  end
  for _,index in ipairs({1,3,8}) do
    local ok,result=cup(index,901)
    local _,own=cup(index,152)
    T.eq(ok and result,own,"Cup "..index.." weighs it as its base")
  end
  local Follower=require("src.core.game4.field.Follower")
  local Events=require("src.core.game4.field.Events")
  local function noop() end
  local failed
  local field={cart=game.cart,effect=noop,audio={play=noop,cry=noop},follower={x=10,z=10,dir="right"},
    world={tile=function() return 0 end,objects=function() return {} end},say=noop,
    dialogue=require("src.core.game4.Dialogue").new(game.cart),
    player={name="A",x=11,z=10,map=33,dir="left",starter=155,flags={},vars={},
      party={{species=901,level=12,hp=20,maxHp=20,friendship=70,pid=5,moves={33}}}}}
  field.events=Events.new(field)
  field.events.data={background={},conditions={}}
  Follower.step(field)
  for seed=1,60 do
    math.randomseed(seed)
    field.events.thread,field.follower.talking=nil,nil
    local ok,reason=pcall(Follower.talk,field)
    if not ok then failed=failed or reason end
  end
  T.eq(failed,nil,"it can be talked to")
  local Size=require("src.core.game4.dex.Size")
  local function scales(species)
    local page={cart=game.cart,data=require("src.core.game4.dex.Data").new(game.cart,{caught={},seen={}}),player={sprite=0},species=species}
    local ok,reason=pcall(Size.setup,page)
    return ok and page.scales.mon..","..page.scales.monDown or reason
  end
  T.eq(scales(901),scales(152),"the Pokédex shows it at its base's size")
end

-- ------- in the save
local function stored(species)
  local b=Roster.mon(game.cart,{species=species,level=12,pid=species})
  local r={species=species,level=12,pid=species,moves={},pp={},hp=b.maxHp,maxHp=b.maxHp,experience=b.experience}
  for i,m in ipairs(b.moves) do r.moves[i],r.pp[m.key]=m.id,m.maxPP end
  return r
end
local p=Profile.new(0,"Test",version)
Profile.prepare(p)
p.party,p.box={stored(155),stored(901)},{stored(902),stored(1524)}
p.map,p.x,p.z=64,6,6
p.hallOfFame={total=1,teams={{mons={{species=901,level=12}}}}}
p.pokeathlon={points=5,medals={["25"]=1,["901"]=3},events={["0"]={times=1,top={{score=9,mons={901,25,152}}}}}}
SaveCheck.prepare(game.cart,p)
local Stats=require("src.core.game4.pokeathlon.Stats")
T.eq(table.concat(Stats.base(game.cart,901,0) or {},","),table.concat(Stats.base(game.cart,152,0) or {},","),"its base's Pokéathlon stats")
SaveData.setActiveSlot(version,SaveData.createSlot(version))
T.eq(SaveData.save(p),true,"it saves")
local raw=require("src.core.SaveSerializer").decode(love.filesystem.read(SaveData.saveFilename(version)))
T.eq(raw.party[2].species,901,"as an ordinary record of the party")
T.eq(raw.box[1].species,902,"and of a Box")
local function continue(from)
  return (assert(Profile.open(world,function(q) SaveCheck.prepare(from.cart,q) end,version)))
end
local q=continue(game)
T.eq(#q.party.." "..#q.box.." "..#q.hallOfFame.teams,"2 2 1","CONTINUE has them where they were")
T.eq(q.orphaned,nil,"with nothing set aside")
T.eq(q.pokeathlon.medals["901"],3,"nor its medals")
close(game)

game=session(false)
q=continue(game)
T.eq(#q.party.." "..#q.box.." "..#q.orphaned.mons,"1 0 3","without the mod they wait in orphaned")
T.eq(q.pokeathlon.medals["901"].." "..q.pokeathlon.medals["25"],"3 1","and every medal stays")
SaveCheck.prepare(game.cart,q)
T.eq(SaveData.save(q),true,"and stay there when the game saves")
close(game)

game=session(true)
q=continue(game)
T.eq(#q.party.." "..#q.box,"1 3","with it they are in the Boxes")
T.eq(q.orphaned,nil,"all of them")
p.starter,p.party,p.box=152,{stored(901)},{}
p.party[1].isStarter=true
SaveCheck.prepare(game.cart,p)
T.eq(SaveData.save(p),true,"a starter of the mod saves")
close(game)

game=session(false)
q=continue(game)
SaveCheck.prepare(game.cart,q)
T.eq(q.party[1].species.." "..#q.orphaned.mons,"152 1","without the mod the ball's own takes its place")
T.eq(SaveData.save(q),true,"and is saved")
close(game)

game=session(true)
q=continue(game)
SaveCheck.prepare(game.cart,q)
T.eq(q.box[1].species,901,"with it the starter is in a Box")
T.same({SaveCheck.check(game.cart,q)},{true},"and the game still saves")
close(game)
T.finish("gen4 mod species")
