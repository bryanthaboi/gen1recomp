package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("[skip] Black life events (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/life/manifest.json",[[{"id":"life","name":"Life","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/life/main.lua",[[
  local mod=...
  local out=mod.exports
  out.seen,out.hook={},{}
  for _,name in ipairs({"happiness.changed","breeding.egg_created","egg.hatched","intro.oak_speech.started","intro.oak_speech.step",
      "intro.oak_speech.answered","intro.oak_speech.finished"}) do
    mod.events:on(name,function(ev)
      out.seen[name]=out.seen[name] or {}
      table.insert(out.seen[name],ev)
      if out.edit then out.edit(name,ev) end
    end)
  end
  for _,name in ipairs({"gender.roll","held_item.trigger","breeding.compatibility"}) do
    mod.hooks:wrap(name,function(nextLink,ctx)
      out.last=ctx
      if out.hook[name] then return out.hook[name](nextLink,ctx) end
      return nextLink(ctx)
    end)
  end
]])
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not g.mods then require("src.mods.DSHost").start(g,"black") end
local out=assert(g.mods and g.mods.exports.life)
local function take(name) local list=out.seen[name] or {};out.seen[name]=nil return list end
local b=g.battle

local Rewards=require("src.core.game5.battle.Rewards")
local mon=b:mon(504,20,20)
mon.friendship=100
Rewards.level(b,mon)
local list=take("happiness.changed")
T.eq(#list,1,"a level is felt")
T.same({list[1].event,list[1].reason,list[1].from,list[1].to,list[1].delta,list[1].mon.species},
  {"level","event",100,103,3,"PATRAT"},"by one Pokémon")

local Rules=require("src.core.game5.battle.Rules")
local Gear=require("src.core.game5.battle.Gear")
mon.item=217
T.eq((Rules.held(b,mon)),52,"Quick Claw")
T.same({out.last.effect,out.last.trigger,out.last.item},{"HELD_QUICK_CLAW","priority","QUICK_CLAW"},"the hook knows it")
out.hook["held_item.trigger"]=function() return nil end
T.eq((Rules.held(b,mon)),0,"a mod can switch it off")
T.eq(Gear.item(b,mon),nil,"everywhere")
out.hook["held_item.trigger"]=function() return "HELD_LEFTOVERS",10 end
T.same({Rules.held(b,mon)},{69,10},"or turn it into something else")
T.eq(Gear.item(b,mon).id,217,"it stays the same item")
out.hook["held_item.trigger"]=nil

out.hook["gender.roll"]=function() return "female" end
T.eq(b.data:mon(504,5).gender,1,"a mod decides on genders")
T.same({out.last.species,out.last.level},{"PATRAT",5},"for each new Pokémon")
out.hook["gender.roll"]=function() return "genderless" end
T.eq(b.data:mon(504,5).gender,nil,"or for none")
out.hook["gender.roll"]=nil

local Story=require("src.core.game5.Story")
local Scenes=require("src.core.game5.Scenes")
local function noop() end
for _,name in ipairs({"cover","reveal","timed","release","field"}) do Scenes[name]=noop end
g.player=require("src.core.game5.Profile").new()
local p,shown=g.player,{}
g.say=function(_,text) shown[#shown+1]=text end
g.ask=function() return true end
g.music,g.scene=noop,noop
g.naming={begin=noop}
g.audio=setmetatable({},{__index=function() return noop end})
g.field.animate=noop
out.edit=function(name,ev) if name=="intro.oak_speech.finished" then ev.answers.name="Hilda" end end
local thread=coroutine.create(function() Story.intro(g) end)
local ok,why=coroutine.resume(thread)
p.gender="girl"
if ok then ok,why=coroutine.resume(thread) end
if ok then ok,why=coroutine.resume(thread,"White") end
T.check(ok and coroutine.status(thread)=="dead","the speech plays: "..tostring(why))
T.eq(#take("intro.oak_speech.started"),1,"it starts")
list=take("intro.oak_speech.step")
T.check(#list==13 and list[1].index==1 and list[1].step.text==shown[1],"each message is a step ("..#list..")")
list=take("intro.oak_speech.answered")
T.same({list[1].label,list[1].value,list[2].label,list[2].value,list[2].saveKey},{"gender",1,"name","White","name"},"two answers")
T.eq(#take("intro.oak_speech.finished"),1,"it ends")
T.same({p.name,p.gender},{"Hilda","girl"},"with the answers a mod leaves")

local C=require("src.core.game5.script.Commands")
local Services=require("src.core.game5.Services")
local Breeding=require("src.core.game5.Breeding")
local mother,father=b:mon(504,20),b:mon(506,20)
mother.gender,father.gender=1,0
T.eq(Breeding.compatibility(b.data,p,mother,father),20,"these two rarely get an Egg")
T.same({out.last.mon1.species,out.last.mon2.species},{"PATRAT","LILLIPUP"},"a mod sees both parents")
out.hook["breeding.compatibility"]=function(nextLink,ctx) out.vanilla=nextLink(ctx) return 254 end
T.eq(Breeding.compatibility(b.data,p,mother,father),70,"and makes it likely")
T.eq(out.vanilla,51,"on the scale of the other games")
out.hook["breeding.compatibility"]=nil
local written={}
local run={g=g,write=function(_,at,value) written[at]=value end,word=function() return 1 end}
p.party={b:mon(495,8)}
Services.care(p).care={{mon=mother,level=20},{mon=father,level=20}}
Services.care(p).eggWaiting=true
C[0xec](run)
list=take("breeding.egg_created")
T.same({#list,list[1].egg.species,list[1].mother.species,list[1].father.species,list[1].compatibility},
  {1,"PATRAT","PATRAT","LILLIPUP",51},"an Egg from the Day Care")
p.party[2].friendship=0
g.ask=function() return false end
local Hatch=require("src.core.game5.Hatch")
local hatch=Hatch.run
Hatch.run=function(_,mon) Breeding.hatch(b.data,p,mon,g) end
C[0x106](run)
Hatch.run=hatch
list=take("egg.hatched")
T.same({#list,list[1].slot,list[1].species,list[1].mon.species},{1,2,"PATRAT","PATRAT"},"it hatches")
T.eq(p.party[2].egg,nil,"for good")
T.finish("Black life events")
