-- HeartGold's save to a cartridge file and back, and through the launcher's
-- import and export. Needs HEARTGOLD_ROM.
local T=require("tests.harness").suite("HeartGold cartridge saves")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then return T.finish() end
local original=love
love=setmetatable({},{__index=require("tests.love_stub")})
local files={}
love.filesystem={
  getInfo=function(name) return files[name] and {type="file",size=#files[name]} or nil end,
  read=function(name) return files[name] end,
  write=function(name,data) files[name]=data;return true end,
  remove=function(name) files[name]=nil;return true end,
  createDirectory=function() return true end,
  getDirectoryItems=function() return {} end,
  getSaveDirectory=function() return "/nowhere" end,
}
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local SaveData=require("src.core.SaveData")
local Encoder=require("src.core.SaveSerializer")
local Actors=require("src.core.game4.Actors")
local SaveCheck=require("src.core.game4.SaveCheck")
local DSSave=require("src.save_convert.ds.DSSave")
local Image=require("src.save_convert.ds.HeartGoldImage")
local Codec=require("src.save_convert.ds.HeartGoldSave")
local SaveFileIO=require("src.import.SaveFileIO")
local SaveConvert=require("src.save_convert.SaveConvert")
local Run=require("tests.gen4.support.field_run")
local route33=require("tests.gen4.support.route33_save")
local goldenrod=require("tests.gen4.support.goldenrod_save")
DSSave.setCart(cart)

local function copy(value)
  if type(value)~="table" then return value end
  local out={}
  for k,v in pairs(value) do out[k]=copy(v) end
  return out
end
local function differ(a,b,path,out)
  for key,value in pairs(a) do
    local at=path..tostring(key)
    if type(value)=="table" and type(b[key])=="table" then differ(value,b[key],at..".",out)
    elseif value~=b[key] then out[#out+1]=at end
  end
  for key in pairs(b) do if a[key]==nil then out[#out+1]=path..tostring(key) end end
  return out
end
local function saved(make)
  local p=make(Actors.male,155)
  p.meta=SaveData.buildMeta()
  return Encoder.decode(Run.new(cart,p):save())
end
local function write(p,template)
  local bytes,why=Codec.write(cart,p,template)
  T.check(bytes,"writes: "..(why and ("%s %s %s"):format(why.section,why.field,tostring(why.detail)) or "yes"))
  return bytes
end
local mail={kind=11,author="KENYA",gender=1,otId=65535,icons={{species=21,form=0}},
  messages={{bank=4,number=12,words={3}},{bank=0,number=1,words={}},{bank=1,number=2,words={4,5}}}}
local filled={
  chatot=("08f7"):rep(500),
  signature=("0f3c"):rep(768),
  accessories={["0"]=9,["1"]=2,["60"]=1,["61"]=1,["99"]=1},
  hallOfFame={total=31,teams={}},
  photos={},
  mysteryGift={received={["1"]=true,["2047"]=true},cards={},gifts={}},
  frontier={points=9999,stats={["0"]=9999,["99"]=1},flags={["8"]=true,["16"]=true,["23"]=true,["27"]=true,["31"]=true,["35"]=true},
    rounds={["2"]=65534}},
  pokeathlon={points=99999,medals={["25"]=31,["493"]=1},best={["9"]=150},cards={["26"]=true},
    courses={["4"]={total=999,scores={150,151,152},mons={{species=25,form=0,gender=1,shiny=true,pid=9},
      {species=493,form=17,gender=2,shiny=false,pid=4294967295},{species=201,form=27,gender=2,shiny=false,pid=1}}}},
    events={["0"]={times=9999999,top={{score=2400,mons={25,493,1225}}}}},counts={fans=65535,playTime=59999},
    statues={{species=25,gender=1,form=0},{species=493,gender=2,form=3},{species=1,gender=0,form=0}}},
  spinda=4294967295,
  registered={450,445},
  coins=50000,
  boxNames={["1"]="Vögel",["18"]="ABCDEFGH"},
  boxWallpapers={["1"]=2,["18"]=23},
  records={["0"]=999999999,["74"]=2,["148"]=1},
  mailbox={copy(mail),copy(mail)},
  seals={owned={["1"]=99,["80"]=1},capsules={["12"]={{id=80,x=190,y=70}}}},
  gearSkin=5,
  eventRibbons={["0"]=255,["13"]=1},
  mapMarks={["60"]={icons={["1"]=7},words={}},["75"]={icons={},words={["4"]=25}}},
}
for i=1,30 do
  local team={date=("2026-12-%02d"):format(i),mons={}}
  for k=1,6 do
    team.mons[k]={species=493,level=100,form=k,pid=4294967295,otId=65535,otSecret=65535,nickname="LONG NAME",ot="TESTER",
      moves={1,2,3,467}}
  end
  filled.hallOfFame.teams[i]=team
end
for i=1,36 do
  filled.photos[i]={map=76,x=350+i,z=370,icon=i%10,state=i%4,subject=0,hide={0,7},nick="KENYA",year=2026,month=12,day=24,
    hour=23,min=59,mons={{species=25,form=0,shiny=true,gender=1},{species=0}}}
end
filled.fashion={backdrops={5,0,17},pictures={["1"]={species=25,pid=77,otId=1,otSecret=2,gender=1,nickname="KENYA",
  trainer="GOLD",x=100,y=90,backdrop=17,word=65535,rank=1,items={{id=4,x=10,y=20},{id=99,x=200,y=130}}}}}
local full=saved(goldenrod)
for name,value in pairs(filled) do full[name]=copy(value) end
for id,genders in pairs({["25"]={1,0},["26"]={0},["133"]={0},["327"]={1}}) do
  full.seen[id],full.caught[id],full.seenGenders[id]=true,true,genders
end
full.dexLanguages={["25"]={2},["26"]={0,2,3,4,5}}

local function mismatch(a,b) return table.concat(differ(a,b,"",{})," ") end
local names={["Route 33"]=saved(route33),Goldenrod=saved(goldenrod),["a full save"]=full}
local bytes
for label,p in pairs(names) do
  bytes=write(p)
  T.eq(#bytes,524288,label.." makes a file of the cartridge's size")
  local back,why=Codec.read(cart,bytes)
  T.check(back,label.." reads back: "..tostring(why and why.field))
  T.check(SaveCheck.check(cart,back),label.." may be continued")
  T.check(write(back,bytes)==bytes,label.." comes out the same again")
  T.eq(mismatch(back,Codec.read(cart,write(back))),"",label.." keeps everything without the first file")
  for _,name in ipairs({"name","trainerId","money","map","x","z","badges","bag","seen","caught","playSeconds"}) do
    T.eq(mismatch({p[name]},{back[name]}),"",label.." keeps "..name)
  end
  T.eq(#back.party,#p.party,label.." keeps the party")
  for i,mon in ipairs(p.party) do
    for _,name in ipairs({"species","level","exp","pid","hp","nickname","moves","shiny"}) do
      T.eq(mismatch({mon[name]},{back.party[i][name]}),"",("%s keeps %s of Pokemon %d"):format(label,name,i))
    end
  end
  if p==full then
    for name in pairs(filled) do T.eq(mismatch({full[name]},{back[name]}),"","a full save keeps "..name) end
    T.eq(mismatch(full.dexLanguages,back.dexLanguages),"","a full save keeps the Pokedex languages")
  end
end

-- src/save.c:378
bytes=write(full)
local function spoil(data,at) return data:sub(1,at)..string.char((data:byte(at+1)+1)%256)..data:sub(at+2) end
local later=copy(full)
later.money=full.money+1
local both=write(later,bytes)
local first,second=spoil(both,0x100),spoil(both,0x40100)
local older,notes={},0
for i,data in ipairs({first,second}) do
  local p,err,note=DSSave.import(data,"heartgold")
  T.check(p,"one damaged copy still loads: "..tostring(err))
  older[i]=p and p.money
  if note==DSSave.OLDER then notes=notes+1 end
end
table.sort(older)
T.eq(older[1],full.money,"the copy saved before is used when the newest is damaged")
T.eq(older[2],later.money,"the newest is used when the one before is damaged")
T.check(notes>=1,"says that the older copy was used")
local none,why=DSSave.import(spoil(first,0x40100),"heartgold")
T.check(none==nil and why:find("damaged",1,true),"two damaged copies are refused")
none,why=DSSave.import(bytes:sub(1,1000),"heartgold")
T.check(none==nil and why:find("HeartGold",1,true),"a file of another size is refused")
none,why=DSSave.import(("\0"):rep(524288),"heartgold")
T.check(none==nil and why:find("HeartGold",1,true),"an empty file is refused")

local kept=DSSave.import(bytes,"heartgold")
T.eq(#Image.open(DSSave.export(kept,"heartgold")):data(),524288,"an imported save exports")
T.check(DSSave.intact(kept,"heartgold"),"the first file is kept whole")
local other=copy(full)
other.rawImport,other.name=kept.rawImport,"KRIS"
T.check(DSSave.export(other,"heartgold")==DSSave.export((function() local p=copy(other) p.rawImport=nil return p end)(),"heartgold"),
  "another Trainer's file is not built on")

local lost=copy(full)
lost.mysteryGift={received={},cards={},gifts={["1"]={id=1}}}
local _,note=DSSave.export(lost,"heartgold")
T.eq(note,DSSave.WAITING,"says that a waiting present stays behind")
local afloat=copy(full)
afloat.travel="surf"
none,why=DSSave.export(afloat,"heartgold")
T.check(none==nil and why:find("Walk outside",1,true),"a spot that can't be continued from is refused: "..tostring(why))

local pick={open=function() return true end,read=function() return bytes end,close=function() end,getSize=function() return #bytes end}
local ok,slot,extra=SaveFileIO.importToSlot(pick,"heartgold")
T.check(ok,"the launcher imports the file: "..tostring(slot))
T.check(ok and SaveData.activeSlot("heartgold")==slot,"and selects it")
T.check(not (extra and extra.note),"without a warning")
local good,path=SaveFileIO.exportActiveSlot("heartgold")
T.check(good,"the launcher exports it: "..tostring(path))
local out
for name,data in pairs(files) do if name:find("^exports/heartgold/") then out=data end end
local before,after=Codec.read(cart,bytes),out and Codec.read(cart,out)
T.eq(after and mismatch(before,after),"","and nothing changed on the way")
local text
for name,data in pairs(files) do if name:find("^saves/heartgold/") and name:find("%.lua$") then text=data end end
bytes=text
ok,slot=SaveFileIO.importToSlot(pick,"heartgold")
T.check(ok,"the launcher takes one of its own save files back: "..tostring(slot))
T.check(SaveConvert.importSupported("heartgold") and SaveConvert.exportSupported("heartgold"),"HeartGold takes cartridge saves")
love=original
T.finish()
