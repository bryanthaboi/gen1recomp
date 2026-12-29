-- LuaJIT, no save directory or cartridge required. BLACK_ROM adds a field and
-- party round trip against the supplied cartridge, still using memory-only IO.
love = require("tests.love_stub")
local T = require("tests.harness").suite("Black save recovery")
local Save = require("src.core.SaveData")
local Serializer = require("src.core.SaveSerializer")
local Version = require("src.core.Version")
local Profile = require("src.core.game5.Profile")
local Persistence = require("src.core.game5.Persistence")
local Battle = require("src.core.game5.Battle")
local fs = love.filesystem
local path = "saves/black/slot1.lua"
local full,partner = "saves/black/full/saves/pokeblack.sav","saves/black/partner/saves/pokeblack.sav"
fs.write(full,"primary")
fs.write(partner,"second")
local g={player=Profile.new(),battle=Battle.new(nil)}
g.field={
  mapName=function(_,id) return ({[391]="bedroom",[402]="zone:402"})[id] end,
  tile=function(_,p,x,y)
    if p.map=="bedroom" and x==5 and y==6 then return "floor" end
    if p.map=="zone:402" and x==1500 and y==1030 then return "grass" end
    return "wall"
  end
}
local xp={}
for i=1,100 do xp[i]=i^3 end
for _,id in ipairs({495,496,497,504}) do
  g.battle.data.species[id]={base={50,50,50,50,50,50},abilities={65,0,0},exp=xp,learn={{level=1,id=33}}}
end
g.battle.data.moves[33]={id=33,pp=12}
local function load(slot) return assert(Persistence.read(g,slot)) end
local function copy(t) return assert(Serializer.decode(Serializer.encode(t))) end

local p=g.player
local empty,exists,_,err=Persistence.read(g)
T.check(not empty and not exists and not err,"raw saves alone do not enable Continue")
p.name="Zoë"
T.check(Persistence.write(g),"new trainer")
T.same(load("slot1"),p,"bedroom alias")
local first=fs.read(path)
p.stage,p.starter,p.party[1]=5,495,g.battle:mon(495,5)
p.seen["495"],p.balls,p.potions=true,5,1
local evolved=copy(p)
evolved.stage,evolved.balls=4,0
for _,id in ipairs({496,497}) do
  evolved.party[1]=g.battle:mon(id,40)
  T.check(Profile.valid(evolved,g.field,g.battle),"evolved starter "..id)
