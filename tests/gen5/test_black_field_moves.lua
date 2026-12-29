-- Field moves from the party screen and from what the player faces.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then return T.finish("Black field moves") end
love=require("tests.love_stub")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Moves=require("src.core.game5.field.Moves")
local Services=require("src.core.game5.Services")
local Persistence=require("src.core.game5.Persistence")
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.opening=nil
g:scene("field")
local p,field=g.player,g.field
p.stage,p.starter,p.name,p.season=5,495,"Test",1
g.season=1
p.services={visited={},claimed={},care={},objects={}}
local mon=g.battle:mon(497,50,20)
p.party={mon,g.battle:mon(506,20,20)}
mon.nickname=nil
local name=g.battle:label(mon)
local function knows(...)
  mon.moves={}
  for i,id in ipairs({...}) do mon.moves[i]={id=id,pp=1} end
end

-- Runs an event to its end. Each answer goes to a question or a list.
local said,sounds
g.audio.effect=function(_,id) sounds[#sounds+1]=id end
g.audio.cry=function(_,id) sounds[#sounds+1]="cry"..id end
local function run(fn,...)
  local answers={...}
  said,sounds={},{}
  g.say=function(_,text) said[#said+1]=text end
  g.ask=function(_,text) said[#said+1]=text return table.remove(answers,1) end
  g:event(fn)
  for _=1,4000 do
    if not g.script then break end
    if g.mode=="services" or g.mode=="party" then g:resume(table.remove(answers,1))
    else g:update(1/60) end
  end
  T.check(not g.script,"the event ends")
  g.say,g.ask=nil,nil
end
local function switch() end
local function use(id) run(function() Moves.use(g,id,mon,switch) end) end
local function at(map,x,y,dir,surf)
  p.services.surf=nil
  g:place({map=map,x=x,y=y,dir=dir})
  if surf then p.services.surf=map end
end

-- Every move the Pokémon knows is a row.
knows(148,33,91)
local rows
run(function()
  local List=require("src.core.game5.menu.Services")
  local co=coroutine.create(function() List.party(g,1,switch) end)
  coroutine.resume(co)
  rows=g.service.rows
  g.service=nil
end)
T.eq(rows[4],"Summary","Summary is a row")
T.eq(rows[5],g.battle:move(148).name,"Flash is a row")
T.eq(rows[6],g.battle:move(91).name,"Dig is the next one")
T.eq(#rows,6,"other moves are not")

-- Dig needs a way out.
at("town",782,750,"down")
use(91)
T.eq(said[1],g.text:get(157,80),"no Dig in town")
at("zone:331",128,356,"down")
at("zone:334",5,20,"down")
p.services.escape={zone=331,anchor=0}
use(91)
T.eq(said[1],name.." used Dig!","the line of Dig")
T.eq(sounds[1],"cry497","the Pokémon cries")
T.eq(p.map,"zone:331","Dig leaves the cave")

-- Teleport goes to the last place that healed.
p.returnPoint=2
at("zone:334",5,20,"down")
use(100)
T.eq(said[1],g.text:get(157,80),"no Teleport in a cave")
at("town",782,750,"down")
use(100)
T.eq(field:zone(p.map).id,397,"Teleport arrives in Accumula Town")

-- The five steps of Softboiled.
at("town",782,750,"down")
mon.hp,p.party[2].hp=mon.maxHp,1
local part,room=math.floor(mon.maxHp/5),p.party[2].maxHp-1
run(function() Moves.use(g,135,mon,switch) end,2)
local gain=math.min(part,room)
T.eq(p.party[2].hp,1+gain,"the other one is healed")
T.eq(mon.hp,mon.maxHp-gain,"the user pays what it gave")
T.check(said[2]:find(gain.." point",1,true),"the amount is said")
mon.hp=part
use(208)
T.eq(said[1],g.text:get(157,107),"too little HP")
mon.hp=mon.maxHp

-- Sweet Scent.
local fight=g.fight
local met
g.fight=function(_,kind,o) met=o return "run" end
require("src.core.game5.field.Weather").current=function() return 0 end
use(230)
T.eq(said[1],g.text:get(263,1,true),"nothing lives in town")
T.eq(sounds[2],0x683,"the scent has a sound")
local grass
for x=770,1100 do
  for y=640,760 do
    local probe={map="route",x=x,y=y,flags=p.flags,vars=p.vars,services=p.services,stage=5}
    if not grass and select(2,field:gridCell(probe,x,y))==317 and field:tile(probe,x,y)=="grass" then grass={x,y} end
  end
end
T.check(grass,"Route 1 has grass")
at("route",grass[1],grass[2],"down")
use(230)
T.check(met and met.species,"a wild Pokémon appears in the grass")
T.eq(#said,0,"and nothing is said")
g.fight=fight

-- A waterfall on Route 14 is crossed in one go.
local map=field:mapName(309)
at(map,476,169,"up",true)
T.check(select(3,Moves.fall(g)),"the way up")
T.eq(Services.faces(g),127,"Waterfall works here")
knows(33)
run(function() Services.interact(g,"wall",476,168) end)
T.eq(said[1],g.text:get(280,25,true),"nobody knows the move")
T.eq(p.y,169,"and nobody moves")
knows(127)
run(function() Services.interact(g,"wall",476,168) end,false)
T.eq(p.y,169,"no is no")
run(function() Services.interact(g,"wall",476,168) end,true)
T.eq(p.y,167,"up the waterfall")
T.eq(p.services.surf,map,"still on the water")
T.eq(said[#said],name.." used Waterfall!","the line of Waterfall")
T.eq(sounds[#sounds],0x6e2,"the landing")
p.dir="down"
T.check(Persistence.write(g),"saves above the waterfall")
local loaded=assert(Persistence.read(g))
T.check(loaded.y==167 and loaded.services.surf==map,"resumes on the water")
said={}
g:walk("down")
for _=1,2000 do if g.script then g:update(1/60) end end
T.eq(p.y,169,"down needs no move")
at(map,476,169,"up",true)
use(127)
T.eq(p.y,167,"from the party screen")
use(57)
T.eq(said[1],g.text:get(157,79),"already surfing")

-- The climb is level at both ends.
local fall={x=1,y=5,toX=1,toY=3,from=0,to=60,up=true,start=0,middle=10}
local function pos(tick) return {Moves.position(fall,tick/30)} end
T.eq(pos(0)[2],5,"starts on the tile")
T.eq(pos(16)[2],4.5,"half a tile to the wall")
T.eq(pos(21)[3],30,"six units a tick")
T.eq(pos(42)[2],3,"ends two tiles on")
T.eq(pos(42)[3],60,"at the height of the river")
fall.up,fall.from,fall.to=false,60,0
T.eq(pos(16)[2],3.75,"a longer run before the drop")
T.eq(pos(42)[3],0,"lands below")

-- The words of the other moves come from the cartridge.
at("zone:152",23,27,"up")
knows(33)
run(function() Services.interact(g,"actor",23,26) end)
T.eq(said[1],g.text:get(280,2,true),"a tree with nobody to cut it")
knows(15)
use(15)
T.eq(said[1],name.." used Cut!","Cut from the party screen")
T.eq(field:tile(p,23,26),"floor","the tree is gone")
use(15)
T.eq(said[1],g.text:get(157,80),"nothing left to cut")

-- Honey is Sweet Scent without the Pokémon.
local Apps=require("src.core.game5.Apps")
at("route",grass[1],grass[2],"down")
p.inventory={[94]=2}
g.fight=function(_,kind,o) met=o return "run" end
met=nil
run(function() Apps.useItem(g,94,switch) end)
T.check(met and met.species,"Honey calls a wild Pokémon")
T.eq(p.inventory[94],1,"one is used up")
at("zone:75",5,5,"down")
run(function() Apps.useItem(g,94,switch) end)
T.eq(p.inventory[94],1,"not in the amusement park")
T.eq(said[1],g.battle:msg(3,56,"Test"),"the words for it")
g.fight=fight

-- Gracidea works by day, on a Shaymin of a fateful encounter.
local Clock=require("src.core.game5.Clock")
local period=0
Clock.period=function() return period end
at("town",782,750,"down")
local shaymin=g.battle:mon(492,30,20)
shaymin.nickname=nil
p.party={shaymin,g.battle:mon(506,20,20)}
p.inventory={[466]=1}
local speed=g.battle.data:stat(shaymin,4)
local function flower() run(function() Apps.useItem(g,466,switch) end,1) end
flower()
T.eq(said[1],g.text:get(157,81),"another Shaymin stays as it is")
shaymin.fateful=true
period=3
flower()
T.eq(shaymin.form,nil,"not at night")
period=1
flower()
T.eq(shaymin.form,1,"Sky Forme")
T.eq(said[1],g.battle:label(shaymin).." changed Forme!","the line of the party screen")
T.check(g.battle.data:stat(shaymin,4)~=speed and g.battle:valid(shaymin),"with its own stats")
T.eq(p.inventory[466],1,"the flower stays")
T.check(Persistence.write(g),"saves in Sky Forme")
T.eq(assert(Persistence.read(g)).party[1].form,1,"and resumes in it")
Services.step(g)
T.eq(shaymin.form,1,"a step by day")
period=3
Services.step(g)
T.eq(shaymin.form,nil,"night ends it")
period=1
flower()
Services.deposit(g,1)
T.eq(shaymin.form,nil,"the Day Care too")

T.finish("Black field moves")
