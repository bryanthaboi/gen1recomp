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

p.inventory,p.balls,p.potions={[76]=nil,[79]=2,[50]=1,[149]=1},5,3
local bag=w:bag()
local ids={}
for i,pocket in ipairs(bag) do ids[i]=pocket.id end
T.eq(table.concat(ids," "),"ITEMS MEDICINE TMS_HMS BERRIES KEY_ITEMS","pockets")
T.same({bag[2].name,bag[2].items[1].id,bag[2].items[1].count,bag[2].items[1].usable},{"MEDICINE","POTION",3,true},"one pocket")
T.same({bag[1].items[1].id,bag[1].items[1].usable},{"POKE_BALL",false},"Balls are for battles")
local function refused(reason,...)
  local ok,said=w:useItem(...)
  T.check(ok==nil and said==reason,reason..": "..tostring(said))
end
refused("unknown item: NOTHING","NOTHING")
refused("not in the Bag","SUPER_POTION")
refused("that item does nothing in the field","POKE_BALL")
refused("invalid party slot","POTION",{slot=9})
local function settle()
  for _=1,6000 do
    if g.mode=="dialogue" then g:keypressed("z") g:keyreleased("z") end
    g:step(1/60)
    if not g.script and not g.motion and g.mode=="field" then return true end
  end
end
mon.maxHp=g.battle.data:stat(mon,1)
mon.hp=5
T.check(w:useItem("POTION",{slot=2}),"a Potion goes to one of the party")
refused("world is busy","POTION",{slot=2})
T.check(settle(),"and the field comes back")
T.eq(mon.hp,25,"it healed")
T.eq(p.potions,2,"and is used up")
T.check(w:useItem("RARE_CANDY",{slot=2}) and settle(),"a Rare Candy")
T.eq(mon.level,21,"raises the level")
T.check(w:useItem("REPEL") and settle(),"a Repel needs nobody")
local Arena=require("src.online.ArenaData")
T.check(not Arena.modTouchesGameplay(g.mods,"walker"),"a mod that only reads can go online")
local seen
local off=out.hooks:wrap("item.use",function(_,_,_,item) seen=item return true end)
T.check(w:useItem("POTION",{slot=2}) and settle() and seen=="POTION" and p.potions==2,"item.use can take it over")
T.check(Arena.modTouchesGameplay(g.mods,"walker"),"one with a hook can't")
if type(off)=="function" then off() end
love=setmetatable(require("tests.gen4.support.screens").love(),{__index=love})
local function pictured(reason,...)
  local art,said=w:picture(...)
  T.check(art==nil and said==reason,reason..": "..tostring(said))
end
pictured("unknown kind","map")
pictured("unknown species: NOPE","pokemon","NOPE")
pictured("unknown item: NOPE","item","NOPE")
pictured("unknown sprite: NOPE","person","NOPE")
pictured("unknown sprite: 60000","person",60000)
pictured("invalid party slot","icon",nil,{slot=9})
pictured("invalid side","pokemon","PIKACHU",{side="top"})
pictured("invalid facing","person",nil,{facing="north"})
pictured("unknown picture option: size","item","POTION",{size=2})
for _,row in ipairs({{"pokemon","PIKACHU",{side="back",shiny=true,gender="female"}},{"pokemon",nil,{slot=1}},
  {"icon","PIKACHU"},{"icon",nil,{slot=1}},{"icon","PIKACHU",{egg=true}},{"item","POTION"}}) do
  local art,why=w:picture(row[1],row[2],row[3])
  T.check(art and art.image and art.quad and art.width>0 and art.height>0,row[1].." "..tostring(row[2])..": "..tostring(why))
end

local map=w:townMap()
T.check(map and map.width==256 and map.height==192 and map.x and map.y,"the player is on the town map")
local here,flying
for _,place in ipairs(map.places) do
  if place.current then here=place end
  if place.fly then flying=place end
end
T.check(here and here.x==map.x and here.region=="UNOVA" and #here.name>0,"with the place they are in")
T.check(not flying,"nothing to fly to yet")
for _,place in ipairs(map.places) do T.same({place.width,place.height},{16,8},place.name.." has a size") end
do
  local home=p.map
  local seen,pictures=0,0
  for id=1,426 do
    p.map="zone:"..id
    local ok,list=pcall(g.field.actors,g.field,p)
    local has
    for _,a in ipairs(ok and list or {}) do has=has or not a.rail and require("src.core.game5.script.Trainers").number(a) end
    if has then
      local zone=Lifecycle.mapId(g)
      for _,m in ipairs(w:mapOverview().markers) do
        if m.kind=="trainer" then
          seen=seen+1
          T.check(#m.name>0 and m.trainerId>0 and ({up=1,down=1,left=1,right=1})[m.facing],zone.." names its trainers")
          T.check(w:npc(zone,m.id),"npc takes "..tostring(m.id))
          if m.sprite then pictures=pictures+1 end
          T.check(m.sprite==nil or g.field.models[m.sprite]>0,"no sprite without a picture")
        end
      end
    end
    if seen>40 then break end
  end
  T.check(seen>40 and pictures>=seen-9,"trainers all over Unova: "..seen.." "..pictures)
  p.map=home
end
T.same({w:isBusy()},{false},"nobody is busy")
g:event(function(s) s:say("Hello") end)
T.same({w:isBusy()},{true,"dialog"},"a dialog")
T.check(settle(),"that ends")
T.same({w:isBusy()},{false},"and then nobody is")
T.finish("Black companion calls")
