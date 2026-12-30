package.path="./?.lua;./?/init.lua;"..package.path
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then print("[skip] HeartGold life events (set HEARTGOLD_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set("heartgold")
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love.filesystem.write("mods/life/manifest.json",[[{"id":"life","name":"Life","version":"1.0",
  "api":3,"games":["heartgold"],"entry":"main.lua"}]])
love.filesystem.write("mods/life/main.lua",[[
  local mod=...
  local out=mod.exports
  out.seen,out.hook={},{}
  for _,name in ipairs({"happiness.changed","pokerus.infected","breeding.egg_created","egg.hatched",
      "roamer.moved","roamer.encountered","intro.oak_speech.started","intro.oak_speech.step",
      "intro.oak_speech.answered","intro.oak_speech.finished"}) do
    mod.events:on(name,function(ev)
      out.seen[name]=out.seen[name] or {}
      table.insert(out.seen[name],ev)
      if out.edit then out.edit(name,ev) end
    end)
  end
  for _,name in ipairs({"breeding.compatibility","shiny.roll","gender.roll","held_item.trigger"}) do
    mod.hooks:wrap(name,function(nextLink,ctx)
      out.last=ctx
      if out.hook[name] then return out.hook[name](nextLink,ctx) end
      return nextLink(ctx)
    end)
  end
]])
local r=require("tests.gen4.support.field_run").new(cart,require("tests.gen4.support.goldenrod_save")(0,155))
local game,p=r.game,r.p
require("src.mods.DSHost").start(game,"heartgold")
local out=assert(game.mods and game.mods.exports.life)
local function take(name) local list=out.seen[name] or {};out.seen[name]=nil return list end
local Roster=require("src.core.game4.battle.Roster")

local mon=p.party[1]
mon.friendship=100
Roster.befriend(cart,p,mon,"level")
Roster.befriend(cart,p,mon,1,nil,"walk")
Roster.befriend(cart,p,mon,-5)
local list=take("happiness.changed")
T.eq(#list,3,"three changes")
T.same({list[1].event,list[1].reason,list[1].from,list[1].to,list[1].delta},{"level","event",100,103,3},"a level")
T.same({list[2].event,list[2].reason,list[2].delta},{"walk","step",1},"steps")
T.same({list[3].event,list[3].delta},{"script",-5},"a script")
T.eq(list[1].mon.species,"CYNDAQUIL","the Pokémon is readable")
mon.friendship=255
Roster.befriend(cart,p,mon,"level")
T.eq(#take("happiness.changed"),0,"nothing at the limit")

local Pokerus=require("src.core.game4.field.Pokerus")
local roll=Pokerus.roll
local rolls={0x4000,0,0x21,0}
Pokerus.roll=function() return table.remove(rolls,1) end
p.party[2]={species=16,level=5}
Roster.prepare(cart,p)
mon.pokerus=nil
Pokerus.afterBattle(p.party,game)
Pokerus.roll=roll
list=take("pokerus.infected")
T.eq(#list,2,"one is new and one spreads")
T.same({list[1].slot,list[1].strain,list[1].days,list[1].source},{1,1,2,"contracted"},"it begins")
T.same({list[2].slot,list[2].strain,list[2].days,list[2].source},{2,1,2,"spread"},"and spreads")

local Egg=require("src.core.game4.field.Egg")
local DayCare=require("src.core.game4.field.DayCare")
Egg.give(cart,p,175)
list=take("breeding.egg_created")
T.eq(#list,1,"a gift Egg")
T.check(list[1].egg.species=="TOGEPI" and list[1].egg.isEgg and list[1].mother==nil,"has no parents")
table.remove(p.party)
local function boarder(species,gender,otId) return {species=species,level=20,gender=gender,otId=otId,pid=7,moves={33},boarded=0,ivs={1,2,3,4,5,6}} end
p.daycare={mons={boarder(16,1),boarder(16,0)}}
T.eq(DayCare.compatibility(cart,p),50,"the usual chance")
T.same({out.last.mon1.species,out.last.mon2.species,out.last.dayCare},{"PIDGEY","PIDGEY",false},"both parents are readable")
for answer,want in pairs {[0]=0,[255]=0,[30]=20,[200]=50,[240]=70,[1e9]=0} do
  out.hook["breeding.compatibility"]=function() return answer end
  T.eq(DayCare.compatibility(cart,p),want,"an answer of "..answer)
end
out.hook["breeding.compatibility"]=function(nextLink,ctx) out.vanilla=nextLink(ctx) return "x" end
T.eq(DayCare.compatibility(cart,p),50,"nonsense is ignored")
T.eq(out.vanilla,177,"the shared scale")
out.hook["breeding.compatibility"]=nil
p.daycare.egg=12345
DayCare.give(cart,p)
list=take("breeding.egg_created")
T.eq(#list,1,"one event for a bred Egg")
T.same({list[1].egg.species,list[1].mother.species,list[1].father.species,list[1].compatibility},
  {"PIDGEY","PIDGEY","PIDGEY",177},"with its parents")

local egg=p.party[#p.party]
egg.eggCycles=0
local done
local film=assert(Egg.hatch(game,function() done=true end))
r.names.pokemon="Bird"
for _=1,20000 do
  if done then break end
  film:update(1/30)
  if film.choice and not film.pressed then film:action("z") end
end
list=take("egg.hatched")
T.check(done and #list==1,"it hatches")
T.same({list[1].species,list[1].slot,list[1].nickname,list[1].egg.isEgg,list[1].mon.isEgg==true},{"PIDGEY",#p.party,"Bird",true,false},"before and after")

local Roamer=require("src.core.game4.field.Roamer")
Roamer.create(game,0)
T.eq(#take("roamer.moved"),0,"it appears without moving")
local raikou=p.roamers["0"]
local from=raikou.map
Roamer.move(p,p.map,"step",function(n) return n==16 and 2 or 1 end)
list=take("roamer.moved")
T.eq(#list,1,"it moves on")
T.same({list[1].index,list[1].species,list[1].reason},{1,"RAIKOU","connection"},"to the next route")
T.check(type(list[1].from)=="string" and list[1].from~=list[1].to and raikou.map~=from,"with portable map IDs")
Roamer.move(p,p.map,"fly",function() return 1 end)
T.eq(take("roamer.moved")[1].reason,"jump","or far away")
game.battle=nil
game:startBattle(243,40,function() end,raikou,0)
list=take("roamer.encountered")
T.eq(#list,1,"it is met")
T.same({list[1].index,list[1].species,list[1].level},{1,"RAIKOU",40},"as itself")

local Holding=require("src.core.game4.battle.Holding")
local b=game.battle
b.game=game
local foe=b.foe
Holding.hold(cart,foe,217)
T.eq(Holding.has(foe,52),20,"Quick Claw")
T.same({out.last.effect,out.last.parameter,out.last.trigger,out.last.item},{"HELD_QUICK_CLAW",51,"priority","QUICK_CLAW"},"the hook knows it")
out.hook["held_item.trigger"]=function() return nil end
T.eq(Holding.has(foe,52),nil,"a mod can switch it off")
T.eq(Holding.held(foe),nil,"everywhere")
out.hook["held_item.trigger"]=function() return "HELD_LEFTOVERS" end
T.check(Holding.has(foe,69)~=nil and Holding.has(foe,52)==nil,"or turn it into something else")
T.eq(Holding.held(foe).id,217,"it stays the same item")
out.hook["held_item.trigger"]=function(nextLink,ctx) return (nextLink(ctx)),256 end
T.eq(Holding.has(foe,52),100,"or make it certain")
out.hook["held_item.trigger"]=nil
game.battle=nil

local Identity=require("src.core.game4.Identity")
out.hook["gender.roll"]=function(nextLink,ctx) out.vanilla=nextLink(ctx) return "female" end
local id=Identity.new(cart,16,function(a) return a end)
T.check(id.gender==1 and out.vanilla=="female","gender 0 of 65536 is female")
id=Identity.new(cart,16,function(_,b2) return b2 end)
T.check(id.gender==1 and out.vanilla=="male","a mod decides")
T.same({out.last.species,out.last.ratio},{"PIDGEY",127},"with the ratio at hand")
out.hook["gender.roll"]=function() return "none" end
T.eq(Identity.new(cart,16,function(_,b2) return b2 end).gender,0,"nonsense is ignored")
out.hook["gender.roll"]=nil

local Shiny=require("src.core.game4.battle.Shiny")
local one={species=16,level=5,pid=0x12345678,ivs={1,2,3,4,5,6}}
T.eq(Shiny.of(p,one),false,"plain")
out.hook["shiny.roll"]=function(_,ctx) return ctx.species=="PIDGEY" and ctx.level==5 end
T.eq(Shiny.of(p,one),true,"a mod decides on colors")
one.shiny=false
T.eq(Shiny.of(p,one),false,"trainers' Pokémon stay as they are")
out.hook["shiny.roll"]=nil

local Intro=require("src.core.game4.field.Intro")
local Actors=require("src.core.game4.Actors")
game.title={trainer=1}
local intro=Intro.new(game,game.title)
local made
game.newGame=function(_,sprite,name) made={sprite,name} end
r.names.player="Ethan"
game.title.mode,game.title.index="tutorial",3
intro:action("z")
T.eq(#take("intro.oak_speech.started"),1,"the speech starts")
list=take("intro.oak_speech.step")
T.check(#list==1 and list[1].index==1 and #list[1].step.text>0,"with a greeting")
game.time=game.time+1000
game.naming=function(_,_,_,done) done("Ethan") end
intro:askName(Actors.male)
for _=1,20 do
  if game.title.mode~="oak" then break end
  game.time=game.time+1000
  intro:action("z")
  intro:update()
end
T.eq(game.title.mode,"confirmName","asks for the name")
intro:confirmName()
list=take("intro.oak_speech.answered")
T.same({list[1].label,list[1].value,list[2].label,list[2].value,list[2].saveKey},{"gender",0,"name","Ethan","name"},"two answers")
out.edit=function(name,ev) if name=="intro.oak_speech.finished" then ev.answers.name,ev.answers.gender="Annabelle",1 end end
for _=1,20 do
  if game.title.mode~="oak" then break end
  game.time=game.time+1000
  intro:action("z")
end
game.time=game.time+1000
intro:update()
T.eq(#take("intro.oak_speech.finished"),1,"the speech ends")
T.same(made,{Actors.female,"Annabel"},"with the answers a mod leaves")
T.finish("HeartGold life events")
