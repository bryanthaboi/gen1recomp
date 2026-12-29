-- What mod.world tells a companion screen, on the real cartridge.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("[skip] Black companion calls (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local DSHost=require("src.mods.DSHost")
local Lifecycle=require("src.core.game5.Lifecycle")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/walker/manifest.json",[[{"id":"walker","name":"World","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/walker/main.lua",[[
  local mod=...
  mod.exports.world,mod.exports.hooks,mod.exports.supports=mod.world,mod.hooks,function(...) return mod:supports(...) end
]])
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not g.mods then DSHost.start(g,"black") end
local out=assert(g.mods and g.mods.exports.walker)
local w=out.world
local p=g.player
p.stage,p.starter,p.name,p.season,p.townMap,p.gender=5,495,"Test",1,true,"boy"
p.party[1],p.party[2]=g.battle:mon(497,50,20),g.battle:mon(504,20,20)
g:scene("field")
g:place({map="zone:319",x=754,y=634,dir="up"})
Lifecycle.enter(g,true)


T.eq(out.supports("world","describe"),true,"mods can ask for it")
local mon=p.party[2]
mon.id,mon.level,mon.nature,mon.gender,mon.abilitySlot,mon.friendship=504,20,3,1,1,99
mon.ivs,mon.evs={31,30,29,28,27,26},{4,8,12,16,20,24}
local curve=g.battle.data:personal(504).exp
mon.exp=curve[20]+10
local row=w:party()[2]
T.same({row.gender,row.nature,row.ability,row.form,row.friendship},{"female","ADAMANT","RUN_AWAY",0,99},"who it is")
T.same(row.ivs,{hp=31,attack=30,defense=29,speed=28,specialAttack=27,specialDefense=26},"IVs")
T.same(row.evs,{hp=4,attack=8,defense=12,speed=16,specialAttack=20,specialDefense=24},"EVs")
T.same(row.experience,{now=curve[20]+10,level=curve[20],next=curve[21],progress=10/(curve[21]-curve[20])},"experience")
mon.egg=true
row=w:party()[2]
T.check(row.isEgg and row.nature==nil and row.ivs==nil,"an Egg keeps its secrets")
mon.egg=nil

T.eq(#w:describe("nature"),25,"natures")
T.same(w:describe("nature","ADAMANT"),{id="ADAMANT",name="Adamant",raises="attack",lowers="specialAttack"},"one nature")
T.eq(#w:describe("ability"),164,"abilities")
local blaze=w:describe("ability","BLAZE")
T.check(blaze.name=="Blaze" and #blaze.description>10 and not blaze.description:find("\n"),"one ability")
local none,why=w:describe("ability","NOTHING")
T.check(none==nil and why=="unknown ability: NOTHING",tostring(why))
T.finish("Black companion calls")
