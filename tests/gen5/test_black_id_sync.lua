package.path="./?.lua;./?/init.lua;"..package.path
love=setmetatable({},{__index=require("tests.love_stub")})
local Unova=require("tests.gen5._unova")
local version=Unova.version
require("src.core.GameVersion").set(version)
local T=require("tests.modkit")
local cart=Unova.cart()
if not cart then print("[skip] set BLACK_ROM") T.finish(Unova.label.." ID Sync") return end
local DSSave=require("src.save_convert.ds.DSSave")
local Serializer=require("src.core.SaveSerializer")
local Identity=require("src.core.game5.Identity")
local Profile=require("src.core.game5.Profile")
local Sync=require("src.core.TrainerIdSync")
DSSave.setCart(cart)
local games=require("src.save_convert.ds.BlackSave").games(cart)
math.randomseed(5)
local p=Profile.new(version)
p.name,p.gender,p.trainerId,p.secretId="Hilda","girl",12345,54321
p.stage,p.starter,p.returnPoint,p.season,p.playtime,p.money=5,495,3,2,123456,777777
p.vars={[0x4081]=2,[0x4085]=1,[0x4078]=1,[0x4079]=1,[0x407c]=1}
local function caught(id,level,shiny)
  local mon=games.data:mon(id,level)
  if shiny then
    mon.pid=require("bit").bxor(12345,54321,mon.pid%65536,2)*65536+mon.pid%65536
    mon.shiny=true
  else mon.shiny=nil end
  mon.ball,mon.evs=4,{0,4,0,252,0,0}
  mon.maxHp=games.data:stat(mon,1)
  mon.hp=mon.maxHp
  return mon
end
for i,id in ipairs({497,628,612}) do
  p.party[i]=caught(id,60,i==2)
  p.seen[tostring(id)],p.caught[tostring(id)]=true,true
end
p.boxes={[1]={[1]=caught(504,3,true),[2]=caught(504,3)}}
p.map,p.x,p.y,p.dir="town",772,736,"down"
p.nationalDex=true
p.badges,p.inventory,p.balls,p.potions,p.townMap={[1]=true},{[1]=3,[149]=20},20,5,true
p.clock={offset=0,last=os.time()-5000}
p.services={visited={},claimed={},objects={},care={}}
p.meta=require("src.core.SaveData").buildMeta()
p=Serializer.decode(Serializer.encode(p))
local ok,why=Profile.valid(p,games.field,games.battle)
T.check(ok,"the starting save is valid: "..tostring(why))
local was=Serializer.decode(Serializer.encode(p))
local owners={}
Sync.addOwner(owners,{id=12345,sid=54321,name="Hilda"},5)
local target={id=4242,sid=99,name="Red"}
T.eq(Sync.rewriteSave(p,5,target,owners),true,"the save is rewritten")
p=Serializer.decode(Serializer.encode(p))
ok,why=Profile.valid(p,games.field,games.battle)
T.check(ok,"the game accepts it: "..tostring(why))
local function compare(a,b,name)
  T.eq(Identity.sparkles(Identity.owner(p),b.pid),a.shiny==true,name.." keeps its colours")
  for _,key in ipairs({"shiny","gender","nature","abilitySlot"}) do T.eq(b[key],a[key],name.." keeps its "..key) end
end
for i=1,3 do compare(was.party[i],p.party[i],"party "..i) end
for i=1,2 do compare(was.boxes[1][i],p.boxes[1][i],"box "..i) end
local bytes,err=DSSave.export(p,version)
T.check(bytes,"it exports to a cartridge save: "..tostring(err))
local back,bad=DSSave.import(bytes or "",version)
T.check(back,"which reads back: "..tostring(bad))
if back then
  T.eq(back.trainerId..back.name..(back.secretId or 0),"4242Red99","with the new trainer")
  T.eq(back.party[2].otId,nil,"who owns the party")
  T.eq(back.party[2].shiny,true,"still shiny")
end
T.finish(Unova.label.." ID Sync")
