-- The PC Box screen, driven by keys and touches on cartridge data.
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black PC Boxes")
require("src.core.GameVersion").set("black")
local Storage=require("src.core.game5.Storage")
local p={stage=5,starter=495,party={{id=495,hp=9},{id=504,hp=5}},boxes={}}
T.check(Storage.move(p,0,2,"battle",1) and p.battleBox.mons[1].id==504 and #p.party==1,"into the Battle Box")
T.check(not Storage.move(p,0,1,"battle",2) and #p.battleBox.mons==1,"the last Pokémon stays")
p.battleBox.locked=true
T.eq(select(3,Storage.move(p,"battle",1,1,4)),"locked","a locked Battle Box")
p.battleBox.locked=nil
T.check(Storage.move(p,"battle",1,1,4) and p.boxes[1][4].id==504 and #p.battleBox.mons==0,"back to a box")
p.party[2]={id=504,hp=3,item=137}
T.eq(select(3,Storage.move(p,0,2,1,1)),"mail","Mail can't go in a box")
T.check(Storage.move(p,1,4,0,6) and #p.party==3,"a far party slot is the next one")

local path=os.getenv("BLACK_ROM")
if not path then return T.finish() end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.dualScreen=true
p=g.player
p.name,p.stage,p.starter="Test",5,495
g:place{map="town",x=782,y=750,dir="down"}
local Boxes=require("src.core.game5.menu.Boxes")
local Inventory=require("src.core.game5.Inventory")
local Services=require("src.core.game5.menu.Services")
local function mon(id,level) return g.battle:mon(id,level or 20,15) end
local function press(...) for _,key in ipairs({...}) do g:press(key) end end
local function tap(x,y) Services.tap(g,x,y) end
local function open(mode) g:event(function() T.result=Boxes.open(g,mode) end) end
local function leave() press("b","down","a") T.check(not g.script,"left the Boxes") end
local lead,second=mon(495),mon(504)
local one,two,three=mon(506),mon(509),mon(519)
p.party,p.boxes={lead,second},{[1]={[1]=one,[2]=two,[30]=three}}

open("deposit")
local function line(id,name) return (g.text:get(10,id):gsub("{.-}",function() return name end)) end
press("a")
T.eq(g.service.message,line(0,g.battle:label(lead)),"the menu names it")
press("b","down")
T.eq(g.service.cursor,"t3","down a row of the party")
press("up","right","a","a")
T.check(g.service.placing and g.service.cursor==3,"over the first free slot")
press("up","right","a")
T.check(p.boxes[2][1]==second and #p.party==1 and p.activeBox==2,"deposit in the next Box")
press("a","a")
T.eq(g.service.message,line(6),"the last Pokémon stays")
press("a","b")
leave()

open("move")
T.eq(g.service.current,2,"the Box is remembered")
press("up","left","down","a","a")
T.check(g.service.held.mon==one and p.boxes[1][1]==one,"a held Pokémon stays in its slot")
press("right","a")
T.check(p.boxes[1][2]==one and p.boxes[1][1]==two and not g.service.held,"swap two slots")
press("a","a","right","right","right","right","right","down","a")
T.check(p.boxes[2][2]==one and not p.boxes[1][2],"drop on another Box in the list")
press("select")
T.check(g.service.quick and g.service.side=="list","SELECT starts the quick mode")
tap(24,52)
T.eq(g.service.held.mon,two,"touch picks up")
Boxes.screen.drag(g,48,76)
Boxes.screen.lift(g)
T.check(p.boxes[1][8]==two and not p.boxes[1][1],"and drops where it lifts")
tap(48,76)
Boxes.screen.drag(g,130,176)
Boxes.screen.lift(g)
T.check(p.boxes[1][8]==two and not g.service.held,"outside it goes back")
tap(128,4)
T.check(not g.service.quick,"the line ends the quick mode")
tap(48,76)
T.eq(g.service.lifted,8,"touch opens the menu")
press("down","down","down","down","a","a","down","down","a")
T.eq(g.service.marks,17,"two marks")
press("down","a")
T.check(two.markings==17 and g.service.menu,"marks are kept")
press("down","a","up","a")
T.eq(g.service.message,line(3,g.battle:label(two)),"released")
press("a","a")
T.check(not p.boxes[1][8] and not g.service.message,"a release empties the slot")
press("up","up","a","down","a","down","a","down","a","b","b","down","a")
T.eq(p.boxWallpapers["1"],5,"a wallpaper from the second theme")
local function wait() for _=1,60 do g:update(1/60) end end
wait()
T.eq(g.mode,"name","the name of the Box")
T.eq(table.concat(g.naming.chars),"BOX 1","starts from its name")
g:acceptName(true,"FIRST")
wait()
T.eq(p.boxNames["1"],"FIRST","a new name")
press("b","start")
T.check(not g.script and T.result=="close","START closes the PC")

three.item,lead.item=234,137
open("items")
press("up","up","up","left","a","a")
T.eq(g.service.held.item,234,"take a held item along")
press("right")
tap(192,64)
T.eq(g.service.message,line(47),"Mail can't be moved")
press("a","b","a","down","a","a")
T.eq(g.service.message,line(25,g.text:get(54,234)),"put away")
press("a")
T.check(not three.item and Inventory.count(p,234)==1,"into the Bag")
press("a","a")
wait()
T.eq(g.mode,"bag","GIVE opens the Bag")
g:resume(234)
T.check(three.item==234 and g.service.message==line(15,g.text:get(54,234)),"and holds the chosen item")
press("a")
leave()

open("battle")
press("up","up","up","left","a","a")
tap(192,64)
T.check(p.battleBox.mons[1]==three and not p.boxes[1][30],"fill the Battle Box")
p.battleBox.locked=true
tap(40,180)
press("a","a","a")
T.eq(g.service.message,line(53),"a locked Battle Box keeps its Pokémon")
press("a","b")
leave()
p.battleBox.locked=nil
local Persistence=require("src.core.game5.Persistence")
assert(Persistence.write(g,"slot1"))
local back=assert(Persistence.read(g,"slot1"))
T.check(#back.battleBox.mons==1 and not back.battleBox.locked,"one in the Battle Box")
T.eq(back.battleBox.mons[1].id,519,"the Battle Box is saved")
for _,key in ipairs({"boxNames","boxWallpapers","activeBox"}) do T.same(back[key],p[key],key.." is saved") end
T.finish()
