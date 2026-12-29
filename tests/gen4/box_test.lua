local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." in BOX")
local cart=Johto.open()
if not cart then return T.finish() end
local version=cart.version
local original=love
love=setmetatable({},{__index=require("tests.love_stub")})
local SaveData=require("src.core.SaveData")
local Serializer=require("src.core.SaveSerializer")
local DSSave=require("src.save_convert.ds.DSSave")
local Actors=require("src.core.game4.Actors")
local Records=require("src.box.Records")
local Catalog=require("src.box.Catalog")
local Service=require("src.box.Service")
local Store=require("src.box.Store")
local DS=require("src.box.DS")
local EventMons=require("src.core.game4.battle.Roster")
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
DSSave.setCart(cart)
Catalog.reset()

local files={}
local fs={
  read=function(path) return files[path] end,
  getInfo=function(path) return files[path] and {type="file"} or nil end,
  createDirectory=function() return true end,
  remove=function(path) files[path]=nil return true end,
  write=function(path,body) files[path]=body return true end,
}
local source={version=version,slotId="slot1",path="saves/"..version.."/slot1.lua"}
local function record(species,level,more)
  local mon=require("src.core.game4.Identity").new(cart,species,math.random)
  mon.species,mon.level,mon.evs,mon.ball=species,level,{4,0,6,252,0,0},4
  mon.metLocation,mon.metLevel,mon.metDate=177,level,"2026-12-01"
  for key,value in pairs(more or {}) do mon[key]=value end
  EventMons.store(mon,EventMons.mon(cart,mon))
  return mon