end
local old=copy(p)
old.schema,old.options=1,{musicVol=10}
old.flags,old.vars,old.badges,old.caught,old.boxes=nil,nil,nil,nil,nil
old.inventory,old.clock,old.postgame,old.credits=nil,nil,nil,nil
local source=Serializer.encode(old)
fs.write("save_black.lua",source)
local migrated=load()
T.eq(migrated.schema,2,"old flat save migrates in memory")
T.check(migrated.caught["495"] and migrated.options==nil and migrated.clock.offset==0,"legacy party and defaults")
T.eq(migrated.vars[0x407c],1,"legacy tutorial marks next event ready")
T.eq(fs.read("save_black.lua"),source,"Continue leaves original intact")
g.player=migrated
T.check(Persistence.write(g),"commit migration")
T.eq(fs.read("save_black.lua.bak"),source,"backup is the actual original")
T.eq(fs.read(path),first,"legacy write isolated from slot")
fs.remove("save_black.lua")
fs.remove("save_black.lua.bak")
T.eq(Save.activeSlot("black"),"slot1","first direct save visible to launcher")
g.player=p
p.stage,p.map,p.x,p.y=43,"zone:402",1500,1030
p.seen["504"],p.caught["504"]=true,true
p.boxes[24]={[30]=p.party[1]}
p.party[1]=g.battle:mon(504,8)
p.party[1].nickname="Mon"
p.vars[0x4000],p.flags[139],p.badges[8]=65535,true,true
p.dexUpgrade=true
g.battle.data.species[585]={forms=4}
p.seen["585"],p.seenForms=true,{["585"]=9}
p.defeatedTrainers,p.cgear,p.relocator={[615]=true},true,false
p.inventory[52],p.balls,p.potions=999,16,42
p.clock.offset,p.clock.last,p.season=-3600,1700000000,4
p.postgame,p.credits,p.playtime=true,2,32401.5
p.nationalDex=true
p.services={visited={},claimed={},care={},objects={},postgame={
  records={[255]=999999999},
  hallOfFame={{entry=1,year=2026,month=12,day=1,party={{id=504,level=8,nickname="Mon"}}}},
}}
T.check(Persistence.write(g),"save after depositing starter")
T.same(load(),p,"world, party, box, clock and progression round trip")
do
  local screens=copy(p)
  screens.boxNames,screens.boxWallpapers={["1"]="Zoë 2345"},{["1"]=23,["24"]=0}
  screens.activeBox,screens.boxCount,screens.boxThemes=24,24,3
  screens.battleBox={mons={g.battle:mon(504,8)},locked=true}
  screens.battleBox.mons[1].pid=nil
  screens.seenLooks,screens.seenShinyForms={["585"]=15},{["585"]=8}
  screens.dexShown,screens.dexLanguages={["585"]={form=3,look=8}},{["504"]=127}
  screens.party[1].markings,screens.party[1].ribbons=63,{["0"]=true,["79"]=true}
  local restored=assert(Profile.restore(copy(screens),g.field,g.battle))
  T.check(restored.battleBox.mons[1].pid~=nil,"Battle Box members get an identity")
  screens.battleBox.mons[1].pid=restored.battleBox.mons[1].pid
  T.same(restored,screens,"box, Pokédex, marking and ribbon fields survive")
  for label,change in pairs({
    ["long box name"]=function(q) q.boxNames["1"]="123456789" end,
    ["empty box name"]=function(q) q.boxNames["1"]="" end,
    ["box name number key"]=function(q) q.boxNames[1]="Box" end,
    ["wallpaper overflow"]=function(q) q.boxWallpapers["1"]=24 end,
    ["box 25"]=function(q) q.activeBox=25 end,
    ["odd box count"]=function(q) q.boxCount=9 end,
    ["unknown theme"]=function(q) q.boxThemes=4 end,
    ["Battle Box without a list"]=function(q) q.battleBox={locked=true} end,
    ["Battle Box gap"]=function(q) q.battleBox.mons[3]=q.battleBox.mons[1] end,
    ["Battle Box member"]=function(q) q.battleBox.mons[1].hp=-1 end,
    ["Battle Box lock"]=function(q) q.battleBox.locked=false end,
    ["look overflow"]=function(q) q.seenLooks["585"]=16 end,
    ["look of unseen species"]=function(q) q.seenLooks["1"]=1 end,
    ["shiny form overflow"]=function(q) q.seenShinyForms["585"]=16 end,
    ["shown form overflow"]=function(q) q.dexShown["585"].form=4 end,
    ["two shown looks"]=function(q) q.dexShown["585"].look=3 end,
    ["language overflow"]=function(q) q.dexLanguages["504"]=128 end,
    ["marking overflow"]=function(q) q.party[1].markings=64 end,
    ["ribbon overflow"]=function(q) q.party[1].ribbons["80"]=true end,
    ["ribbon number key"]=function(q) q.party[1].ribbons[1]=true end,
    ["ribbon false"]=function(q) q.party[1].ribbons["1"]=false end,
  }) do
    local q=copy(screens)
    change(q)
    T.check(not Profile.valid(q,g.field,g.battle),label.." rejected")
  end
end
local early=copy(p)
early.vars[0x407f]=1
T.eq(assert(Profile.restore(early,g.field,g.battle)).vars[0x407f],2,"repair an explicit stale town visit")
T.eq(fs.read(path..".bak"),first,"rolling backup")
T.eq(fs.getInfo(path..".tmp"),nil,"staging cleaned")
local original=fs.read(path)
T.check(not Persistence.write(g,"../full"),"unsafe slot rejected")
Save.setActiveSlot("black","slot2")
p.money=50
T.check(Persistence.write(g),"second active slot")
T.eq(load().money,50,"active slot selected")
T.eq(fs.read(path),original,"first slot untouched")
Save.setActiveSlot("black","slot1")

