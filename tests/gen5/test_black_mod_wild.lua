-- Fishing, water and roaming Pokémon for mods in the real Black game.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod encounters skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Wild","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  local out,c=mod.exports,mod.content.encounters
  out.world,out.events=mod.world,{}
  out.supports={mod:supports("hooks","encounter.fishing"),mod:supports("events","roamer.moved"),mod:supports("events","roamer.encountered")}
  for number=0,426 do
    local id="ZONE_"..number
    local row=c:get(id)
    if row and row.fishing.rate>0 and row.water.rate>0 then out.zone=out.zone or id end
    if row and row.fishing.rate==0 then out.dry=out.dry or id end
  end
  local old=c:get(out.zone)
  out.old=old
  local changed={}
  for _,name in ipairs({"darkGrass","rustlingGrass","water","ripplingWater","fishing","ripplingFishing"}) do
    if old[name].rate>0 then
      old[name].slots[1].species="PIKACHU"
      old[name].slots[1].minLevel,old[name].slots[1].maxLevel=33,33
      changed[name]={rate=100,slots=old[name].slots}
    end
  end
  out.changed=changed
  assert(c:patch(out.zone,changed))
  out.refused=tostring(select(2,pcall(function() return assert(c:patch(out.dry,{fishing={rate=50}})) end)))
  for _,name in ipairs({"roamer.moved","roamer.encountered"}) do
    mod.events:on(name,function(ev) out.events[#out.events+1]={name=name,ev=ev} end)
  end
  mod.hooks:wrap("shiny.roll",function(nextLink,ctx)
    if out.shiny then return out.shiny(nextLink,ctx) end
    return nextLink(ctx)
  end)
  mod.hooks:wrap("encounter.fishing",function(nextLink,rod,map,list)
    out.cast={rod=rod,map=map,list=list}
    if out.answer then return out.answer(nextLink,rod,map,list) end
    return nextLink(rod,map,list)
  end)
]])
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then require("src.mods.DSHost").start(game,"black") end
local probe=assert(game.mods and game.mods.exports.probe,"the mod did not load")
T.same(probe.supports,{true,true,true},"supported")
T.check(probe.refused:find("needs a species",1,true),"an empty table can't be switched on: "..probe.refused)

local Wild=require("src.core.game5.field.Wild")
local Roamers=require("src.core.game5.field.Roamers")
local p=game.player
p.party,p.season,game.season={game.battle:mon(495,50)},1,1
local number=tonumber(probe.zone:match("%d+"))
p.map=game.field:mapName(number)
game.adopted=nil
local area=game.field:zone(p.map).encounter
local methods={darkGrass=2,rustlingGrass=3,water=4,ripplingWater=5,fishing=6,ripplingFishing=7}
for name in pairs(probe.changed) do
  local id,level=game.battle.data:wildSlot(1,area,methods[name],1)
  T.same({id,level,game.battle.data:rate(area,methods[name],1)},{25,33,100},name.." has the mod's row")
end
local found=assert(Wild.fish(game),"something bites")
T.eq(probe.cast.rod..probe.cast.map,"SUPER_ROD"..probe.zone,"the hook knows the rod and the place")
T.same({#probe.cast.list,probe.cast.list[1].species,probe.cast.list[1].chance},{5,"PIKACHU",40},"and what lives there")
T.check(found.species and found.level,"the cartridge's roll")
probe.answer=function() return {species="MAGIKARP",level=7} end
found=Wild.fish(game)
T.same({found.species,found.level,found.form},{129,7},"a mod picks what bites")
probe.answer=function() return nil end
T.eq(Wild.fish(game),nil,"or that nothing does")
probe.answer=function(nextLink,rod,map) return nextLink(rod,map,{{species="GYARADOS",level=20,chance=100}}) end
found=Wild.fish(game)
T.same({found.species,found.level},{130,20},"or a list of its own")

Roamers.start(game,1)
T.eq(#probe.events,0,"a roaming Pokémon appears without moving")
local entry=p.services.roamers[2]
entry.at=5
Roamers.moveAll(game)
local ev=probe.events[1]
T.same({#probe.events,ev.name,ev.ev.index,ev.ev.species,ev.ev.from,ev.ev.reason},{1,"roamer.moved",2,"TORNADUS","ZONE_337","jump"},"it moves on")
T.check(ev.ev.to~="ZONE_337","to another route or none")
T.eq(ev.ev.slot.at,entry.at,"with its record")
entry.at=5
Roamers.met(game,entry)
ev=probe.events[2]
T.same({ev.name,ev.ev.species,ev.ev.level,ev.ev.mapId},{"roamer.encountered","TORNADUS",40,"ZONE_337"},"and is met")

local Actions=require("src.world.game5.WorldAPI").world
local Fishing=require("src.core.game5.field.Fishing")
local spot=Fishing.spot
Fishing.spot=function() return 1,1 end
T.eq(#Actions.actions(game),0,"no rod, no fishing")
require("src.core.game5.Inventory").add(p,447,1)
local act=Actions.actions(game)[1]
T.same({act.id,act.label,act.rods[1].id},{"fish","FISH","SUPER_ROD"},"the rod is a field action")
T.eq(act.use({rod="OLD_ROD"}),nil,"another rod isn't there")
Fishing.spot=spot

local Identity=require("src.core.game5.Identity")
probe.shiny=function(nextLink,ctx) probe.ctx=ctx return true end
local wild=Identity.wild(game.battle,p,504,12)
T.eq(wild.shiny,true,"shiny.roll makes a wild one shiny")
T.same({probe.ctx.species,probe.ctx.level,probe.ctx.personality,#probe.ctx.ivs},{"PATRAT",12,wild.pid,6},"and knows who it is")
T.eq(Identity.gift(game.battle,p,504,12).shiny,true,"a gift too")
probe.shiny=function() return false end
T.eq(Identity.gift(game.battle,p,504,12,nil,{mode=1}).shiny,nil,"or never")
probe.shiny=nil
T.eq(Identity.gift(game.battle,p,504,12,nil,{mode=1}).shiny,true,"the cartridge's own rule stays")
T.finish("Black mod encounters")
