-- The fields a save holds. Every one that later parts of the game need is
-- declared already, so a filled one must survive Continue, a damaged one must
-- not cost the save, and an old save must stay as it was. Needs HEARTGOLD_ROM or SOULSILVER_ROM.
-- HEARTGOLD_SAVES or SOULSILVER_SAVES names folders separated by ":" whose
-- saves are all continued, saved and continued again.
local Johto=require("tests.gen4.support.johto")
local T=require("tests.harness").suite(Johto.label.." save fields")
local cart=Johto.open()
if not cart then return T.finish() end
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
local SaveData=require("src.core.SaveData")
local Encoder=require("src.core.SaveSerializer")
local Game=require("src.core.Game4")
local World=require("src.core.game4.World")
local Profile=require("src.core.game4.Profile")
local Identity=require("src.core.game4.Identity")
local SaveCheck=require("src.core.game4.SaveCheck")
local Roster=require("src.core.game4.battle.Roster")
local Actors=require("src.core.game4.Actors")
local Run=require("tests.gen4.support.field_run")
local route33=require("tests.gen4.support.route33_save")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local slot="saves/"..cart.version.."/slot1.lua"

local function copy(value)
  if type(value)~="table" then return value end
  local out={}
  for k,v in pairs(value) do out[k]=copy(v) end
  return out
end
local function has(list,text) return type(list)=="string" and list:find(text,1,true)~=nil end

-- What the title opens from these bytes: the save, or nil and the reason.
local function open(text)
  files={[slot]=text}
  SaveData.invalidateOptionsCache()
  SaveData.resetSlotState()
  local options=SaveData.defaultOptions()
  options.saveSlots={[cart.version]={list={"slot1"},active="slot1"}}
  SaveData.saveOptions(options)
  local game=Game.new(cart.version)
  game.cart,game.world=cart,World.new(cart)
  local save=game:openSlot()
  T.check(files[slot]==text,"opening a save leaves its file alone")
  return save,game.refused
end
-- Continue and save again on the spot. Returns the new bytes.
local function continued(text,label)
  local save,why=open(text)
  T.check(save,label.." opens: "..tostring(why))
  if not save then return end
  local ok,run=pcall(Run.new,cart,save)
  T.check(ok,label.." continues: "..tostring(not ok and run))
  if not ok then return end
  local good,problem=SaveCheck.check(cart,run.p,run.w)
  T.check(good,label.." could be written with mods: "..tostring(problem))
  return run:save(),run
