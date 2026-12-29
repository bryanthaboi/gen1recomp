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
  mod.exports.events,mod.exports.input=mod.events,mod.input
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
    if g.mode=="confirm" then
      local key=g.page[1]:find("^Give up") and "z" or "x"
      g:keypressed(key) g:keyreleased(key)
    end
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
do
  local home={map=p.map,x=p.x,y=p.y,dir=p.dir}
  local Rails=require("src.core.game5.field.Rails")
  local paths=0
  for _,id in ipairs({28,30,36,66,121,137,209,211,214,241,249,255,338,339,340,341}) do
    p.map,p.x,p.y,p.rail,p.upper="zone:"..id,0,0,nil,nil
    local data=g.field:railData(p.map)
    local view=w:mapOverview()
    T.eq(#view.rows,view.height,"rows of zone "..id)
    T.eq(#view.rows[1],view.width,"columns of zone "..id)
    local width=id==121 and 1
    local open,shown=0,0
    for rail,line in pairs(data.lines) do
      for d=0,line.length-1 do
        local n=width or line.width
        if data.cells.u16(line.offset+4*(d*n+math.floor(n/2))+2)%2==0 then
          p.rail,p.x,p.y=rail,d,0
          local at=w:current()
          local cell=view.rows[at.y-view.originY+1]
          cell=cell and cell:sub(at.x-view.originX+1,at.x-view.originX+1)
          open=open+1
          if cell=="." or cell=="+" then shown=shown+1 end
          if at.rail.line~=rail or at.rail.distance~=d then shown=-1e6 end
        end
      end
    end
    T.check(open>0 and shown==open,"every path of zone "..id.." is on its overview: "..shown.." of "..open)
    paths=paths+open
    for _,m in ipairs(view.markers) do
      if m.x<math.min(0,view.x0) or m.x>=view.originX+view.width or m.y<view.originY or m.y>=view.originY+view.height then
        T.check(false,"a marker of zone "..id.." is off the map: "..m.kind.." "..m.x.." "..m.y)
      end
    end
  end
  T.check(paths>1000,"all curved paths: "..paths)
  p.rail=nil
  g:place(home)
  T.check(w:current().rail==nil,"no path on ordinary ground")
end
do
  local events={}
  for _,name in ipairs({"world.stepped","player.warped"}) do out.events:on(name,function(e) events[name]=e end) end
  g:place({map="zone:214",rail=0,x=5,y=0,dir="up"})
  local at=w:current()
  T.same({at.rail.line,at.rail.distance,at.rail.lane},{0,5,0},"where on the path")
  T.same({events["player.warped"].x,events["player.warped"].y},{at.x,at.y},"player.warped has the tile")
  Lifecycle.stepped(g)
  T.same({events["world.stepped"].x,events["world.stepped"].y},{at.x,at.y},"world.stepped too")
end
do
  local here=w:current().mapId
  local seen,count,maps={},{item=0,hidden=0},0
  local bad=0
  for zone=0,426 do
    local id="ZONE_"..zone
    local view,why=w:mapOverview(id,{taken=true})
    if view then
      maps=maps+1
      if view.mapId~=id then bad=bad+1 end
      for _,m in ipairs(view.markers) do
        if m.kind=="item" or m.kind=="hidden" then
          count[m.kind]=count[m.kind]+1
          if seen[m.id] or not m.item or m.count<1 then bad=bad+1 print(m.id,m.item,m.count) end
          seen[m.id]={id=id,m=m}
        end
      end
    elseif zone~=300 and not why:find("unknown map",1,true) then bad=bad+1 print(id,why) end
  end
  T.eq(bad,0,"overviews of other maps")
  T.check(maps>400 and count.item>150 and count.hidden>100,("%d maps with %d Item Balls and %d hidden items"):format(maps,count.item,count.hidden))
  T.eq(w:current().mapId,here,"the player stays where they are")
  T.same(w:mapOverview(here),w:mapOverview(),"the player's own map is the default")
  local totals={}
  for zone=0,426 do
    local view=w:mapOverview("ZONE_"..zone,{detail=true})
    for y,row in ipairs(view and view.detailRows or {}) do
      for x=1,#row do
        local a,b=view.rows[y]:sub(x,x),row:sub(x,x)
        if a~=b then totals[b]=totals[b] or {} totals[b][zone]=(totals[b][zone] or 0)+1 end
      end
    end
  end
  for _,letter in ipairs({"g",">","<","v","C"}) do T.check(totals[letter],"a tile with "..letter) end
  local ball,flag
  for _,row in pairs(seen) do
    if row.m.kind=="item" and not row.m.taken and not ball then
      for _,a in ipairs(g.field:zone(g.field:mapName(tonumber(row.id:match("%d+")))).list) do
        if row.m.id==row.id.."_obj_"..a.id and a.flag>0 then ball,flag=row,a.flag end
      end
    end
  end
  local function find(opts)
    for _,m in ipairs(w:mapOverview(ball.id,opts).markers) do if m.id==ball.m.id then return m end end
  end
  T.check(find(),"an Item Ball is there")
  p.flags[flag]=true
  T.eq(find(),nil,"and gone once it is taken")
  local m=find({taken=true})
  T.check(m and m.taken==true and m.item==ball.m.item,"unless a mod asks for those too")
  p.flags[flag]=nil
end
do
  local Clock=require("src.core.game5.Clock")
  local date,season,flags,vars=Clock.date,g.season,p.flags,p.vars
  local function at(wday,hour,s) g.season=s Clock.date=function() return {month=s,wday=wday+1,hour=hour,min=5} end end
  local function event(id) for _,row in ipairs(w:weeklyEvents()) do if row.id==id then return row end end end
  p.flags,p.vars={},setmetatable({},{__index=vars})
  p.vars[0x40a4]=0
  at(2,18,3)
  T.same(w:clock(),{weekday=2,hour=18,minute=5,period="EVENING",season="AUTUMN"},"the clock")
  local cone=event("CASTELIACONE")
  T.same({cone.state,cone.item,cone.mapId,cone.seasons},{"open","CASTELIACONE","ZONE_33",{"SPRING","SUMMER","AUTUMN"}},"Casteliacones on a Tuesday")
  T.same({event("ROYAL_UNOVA").state,event("BLACK_EMPIRE").state},{"locked","locked"},"what the story holds back")
  at(2,18,4)
  T.eq(event("CASTELIACONE").state,"later","not in winter")
  p.flags[0x960],p.vars[0x40a4]=true,1
  T.eq(event("ROYAL_UNOVA").state,"open","the cruise in the evening")
  p.flags[0xac2]=true
  T.eq(event("ROYAL_UNOVA").state,"done","once a day")
  at(5,18,1)
  T.same({event("MUSHARNA").state,event("MUSHARNA").species,event("BLACK_EMPIRE").state,event("ANVILLE_TRADERS").state},
    {"open","MUSHARNA","open","later"},"Friday")
  T.check(event("CAFE_WAREHOUSE").item=="SODA_POP" and #event("CAFE_WAREHOUSE").place>0,"Wednesday's drink")
  Clock.date,g.season,p.flags,p.vars=date,season,flags,vars
  local none,why=w:gear()
  T.check(none==nil and why:find("Black",1,true),tostring(why))
end
do
  local Breeding=require("src.core.game5.Breeding")
  local services,party,data=p.services,p.party,g.battle.data
  local function mon(gender) local m=data:mon(25,10) m.gender=gender return m end
  local a,b=mon(0),mon(1)
  a.level=12
  p.services={visited={},claimed={},objects={},care={{mon=a,level=10},{mon=b,level=10}},eggSteps=3,hatchSteps=40}
  local view=w:dayCare()
  T.same({#view.boarders,view.compatibility,view.chance,view.eggWaiting,view.stepsToCheck},{2,50,50/1600,false,14},"a couple")
  T.same({view.boarders[1].species,view.boarders[1].level,view.boarders[1].levelNow,view.boarders[1].fee},{"PIKACHU",10,12,300},"a boarder")
  local egg=Breeding.wrap(data,data:mon(172,1))
  egg.friendship=2
  p.party={party[1],egg}
  p.services.care={}
  local row=w:party()[2]
  T.eq(row.eggCycles,2,"cycles left")
  local count=0
  repeat count=count+1 Breeding.step(g,p.services) until egg.friendship==0 or count>5000
  T.eq(row.eggSteps,count,"and the steps until it hatches")
  p.services,p.party=services,party
end
do
  local home={map=p.map,x=p.x,y=p.y,dir=p.dir}
  local Rails=require("src.core.game5.field.Rails")
  local event,effect=g.event,g.audio.effect
  g.event=function(self,fn,arg) self.sent=type(arg)=="table" and arg or true end
  g.audio.effect=function() end
  local tries,moved,jumps,wrong=0,0,0,0
  local function try(map,x,y,rail,dir)
    p.map,p.x,p.y,p.rail,p.upper,p.dir=map,x,y,rail,nil,dir
    g.motion,g.sent=nil,nil
    local at=w:current()
    local to=w:canStep(at.x,at.y,dir)
    local other=w:canStep(at.x,at.y,dir,at)
    tries=tries+1
    g:walk(dir)
    local now=w:current()
    if g.motion and g.motion.victory then
      local t=g.motion.target
      p.rail,p.x,p.y=t.rail,t.x,t.y
      now=w:current()
    end
    if g.sent then
      if type(g.sent)=="table" and g.sent.map and not (to and to.mapId) then wrong=wrong+1 print("warp",map,rail,x,y,dir) end
    elseif g.motion then
      moved=moved+1
      if to and to.jump then jumps=jumps+1 end
      for _,row in ipairs({to or false,other or false}) do
        if not row or row.x~=now.x or row.y~=now.y or (row.rail and row.rail.line)~=(now.rail and now.rail.line) then
          wrong=wrong+1 if wrong<12 then print(map,rail,x,y,dir,row and row.x,row and row.y,now.x,now.y) end end
      end
    elseif to or other then wrong=wrong+1 if wrong<12 then print("blocked",map,rail,x,y,dir) end end
  end
  for _,id in ipairs({28,30,36,66,121,209,211,214,241,249,338}) do
    local map="zone:"..id
    p.map,p.x,p.y,p.rail,p.upper=map,0,0,nil,nil
    for rail,line in pairs(g.field:railData(map).lines) do
      for d=0,line.length-1,3 do
        local lane=id==121 and 0 or d%(math.floor(line.width/2)+1)
        p.map,p.x,p.y,p.rail=map,d,lane,rail
        if g.field:tile(p,d,lane,rail)=="floor" then
          for _,dir in ipairs({"up","down","left","right"}) do try(map,d,lane,rail,dir) end
        end
      end
    end
  end
  T.check(wrong==0 and moved>300,("%d tries on paths, %d moves, %d jumps, %d wrong"):format(tries,moved,jumps,wrong))
  tries,moved,jumps,wrong=0,0,0,0
  for _,map in ipairs({"zone:319","zone:160","zone:195","zone:223"}) do
    p.map,p.x,p.y,p.rail,p.upper=map,0,0,nil,nil
    local view=w:mapOverview()
    for y=1,view.height,2 do
      for x=1,view.width do
        if view.rows[y]:sub(x,x)=="." then
          for _,dir in ipairs({"up","down","left","right"}) do try(map,x-1+view.originX,y-1+view.originY,nil,dir) end
        end
      end
    end
  end
  T.check(wrong==0 and moved>300 and jumps>0,("%d tries on tiles, %d moves, %d jumps, %d wrong"):format(tries,moved,jumps,wrong))
  g.event,g.audio.effect,g.motion,g.sent=event,effect,nil,nil
  p.rail,p.upper=nil,nil
  g:place(home)
end
do
  local Input=require("src.core.Input")
  for _,button in ipairs({"x","y","l","r"}) do
    local token=out.input:press(g,button)
    T.eq(Input:isDown(button),true,button.." is held")
    out.input:release(token)
    T.eq(Input:isDown(button),false,"and let go")
  end
end
T.finish("Black companion calls")
