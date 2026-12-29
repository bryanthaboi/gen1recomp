-- What mod.world tells a companion screen about the party, on the real cartridge.
local T=require("tests.harness").suite("HeartGold companion calls")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local Runtime=require("src.mods.Runtime")
local Loader=require("src.mods.Loader")
local WorldAPI=require("src.world.game4.WorldAPI")
local oldEvents,oldHooks,oldErrors=Runtime.events,Runtime.hooks,Runtime.errors
local bus=Loader.new({fs={},generation=4,version="heartgold"})
Runtime.install(bus.events,bus.hooks,bus.errors)
local p=require("tests.gen4.support.goldenrod_save")(0,155)
p.map,p.x,p.z,p.dir=185,8,13,"up"
local r=Run.new(cart,p)
local game=r.game
game.scene.height=function(_,...) return game.world:height(...) end
game.mods,game.data,bus.game=bus,{},game
bus.modSave=r.p.modData
game.adopted={player=r.p}
local w=WorldAPI.new(game,"companion")

local mine={species=155,level=18,pid=25*40+3,gender=0,ivs={31,30,29,28,27,26},evs={4,8,12,16,20,24},friendship=120}
local Roster=require("src.core.game4.battle.Roster")
local growth=Roster.mon(cart,{species=155,level=18}).growth
mine.experience=growth.u32(18*4)+10
r.p.party[1]=mine
local row=w:party()[1]
T.same({row.gender,row.nature,row.ability,row.form,row.friendship},{"male","ADAMANT","BLAZE",0,120},"who it is")
T.same(row.ivs,{hp=31,attack=30,defense=29,speed=28,specialAttack=27,specialDefense=26},"IVs")
T.same(row.evs,{hp=4,attack=8,defense=12,speed=16,specialAttack=20,specialDefense=24},"EVs")
local low,high=growth.u32(18*4),growth.u32(19*4)
T.same(row.experience,{now=low+10,level=low,next=high,progress=10/(high-low)},"experience")
r.p.party[1]={species=155,level=100,pid=1}
row=w:party()[1]
T.check(row.experience.next==nil and row.experience.progress==0,"nothing comes after level 100")
r.p.party[1]={species=175,level=1,egg=true,pid=1}
row=w:party()[1]
T.check(row.isEgg and row.nature==nil and row.ability==nil and row.ivs==nil,"an Egg keeps its secrets")

local natures=w:describe("nature")
T.eq(#natures,25,"natures")
T.same(w:describe("nature","ADAMANT"),{id="ADAMANT",name="Adamant",raises="attack",lowers="specialAttack"},"one nature")
T.check(w:describe("nature","HARDY").raises==nil,"some change nothing")
T.eq(#w:describe("ability"),123,"abilities")
local blaze=w:describe("ability","BLAZE")
T.check(blaze.name=="Blaze" and #blaze.description>10 and not blaze.description:find("\n"),"one ability")
blaze.name="Other"
T.eq(w:describe("ability","BLAZE").name,"Blaze","an answer is a copy")
local none,why=w:describe("ability","NOTHING")
T.check(none==nil and why=="unknown ability: NOTHING",tostring(why))
none,why=w:describe("color")
T.check(none==nil and why=="unknown kind",tostring(why))

Runtime.events,Runtime.hooks,Runtime.errors=oldEvents,oldHooks,oldErrors
T.finish()
