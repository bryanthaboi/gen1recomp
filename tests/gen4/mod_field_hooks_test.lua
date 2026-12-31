-- The starter, Sweet Scent and a mod's own people, through the hooks that
-- Gen 1 to 3 already ask for them.
package.path="./?.lua;./?/init.lua;"..package.path
local version=require("tests.gen4.support.johto").version
local rom=os.getenv(version:upper().."_ROM")
if not rom then print("[skip] field hooks (set "..version:upper().."_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set(version)
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"),version)
file:close()
local EventMons=require("src.core.game4.EventMons")
local SweetScent=require("src.core.game4.field.SweetScent")
local Wild=require("src.core.game4.battle.Wild")
local Ids=require("src.mods.gen4.Ids")
local center="GOLDENROD_POKECENTER_1F"

local function run()
  local p=require("tests.gen4.support.goldenrod_save")(0,155)
  p.version,p.map,p.x,p.z,p.dir=version,185,9,14,"down"
  local r=require("tests.gen4.support.field_run").new(cart,p)
  r.game.adopted={player=r.p}
  require("src.mods.DSHost").start(r.game,version)
  return r,r.game,r.p
end
-- Sweet Scent in the grass of Route 29, whatever tile the test stands on.
local function scent(r)
  local p,world,step=r.p,r.game.world,Wild.step
  local at={p.map,p.x,p.z}
  local cell=world.cell
  p.map=Ids.mapNumber("ROUTE_29")
  world.cell=function() return {map=p.map} end
  Wild.step=function() return {} end
  local species,level=SweetScent.encounter(r.game)
  Wild.step,world.cell=step,cell
  p.map,p.x,p.z=at[1],at[2],at[3]
  return species,level
end

-- without a mod
local r,game,p=run()
local mon=EventMons.starter(cart,p,152)
T.same({mon.species,mon.level,mon.isStarter,mon.nickname},{152,5,true,nil},"no mod: the ball's own Pokemon")
local species,level=scent(r)
T.check(species and level,"no mod: Sweet Scent finds something")

love.filesystem.write("mods/field/manifest.json",[[{"id":"field","name":"Field","version":"1.0",
  "api":3,"games":["heartgold","soulsilver"],"entry":"main.lua"}]])
love.filesystem.write("mods/field/main.lua",[[
  local mod=...
  local out=mod.exports
  out.world,out.rolls,out.talks=mod.world,{},{}
  mod.events:on("pokemon.before_give",function(ev)
    out.given=ev.species
    for key,value in pairs(out.change or {}) do ev[key]=value end
  end)
  mod.hooks:wrap("encounter.roll",function(next,def,ctx)
    out.rolls[#out.rolls+1]=ctx.mapId.." "..ctx.terrain.." "..ctx.kind
    local enc=next(def,ctx)
    if enc and out.wild then return {species=out.wild,level=out.level} end
    return enc
  end)
  mod.content.map_scripts:register("GOLDENROD_POKECENTER_1F",{onInteract=function() return out.near==true end})
  mod.hooks:wrap("world.talk",function(next,game,target)
    out.talks[#out.talks+1]=target.id
    if not out.claim then return next(game,target) end
  end)
]])
r,game,p=run()
local out=assert(game.mods and game.mods.exports.field)

mon=EventMons.starter(cart,p,152)
T.eq(out.given,"CHIKORITA","the starter is announced")
T.same({mon.species,mon.level,mon.isStarter},{152,5,true},"and given as it is")
out.change={species="TREECKO",level=7,nickname="LEAF"}
mon=EventMons.starter(cart,p,152)
T.same({mon.species,mon.level,mon.isStarter,mon.nickname},{252,7,true,"LEAF"},"a mod can hand over another one")
local kept,ball=p.party,p.starter
p.party,p.starter={mon},152
require("src.core.game4.battle.Roster").heal(cart,p)
T.same({require("src.core.game4.SaveCheck").check(cart,p)},{true},"and the game saves with it")
out.change={level=2}
p.party={EventMons.starter(cart,p,152)}
require("src.core.game4.battle.Roster").heal(cart,p)
T.same({require("src.core.game4.SaveCheck").check(cart,p)},{true},"below level 5 too")
p.party,p.starter=kept,ball
out.change=nil

species=scent(r)
T.same(out.rolls,{"ROUTE_29 land sweet_scent"},"Sweet Scent asks encounter.roll")
out.wild,out.level="PIKACHU",9
T.same({scent(r)},{25,9},"and takes its answer")
out.level=nil
T.eq(scent(r),nil,"nothing comes without a level")

p.modData=p.modData or {}
game.mods.modSave=p.modData
local id=assert(out.world:spawnNpc(center,{x=9,y=15,sprite=1,facing="up"}))
p.map,p.x,p.z,p.dir=185,9,14,"down"
out.claim=true
T.check(r.ev:talk(),"A on a mod's person is claimed")
T.same(out.talks,{id},"world.talk names them")
out.claim=nil
T.check(not r.ev:talk(),"and nothing happens when nobody claims it")
out.near=true
T.check(r.ev:talk(),"unless the map's onInteract answers")
T.finish(version.." field hooks")
