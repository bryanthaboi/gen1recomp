-- What mod.world tells a companion screen about the party, on the real cartridge.
local T=require("tests.harness").suite("HeartGold companion calls")
local version=require("tests.gen4.support.johto").version
local rom=os.getenv(version:upper().."_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"),version)
file:close()
local Run=require("tests.gen4.support.field_run")
local Runtime=require("src.mods.Runtime")
local Loader=require("src.mods.Loader")
local WorldAPI=require("src.world.game4.WorldAPI")
local oldEvents,oldHooks,oldErrors=Runtime.events,Runtime.hooks,Runtime.errors
local bus=Loader.new({fs={},generation=4,version=version})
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

-- ------- the Bag
r.p.inventory={["17"]=3,["4"]=5,["149"]=2,["450"]=1,["79"]=2,["84"]=1,["50"]=1}
r.p.bagOrder={}
local bag=w:bag()
local ids={}
for i,pocket in ipairs(bag) do ids[i]=pocket.id end
T.eq(table.concat(ids," "),"ITEMS MEDICINE BALLS TMS_HMS BERRIES MAIL BATTLE_ITEMS KEY_ITEMS","pockets")
T.same(bag[2],{id="MEDICINE",name="Medicine",items={{id="POTION",name="Potion",count=3,usable=true},
  {id="RARE_CANDY",name="Rare Candy",count=1,usable=true}}},"one pocket")
T.same(bag[3].items,{{id="POKE_BALL",name="Poké Ball",count=5,usable=false}},"Balls are for battles")

local function refused(reason,...)
  local ok,said=w:useItem(...)
  T.check(ok==nil and said==reason,reason..": "..tostring(said))
end
refused("unknown item: NOTHING","NOTHING")
refused("not in the Bag","SUPER_POTION")
refused("that item does nothing in the field","POKE_BALL")
refused("invalid party slot","POTION",{slot=9})
refused("unknown item option","POTION",{target=1})
r.p.party[2]={species=175,level=1,egg=true,pid=1}
refused("an Egg can't use items","POTION",{slot=2})
r.p.party[2]=nil

love=require("tests.gen4.support.screens").love()
require("src.core.Input"):init()
r.p.settings=r.p.settings or {2,1,0}
r.p.party[1]={species=155,level=10,pid=1,friendship=100,ot="Ethan",otId=1,moves={33},pp={}}
Roster.store(r.p.party[1],Roster.mon(cart,r.p.party[1]))
r.p.party[1].hp=5
game.audio.effect,game.audio.fanfare=function() end,function() end
local function finish()
  for i=1,3000 do
    if not game.menu and not game.battle then return true end
    if game.battle then game.battle:update(1/30) else game.menu:update(1/30) end
    if i%10==0 and game.menu and not game.battle then game.menu:keypressed("z") end
  end
end
T.check(w:useItem("POTION",{slot=1}),"a Potion goes to one of the party")
refused("world is busy","POTION",{slot=1})
T.check(finish(),"and the Bag closes on its own")
T.eq(r.p.party[1].hp,25,"it healed")
T.eq(w:bag()[2].items[1].count,2,"and is used up")
T.check(w:useItem("REPEL") and finish(),"a Repel needs nobody")
T.eq(r.p.repel,100,"and works")
T.check(w:useItem("RARE_CANDY",{slot=1}) and finish(),"a Rare Candy")
T.eq(r.p.party[1].level,11,"raises the level")

game.scene.actors=require("src.core.game4.Actors").new(cart)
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
  {"icon","PIKACHU"},{"icon",nil,{slot=1}},{"icon","PIKACHU",{egg=true}},{"item","POTION"},{"person",nil,{facing="left"}},{"person",5}}) do
  local art,why=w:picture(row[1],row[2],row[3])
  T.check(art and art.image and art.quad and art.width>0 and art.height>0,row[1].." "..tostring(row[2])..": "..tostring(why))
end

r.p.mapUnlock=0
local function named(map,name) for _,place in ipairs(map.places) do if place.name==name then return place end end end
local Spawns=require("src.core.game4.field.Spawns")
local Ids=require("src.mods.gen4.Ids")
local violet=tostring(Spawns[Spawns.town(Ids.mapNumber("VIOLET"))].flag)
r.p.flags[violet]=nil
local map=w:townMap()
T.check(map and map.x>0 and map.x<map.width and map.y>0 and map.y<map.height,"the player is on the town map")
local town=named(map,"Violet City")
T.check(town and town.region=="JOHTO" and town.visited==false and town.fly==false,"a town nobody visited")
T.check(not named(map,"Pallet Town"),"Kanto is a secret")
r.p.flags[violet]=true
town=named(w:townMap(),"Violet City")
T.check(town.visited and town.fly,"and once it was")
local long
for _,place in ipairs(w:townMap().places) do
  T.check(place.width>=8 and place.height>=8 and place.x-place.width/2>=0 and place.y-place.height/2>=0,place.name.." has a size")
  long=long or place.width>16 or place.height>16
