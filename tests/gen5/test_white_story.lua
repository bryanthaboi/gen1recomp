-- Run without a ROM for handlers and save validation. WHITE_ROM adds the
-- forest map, native pickup and research scripts, scenes and credit roll.
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("White field and story")
local Commands=require("src.core.game5.script.Commands")
local BlackCity=require("src.core.game5.field.BlackCity")
local Clock=require("src.core.game5.Clock")
local Repel=require("src.core.game5.Repel")
local Opening=require("src.core.game5.Opening")
local Script=require("src.core.game5.script.Script")

local function command(s,op,...)
  local args={...}
  function s:word() return assert(table.remove(args,1)) end
  s.value=s.word
  function s:write(key,value) self.values[key]=value end
  Commands[op](s)
  assert(#args==0)
end

for _,version in ipairs({"black","white"}) do
  local white=version=="white"
  local p={trainerId=1,flags={},party={{id=644}},gender="girl"}
  local g={version=version,player=p,cart={version=version},say=function() end}
  local s={g=g,values={},member=556,pc=0,r={size=0},slots={}}
  command(s,0xe0,0x8010)
  T.eq(s.values[0x8010],white and 20 or 21,"script edition "..version)
  g.text={get=function(_,_,line) s.line=line return "Speaker" end}
  command(s,0x49,0x400,7,8,0,0,0)
  T.eq(s.line,white and 7 or 8,"edition-specific message")
  command(s,0x48,0x400,7,8,0,0,0)
  T.eq(s.line,8,"gender-specific message")
  command(s,0x245,0,0x8010)
  T.eq(s.values[0x8010],white and 1 or 0,"Zekrom belongs to White")
  p.party[1].id=643
  command(s,0x245,0,0x8010)
  T.eq(s.values[0x8010],white and 0 or 1,"Reshiram belongs to Black")
  T.eq(Opening.new(g.cart).cryDuration,((white and 130 or 110)+23+18)/60,"title cry duration")
end

do
  local city={seed=1,wins=0,goal=10,day=0,forest=true,species=63,finds={[1]=7051},
    residents={{id=4,stay=30,flags=7}},visitors={}}
  local p={services={city=city},party={}}
  local field={zone=function() return {place=51} end,mapName=function(_,id) return "zone:"..id end}
  local s={g={player=p,field=field,cart={version="white"}},values={},slots={},object={id=0x84}}
  T.check(BlackCity.valid(city,"white") and not BlackCity.valid(city,"black"),"forest is edition-specific")
  for _,change in ipairs({{"forest",1},{"species",0},{"finds",{[11]=7051}},{"finds",{[1]=0xaa0}}}) do
    local old=city[change[1]]
    city[change[1]]=change[2]
    T.check(not BlackCity.valid(city,"white"),"reject damaged "..change[1])
    city[change[1]]=old
  end
  command(s,0x1c4,2,1)
  T.eq(s.values[1],0,"moved in alone")
  city.residents[1].from="Hilda"
  command(s,0x1c4,2,1)
  command(s,0x1c5,0)
  T.check(s.values[1]==1 and s.slots[0]=="Hilda","introduced by another trainer")
  command(s,0x1c9,1,4)
  T.eq(s.values[1],28,"forest dialogue offset")
  command(s,0x1c4,8,1)
  T.eq(s.values[1],63,"research target")
  local date=Clock.date(p)
  p.party={{id=63},{id=63,metLocation=51,metOn={0,1,1}}}
  command(s,0x1c6,1,2,3)
  T.same(s.values,{1,0,1},"prior catch in the forest")
  p.party[3]={id=63,metLocation=51,metOn={date.year%100,date.month,date.day}}
  command(s,0x1c6,1,2,3)
  T.same(s.values,{1,1,2},"prefer today's catch")
  p.party={{id=63,metLocation=14},{id=63,metLocation=51,egg=true}}
  command(s,0x1c6,1,2,3)
  T.same(s.values,{0,0,65535},"eggs and catches elsewhere are ineligible")

  p.repelSteps,p.party=10,{{id=1,level=6,hp=20}}
  s.g.battle={data={wildSlot=function() error("forest must not use a route's slots") end}}
  local options={method=1,roll=function() return 16,5,0 end}
  T.check(not Repel.allow(s.g,options),"Repel blocks weaker forest encounter")
  p.party[1].level=5
  T.check(Repel.allow(s.g,options) and options.species==16 and options.level==5,"retain accepted resident slot")
  city.residents={}
  BlackCity.grow(s.g.cart,city)
  T.check(BlackCity.valid(city,"white") and not city.species and BlackCity.encounterRate(s.g.cart,city)==0,
    "an empty forest has no daily target and can still be saved")
end

local path=os.getenv("WHITE_ROM")
if not path or path=="" then T.finish() return end
require("src.core.GameVersion").set("white")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"),"white")
file:close()
local g=require("src.core.Game5").new("white")
g:init(cart,{})
local field,p=g.field,g.player
local Services=require("src.core.game5.Services")
local Weather=require("src.core.game5.field.Weather")
local GateBoard=require("src.core.game5.field.GateBoard")
p.name,p.stage,p.starter="Test",5,495
p.party[1]=g.battle:mon(445,100,31)
p.party[1].moves={{id=57,pp=8}}
p.map,p.x,p.y="zone:424",42,36
Services.visit(g)
local city=p.services.city
T.check(BlackCity.valid(city,"white") and #city.residents==10 and #city.visitors==3,"initial local residents")
T.eq(BlackCity.encounterRate(cart,city),24,"resident-based encounter rate")
for _,method in ipairs({1,2,4}) do
  local id,level,form=BlackCity.encounterSlot(cart,city,method)
  local found=false
  for _,resident in ipairs(city.residents) do
    local entry=BlackCity.person(cart,resident.id)
    if entry.wild[method==4 and 3 or method]==id then found=true end
  end
  T.check(found and level==5 and form==0,"resident encounter method "..method)
end
for n=228,231 do T.check(BlackCity.block(field,p,424,n)>65535,"assembled grove "..n) end
T.eq(field.lastError,nil,"map assembled")
-- Both exterior gates point to zone 0 in the shared event file. Check
-- actual walking, the matching return anchors and the two forest buildings.
local function step(dir,map,x,y)
  g:walk(dir)
  for _=1,600 do
    if not g.motion and not g.script then break end
    if g.mode=="dialogue" then g:press("a") else g:step(1/60) end
  end
  T.check(not g.scriptError and not g.motion and not g.script and p.map==map and p.x==x and p.y==y,
    dir.." to "..map.." at "..x..","..y)
end
g.mode="field"
p.map,p.x,p.y="zone:375",5,13
T.eq(g.text:get(89,field:zone(p.map).place),"White Gate","Route 14 gate")
step("down","zone:424",51,10)
step("up","zone:375",5,13)
p.map,p.x,p.y="zone:379",14,5
T.eq(g.text:get(89,field:zone(p.map).place),"White Gate","Route 15 gate")
step("right","zone:424",9,52)
step("left","zone:379",14,5)
p.map,p.x,p.y="zone:424",43,37
step("up","zone:425",7,18)
step("down","zone:424",43,37)
p.x,p.y=19,47
step("up","zone:426",6,8)
step("down","zone:424",19,47)
T.check(p.services.visited[424] and not p.services.visited[0],"register the forest for Fly")
p.services.visited[389]=true
p.party[1].moves[2]={id=19,pp=15}
T.check(Services.fly(g,389) and p.map=="town" and Services.fly(g,424) and p.map=="zone:424",
  "fly out of the forest and return")
local Persistence=require("src.core.game5.Persistence")
T.check(Persistence.write(g,"slot1"),"save in White Forest")
T.same(Persistence.read(g,"slot1").services.city,city,"retain the resident layout on Continue")
city.finds={[1]=7051,[10]=7080}
local function actor(id)
  for _,obj in ipairs(field:actors(p)) do if obj.id==id then return obj end end
end
local item,resident=actor(0xa0),actor(0x80+city.residents[1].id)
T.check(item.script==7051 and item.flag==0xaa0 and actor(0xa9).flag==0xaa9,"pickup scripts and daily flags")
T.check(resident.script==10 and city.residents[1].stay==BlackCity.person(cart,city.residents[1].id).forestStay+3,
  "forest visit bonus")
local Press=require("src.core.game5.battle.Press")
local chooseBall=require("tests.support.black_ball")
local function finish()
  for _=1,4000 do
    if not g.script then return end
    if g.mode=="dialogue" or g.mode=="confirm" then g:press("a")
    elseif g.mode=="battle" then
      local b=g.battle
      if Press.busy(b) then g:step(1/60)
      elseif b.mode=="commands" then
        if b.cursor~=2 then g:press("left") end
        g:press("a")
      elseif b.mode=="bag" then
        local key=chooseBall(b.sack,1)
        g:press(key=="z" and "a" or key)
      else g:press(b.mode=="message" and "start" or "a") end
    else g:step(1/60) end
  end
  error("unfinished forest event")
end
local function talk(obj)
  p.x,p.y,p.dir=obj.x,obj.y+1,"up"
  g:event(function() assert(Script.run(g,field:zone(p.map),obj.script,obj)) end)
  finish()
end
local stay=city.residents[1].stay
talk(resident)
T.eq(city.residents[1].stay,stay+10,"talk bonus")
talk(item)
T.check(p.flags[0xaa0] and not actor(0xa0) and actor(0xa9),"only the collected item is gone")
-- Walk in a grove, catch the actual wild opponent, and have the researcher
-- request that resident's species. No edits to the catch metadata.
local function grassPair()
  for y=1,62 do for x=1,62 do
    if field:tile(p,x,y)=="grass" and field:tile(p,x+1,y)=="grass" then return x,y end
  end end
end
local start,row=grassPair()
p.x,p.y=start,row
p.inventory[1]=1
math.randomseed(42)
for _=1,100 do
  g:walk(p.x==start and "right" or "left")
  while g.motion do g:step(1/60) end
  if g.script then finish() break end
end
local catch=assert(p.party[2],"expected a caught Pokémon")
local supplied=false
for _,r in ipairs(city.residents) do
  if BlackCity.person(cart,r.id).wild[1]==catch.id then supplied=true end
end
T.check(supplied and catch.level==5 and catch.ball==1,"caught a resident's wild species")
local now=Clock.date(p)
T.eq(catch.metLocation,field:zone(p.map).place,"caught in White Forest")
T.same(catch.metOn,{now.year%100,now.month,now.day},"record today's date")
city.species=catch.id
p.map="zone:426"
talk(actor(0))
T.check(p.flags[0xaaa],"researcher accepted today's catch")
Services.visit(g,p.clock.last+86400)
T.check(not p.flags[0xaaa] and not p.flags[0xaa0] and city.species,"daily flags reset with fresh research")

-- A smaller settlement has ponds. Approach a dry bank and use Surf both ways.
p.map="zone:424"
city=BlackCity.new(cart,31337,20000)
p.services.city=city
table.remove(city.residents)
table.remove(city.residents)
local function shore()
  for y=1,62 do for x=1,62 do
    if field:attribute(p,x,y)==65 and field:attribute(p,x,y+1)==61 and field:tile(p,x,y-1)=="floor" then
      return x,y
    end
  end end
end
local x,y=shore()
p.x,p.y=x,y-1
g.ask=function() return true end
local function surf()
  g:event(function() assert(Services.interact(g,"wall",x,y)) end)
  finish()
end
surf()
T.check(p.y==y+1 and p.services.surf==p.map,"enter pond")
T.check(field:tile(p,x,y+1)=="floor" and field:encounterMethod(p)==4,"pond uses resident water slots")
surf()
T.check(p.y==y-1 and not p.services.surf,"return to shore")
g.ask=nil

-- Route 7's storm and the gate notices use different edition selectors.
p.map,p.x,p.y,p.dir="zone:337",130,245,"right"
p.flags[0x96f]=true
T.eq(Weather.natural(g),6,"Thundurus brings a thunderstorm")
p.flags[0x96f]=nil
g:event(function() assert(Script.run(g,field:zone(p.map),7)) end)
finish()
T.eq(p.services.roamers[1].mon.id,642,"Thundurus starts roaming")
T.eq(p.services.roamers[2].state,0,"Tornadus stays inactive")
GateBoard.weather(field,424,now)
local foundWhite=false
for _,row in pairs(field.boardData.places) do
  assert(row[1]~=21,"Black-only gate")
  foundWhite=foundWhite or row[1]==20
end
T.check(foundWhite,"White gate record present")
for _,row in ipairs(field.boardData.news) do assert(row[0]~=21,"Black-only headline") end

-- Exercise the guarded scene dispatcher with real operands, not just the decoders.
for _,case in ipairs({{426,1,0x311,551},{556,3,0x4cf,1261,1167},{556,3,0x643,1361,1106}}) do
  local member,entry,at,frames,music=unpack(case)
  local r=require("src.import.gen5.Binary").reader(cart:member("a/0/5/7",member))
  local s=setmetatable({g=g,member=member,entry=entry,r=r,at=at,pc=at+2,app=true},Script)
  g:event(function() Commands[r.u16(at)](s) end)
  local scene=g.castleDemo or g.summit
  T.check(scene and scene.frames==frames and scene.music==music,"White scene at "..at)
  finish()
  T.check(not g.summit and not g.castleDemo,"release scene")
end
local data=assert(require("src.core.game5.Credits").load(cart))
T.eq(data.rows[424+data.rows[424].param].id,344,"White edition credit")
T.check(data.demo.frames==421 and data.demo.music==1172 and data.demo.fadeWhite,"White interlude")
local Demo=require("src.core.game5.CreditsDemo")
g.credits=assert(Demo.start(g,data.demo))
T.check(not Demo.update(g,420/30) and Demo.update(g,1/30),"last interlude sample")
Demo.release(g.credits)
g.credits=nil
g:reset()
T.finish()
