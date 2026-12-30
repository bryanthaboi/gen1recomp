-- Black's cartridge saves, written from an adventure and read back.
package.path="./?.lua;./?/init.lua;"..package.path
love=setmetatable({},{__index=require("tests.love_stub")})
local Unova=require("tests.gen5._unova")
local version=Unova.version
require("src.core.GameVersion").set(version)
local T=require("tests.modkit")
local Image=require("src.save_convert.ds.BlackImage")
local DSSave=require("src.save_convert.ds.DSSave")
local Serializer=require("src.core.SaveSerializer")

local blank=require("src.save_convert.ds.BlackBlank").new({name="Hilda",trainerId=1,gender="girl"},0):data()
T.eq(#blank,Image.size,"512 KB")
T.check(Image.recognized(blank) and Image.open(blank):data()==blank,"opens and writes the same bytes")
local torn=blank:sub(1,100)..("x"):rep(500)..blank:sub(601)
T.check(Image.open(torn) and Image.open(torn):data()==blank,"a damaged part comes from the other copy")
T.check(not Image.recognized(("\255"):rep(Image.size)) and not Image.recognized(blank:sub(1,32768)),"other files are refused")

local cart=Unova.cart()
if not cart then print("[skip] set BLACK_ROM") T.finish(Unova.label.." cartridge files") return end
DSSave.setCart(cart)
local games=require("src.save_convert.ds.BlackSave").games(cart)
local Profile=require("src.core.game5.Profile")
math.randomseed(5)

local function caught(id,level)
  local mon=games.data:mon(id,level)
  mon.ball,mon.evs=4,{0,0,0,0,0,0}
  return mon
end
local function adventure()
  local p=Profile.new(version)
  p.name,p.gender,p.trainerId,p.secretId="Hilda","girl",12345,54321
  p.stage,p.starter,p.returnPoint,p.season,p.playtime,p.money=5,495,3,2,123456,777777
  p.vars={[0x4081]=2,[0x4085]=1,[0x4078]=1,[0x4079]=1,[0x407c]=1}
  p.flags={[0x123]=true}
  for i,id in ipairs({497,628,612}) do
    p.party[i]=caught(id,60)
    p.seen[tostring(id)],p.caught[tostring(id)]=true,true
  end
  p.party[2].markings,p.party[3].pokerus=5,0x21
  p.party[1].item,p.party[1].moves[1].pp=1,3
  p.boxes={[1]={[1]=caught(504,3)},[24]={[30]=caught(550,40)}}
  p.badges={[1]=true,[8]=true}
  p.inventory,p.balls,p.potions,p.townMap={[1]=3,[149]=20,[328]=1,[450]=1},20,5,true
  p.defeatedTrainers={[1]=true,[615]=true}
  p.boxNames,p.boxWallpapers,p.activeBox={["2"]="Dragons"},{["3"]=20},4
  p.battleBox={mons={caught(635,64)},locked=true}
  p.ready,p.repelSteps,p.nationalDex,p.cgear,p.cgearActive={3,7,1},55,true,true,true
  p.clock={offset=0,last=os.time()-5000}
  p.map,p.x,p.y,p.dir="town",772,736,"down"
  p.services={visited={},claimed={},objects={},care={{mon=caught(505,30),level=25},{mon=caught(510,31),level=31}}}
  return p
end
local function same(a,b)
  if type(a)~="table" or type(b)~="table" then return a==b end
  for k,v in pairs(a) do if not same(v,b[k]) then return false,k end end
  for k in pairs(b) do if a[k]==nil then return false,k end end
  return true
end

local spots={
  walking=function() end,
  cycling=function(p) p.map,p.x,p.y,p.cycling="zone:331",100,352,true end,
  surfing=function(p) p.map,p.x,p.y,p.dir,p.services.surf="zone:309",476,169,"up","zone:309" end,
  ["on a path"]=function(p) p.map,p.x,p.y,p.rail,p.dir="zone:28",1,0,0,"up" end,
}
for name,move in pairs(spots) do
  local p=adventure()
  move(p)
  T.check(Profile.valid(p,games.field,games.battle),"valid while "..name)
  local before=Serializer.decode(Serializer.encode(p))
  local bytes,why=DSSave.export(p,version)
  T.eq(why,nil,"exports while "..name)
  local q,err,note=DSSave.import(bytes,version)
  T.check(q and not err and not note,"imports while "..name)
  T.check(Profile.valid(q,games.field,games.battle),"the import is playable while "..name)
  for _,key in ipairs({"name","gender","trainerId","secretId","stage","starter","returnPoint","season","playtime","money",
    "party","boxes","seen","caught","badges","inventory","balls","potions","townMap","defeatedTrainers","boxNames",
    "boxWallpapers","activeBox","battleBox","ready","repelSteps","nationalDex","cgear","map","x","y","dir","rail","cycling",
    "flags"}) do
    T.check(same(before[key],q[key]),key.." survives while "..name)
  end
  T.check(same(before.services.care,q.services.care),"the Day Care survives while "..name)
  T.eq(q.services.surf,before.services.surf,"surfing survives while "..name)
  T.check(DSSave.export(q,version)==bytes,"an untouched import gives the same file while "..name)
end

local p=adventure()
p.map,p.x,p.y,p.dir="zone:97",0,0,"down"
T.check(not DSSave.export(p,version),"a lift puzzle is refused")

local function champion(clears)
  local p=adventure()
  p.postgame,p.credits,p.flags[0x960],p.flags[0x97B]=true,1,true,true
  p.party[1].nickname="Smugleaf"
  p.party[2].otId,p.party[2].otSecret,p.party[2].otName=777,888,"Cheren"
  local Postgame=require("src.core.game5.script.Postgame")
  Postgame.firstClear(p,1600000000)
  for i=1,clears do
    p.party[3].level=40+i
    Postgame.recordHallOfFame(p,1700000000+i*86400)
    p.credits=p.credits+1
  end
  p.party[3].level=60
  return p
end
for _,clears in ipairs({1,14,15,17}) do
  p=champion(clears)
  local before=Serializer.decode(Serializer.encode(p.services.postgame))
  local bytes=assert(DSSave.export(p,version))
  local q=assert(DSSave.import(bytes,version))
  T.check(same(before.firstClear,q.services.postgame.firstClear),"the first team survives after "..clears)
  T.check(same(before.hallOfFame,q.services.postgame.hallOfFame),"the Hall of Fame survives after "..clears)
  T.eq(q.credits,clears+1,"the next clear is numbered on after "..clears)
  T.check(Profile.valid(q,games.field,games.battle),"and it is playable after "..clears)
  T.check(DSSave.export(q,version)==bytes,"an untouched import gives the same file after "..clears)
  local image=Image.open(bytes)
  local list=image:file("FAME")
  T.eq(list:u32(0x1554),math.min(clears,15)%15,"the next slot after "..clears)
  T.eq(list:u32(0x1558),clears,"the count after "..clears)
  require("src.core.game5.script.Postgame").recordHallOfFame(q,1800000000)
  local again=DSSave.import(assert(DSSave.export(q,version)),version)
  T.eq(#again.services.postgame.hallOfFame,math.min(clears+1,15),"another clear is added after "..clears)
end

p=champion(1)
local CardData=require("src.core.game5.CardData")
local ink={}
for x=0,191 do ink[(x%64)*192+x]=true end
CardData.sign(p,ink)
local card=CardData.state(p)
card.class,card.nature,card.moving,card.seen=5,13,true,1790000000
card.began,card.debut={year=2026,month=9,day=18,hour=7,min=5},{year=2026,month=10,day=2,hour=21,min=40}
card.dates,card.shine={},{}
for id=1,8 do card.dates[id],card.shine[id]={year=2026,month=9,day=18+id},CardData.shine+id end
card=Serializer.decode(Serializer.encode(card))
local signed=assert(DSSave.export(p,version))
local reader=Image.open(signed)
local v=reader:chunk("CARD")
T.eq(v:u8(0),1,"the first pixel is the lowest bit of the first byte")
T.eq(v:u8(0x600),13,"the Nature follows the signature")
T.eq(v:u8(0x602),1,"the class has been chosen")
T.eq(v:u8(0x603),1,"the picture moves")
T.eq(v:sub(0x608,4),string.char(26,9,20,0),"the second Badge's date")
T.eq(v:u16(0x638),241,"the first Badge's shine")
T.eq(reader:chunk("TRAINER"):u8(0x20),p.gender=="girl" and 12 or 4,"the class is the trainer's look")
local owner=assert(DSSave.import(signed,version))
T.check(same(card,owner.services.card),"the Trainer Card survives")
T.check(DSSave.export(owner,version)==signed,"an untouched card gives the same file")
CardData.sign(owner,{})
owner.services.card.moving=nil
local wiped=assert(DSSave.import(assert(DSSave.export(owner,version)),version))
T.check(wiped.services.card.signature==nil and wiped.services.card.moving==nil and wiped.services.card.class==5,
  "an erased signature is gone")
owner=assert(DSSave.import(signed,version))
owner.services.card=nil
T.check(DSSave.export(owner,version)==signed,"a slot from before the card keeps the one in its file")

local Records=require("src.core.game5.activities.MusicalRecords")
local function dressed(outfit,new)
  local p=adventure()
  local state=Records.state(p)
  for _,id in ipairs({2,3,99}) do Records.add(state,id) end
  state.outfit,state.newProps=outfit,new
  local bytes=assert(DSSave.export(p,version))
  local q=assert(DSSave.import(bytes,version))
  T.check(Profile.valid(q,games.field,games.battle),"it is playable")
  T.check(DSSave.export(q,version)==bytes,"an untouched import gives the same file")
  return q,Image.open(bytes):chunk("MUSICAL")
end
local rows={{id=2,slot=4,angle=-2730},{id=48,slot=0,angle=15}}
local q,v=dressed(rows,{99})
local state=q.services.activities
T.check(same(rows,state.outfit),"the outfit survives")
T.check(same({99},state.newProps),"so does the new tag")
T.eq(v:u8(0x1B0),4,"slot")
T.eq(v:u16(0x1B4),65536-2730,"angle")
T.eq(v:u8(0x1BC),10,"an empty row")
T.eq(v:u8(0x29F),1,"the lesson has been shown")
T.check(not v:flag(0x278,48),"a first Prop is no longer new")
state.outfit,state.newProps={},nil
q=assert(DSSave.import(assert(DSSave.export(q,version)),version))
T.check(same({},q.services.activities.outfit),"an emptied outfit stays emptied")
T.eq(q.services.activities.newProps,nil,"and its Props stay old")
q,v=dressed(nil,{2,3,99})
T.eq(q.services.activities.outfit,nil,"no visit means no outfit")
T.eq(v:u8(0x29F),0,"and the lesson is still to come")
T.check(same({2,3,99},q.services.activities.newProps),"with every Prop new")
T.check(v:flag(0x278,48),"the first ones included")

p=adventure()
p.help={0,31,32,200,255}
local bytes=assert(DSSave.export(p,version))
q=assert(DSSave.import(bytes,version))
T.check(same({0,31,32,200,255},q.help),"the read Help topics survive")
T.eq(Image.open(bytes):chunk("BLOCK68"):u8(0x88),1,"topic 32 starts the second word")
T.check(Profile.valid(q,games.field,games.battle) and DSSave.export(q,version)==bytes,"and the file stays the same")
q.help=nil
T.eq(assert(DSSave.import(assert(DSSave.export(q,version)),version)).help,nil,"nothing read gives no list")
local Photos=require("tests.gen5._black_photos")
for n=1,8 do
  p=adventure()
  Records.state(p).photo=Photos.make(n)
  bytes=assert(DSSave.export(p,version))
  q=assert(DSSave.import(bytes,version))
  T.check(same(Photos.make(n),q.services.activities.photo),"Musical photo "..n.." survives")
  T.check(Profile.valid(q,games.field,games.battle) and DSSave.export(q,version)==bytes,"and the file stays the same")
end
local friend=cart:archive("a/1/1/2").member(0)
local taken=Photos.make(1)
taken.show,taken.cast[2].id,taken.cast[1].shiny=2,friend:byte(13)+friend:byte(14)*256,true
q.services.activities.photo=taken
v=Image.open(assert(DSSave.export(q,version))):chunk("MUSICAL")
T.eq(v:bits(0,0,5),3,"the show's own number")
T.eq(v:bits(0,5,4),2,"the raised performer")
T.eq(v:bits(0,9,7),11,"the year")
T.eq(v:bits(2,0,5),2,"the month")
T.eq(v:bits(2,5,6),2,"the day")
T.eq(v:bits(2,11,2),0,"the player's place")
T.eq(v:u16(4),495,"the player's Pokémon")
T.eq(v:bits(6,2,1),1,"which is shiny")
T.eq(v:u16(12),p.name:byte(1),"the player's name")
T.eq(v:u16(0x58+12),games.data.text:get(76,friend:byte(16)):byte(1),"a performer's name from the show")
T.eq(v:u16(0x26),65536-910,"a tilted Prop")
T.eq(v:u16(0x164),("F"):byte(),"the title")
T.eq(v:u8(0x1AE),Unova.number,"the version")
T.check(not Records.state(assert(DSSave.import(assert(DSSave.export(adventure(),version)),version))).photo,"no photo stays no photo")

p=adventure()
p.party[2].origin=41-Unova.number
bytes=assert(DSSave.export(p,version))
v=Image.open(bytes)
T.eq(v:version(),version,"the file is this edition's")
local BlackMon=require("src.save_convert.ds.BlackMon")
T.eq(BlackMon.toRaw(games.data,p,p.party[1]).origin,Unova.number,"a Pokémon caught here is from this game")
q=assert(DSSave.import(bytes,version))
T.eq(q.party[1].origin,nil,"which needs no note")
T.eq(q.party[2].origin,41-Unova.number,"one from the other game keeps its origin")
local other=version=="black" and "white" or "black"
local no,why=DSSave.import(bytes,other)
T.check(not no and why:find("cartridge save"),"the other game refuses it")

local City=require("src.core.game5.field.BlackCity")
math.randomseed(9)
local city=City.new(cart,p.trainerId,20000)
if city.finds then city.finds[4]=7055 end
p.services.city=city
bytes=assert(DSSave.export(p,version))
v=Image.open(bytes):chunk("CITY")
q=assert(DSSave.import(bytes,version))
local back=q.services.city
T.check(back and City.valid(back,version),"the city or forest is read back")
T.check(same(city.residents,back.residents) and same(city.visitors,back.visitors),"with everyone in it")
T.eq(v:u16(0),1,"it has been set up")
if version=="white" then
  T.eq(v:u16(2),1,"as a forest")
  T.eq(back.species,city.species,"the researcher expects the same species")
  T.check(same(city.finds,back.finds) and next(back.finds),"the finds are still there")
  T.eq(v:u16(0x1FE),city.species,"in the original's place")
  T.check(v:u16(0x1FC)>=7051 and v:u16(0x1FC)<=7080,"next to its resident's find")
else
  T.eq(v:u16(2),0,"as a city")
  T.eq(back.goal,city.goal,"with the next goal")
end
T.check(DSSave.export(q,version)==bytes,"and the file stays the same")

p=adventure()
p.clock.last=os.time({year=2026,month=3,day=9,hour=14,min=5,sec=0})
p.playtime=400*3600
bytes=assert(DSSave.export(p,version))
local function clock(from)
  local v,out=Image.open(from):chunk("STARTED"),{}
  for at=0x14,0x30,4 do out[#out+1]=v:u32(at) end
  return table.concat(out," ")
end
T.eq(clock(bytes),"26 3 9 1 14 5 0 9564","the clock was last seen when the adventure was saved")
q=assert(DSSave.import(bytes,version))
T.check(DSSave.export(q,version)==bytes,"and an untouched import keeps it")
q.clock.last=q.clock.last+2*86400
T.eq(clock(assert(DSSave.export(q,version))),"26 3 11 3 14 5 0 9566","playing on moves it")
T.finish(Unova.label.." cartridge files")
