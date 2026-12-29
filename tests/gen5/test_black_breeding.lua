-- Day Care eggs. BLACK_ROM adds the species tables and the counter events.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black breeding")
local Breeding=require("src.core.game5.Breeding")
local Party=require("src.core.game5.Party")
local Services=require("src.core.game5.Services")
local Story=require("src.core.game5.Story")

local groups={[132]={13,13},[1]={1,7},[4]={1,14},[7]={2,2},[144]={15,15}}
local data={personal=function(_,id) return {groups=groups[id],abilities={0,0,0}} end}
local p={trainerId=9,party={}}
local function rate(a,ag,b,bg,other)
  return Breeding.compatibility(data,p,{id=a,gender=ag},{id=b,gender=bg,otId=other})
end
T.eq(rate(1,0,1,1),50,"same species, same Trainer")
T.eq(rate(1,0,1,1,4),70,"same species, different Trainer")
T.eq(rate(1,0,4,1),20,"shared group, same Trainer")
T.eq(rate(1,0,4,1,4),50,"shared group, different Trainer")
T.eq(rate(1,0,1,0),0,"same gender")
T.eq(rate(1,0,7,1),0,"no shared group")
T.eq(rate(1,nil,132,nil),20,"genderless with Ditto")
T.eq(rate(132,nil,132,nil),0,"two Ditto")
T.eq(rate(144,nil,132,nil),0,"no eggs group")

do
  local egg={egg=true,friendship=2,hp=0,moves={}}
  local g={player={party={egg}},battle={data=data}}
  local s={care={}}
  for _=1,256 do Breeding.step(g,s) end
  T.eq(egg.friendship,2,"a cycle is 257 steps")
  Breeding.step(g,s)
  T.eq(egg.friendship,1,"one cycle passed")
  T.eq(Breeding.ready(g.player),nil,"not ready")
  for _=1,257 do Breeding.step(g,s) end
  T.eq(Breeding.ready(g.player),1,"ready to hatch")
  local sent
  function g:event(_,_,event) sent=event.script end
  g.field={zone=function() return {} end}
  T.check(Story.hatch(g) and sent==2250,"hatching event")
  egg.friendship=1
  T.check(not Story.hatch(g),"nothing to hatch")
  local seen={seen={},caught={}}
  Party.register(seen,{id=1,egg=true})
  T.eq(next(seen.seen),nil,"an egg stays out of the Pokédex")
end

