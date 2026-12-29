-- Encounters on water and in rustling grass, dust, ripples and shadows.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then return T.finish("Black phenomena") end
love=require("tests.love_stub")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Phenomena=require("src.core.game5.field.Phenomena")
local Wild=require("src.core.game5.field.Wild")
local Persistence=require("src.core.game5.Persistence")
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.opening=nil
g:scene("field")
local p,field=g.player,g.field
p.stage,p.starter,p.name,p.season=5,495,"Test",1
g.season=1
p.party={g.battle:mon(497,50,20)}
p.services={visited={},claimed={},care={},objects={}}
local real=math.random
local function fixed(list)
  math.random=function(a,b)
    local v=table.remove(list,1)
    if v==nil then return b and a or 1 end
    return v
  end
end

-- Slot odds of the four water tables.
local data=g.battle.data
local function odds(method)
  local rate,out=data:wildSpecies(field:zone("zone:370").encounter,method,1)
  local total=0
  for _,n in pairs(out) do total=total+n end
  return rate,total
end
T.eq(odds(4),3,"surf rate")
T.eq(odds(6),50,"fishing rate")
local area=field:zone("zone:370").encounter
local function slotAt(roll,method)
  fixed({})
  local id,level=data:wildSlot(roll,area,method,1)
  math.random=real
  return id,level
end
local r=require("src.import.gen5.Binary").reader(cart:member("a/1/2/6",area))
T.eq(slotAt(80,6),r.u16(192+4)%2048,"the second fishing slot goes up to 80")
T.eq(slotAt(81,6),r.u16(192+8)%2048,"the third starts at 81")
T.eq(slotAt(60,4),r.u16(152)%2048,"the first surfing slot goes up to 60")

-- Ponds and the sea both carry the Pokémon under the player.
local function shore(map)
  local z=field:zone(map)
  for x=1,z.matrix.width*32-2 do
    for y=1,z.matrix.height*32-2 do
      local at={map=map,x=x,y=y,flags=p.flags,vars=p.vars,services=p.services}
      if field:water(at,x,y) and field:water(at,x+1,y) and field:water(at,x+2,y) then return x,y end
    end
  end
end
local x,y=shore("zone:321")
T.eq((field:surface({map="zone:321"},x,y)),61,"Route 3 has a pond")
p.map,p.x,p.y,p.dir="zone:321",x,y,"right"
T.eq(field:tile(p,x+1,y),"wall","a pond is closed on foot")
p.services.surf="zone:321"
T.eq(field:tile(p,x+1,y),"floor","and open while surfing")
T.eq((field:encounterMethod(p)),4,"surfing uses the water table")
local o=nil
for _=1,2000 do o=o or Wild.step(g) end
T.check(o and o.method==4 and o.environment=="surf","a surfing battle on water")
T.check(g.battle:begin(p,"wild",o) and g.battle.waterEncounter,"Net and Dive Balls see the water")
T.eq(require("src.core.game5.battle.Lighting").sceneKey(false,g.battle),"surf","the battle takes place on water")
g.mode="field"

-- The lead's ability and item change the rate.
local lead=p.party[1]
lead.ability=35 T.eq(Wild.rate(g,8),16,"Illuminate doubles")
lead.ability=1 T.eq(Wild.rate(g,8),4,"Stench halves")
lead.ability=21 T.eq(Wild.rate(g,50,true),100,"Suction Cups doubles bites")
lead.ability,lead.item=nil,224 T.eq(Wild.rate(g,9),6,"Cleanse Tag takes a third off")
lead.item=nil
p.services.surf=nil

-- Twenty steps on Route 1, then one chance in ten.
g:place({map="route",x=790,y=682,dir="left"})
local function steps(n,rolls)
  local out
  for i=1,n do
    if i==n then fixed(rolls or {}) end
    out=Phenomena.step(g)
    math.random=real
  end
  return out
end
steps(60)
T.eq(p.services.phenomenon,nil,"nothing before the first badge")
p.badges[1]=true
steps(20,{100})
T.eq(p.services.phenomenon,nil,"a roll of 100 in 1000 misses")
steps(20,{99,1,3})
local at=p.services.phenomenon
T.check(at and at.map=="route" and at.kind==0 and at.x>=p.x and at.x<=p.x+5 and math.abs(at.y-p.y)<=5,
  "grass rustles within five tiles")
T.eq(math.floor(at.x/32),math.floor(p.x/32),"inside the same block")
steps(60,{0,1,1})
T.eq(p.services.phenomenon,at,"only one at a time")

-- It is there after a restart.
assert(Persistence.write(g,"slot1"))
local loaded=assert(Persistence.read(g,"slot1"))
local kept=loaded.services.phenomenon
T.check(kept and kept.x==at.x and kept.y==at.y and kept.kind==0,"saved and loaded")
Phenomena.update(g)
T.check(field.phenomenon and field.phenomenon.at==at and field.phenomenon.frames>1,"the grass moves")