end
T.check(long,"and some are long")
r.p.mapUnlock=2
local pallet=named(w:townMap(),"Pallet Town")
T.check(pallet and pallet.region=="KANTO" and not pallet.fly,"Kanto later")
r.p.flags[tostring(Spawns[Spawns.town(Ids.mapNumber(pallet.mapId))].flag)]=true
pallet=named(w:townMap(),"Pallet Town")
T.check(pallet.visited and not pallet.fly,"nobody flies there from Johto")
map.draw(0,0,1)

do
  local map,x,z=r.p.map,r.p.x,r.p.z
  r.p.map=Ids.mapNumber("ROUTE_30")
  local seen=0
  for _,m in ipairs(w:mapOverview().markers) do
    if m.kind=="trainer" then
      seen=seen+1
      T.eq(m.name,require("src.core.game4.battle.Rules").message(cart,729,m.trainerId),"a trainer's name")
      T.check(#m.name>0 and ({up=1,down=1,left=1,right=1})[m.facing],"and where they look")
      T.check(m.id:match("^ROUTE_30_obj_%d+$") and w:npc("ROUTE_30",m.id),"an id for npc: "..tostring(m.id))
      T.check(w:picture("person",m.sprite,{facing=m.facing}),"and a picture")
    end
  end
  T.check(seen>0,"trainers on Route 30")
  r.p.map,r.p.x,r.p.z=map,x,z
end
T.same({w:isBusy()},{false},"nobody is busy")
game.dialog="Hello"
T.same({w:isBusy()},{true,"dialog"},"a dialog")
game.dialog=nil
game.battle={}
T.same({w:isBusy()},{true,"battle"},"a battle")
game.battle=nil

local seen,whom
local DSHost=require("src.mods.DSHost")
local opened=DSHost.game
DSHost.game=function() return game end
require("src.mods.DSRecords").bind(game.data,game)
local off=bus.hooks:wrap("item.use",function(_,_,_,item,target) seen,whom=item,target.species return true end)
T.check(w:useItem("POTION",{slot=1}) and finish() and seen==17 and whom==155,"item.use can take it over")
off()
DSHost.game=opened
T.eq(w:bag()[2].items[1].count,2,"then the Potion stays")

Runtime.events,Runtime.hooks,Runtime.errors=oldEvents,oldHooks,oldErrors
do
  local p,game=r.p,r.game
  local keep={}
  for _,k in ipairs({"gear","radioCard","mapCard","contacts","phoneOrder","phone","map","x","z","radioX","radioY"}) do keep[k]=p[k] end
  p.gear=nil
  local none,why=w:gear()
  T.check(none==nil and why=="no Pokégear yet",tostring(why))
  p.gear,p.radioCard,p.mapCard,p.phone=true,nil,nil,nil
  p.contacts={["0"]=true,["2"]=true,["16"]=true}
  p.phoneOrder={2}
  local gear=w:gear()
  T.same(gear.cards,{"settings","phone"},"the cards")
  T.same({gear.contacts[1].id,gear.contacts[2].id,gear.contacts[3].id},{2,0,16},"contacts in the player's order")
  T.check(#gear.contacts[2].name>0 and gear.contacts[2].mapId and gear.contacts[2].canCall and not gear.contacts[2].hasGift,"a contact")
  T.eq(#gear.stations,0,"no radio yet")
  require("src.core.game4.Calls").seek(p,16,true)
  require("src.core.game4.Calls").setGift(p,16,4)
  local row=w:gear().contacts[3]
  T.check(row.wantsRematch and row.hasGift,"who waits with a rematch and a gift")
  none,why=w:tuneRadio("music")
  T.check(none==nil and why=="no Radio Card",tostring(why))
  p.radioCard,p.mapCard=true,true
  gear=w:gear()
  T.same(gear.cards,{"settings","radio","map","phone"},"all cards")
  T.eq(#gear.stations,4,"the stations of Johto")
  T.check(not gear.radioOn and not gear.stations[1].playing and #gear.stations[1].name>0,"the radio is off")
  local audio=game.audio
  game.audio=setmetatable({play=function(self,id) self.song,self.radio=id,nil end,stopMusic=function(self) self.song,self.radio=nil,nil end},
    {__index=function(_,k) return k~="radio" and k~="song" and function() end or nil end})
  T.check(w:tuneRadio("talk"),"a station")
  gear=w:gear()
  T.check(gear.radioOn and gear.stations[2].playing and not gear.stations[1].playing and game.audio.radio==1103,"plays")
  none,why=w:tuneRadio("flute")
  T.check(none==nil and why=="no such station here",tostring(why))
  T.check(w:tuneRadio(),"and off")
  T.check(not game.audio.radio and game.audio.song==p.map,"the map's own music returns")
  game.audio=audio
  none,why=w:openGear("radar")
  T.check(none==nil and why=="no such card: radar",tostring(why))
  none,why=w:openGear("phone",7)
  T.check(none==nil and why=="no such contact",tostring(why))
  for _,k in ipairs({"gear","radioCard","mapCard","contacts","phoneOrder","phone","map","x","z","radioX","radioY"}) do p[k]=keep[k] end
end
do
  local date=os.date
  local function at(wday,hour)
    os.date=function(format,time)
      if format~="*t" then return date(format,time) end
      return {year=2010,month=3,day=13+wday,wday=wday+1,hour=hour,min=5,sec=0,yday=80}
    end
  end
  local function event(id) for _,row in ipairs(w:weeklyEvents()) do if row.id==id then return row end end end
  local p=r.p
  local flags,vars,swarm=p.flags,p.vars,p.swarm
  p.flags,p.vars,p.swarm={},{},nil
  at(5,12)
  T.same(w:clock(),{weekday=5,hour=12,minute=5,period="DAY"},"the clock")
  local lapras=event("LAPRAS")
  T.same({lapras.species,lapras.mapId,lapras.state,lapras.days},{"LAPRAS","UNION_CAVE_B2F","open",{5}},"Friday's Lapras")
  p.flags[tostring(0xAB8)]=true
  T.eq(event("LAPRAS").state,"done","caught")
  T.same({event("FRIEDA").state,event("FRIEDA").item,event("MONICA").state},{"open","POISON_BARB","later"},"the siblings")
  p.flags[tostring(0xD9)]=true
  T.eq(event("FRIEDA").state,"done","her item is taken")
  p.vars[tostring(0x4094)]=7
  T.check(event("FRIEDA").state=="open" and event("FRIEDA").item==nil,"then she has a Ribbon")
  T.eq(event("HAIRCUT_YOUNGER").state,"open","a haircut")
  p.vars[tostring(0x4077)]=3
  T.eq(event("HAIRCUT_YOUNGER").state,"locked","not with Team Rocket around")
  local function dance(day,hour) at(day,hour) return event("CLEFAIRY_DANCE").state end
  T.same({dance(1,19),dance(1,20),dance(2,3),dance(2,4),dance(1,3)},{"later","open","open","later","later"},"a night goes past midnight")
  T.eq(event("OUTBREAK"),nil,"no outbreaks yet")
  require("src.core.game4.field.Swarm").start(p)
  T.check(event("OUTBREAK").species and event("OUTBREAK").state=="open" and #event("OUTBREAK").place>0,"an outbreak")
  os.date,p.flags,p.vars,p.swarm=date,flags,vars,swarm
end
do
  local DayCare,Egg=require("src.core.game4.field.DayCare"),require("src.core.game4.field.Egg")
  local p=r.p
  local care,party,steps=p.daycare,p.party,p.eggSteps
  local function mon(species,gender,boarded) return {species=species,level=10,moves={33},pp={},gender=gender,pid=gender==1 and 1 or 255,boarded=boarded} end
  p.daycare={mons={mon(25,0,5000),mon(25,1,250)}}
  local asked=0
  local hook=DayCare.compatibility
  DayCare.compatibility=function(...) asked=asked+1 return hook(...) end
  local view=w:dayCare()
  DayCare.compatibility=hook
  T.eq(asked,0,"reading asks no hook")
  T.same({#view.boarders,view.compatibility,view.chance,view.eggWaiting,view.stepsToCheck},{2,50,0.5,false,5},"a couple")
  local first=view.boarders[1]
  T.check(first.species=="PIKACHU" and first.level==10 and first.levelNow>10 and first.fee==100*(first.levelNow-9)
    and first.moves[1].id=="TACKLE",first.species.." grows to "..first.levelNow)
  local found
  for step=1,5 do found=DayCare.step(cart,p,function() return 1 end) if found then T.eq(step,view.stepsToCheck,"the check comes then") end end
  T.check(found and w:dayCare().eggWaiting and w:dayCare().stepsToCheck==nil,"an Egg waits")
  p.party,p.eggSteps={party[1]},100
  local egg=Egg.make(cart,p,172)
  egg.eggCycles=3
  local date={month=6,day=2}
  local real=os.date
  os.date=function(f,t) if f=="*t" then return {year=2010,month=6,day=2,wday=4,hour=12,min=0,sec=0,yday=153} end return real(f,t) end
  local row=w:party()[2]
  os.date=real
  T.eq(row.eggCycles,3,"cycles left")
  local count=0
  repeat count=count+1 until Egg.step(cart,p,date) or count>5000
  T.eq(row.eggSteps,count,"and the steps until it hatches")
  p.daycare,p.party,p.eggSteps=care,party,steps
end
do
  local p,world=r.p,game.world
  local home={p.map,p.x,p.z,p.y}
  local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
  local seen,wrong={walk=0,jump=0,warp=0,blocked=0},0
  p.map=34
  local view=w:mapOverview(nil,{detail=true})
  for y,row in ipairs(view.detailRows) do
    for x=1,#row do
      if row:sub(x,x)=="." or row:sub(x,x)=="g" then
        local tx,ty=x-1+view.originX,y-1+view.originY
        for dir,d in pairs(delta) do
          local to,why=w:canStep(tx,ty,dir)
          if to then
            local far=math.abs(to.x-tx)+math.abs(to.y-ty)
            local kind=to.warp and "warp" or to.jump and "jump" or "walk"
            seen[kind]=seen[kind]+1
            if not to.warp and far~=(to.jump and 2 or 1) then wrong=wrong+1 end
            if to.jump and view.detailRows[ty+d[2]-view.originY+1]:sub(tx+d[1]-view.originX+1,tx+d[1]-view.originX+1)
              ~=({up="^",down="v",left="<",right=">"})[dir] then wrong=wrong+1 end
          else
            seen.blocked=seen.blocked+1
            if not why then wrong=wrong+1 end
          end
        end
      end
    end
  end
  T.check(wrong==0 and seen.walk>500 and seen.jump>5 and seen.warp>0,
    ("%d steps, %d jumps, %d warps, %d blocked, %d wrong"):format(seen.walk,seen.jump,seen.warp,seen.blocked,wrong))
  p.map,p.x,p.z,p.y=home[1],home[2],home[3],home[4]
  local none,why=w:canStep(1,1,"north")
  T.check(none==nil and why=="invalid direction",why)
  T.check(w:canStep(-5,-5,"up")==nil,"nowhere to start")
end
do
  local Ids=require("src.mods.gen4.Ids")
  local Maps=require("src.core.game4.Maps")
  local here=w:current().mapId
  local seen,count,bad={},{item=0,hidden=0},0
  for number in pairs(Maps.all) do
    local id=Ids.map(number)
    local view,why=id and w:mapOverview(id)
    if id and Maps[number] then
      if not view or view.mapId~=id then bad=bad+1 print(id,why) end
      for _,m in ipairs(view and view.markers or {}) do
        if m.kind=="item" or m.kind=="hidden" then
          count[m.kind]=count[m.kind]+1
          if seen[m.id] or not m.item or m.count<1 or m.taken~=false then bad=bad+1 print(m.id,m.item,m.count,m.taken) end
          seen[m.id]=m
        end
      end
    end
  end
  T.eq(bad,0,"every open map has an overview")
  T.check(count.item>150 and count.hidden>150,("with %d Item Balls and %d hidden items"):format(count.item,count.hidden))
  T.eq(w:current().mapId,here,"and the player stays where they are")
  T.same(w:mapOverview(here),w:mapOverview(),"the player's own map is the default")
  local function letters(id)
    local view,seen=w:mapOverview(id,{detail=true}),{}
    for y,row in ipairs(view.detailRows) do
      for x=1,#row do
        local a,b=view.rows[y]:sub(x,x),row:sub(x,x)
        if a~=b then seen[b]=(seen[b] or 0)+1 end
      end
      if #row~=view.width then T.check(false,"a detailed row") end
    end
    return seen
  end
  local route,mart=letters("ROUTE_30"),letters("GOLDENROD_DEPARTMENT_STORE_5F")
  T.check(route.g and route.v and route.D and not route.C,"grass, ledges and doors")
  T.check(mart.C and mart.S and not mart.g,"a counter and stairs")
  T.eq(w:mapOverview().detailRows,nil,"only when asked")
  local none,why=w:mapOverview("NOWHERE")
  T.check(none==nil and why:find("unknown map",1,true),"an unknown map is refused")
  local ball,spot
  for number in pairs(Maps.all) do
    for _,o in ipairs(Maps[number] and game.world:allObjects(number) or {}) do
      if o.item and o.flag~=0 and not ball then ball={map=Ids.map(number),flag=o.flag,id=Ids.map(number).."_obj_"..o.id} end
    end
  end
  local function find(map,id,opts)
    for _,m in ipairs(w:mapOverview(map,opts).markers) do if m.id==id then return m end end
  end
  T.check(find(ball.map,ball.id),"an Item Ball is there")
  r.p.flags[tostring(ball.flag)]=true
  T.eq(find(ball.map,ball.id),nil,"and gone once it is taken")
  spot=find(ball.map,ball.id,{taken=true})
  T.check(spot and spot.taken==true and spot.item==seen[ball.id].item,"unless a mod asks for those too")
  r.p.flags[tostring(ball.flag)]=nil
end
T.finish()