end
-- The paths under which two saves differ.
local function changes(a,b,path,out)
  out,path=out or {},path or ""
  for key,value in pairs(a) do
    local at=path..tostring(key)
    if type(value)=="table" and type(b[key])=="table" then changes(value,b[key],at..".",out)
    elseif value~=b[key] then out[#out+1]=at..(b[key]==nil and " is lost" or " changed") end
  end
  for key in pairs(b) do if a[key]==nil then out[#out+1]=path..tostring(key).." is new" end end
  table.sort(out)
  return out
end

-- What Continue itself changes: the beasts move on, and on another day so do
-- the date, its flags (0xAA0 and up) and the time that has passed.
local function moved(path)
  local flag=tonumber(path:match("^flags%.(%d+) is lost$"))
  return path:find("^roamers%.[%dh]") or path:find("^day ") or path:find("^clock ") or flag and flag>=0xAA0
end
local function kept(before,after,label,older)
  local lost={}
  for _,path in ipairs(changes(Encoder.decode(before),Encoder.decode(after))) do
    if not moved(path) and not (older and path:find(" is new$")) then lost[#lost+1]=path end
  end
  T.eq(table.concat(lost,", "),"",label.." keeps everything")
end

-- ------- the list
local function saved(make)
  local p=make(Actors.male,155)
  p.version=cart.version
  p.meta=SaveData.buildMeta()
  return Run.new(cart,p):save()
end
local sample=Encoder.decode(saved(goldenrod))
for name,field in pairs(Profile.fields) do
  if field.default~=nil then
    T.check(not field.valid or field.valid(field.default,sample),name.." has a usable default")
    local p=copy(sample)
    p[name]=nil
    local value=Profile.get(p,name)
    T.same(value,field.default,name.." answers with its default")
    if type(value)=="table" then
      T.check(p[name]==value and value~=field.default,name.." gets a table of its own")
    else T.eq(p[name],nil,name.." isn't stored by asking") end
  end
end
for name in pairs(sample) do
  T.check(Profile.fields[name] or name=="engine" or name=="version" or name=="schema" or name=="map"
    or name=="x" or name=="z",name.." is listed")
end

-- ------- an old save stays as it was
for label,make in pairs({["Route 33"]=route33,["Goldenrod"]=goldenrod}) do
  local text=saved(make)
  local again=continued(text,label)
  kept(text,again,label)
  local p=Encoder.decode(again)
  for name,field in pairs(Profile.fields) do
    -- These two saves are made with an empty Pokédex, and get their party in it.
    if field.must and name~="seenGenders" then T.eq(p[name],nil,label.." has no "..name.." until it is used") end
  end
  T.eq(p.setAside,nil,label.." has nothing put aside")
end

-- ------- every new field filled
local mail={kind=11,author="KENYA",gender=1,otId=65535,icons={{species=21,form=0},{species=0}},
  messages={{bank=4,number=12,words={3,65535}},{bank=0,number=1}}}
local filled={
  dynamicWarp={map=76,warp=3,x=352,z=369,dir=1},
  hallOfFame={total=31,teams={}},
  seenGenders={["25"]={1,0},["133"]={0}},
  seenForms={["201"]={27,0,5},["479"]={3,1}},
  caughtForms={["201"]={0}},
  dexLanguages={["25"]={2},["26"]={2,3,4,5,0}},
  spinda=4294967295,
  chatot=("08"):rep(1000),
  registered={450,445},
  bagOrder={4,17,484},
  coins=50000,
  boxNames={["1"]="Vögel",["18"]="ABCDEFGH"},
  boxWallpapers={["1"]=0,["18"]=23},
  records={["0"]=999999999,["74"]=2,["148"]=1},
  mailbox={},
  berryPots={time=1798300000,pots={["1"]={berry=1,stage=5,minutes=240,drain=60,yield=12,regrown=9,water=100,
    health=5,mulch=4},["4"]={berry=64}}},
  sayings={},
  mysteryGift={received={["1"]=true,["2047"]=true},cards={["3"]={id=1,date="2010-02-14"}},
    gifts={["8"]={id=1,card=3},["1"]={id=2047}}},
  safari={balls=30,steps=500,active=2,passed=3,levels={["0"]=1,["11"]=255},
    sets={{{area=0,objects={{id=23,x=31,y=1,z=31}}}},{{area=11}}}},
  phone={seeking={["10"]=true},gifts={["74"]=158},recent={["0"]={11,12,14,19},["2"]={50}},areas={0,11},
    kenji={wait=6,active=true,day="20270104"},
    mom={given={["0"]=true,["8"]=true},queue={{152,3},{26,1},{149,5},{150,5},{151,5}}}},
  swarm={on=true,seed=2147483647,day="20270104"},
  vermilionGym={first=14,second=9,open=1},
  photos={},
  seals={owned={["1"]=99,["80"]=1},capsules={["12"]={{id=80,x=190,y=70}}}},
  fashion={backdrops={0,17},pictures={["1"]={species=25,items={{1,2,3}}}}},
  signature=("0f"):rep(1536),
  debut="2026-12-24 18:05",
  gearCard=2,
  gearSkin=5,
  gearCard=1,
  eventRibbons={["0"]=255,["13"]=1},
  mapMarks={["60"]={icons={["1"]=7},words={}},["75"]={icons={},words={["4"]=25}}},
  aprijuice={servings=3,queue={0,6,5},since=99950,aged=99900,progress=50,news=3,mildness=255,flavors={63,0,20,0,17}},
  pokeathlon={points=99999,medals={["25"]=31},best={["9"]=150},cards={["26"]=true},
    courses={["4"]={total=999,scores={150,150,150},mons={{species=25},{species=493},{species=201,form=27}}}},
    events={["0"]={times=9999999,top={{score=2400,mons={25,493,1225}}}}},counts={fans=65535}},
  frontier={points=9999,stats={["0"]=9999,["143"]=1},flags={["8"]=true},rounds={["2"]=65534},seed=4294967295,
    seedDay="3",species={["0/493"]=170},challenge={place="tower",mode=0,number=3}},
  recorder={scheme=6,video=(require("tests.gen4.support.video").fight(cart,6))},
}
for i=1,30 do
  local team={date="2026-12-"..i,mons={}}
  for k=1,6 do
    team.mons[k]={species=493,level=100,form=k,pid=4294967295,otId=65535,otSecret=65535,nickname="LONG NAME",ot="TESTER",
      moves={1,2,3,467}}
  end
  filled.hallOfFame.teams[i]=team
end
for i=1,20 do filled.mailbox[i]=copy(mail) end
for i=1,32 do filled.sayings[i]=32-i end
for i=1,36 do filled.photos[i]={map=76,x=350,z=370,hour=23,mons={{species=25}}} end
for name,field in pairs(Profile.fields) do
  T.check((field.must~=nil)==(filled[name]~=nil),name.." is filled here if it is new")
end
local evs={255,255,0,0,0,0}
local function full()
  local p=Encoder.decode(Encoder.encode(sample))
  for name,value in pairs(filled) do p[name]=copy(value) end
  p.party[1].evs,p.party[1].status=copy(evs),"toxic"
  p.party[1].nature=p.party[1].pid%25
  return p
end
do
  local text=Encoder.encode(full())
  local first,run=continued(text,"a full save")
  -- This one is from before what they learned counted. HP keeps its share.
  local mon=run.p.party[1]
  local share=sample.party[1].hp/sample.party[1].maxHp
  T.check(mon.maxHp>sample.party[1].maxHp and mon.hp==math.ceil(share*mon.maxHp-1e-9),"what it learned brings HP")
  local before=full()
  before.party[1].hp,before.party[1].maxHp,before.hp,before.maxHp=mon.hp,mon.maxHp,mon.hp,mon.maxHp
  text=Encoder.encode(before)
  first,run=continued(text,"a full save")
  kept(text,first,"a full save")
  T.check(run:continue(),"and Continue brings it back to the byte")
  T.same(run.p.party[1].evs,evs,"with what its Pokémon learned")
  T.eq(run.p.party[1].status,"toxic","badly poisoned")
  kept(first,continued(first,"a full save, again"),"a full save, again")
  local a,b=Roster.mon(cart,run.p.party[1]),Roster.mon(cart,sample.party[1])
  T.check(a.attack>b.attack,"which counts for its attack")
  for _,stat in ipairs({"defense","speed","specialAttack","specialDefense"}) do
    T.eq(a[stat],b[stat],stat.." has learned nothing")
  end
end

-- ------- damage costs the field, not the save
local broken={
  dynamicWarp={{},{map="76",warp=0},{map=76},{map=76,warp=0,x=-1},{map=76,warp=0,dir="in"}},
  hallOfFame={{},{total=1},{total=1,teams={{mons={{species=494,level=5}}}}},{total=1,teams={[2]={mons={}}}},
    {total=10000,teams={}}},
  seenGenders={{["25"]={2}},{["25"]={0,1,0}},{[25]={0}},{pikachu={0}}},
  seenForms={{["201"]={-1}},{["494"]={0}},{["0201"]={0}}},
  caughtForms={{["201"]=1}},
  dexLanguages={{["25"]={6}},{["25"]=2},{["494"]={2}}},
  chatot={"08",("0g"):rep(1000),("08"):rep(1001),{}},
  spinda={-1,4294967296,"5"},
  bagOrder={{0},{10000},"17",{[2]=17},{1.5}},
  registered={{1,2,3},{450.5},{[2]=450},{1,x=2}},
  coins={-1,50001,0.5,1/0},
  boxNames={{["0"]="A"},{["19"]="A"},{["1"]="  "},{["1"]="ABCDEFGHI"},{["1"]=5}},
  boxWallpapers={{["1"]=24},{["1"]=-1},{["19"]=0}},
  records={{["149"]=1},{["0"]=-1}},
  mailbox={{{}},{{kind=12}},{{kind=1,messages={{}}}}},
  berryPots={{},{pots={["5"]={berry=1}}},{pots={["1"]={berry=0}}},{pots={},time="now"}},
  sayings={{32},{-1},{0.5},{[2]=1}},
  mysteryGift={{received={},cards={}},{received={},cards={["4"]={id=1}},gifts={}},{received={},cards={},gifts={["1"]={card=1}}},
    {received={["2048"]=true},cards={},gifts={}}},
  safari={{balls=31},{sets={{},{},{}}},{sets={{{area=12}}}}},
  phone={{seeking={["75"]=true}},{gifts={["10"]=0}},{recent={["0"]={1,2,3,4,5}}},{mom={queue={5}}}},
  swarm={{on=1},{seed="x"}},
  vermilionGym={{},{first=15,second=9,open=1},{first=1,second=0,open=3}},
  photos={{{}},{{map=1,x=1}},{{map=1,x=1,z=1,mons={{species=494}}}},{{map=1,x=1,z=1,hour=24}},{{map=1,x=1,z=1,nick=1}},{{map=1,x=1,z=1,hide=0}}},
  seals={{},{owned={["81"]=1},capsules={}},{owned={},capsules={["1"]={{id=1}}}}},
  fashion={{},{backdrops={18},pictures={}}},
  signature={"0f",("0g"):rep(1536)},
  debut={},
  gearCard={4,-1,1.5},
  gearSkin={6,-1,1.5},
  gearCard={4,-1,0.5},
  eventRibbons={{["14"]=1},{["0"]=256},{1}},
  mapMarks={{["60"]={}},{["60"]={icons={["5"]=1},words={}}},{["60"]={icons={["1"]=8},words={}}},{x={icons={},words={}}}},
  aprijuice={{},{servings=3}},
  pokeathlon={{},{points=100000},{points=0,medals={["25"]=32}},{points=0,events={["10"]={times=0,top={}}}}},
  frontier={{},{points=10000},{points=1,stats={["0"]=10000}},{points=1,stats={["144"]=1}},{points=1,flags={["8"]=1}},
    {points=1,seed=-1},{points=1,challenge=2}},
  recorder={{},{scheme=7},{scheme=0.5},{scheme=0,video=1},{scheme=0,video={version=1}}},
}
local base=continued(Encoder.encode(full()),"the undamaged save")
for name in pairs(filled) do
  local values=copy(broken[name])
  for _,value in ipairs({"x",true,(name=="coins" or name=="spinda") and {} or 7}) do values[#values+1]=value end
  for i,value in ipairs(values) do
    local label=name.." damaged ("..i..")"
    local p=Encoder.decode(base)
    p[name]=copy(value)
    T.check(not SaveCheck.check(cart,p),label.." can't be saved by a mod")
    -- The writer has no word for infinity that the reader knows.
    if value~=1/0 then
      local text=Encoder.encode(p)
      local save=continued(text,label)
      local after=Encoder.decode(save)
      T.eq(after[name],nil,label.." is out of the way")
      T.same(after.setAside,{[name]=value},label.." is put aside")
      after[name],after.setAside=value,nil
      kept(text,Encoder.encode(after),label..": the rest")
      local later=continued(save,label.." again")
      kept(save,later,label.." again")
    end
  end
end
do
  -- A version that can use the value finds it again, unless there is a new one.
  local p=Encoder.decode(base)
  p.coins,p.setAside=nil,{coins=60000,registered={450}}
  local valid=Profile.fields.coins.valid
  Profile.fields.coins.valid=function(v) return v==60000 end
  local after=Encoder.decode((continued(Encoder.encode(p),"a later version")))
  Profile.fields.coins.valid=valid
  T.eq(after.coins,60000,"a later version gets the coins back")
  T.same({after.registered,after.setAside},{filled.registered,{registered={450}}},"a newer value stays")
  p.setAside="x"
  T.check(continued(Encoder.encode(p),"a damaged setAside"),"and it can't stop Continue itself")

  -- What isn't known here stays, in the save and inside a field.
  p=Encoder.decode(base)
  p.fromLater,p.frontier.brains,p.party[1].ribbons={1,{deep="x"}},{gold=true},{["3"]=true}
  local text=Encoder.encode(p)
  kept(text,continued(text,"a later version's save"),"a later version's save")

  -- Values the game used to trip over later.
  for name,value in pairs({savings="x",apricorns=5,trees=true,accessories="x",phoneOrder=3,radioX="x"}) do
    p=Encoder.decode(base)
    p[name]=value
    after=Encoder.decode((continued(Encoder.encode(p),"bad "..name)))
    T.check(after[name]==nil and after.setAside[name]==value,"bad "..name.." is put aside")
  end
end

-- ------- Pokémon records
for _,case in ipairs({{"evs","x"},{"evs",{1,2,3}},{"evs",{256,0,0,0,0,0}},{"evs",{255,255,1,0,0,0}},
    {"evs",{0,0,0,0,0,0.5}},{"nature","x"},{"nature",25},{"nature",0.5},{"beauty","x"},{"beauty",256},{"sheen",-1}}) do
  local key,value=case[1],case[2]
  local label=key.." of "..Encoder.encode({value}):gsub("%s+"," ")
  local p=Encoder.decode(base)
  p.party[1][key]=copy(value)
  local ok,why=SaveCheck.check(cart,p)
  T.check(not ok and has(why,"party.1."..key),label.." can't be saved by a mod: "..tostring(why))
  local text=Encoder.encode(p)
  local after=Encoder.decode((continued(text,label)))
  T.eq(after.party[1][key],nil,label.." is left out")
  after.party[1][key]=value
  -- Without what it learned it has less HP.
  if key=="evs" then
    T.eq(after.party[1].maxHp,sample.party[1].maxHp,label..": HP without them")
    for _,record in ipairs({after,after.party[1]}) do record.hp,record.maxHp=p.party[1].hp,p.party[1].maxHp end
  end
  kept(text,Encoder.encode(after),label..": the rest")
end
do
  -- This stopped Continue before, for want of a personality.
  local record={species=155,level=5,moves={33},nature="x"}
  Identity.prepare(cart,record)
  T.check(record.pid and record.nature==nil,"a bad nature doesn't get in the way of a personality")
  record={species=155,level=5,moves={33},nature=7}
  T.eq(Identity.nature(record),7,"a nature without a personality counts")
  Identity.prepare(cart,record)
  T.check(record.pid%25==7 and Identity.nature(record)==7,"and the personality follows it")
  record.nature=nil
  T.eq(Identity.nature(record),7,"which then decides")
end

-- ------- the towns an old save knows
local names={[11]="New Bark",[12]="Cherrygrove",[13]="Violet",[14]="Azalea",[16]="Goldenrod",[18]="Ecruteak"}
local order={11,12,13,14,16,18}
local function towns(changes)
  local p,known={map=64,flags={},taken={}},{}
  for key,value in pairs(changes) do p[key]=value end
  for id=0,41 do if Profile.visited(p,id) then known[#known+1]=names[id] or id end end
  return table.concat(known," ")
end
local function upTo(n)
  local list={}
  for i=1,n do list[i]=names[order[i]] end
  return table.concat(list," ")
end
T.eq(towns({}),upTo(1),"a new game knows New Bark")
T.eq(towns({map=33}),upTo(1),"and so does Route 29")
T.eq(towns({taken={["34:3"]=true}}),upTo(2),"an item from Route 30 was beyond Cherrygrove")
T.eq(towns({badgeSet={["0"]=true}}),upTo(3),"the Zephyr Badge")
T.eq(towns({spawn=28}),upTo(3),"the Center on Route 32")
T.eq(towns({ropeExit={map=74,x=1,z=1}}),upTo(4),"Slowpoke Well")
T.eq(towns({map=76,badgeSet={["0"]=true,["1"]=true}}),upTo(5),"Goldenrod's streets")
T.eq(towns({spawn=8}),upTo(6),"Ecruteak's Center")
T.eq(towns({flags={[tostring(0x9B0+17)]=true}}),"New Bark 17","a flag counts for itself")
T.eq(towns({flags={[tostring(0x9B0+17)]=false},map=9999}),upTo(1),"unless it is off")

-- ------- real saves
local saves=os.getenv(cart.version:upper().."_SAVES")
if saves then
  local done,count={},0
  local quote=require("src.core.HostShell").quote
  local pattern=quote("*/saves/"..cart.version.."/slot*.lua")
  for folder in saves:gmatch("[^:]+") do
    local paths=assert(io.popen('find '..quote(folder)..' -path '..pattern..' -not -path "*save-backup-*"'))
    for path in paths:lines() do
      local handle=assert(io.open(path,"rb"))
      local text=handle:read("*a")
      handle:close()
      if not done[text] then
        done[text],count=true,count+1
        local first=continued(text,path)
        if first then
          kept(text,first,path,true) -- an early one gets what it lacks
          for name in pairs(Encoder.decode(text)) do
            T.check(Profile.fields[name] or #name==1 or name=="map" or name=="engine" or name=="version"
              or name=="schema",name.." is listed: "..path)
          end
          local second=continued(first,path.." again")
          if second then kept(first,second,path.." again") end
        end
      end
    end
    paths:close()
  end
  print(count.." different saves continued twice")
  T.check(count>0,"there were saves to try")
end
love=original
T.finish()
