package.path="./?.lua;./?/init.lua;"..package.path
love=setmetatable({},{__index=require("tests.love_stub")})
local Unova=require("tests.gen5._unova")
local version=Unova.version
require("src.core.GameVersion").set(version)
local T=require("tests.modkit")
local cart=Unova.cart()
if not cart then print("[skip] set BLACK_ROM") T.finish(Unova.label.." in BOX") return end
local DSSave=require("src.save_convert.ds.DSSave")
local Serializer=require("src.core.SaveSerializer")
local Records=require("src.box.Records")
local Catalog=require("src.box.Catalog")
local Service=require("src.box.Service")
local Store=require("src.box.Store")
DSSave.setCart(cart)
Catalog.reset()
local games=require("src.save_convert.ds.BlackSave").games(cart)
local Profile=require("src.core.game5.Profile")
math.randomseed(5)

local files={}
local fs={
  read=function(name) return files[name] end,
  getInfo=function(name) return files[name] and {type="file"} or nil end,
  createDirectory=function() return true end,
  remove=function(name) files[name]=nil return true end,
  write=function(name,body) files[name]=body return true end,
}
local source={version=version,slotId="slot1",path="saves/"..version.."/slot1.lua"}
local function caught(id,level,more)
  local mon=games.data:mon(id,level)
  mon.ball,mon.evs=4,{0,4,0,252,0,0}
  for key,value in pairs(more or {}) do mon[key]=value end
  mon.maxHp=games.data:stat(mon,1)
  mon.hp=mon.egg and 0 or mon.maxHp
  return mon
end
local p=Profile.new(version)
p.name,p.gender,p.trainerId,p.secretId="Hilda","girl",12345,54321
p.stage,p.starter,p.returnPoint,p.season,p.playtime,p.money=5,495,3,2,123456,777777
p.vars={[0x4081]=2,[0x4085]=1,[0x4078]=1,[0x4079]=1,[0x407c]=1}
p.flags={[0x123]=true}
for i,id in ipairs({497,628,612}) do
  p.party[i]=caught(id,60)
  p.seen[tostring(id)],p.caught[tostring(id)]=true,true
end
p.party[2].markings,p.party[2].pokerus,p.party[2].nickname,p.party[2].item=5,0x21,"Hawk",1
p.party[2].hp,p.party[2].status,p.party[2].moves[1].pp=7,5,1
p.party[2].metOn,p.party[2].metLocation,p.party[2].metLevel={26,12,1},20,50
p.boxes={[1]={[1]=caught(504,3)},[24]={[30]=caught(550,40,{form=1,otId=777,otSecret=9,otName="N",otGender=0,ribbons={["7"]=true}}),
  [2]=caught(633,1,{egg=true,friendship=10})}}
p.badges={[1]=true,[8]=true}
p.inventory,p.balls,p.potions,p.townMap={[1]=3,[149]=20},20,5,true
p.battleBox={mons={caught(635,64)},locked=true}
p.nationalDex=true
p.clock={offset=0,last=os.time()-5000}
p.map,p.x,p.y,p.dir="town",772,736,"down"
p.services={visited={},claimed={},objects={},care={}}
p.meta=require("src.core.SaveData").buildMeta()
T.check(Profile.valid(p,games.field,games.battle),"the starting save is valid")
files[source.path]=Serializer.encode(p)