local path=os.getenv("BLACK_ROM")
if not path then T.finish() return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Battle=require("src.core.game5.Battle")
local Field=require("src.core.game5.Field")
local Scenes=require("src.core.game5.Scenes")
local Menu=require("src.core.game5.menu.Services")
local profile=require("src.core.game5.Profile").new()
local cries={}
local g={player=profile,cart=cart,field=Field.new(cart),battle=Battle.new(cart),time=0,said={},
  text=require("src.core.game5.Text").new(cart),
  audio=setmetatable({cry=function(_,id) cries[#cries+1]=id end},{__index=function() return function() end end})}
function g:say(text) self.said[#self.said+1]=text end
local answers={}
function g:ask(text) self.said[#self.said+1]=text return table.remove(answers,1) end
function g:event(fn,...)
  local co=coroutine.create(fn)
  assert(coroutine.resume(co,self,...))
  for _=1,2000 do
    if coroutine.status(co)=="dead" then return end
    self.time=self.time+1/60
    assert(coroutine.resume(co))
  end
  error("event did not finish")
end
local D=g.battle.data

local mother,father=D:mon(504,20),D:mon(506,20)
mother.gender,father.gender=1,0
mother.item,father.item=289,nil
T.eq(Breeding.compatibility(D,profile,mother,father),20,"Patrat and Lillipup share a group")
father.moves={{id=242,pp=1},{id=33,pp=1}}
for _=1,20 do
  local egg=Breeding.create(D,father,mother,profile)
  T.check(egg.id==504 and egg.level==1 and egg.egg and egg.hp==0,"mother's species")
  T.eq(egg.ivs[2],mother.ivs[2],"Power Bracer passes Attack")
  T.eq(egg.friendship,D:personal(504).hatch,"egg cycles")
  T.check(D:valid(egg),"egg can be saved")
end
local list=require("src.import.gen5.Binary").reader(cart:member("a/1/2/3",504))
local bred=list.u16(2)
father.moves={{id=bred,pp=1}}
local egg=Breeding.create(D,mother,father,profile)
local known
for _,move in ipairs(egg.moves) do known=known or move.id==bred end
T.check(known,"egg move from the father")
local snorlax,ditto=D:mon(143,20),D:mon(132,20)
T.eq(Breeding.create(D,snorlax,ditto,profile).id,143,"Snorlax without incense")
snorlax.item=316
T.eq(Breeding.create(D,snorlax,ditto,profile).id,446,"Munchlax with Full Incense")

local function at(map,x,y,dir)
  profile.map,profile.x,profile.y,profile.dir=map,x,y,dir
end
local rows,choices,hatched={},{}
Menu.choose=function(_,_,list) rows[#rows+1]=list return table.remove(choices,1) end
require("src.core.game5.menu.Member").pick=function() return table.remove(choices,1) end
require("src.core.game5.Hatch").run=function(_,mon)
  Breeding.hatch(D,profile,mon,g)
  hatched=mon
end
Scenes.cover,Scenes.reveal=function() end,function() end
local function talk(...)
  g.said,rows={},{}
  g:event(Story.talk,...)
  T.eq(g.scriptError,nil,"event completed")
end
profile.name,profile.stage="Care",5
mother.item,father.item=nil,nil
profile.party={D:mon(495,8),mother,father,D:mon(507,9)}
profile.money=1000
profile.flags[0x99]=true -- the counter takes a second Pokémon
at("zone:323",6,9,"up")
answers,choices={true},{1,2,2}
talk("wall",6,8)
-- One event leaves the first Pokémon, then offers to take another.
T.eq(#profile.services.care,2,"two Pokémon left at the counter")
T.eq(#profile.party,2,"two Pokémon kept")
T.check(#cries>=2,"deposit cries")
Services.valid(profile,g.battle)
profile.services.eggWaiting=true
at("zone:322",6,8,"up")
local man
for _,z in ipairs({321,322,323}) do
  for _,obj in ipairs(g.field:zone(g.field:mapName(z)).list) do
    if obj.script==2200 then man={map=g.field:mapName(z),x=obj.x,y=obj.y} end
  end
end
T.check(man,"Day-Care Man")
at(man.map,man.x,man.y+1,"up")
answers={true}
talk("actor",man.x,man.y)
local baby=profile.party[3]
T.check(baby and baby.egg and not profile.services.eggWaiting,"egg received")
T.eq(g.battle:label(baby),g.text:get(70,650),"egg label")
T.check(Services.valid(profile,g.battle),"Day Care state can be saved")
baby.friendship=0
answers={false}
g.said={}
Story.hatch(g)
T.eq(g.scriptError,nil,"hatching completed")
T.check(not baby.egg and baby.hp==baby.maxHp and baby.hp>0,"hatched")
T.check(D:valid(baby),"hatched Pokémon can be saved")
T.eq(hatched,baby,"the scene shows the Egg")
do
  local View=require("src.core.game5.HatchView")
  for _,case in ipairs({{false,380},{true,300}}) do
    local view=View.new(cart,case[1])
    for _=1,130 do view:step() end
    T.check(view:opened(),"the bands open")
    view:start()
    local n=0
    while not view:burst() do view:step() n=n+1 end
    T.eq(n,case[2],"frames until the Egg bursts")
    while not view:lit() do view:step() n=n+1 end
    T.check(n-case[2]<40,"the light fills the stage")
    view:show(baby)
    view:reveal()
    for _=1,48 do view:step() end
    T.eq(view.white,0,"the Pokémon has its colors")
  end
end
at("zone:323",6,9,"up")
local before=profile.money
answers,choices={true},{1,1,2}
talk("wall",6,8)
T.check(#profile.services.care==1 and #profile.party==4,"one Pokémon returned")
T.eq(before-profile.money,100,"flat fee without a level gained")
T.finish()