end
math.randomseed(4)
local p=goldenrod(Actors.male,155)
p.version,p.meta=version,SaveData.buildMeta()
p.meta.playthroughId="box-test"
local p1=record(25,30,{nickname="Sparky",item=149,markings=5,ribbons={["3"]=true},cute=40,pokerus=0x21,shinyLeaves=3})
p1.hp=5
p.party[#p.party+1]=p1
p.party[#p.party+1]=record(487,60,{item=112,form=1})
p.box={record(16,5,{pcSlot=1}),record(130,40,{pcSlot=33,otId=777,otSecret=12,ot="RED",otGender=0,metGame=3}),
  record(175,1,{pcSlot=540,egg=true,eggCycles=10,eggLocation=2013,eggDate="2026-12-01"})}
p.box[3].metLocation,p.box[3].metLevel,p.box[3].metDate=nil,nil,nil
local ready=assert(DSSave.ready(cart,Serializer.decode(Serializer.encode(p)),version))
local ok,why=DSSave.check(cart,ready,version)
T.check(ok,"the starting save is valid: "..tostring(why))
files[source.path]=Serializer.encode(ready)

local service=assert(Service.open(fs))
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

local read=assert(service:read(source))
local rows=Records.candidates(read,4)
T.eq(#rows,#ready.party+3,"BOX lists the party and all 18 Boxes")
T.eq(rows[#rows].box,18,"the last Box is found")
T.eq(rows[#rows].index,30,"the last place is found")

for _,ref in ipairs({{where="box",box=1,index=1},{where="box",box=2,index=3},{where="box",box=18,index=30}}) do
  local was=Records.at(now(),4,ref)
  T.check(service:deposit(source,{ref},1,files[source.path]),"stores one from Box "..ref.box)
  T.eq(#now().box,2,"it left the save")
  local entry=Store.at(service.state,1,1)
  T.eq(entry.mon.metGame,was.metGame or require("src.import.gen4.Cart").gameVersionId(cart),"its own game is kept")
  T.check(service:withdraw(source,{{box=1,slot=1}},ref.box),"it comes back")
  T.eq(Store.count(service.state),0,"BOX keeps no copy")
  local row=Records.list(now(),4,ref.box)
  local back
  for _,mon in pairs(row) do if mon.pid==was.pid then back=mon end end
  T.check(back,"it is in the chosen Box")
  local left=Store.copy(was)
  left.pcSlot,back.pcSlot=nil,nil
  if left.otId==nil then left.otId,left.ot,left.otSecret,left.otGender=ready.trainerId,ready.name,ready.secretId,0 end
  T.eq(same(left,back,""),"","nothing about it changed")
end

local sparky=#ready.party-1
local was=now().party[sparky]
local ok2,err=service:deposit(source,{{where="party",index=sparky}},2)
T.check(ok2,"stores a party member: "..tostring(err))
T.eq(#now().party,#ready.party-1,"the party closes up")
local shown=Store.at(service.state,2,1).display
T.eq(shown.name,"Sparky","shows its nickname")
T.eq(shown.species,"PIKACHU","shows its species")
T.eq(shown.level,30,"shows its level")
T.eq(shown.trainer,ready.name,"shows its Trainer")
T.check(shown.item~="" and shown.ability and shown.nature and shown.gender and shown.hp and shown.location,"shows the rest")
T.check(not shown.damaged,"every fact can be read")
T.eq(#shown.moveDetails,#was.moves,"shows its moves")
T.check(service:withdraw(source,{{box=2,slot=1}},7),"back into Box 7")
local back=Records.list(now(),4,7)[1]
T.eq(back.hp,back.maxHp,"rested on the way")
for _,key in ipairs({"pid","nickname","item","markings","cute","pokerus","shinyLeaves","experience","friendship","ball",
  "metLocation","metLevel","metDate","level","species"}) do T.eq(back[key],was[key],key.." is kept") end
T.eq(back.metGame,nil,"a Pokémon of this game stays one")
T.eq(same(was.ivs,back.ivs,"")..same(was.evs,back.evs,"")..same(was.ribbons,back.ribbons,""),"","values and ribbons are kept")

for i,mon in ipairs(now().party) do
  if mon.isStarter then
    T.check(service:deposit(source,{{where="party",index=i}},3),"the starter can be stored")
    T.check(service:withdraw(source,{{box=3,slot=1}},1),"and comes back")
    T.check(DS.hasStarter(now()),"it is still the starter in its own save")
    break
  end
end

local party=now().party
local all={}
for i=1,#party do all[i]={where="party",index=i} end
local before=files[source.path]
local refused,reason=service:deposit(source,all,4)
T.check(not refused and reason:find("able to battle"),"the last able Pokémon stays")
T.eq(files[source.path],before,"a refusal changes nothing")
T.eq(Store.count(service.state),0,"and stores nothing")

local held=now()
held.party[1].item=137
files[source.path]=Serializer.encode(held)
refused,reason=service:deposit(source,{{where="party",index=1}},4)
T.check(not refused and reason:find("mail"),"held mail is refused")
held.party[1].item=nil
files[source.path]=Serializer.encode(held)

local moved,moveWhy=service:movePC(source,{{where="box",box=18,index=1}},{where="box",box=3,index=4})
T.check(moved,"moves inside the PC: "..tostring(moveWhy))
T.check(Records.at(now(),4,{where="box",box=3,index=4}),"to the chosen place")
T.check(service:movePC(source,{{where="box",box=3,index=4}},{where="party"}),"moves to the party")
T.check(now().party[#now().party].egg,"at the end of it")

do
  local Inventory=require("src.core.game4.Inventory")
  local stock=now()
  assert(Inventory.add(stock,17,5))
  files[source.path]=Serializer.encode(stock)
  local had=Inventory.count(now(),17)
  local put,putWhy=service:depositItem(source,17,3)
  T.check(put,"items go into the locker: "..tostring(putWhy))
  T.eq(Inventory.count(now(),17),had-3,"and leave the Bag")
  local locker=require("src.box.Items").locker(service.state,"gen45")
  T.eq(locker[1] and locker[1].count,3,"in the Gen 4 and 5 locker")
  T.check(service:withdrawItem(source,locker[1].key,3),"and go back")
  T.eq(Inventory.count(now(),17),had,"to the Bag")
  local key,keyWhy=service:depositItem(source,450,1)
  T.check(not key and keyWhy,"key items stay in the game")

  local function stored()
    local out={}
    for box=1,24 do
      for _,placed in pairs(Records.list(now(),4,box)) do out[#out+1]=placed.pid end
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

local game=Run.new(cart,now())
T.check(game.p or game,"the game continues that save")

local other=version=="heartgold" and "soulsilver" or "heartgold"
T.eq(require("src.core.GameVersion").generation(other),4,"both Johto games share a generation")
love=original
DSSave.setCart(nil)
Catalog.reset()
return T.finish()