-- With no room for one, the count waits at the top.
local x0,y0=p.x,p.y
p.services.phenomenon=nil
p.x,p.y=788,730
steps(19)
for _=1,40 do steps(1,{0,1}) end
T.check(p.services.phenomenon or p.services.phenomenonSteps==20,"the count stops at twenty")
T.check(Persistence.write(g,"slot1"),"and can be saved")
p.x,p.y=x0,y0
p.services.phenomenon=at

-- Stepping in always starts a battle from the special table.
p.x,p.y=at.x,at.y
local fight=steps(1,{0})
T.check(type(fight)=="table" and fight.method==3 and fight.species and fight.paired==false,"special grass table")
T.eq(p.services.phenomenon,nil,"and it is gone")
local special=select(2,data:wildSpecies(field:zone("route").encounter,3,1))
T.check(special[fight.species],"species from that table")

-- Dust clouds and shadows mostly hide items.
local function item(map,kind,rolls)
  local z=field:zone(map)
  p.map=map
  for bx=0,z.matrix.width*32-1 do
    for by=0,z.matrix.height*32-1 do
      p.x,p.y=bx,by
      if Phenomena.kind(field,p,bx,by)==kind then
        p.services.phenomenon={map=map,x=bx,y=by,kind=kind}
        local queued
        local event=g.event
        g.event=function(_,...) queued={...} end
        local out=steps(1,rolls)
        g.event=event
        return out,queued,g.foundItem
      end
    end
  end
end
local out,event,id=item("zone:202",4,{400,99,1})
T.check(out==true and event and id==80,"a dust cloud hides a stone")
out,event,id=item("zone:202",4,{999,949,16})
T.eq(id,564,"the last Gem")
out,event,id=item("zone:202",4,{999,950})
T.eq(id,229,"an Everstone")
out,event=item("zone:202",4,{399,1})
T.check(type(out)=="table" and not event and out.cave,"or a cave Pokémon")
out,event,id=item("zone:253",7,{200,899,5})
T.eq(id,570,"a shadow drops a wing")
out,event,id=item("zone:253",7,{200,900})
T.eq(id,571,"or a Pretty Wing")
out=item("zone:253",7,{199})
T.check(type(out)=="table" and out.method==3,"or a bird attacks")

-- The event puts the item in the Bag.
item("zone:253",7,{200,900})
g:event(function() require("src.core.game5.script.Script").run(g,field:zone(p.map),10133) end)
for _=1,600 do
  if g.mode=="field" and not g.co then break end
  if g.mode=="dialogue" then g:press("a") end
  g:step(1/30)
end
T.eq(g.scriptError,nil,"the item event runs")
T.eq(require("src.core.game5.Inventory").count(p,571),1,"one Pretty Wing")

-- The Super Rod from the shore of Route 13.
local Fishing=require("src.core.game5.field.Fishing")
local Inventory=require("src.core.game5.Inventory")
T.check(Inventory.usable(cart,447),"the Super Rod can be used")
g.event=nil
p.services.phenomenon=nil
g:place({map="zone:370",x=709,y=240,dir="up"})
g.scriptError=nil
local fx,fy=Fishing.spot(g)
T.check(fx==709 and fy==238,"the shore is one tile and the water follows")
local function cast(rolls,early,late)
  g.steps=9
  fixed(rolls)
  local heard={}
  local effect,fight=g.audio.effect,g.fight
  g.audio.effect=function(_,id) heard[#heard+1]=id return true end
  local options
  g.fight=function(_,kind,o) options=o g.mode="field" return "win" end
  g:event(function() require("src.core.game5.Apps").useItem(g,447,function() end) end)
  local said,bites={},0
  for _=1,2000 do
    local f=g.fishing
    if g.mode=="field" and not f then break end
    if g.mode=="dialogue" then
      said[#said+1]=g.page[1]
      g.printTime=1e3
      g:press("a")
    elseif f and f.bite then
      bites=bites+1
      if not late and bites==5 then g:press("a") end
    elseif early and f and f.bobber then g:press("a") end
    g:step(1/60)
  end
  g.audio.effect,g.fight,math.random=effect,fight,real
  return said[1],options,heard,bites
end
local line=function(n) return (g.text:get(263,n,true):gsub("{.-}","")) end
local said,options,heard=cast({50,1})
T.eq(said,line(3),"landed")
T.check(options and options.method==6 and options.species==r.u16(192)%2048,"the fishing table's first slot")
T.check(heard[1]==0x684,"the cast can be heard")
said,options=cast({51})
T.check(said==line(4) and not options,"a roll of 51 catches nothing at a rate of 50")
said,options=cast({50,1},true)
T.check(said==line(5) and not options,"too early")
local bites
said,options,heard,bites=cast({50,1},false,true)
T.check(said==line(6) and not options,"too late")
T.check(bites>=60 and bites<=64,"half a second and a tick to react, got "..bites)
p.services.phenomenon={map="zone:370",x=709,y=238,kind=6}
said,options=cast({1})
T.check(options and options.method==7 and not p.services.phenomenon,"rippling water always bites")
p.dir="down"
T.eq(Fishing.spot(g),nil,"nothing to fish on land")
math.random=real
T.finish("Black phenomena")