local function now() return Serializer.decode(files[source.path]) end
local function same(a,b,at,out)
  out=out or {}
  for k,v in pairs(a) do
    if type(v)=="table" and type(b[k])=="table" then same(v,b[k],at..k..".",out)
    elseif v~=b[k] then out[#out+1]=at..tostring(k).."="..tostring(v)..">"..tostring(b[k]) end
  end
  for k,v in pairs(b) do if a[k]==nil then out[#out+1]=at..tostring(k).."=nil>"..tostring(v) end end
  return table.concat(out," ")
end
local service=assert(Service.open(fs))
T.eq(#Records.candidates(assert(service:read(source)),5),6,"BOX lists the party and all 24 Boxes")

for _,ref in ipairs({{where="box",box=1,index=1},{where="box",box=24,index=30},{where="box",box=24,index=2}}) do
  local was=Records.at(now(),5,ref)
  local ok,why=service:deposit(source,{ref},1,files[source.path])
  T.check(ok,"stores one from Box "..ref.box..": "..tostring(why))
  T.eq(Records.at(now(),5,ref),nil,"it left the save")
  T.check(service:withdraw(source,{{box=1,slot=1}},ref.box),"it comes back")
  T.eq(Store.count(service.state),0,"BOX keeps no copy")
  local back
  for _,mon in pairs(Records.list(now(),5,ref.box)) do if mon.pid==was.pid then back=mon end end
  T.check(back,"it is in the chosen Box")
  if was.otId==nil then was.otId,was.otName,was.otSecret,was.otGender=12345,"Hilda",54321,1 end
  T.eq(same(was,back,""),"","nothing about it changed")
end

local was=now().party[2]
local ok,why=service:deposit(source,{{where="party",index=2}},2)
T.check(ok,"stores a party member: "..tostring(why))
T.eq(#now().party,2,"the party closes up")
local shown=Store.at(service.state,2,1).display
T.check(not shown.damaged,"every fact can be read")
T.eq(shown.name,"Hawk","shows its nickname")
T.eq(shown.trainer,"Hilda","shows its Trainer")
T.check(shown.item~="" and shown.ability and shown.nature and shown.gender and shown.hp and shown.location,"shows the rest")
T.eq(#shown.moveDetails,#was.moves,"shows its moves")
T.check(service:withdraw(source,{{box=2,slot=1}},7),"back into Box 7")
local back=Records.list(now(),5,7)[1]
T.eq(back.hp,back.maxHp,"rested on the way")
T.eq(back.status,nil,"and healthy")
T.eq(back.moves[1].pp,games.data:pp(back.moves[1]),"with full PP")
for _,key in ipairs({"id","pid","nature","nickname","item","markings","pokerus","exp","friendship","ball","metLocation",
  "metLevel","level","gender","abilitySlot","shiny"}) do T.eq(back[key],was[key],key.." is kept") end
T.eq(same(was.ivs,back.ivs,"")..same(was.evs,back.evs,"")..same(was.metOn,back.metOn,""),"","values and dates are kept")

local before=files[source.path]
local refused,reason=service:deposit(source,{{where="party",index=1},{where="party",index=2}},3)
T.check(not refused and reason:find("can battle"),"the last able Pokémon stays")
T.eq(files[source.path],before,"a refusal changes nothing")
T.eq(Store.count(service.state),0,"and stores nothing")
T.eq(#now().battleBox.mons,1,"the Battle Box is left alone")

T.check(service:movePC(source,{{where="box",box=24,index=1}},{where="box",box=3,index=4}),"moves inside the PC")
T.check(Records.at(now(),5,{where="box",box=3,index=4}),"to the chosen place")
T.check(service:movePC(source,{{where="box",box=3,index=4}},{where="party"}),"moves to the party")
T.eq(now().party[3].id,550,"at the end of it")
do
  local Inventory=require("src.core.game5.Inventory")
  local stock=now()
  assert(Inventory.add(stock,50,5))
  files[source.path]=Serializer.encode(stock)
  local had=Inventory.count(now(),50)
  local put,putWhy=service:depositItem(source,50,3)
  T.check(put,"items go into the locker: "..tostring(putWhy))
  T.eq(Inventory.count(now(),50),had-3,"and leave the Bag")
  local locker=require("src.box.Items").locker(service.state,"gen45")
  T.eq(locker[1] and locker[1].count,3,"in the Gen 4 and 5 locker")
  T.check(service:withdrawItem(source,locker[1].key,3),"and go back")
  T.eq(Inventory.count(now(),50),had,"to the Bag")
  local key,keyWhy=service:depositItem(source,450,1)
  T.check(not key and keyWhy,"key items stay in the game")

  local function stored()
    local out={}
    for box=1,24 do
      for _,placed in pairs(Records.list(now(),5,box)) do out[#out+1]=placed.pid end
    end
    table.sort(out)
    return out
  end
  local wanted=stored()
  T.check(#wanted>0,"the PC has Pokémon to sort")
  local plan,planWhy=service:previewOrganize("pc",source,{mode="sort",sort="level",descending=true})
  T.check(plan and plan.report.moved>0,"the PC can be sorted: "..tostring(planWhy))
  T.check(service:applyOrganize(plan),"and is")
  local got=stored()
  T.eq(table.concat(got,","),table.concat(wanted,","),"sorting keeps every Pokémon")
end
T.check(Profile.valid(now(),games.field,games.battle),"the game accepts the save")
do
  local DS=require("src.box.DS")
  local other=version=="black" and "white" or "black"
  local own=now()
  local rec=assert(DS.pack(version,own,Store.copy(own.party[1])))
  T.eq(rec.origin,Unova.number,"BOX notes the game it is from")
  T.eq(DS.unpack(version,rec).origin,nil,"which goes away at home")
  cart.version=other
  DSSave.setCart(cart)
  DS.reset()
  T.eq(assert(DS.unpack(other,rec)).origin,Unova.number,"and stays in the other game")
  local old=Records.stampOrigin(5,{id=495},version)
  T.eq(old.origin,Unova.number,"an older BOX entry gets it from its save")
  cart.version=version
  DSSave.setCart(cart)
  DS.reset()
end
DSSave.setCart(nil)
Catalog.reset()
T.finish(Unova.label.." in BOX")