for label,change in pairs({
  ["noncanonical zone"]=function(q) q.map="zone:0402" end,
  ["alias as number"]=function(q) q.map="zone:391" end,
  ["unknown zone"]=function(q) q.map="zone:999" end,
  ["bad tile"]=function(q) q.y=1031 end,
  ["negative coordinate"]=function(q) q.x=-1 end,
  ["bad name"]=function(q) q.name="\128" end,
  ["bad nickname"]=function(q) q.party[1].nickname="12345678901" end,
  ["invalid move"]=function(q) q.party[1].moves[1].pp=13 end,
  ["party gap"]=function(q) q.party[4]=q.party[1] end,
  ["boxed HP"]=function(q) q.boxes[24][30].hp=-1 end,
  ["invalid flag"]=function(q) q.flags[0]=10 end,
  ["variable overflow"]=function(q) q.vars[1]=65536 end,
  ["invalid inventory"]=function(q) q.inventory[42]=-1 end,
  ["invalid clock"]=function(q) q.clock.last=math.huge end,
  ["badge overflow"]=function(q) q.badges[9]=true end,
  ["missing progression"]=function(q) q.postgame=nil end,
  ["invalid dex"]=function(q) q.seen["650"]=true end,
  ["invalid dex upgrade"]=function(q) q.dexUpgrade=1 end,
  ["invalid national mode"]=function(q) q.nationalDex=1 end,
  ["malformed records"]=function(q) q.services.postgame=false end,
  ["record overflow"]=function(q) q.services.postgame.records[255]=1000000000 end,
  ["bad historical party"]=function(q) q.services.postgame.hallOfFame[1].party[1].level=0 end,
  ["form of unseen species"]=function(q) q.seen["585"]=false end,
  ["invalid form history"]=function(q) q.seenForms=false end,
  ["empty form mask"]=function(q) q.seenForms["585"]=0 end,
  ["nonexistent form"]=function(q) q.seenForms["585"]=16 end,
  ["bad credits"]=function(q) q.credits=-1 end,
  ["bad setting"]=function(q) q.noScene=0 end,
  ["bad gear"]=function(q) q.cgear=1 end,
  ["bad gear shape"]=function(q) q.cgearShape=5 end,
  ["trainer overflow"]=function(q) q.defeatedTrainers[616]=true end,
  ["unknown item"]=function(q) q.inventory[627]=1 end,
  ["bad metadata"]=function(q) q.meta.mods[1]={} end,
}) do
  g.player=copy(p)
  change(g.player)
  local ok,reason=Persistence.write(g)
  T.check(not ok and reason=="invalid" and fs.read(path)==original,label.." rejected before write")
end
g.player=p

local function refuse(bytes,reason)
  fs.write(path,bytes)
  local q,found,recovered,why=Persistence.read(g)
  T.check(not q and found and not recovered and why==reason,reason.." refused on load")
  local ok,code=Persistence.write(g)
  T.check(not ok and code==reason and fs.read(path)==bytes,reason.." cannot be overwritten")
end
local future=copy(p)
future.schema=Profile.schema+1
refuse(Serializer.encode(future),"future")
future.schema,future.meta.format=Profile.schema,Version.saveFormat+1
refuse(Serializer.encode(future),"future")
fs.remove(path..".bak")
refuse("return os.exit(1)","damaged")
refuse("return {schema=2}","damaged")
old.balls=6
refuse(Serializer.encode(old),"damaged")
fs.write(path,original)
fs.write(path..".tmp",Serializer.encode(future))
T.check(not Persistence.write(g),"protect future staged save")
fs.remove(path..".tmp")
local read=fs.read
fs.read=function(name)
  if name==path then return original:sub(1,20) end
  return read(name)
end
T.eq(select(4,Persistence.read(g)),"io","short disk read is not an empty slot")
T.check(not Persistence.write(g) and read(path)==original,"unreadable original stays intact")
fs.read=read

-- Simulate a short write which reports success, including failure while the
-- only remaining good file is the witness from an earlier interruption.
local write=fs.write
local function interrupt(suffix)
  fs.write=function(name,bytes)
    if name==path..suffix then return write(name,bytes:sub(1,20)) end
    return write(name,bytes)
  end
  local meta=p.meta
  local ok,reason=Persistence.write(g)
  fs.write=write
  T.check(not ok and reason=="io" and p.meta==meta,"short write detected at "..suffix)
end
interrupt(".bak")
T.eq(fs.read(path),original,"failed backup preserves main")
interrupt(".tmp")
T.eq(fs.read(path),original,"failed staging preserves main")
interrupt("")
local staged,_,recovered=Persistence.read(g)
T.check(recovered and staged.money==50 and fs.read(path..".bak")==original,"Continue prefers valid stage to old backup")
local witness=fs.read(path..".tmp")
p.money=80
interrupt(".bak")
T.eq(fs.read(path..".tmp"),witness,"failed backup preserves sole witness")
interrupt(".tmp")
local rolled,_,fromBackup=Persistence.read(g)
T.check(fromBackup and rolled.money==50 and fs.read(path..".bak")==witness,"recover backup after two interruptions")
T.check(Persistence.write(g) and load().money==80,"retry after recovery")
T.eq(fs.read(path..".bak"),witness,"recovered backup not clobbered")
local bad=copy(p)
bad.inventory[1]=1000
fs.write(path,Serializer.encode(bad))
T.eq(load().money,50,"parseable invalid primary does not conceal good backup")
T.check(Persistence.write(g) and fs.read(path..".bak")==witness,"never rotate invalid primary")
fs.remove(path)
fs.remove(path..".bak")
interrupt(".tmp")
T.check(Persistence.write(g),"retry after first short write")
T.eq(fs.read(full),"primary","primary cartridge untouched")
T.eq(fs.read(partner),"second","partner cartridge untouched")

