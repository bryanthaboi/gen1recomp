local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." ID Sync")
local cart=Johto.open()
if not cart then return T.finish() end
local version=cart.version
love=setmetatable({},{__index=require("tests.love_stub")})
local Serializer=require("src.core.SaveSerializer")
local DSSave=require("src.save_convert.ds.DSSave")
local Shiny=require("src.core.game4.battle.Shiny")
local Identity=require("src.core.game4.Identity")
local Roster=require("src.core.game4.battle.Roster")
local Sync=require("src.core.TrainerIdSync")
local SaveData=require("src.core.SaveData")
DSSave.setCart(cart)
math.randomseed(6)
local p=require("tests.gen4.support.goldenrod_save")(require("src.core.game4.Actors").male,155)
p.version,p.meta=version,SaveData.buildMeta()
p.secretId=p.secretId or 777
local function add(species,shiny,more)
  local pid=shiny and Shiny.personality(p.secretId*65536+p.trainerId) or nil
  local mon=Identity.new(cart,species,math.random,pid)
  mon.species,mon.level,mon.evs,mon.ball=species,20,{0,0,0,0,0,0},4
  mon.metLocation,mon.metLevel,mon.metDate=177,20,"2026-12-01"
  for key,value in pairs(more or {}) do mon[key]=value end
  Roster.store(mon,Roster.mon(cart,mon))
  return mon
end
p.box={}
local n=0
for _,species in ipairs({25,265,130,201,327,133}) do
  for _,shiny in ipairs({true,false}) do
    n=n+1
    p.box[n]=add(species,shiny,{pcSlot=n,form=species==201 and 5 or nil})
  end
end
p=assert(DSSave.ready(cart,Serializer.decode(Serializer.encode(p)),version))
local ok,why=DSSave.check(cart,p,version)
T.check(ok,"the starting save is valid: "..tostring(why))
local was=Serializer.decode(Serializer.encode(p))
local owners={}
Sync.addOwner(owners,{id=p.trainerId,sid=p.secretId,name=p.name},4)
local target={id=(p.trainerId+4321)%65536,sid=(p.secretId+99)%65536,name="Red"}
T.eq(Sync.rewriteSave(p,4,target,owners),true,"the save is rewritten")
p=Serializer.decode(Serializer.encode(p))
ok,why=DSSave.check(cart,p,version)
T.check(ok,"the game accepts it: "..tostring(why))
for i=1,n do
  local a,b=was.box[i],p.box[i]
  local name="species "..a.species.." "..i
  T.eq(Shiny.native(p,b),Shiny.native(was,a),name.." keeps its colours")
  T.eq(Identity.gender(cart,b.species,b.pid),Identity.gender(cart,a.species,a.pid),name.." keeps its gender")
  T.eq(Identity.nature(b),Identity.nature(a),name.." keeps its nature")
  T.eq(b.ability,a.ability,name.." keeps its ability")
  T.eq(b.form,a.form,name.." keeps its form")
end
local bytes,err=DSSave.export(p,version)
T.check(bytes,"it exports to a cartridge save: "..tostring(err))
local back,bad=DSSave.import(bytes,version)
T.check(back,"which reads back: "..tostring(bad))
if back then
  T.eq(back.trainerId..back.name..(back.secretId or 0),target.id.."Red"..target.sid,"with the new trainer")
  T.eq(back.party[1].otId,nil,"who owns the party")
end

do
  local files={}
  local fs={read=function(path) return files[path] end,getInfo=function(path) return files[path] and {type="file"} or nil end,
    createDirectory=function() return true end,remove=function(path) files[path]=nil return true end,
    write=function(path,body) files[path]=body return true end}
  love.filesystem=fs
  SaveData.setCart(nil)
  SaveData.resetSlotState()
  require("src.core.GameVersion").set("red")
  require("src.box.Catalog").reset()
  local slot=SaveData.createSlot(version)
  T.check(SaveData.writeSlot(version,slot,was),"the save is in its slot")
  local red=SaveData.createSlot("red")
  SaveData.writeSlot("red",red,{version="red",player={id=4242,name="ASH"},party={}})
  local service=assert(require("src.box.Service").open(fs))
  local source={version=version,slotId=slot,path="saves/"..version.."/"..slot..".lua"}
  local stored,reason=service:deposit(source,{{where="box",box=1,index=1}},1,files[source.path])
  T.check(stored,"a shiny Pikachu goes into BOX: "..tostring(reason))
  local job=Sync.newJob({scope="red",slot=red})
  while not job:step() do end
  T.eq(job.error,nil,"ID Sync runs with a BOX")
  T.check(job.boxUpdated,"and updates it")
  service=assert(require("src.box.Service").open(fs))
  local entry=require("src.box.Store").at(service.state,1,1)
  T.eq(entry.mon.ot..entry.mon.otId,"ASH4242","the stored one takes the trainer")
  T.eq(entry.mon.otSecret,job.target.sid,"and the secret ID")
  T.check(Shiny.native(nil,entry.mon),"it stays shiny")
  T.eq(entry.display.trainer,"ASH","BOX shows the trainer")
  local took,refused=service:withdraw(source,{{box=1,slot=1}},1)
  T.check(took,"it goes back into the save: "..tostring(refused))
  local saved=Serializer.decode(files[source.path])
  local found
  for _,mon in ipairs(saved.box) do if mon.pid==entry.mon.pid then found=mon end end
  T.check(found and Shiny.of(saved,found),"still shiny there")
  local valid,problem=DSSave.check(cart,saved,version)
  T.check(valid,"and the game accepts the save: "..tostring(problem))
end
return T.finish()