local rom=os.getenv("BLACK_ROM")
if rom then
  local file=assert(io.open(rom,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  g.field=require("src.core.game5.Field").new(cart)
  g.battle=Battle.new(cart)
  g.player=Profile.new()
  g.player.name,g.player.stage,g.player.starter="Trainer",1,495
  g.player.party[1]=g.battle:mon(495,5)
  -- The sand beside the pit is safe at rest. The center must finish its
  -- fall before a save can be made or resumed there.
  do
    local traveler=copy(g.player)
    traveler.stage,traveler.map,traveler.x,traveler.y=5,"zone:160",16,14
    local castle={player=traveler,field=g.field,battle=g.battle}
    local filePath="saves/black/slot6.lua"
    T.check(Persistence.write(castle,"slot6"),"save beside the pit")
    local safe=assert(fs.read(filePath))
    T.same(Persistence.read(castle,"slot6"),traveler,"Continue beside the pit")
    traveler.y=15
    local ok,reason=Persistence.write(castle,"slot6")
    T.check(not ok and reason=="invalid" and fs.read(filePath)==safe,"fall cannot replace safe slot")
    fs.write(filePath..".bak",safe)
    fs.write(filePath,Serializer.encode(traveler))
    local rescue,hasSlot,usedBackup=Persistence.read(castle,"slot6")
    T.check(hasSlot and usedBackup and rescue and rescue.y==14,"recover before the fall")
  end
  local Services=require("src.core.game5.Services")
  Services.visit(g,1700000000)
  T.check(Services.valid(g.player,g.battle),"service state on field arrival")
  T.check(Persistence.write(g,"slot3"),"cartridge bedroom and starter")
  T.same(load("slot3"),g.player,"cartridge-backed Continue")
  local legacy=copy(old)
  legacy.party[1],legacy.balls=g.player.party[1],5
  legacy.map,legacy.x,legacy.y="route",790,672
  fs.write("saves/black/slot4.lua",Serializer.encode(legacy))
  local route=load("slot4")
  local trigger=g.field:triggerAt(route,790,678)
  T.check(trigger and trigger.var==0x407c,"migrated Route 1 enables post-tutorial trigger")
  -- The matrix cell immediately north of Route 1 has a numeric zone.
  local q=g.player
  q.map,q.stage,q.x,q.y="route",5,790,672
  local exit=g.field:tile(q,790,671)
  T.eq(exit.map,"zone:397","canonical cartridge zone")
  q.map,q.x,q.y=exit.map,exit.x,exit.y
  Services.visit(g,1700000000)
  q.party[2]=g.battle:mon(504,5)
  T.check(Services.deposit(g,2),"Day Care accepts second member")
  Services.step(g,1700000000)
  Services.daily(g,42,1700000000)
  T.check(Persistence.write(g,"slot3"),"save beyond Route 1")
  T.same(load("slot3"),q,"canonical cartridge zone Continue")
  local forest=copy(q)
  forest.map,forest.x,forest.y,forest.dir="zone:155",22,53,"right"
  forest.vars[0x40aa]=3
  local bytes=Serializer.encode(forest)
  fs.write("saves/black/slot5.lua",bytes)
  local restored=load("slot5")
  T.check(restored.flags[551] and restored.flags[636],"older forest checkpoint restores hidden actors")
  T.eq(restored.vars[0x40aa],3,"restore cannot advance the pursuit")
  T.eq(fs.read("saves/black/slot5.lua"),bytes,"restore leaves original untouched")
  forest.x=-1
  T.check(not Profile.restore(forest,g.field,g.battle) and not forest.flags[551],
    "invalid locations refused before restoring actor flags")
  q.services.care[1].mon.hp=-1
  T.check(not Persistence.write(g,"slot3"),"invalid Day Care data refused")
end
T.finish()
