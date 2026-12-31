local ItemList = require("src.core.game4.ItemList")
local MoveList = require("src.core.game4.MoveList")
local Actors = require("src.core.game4.Actors")
local Cart = require("src.import.gen4.Cart")
local Maps = require("src.core.game4.Maps")
local Rng = require("src.core.game4.Rng")
local SaveData = require("src.core.SaveData")
local SaveSerializer = require("src.core.SaveSerializer")
local Species = require("src.core.game4.Species")
local Travel = require("src.core.game4.field.Travel")
local Profile = {}

function Profile.new(sprite, name, version)
  return {engine="game4", version=Cart.normalizeVersion(version), schema=1, map=64, x=6, z=6,
    dir="down", wins=0, sprite=sprite, name=name, trainerId=math.random(0,65535), secretId=Rng.random(0,65535),
    friendName=sprite == Actors.male and "Lyra" or "Ethan", started=os.date("%b %d, %Y")}
end

local function integer(x,min,max)
  return type(x)=="number" and x%1==0 and x>=min and x<=max
end

local function finite(x) return type(x)=="number" and x>-math.huge and x<math.huge end

-- What a record needs in the party, a Box or the Day Care.
local function known(mon)
  if type(mon)~="table" or not Species.known(mon.species) or not integer(mon.level,1,100)
      or type(mon.moves)~="table"
      or mon.experience~=nil and type(mon.experience)~="number" then return false end
  for _,id in ipairs(mon.moves) do if not MoveList.known(id) then return false end end
  return true
end

-- ------- the fields of a save

local function whole(min,max) return function(v) return integer(v,min,max) end end
local function pictured(v) return v==0 or Species.known(v) end
local function typed(kind) return function(v) return type(v)==kind end end

-- Up to max values without a gap.
local function list(max,item)
  return function(v)
    if type(v)~="table" or #v>max then return false end
    local count=0
    for _ in pairs(v) do count=count+1 end
    if count~=#v then return false end
    for _,entry in ipairs(v) do if not item(entry) then return false end end
    return true
  end
end

-- Values under a number written as text, as flags and items are.
local function keyed(min,max,item)
  return function(v)
    if type(v)~="table" then return false end
    for key,entry in pairs(v) do
      local id=type(key)=="string" and tonumber(key)
      if not id or tostring(id)~=key or not integer(id,min,max) or not item(entry) then return false end
    end
    return true
  end
end

-- By species. A mod's stay when the mod is off.
local function bySpecies(item)
  local own,added=keyed(1,Species.LAST,item),keyed(Species.FIRST,Species.MAX,item)
  return function(v)
    if type(v)~="table" then return false end
    for key,entry in pairs(v) do
      local one={[key]=entry}
      if not own(one) and not added(one) then return false end
    end
    return true
  end
end

-- A record with named members. Members this version doesn't know are fine.
local function shape(needed,others)
  return function(v)
    if type(v)~="table" then return false end
    for key,check in pairs(needed) do if not check(v[key]) then return false end end
    for key,check in pairs(others or {}) do
      if v[key]~=nil and not check(v[key]) then return false end
    end
    return true
  end
end

local text,natural=typed("string"),whole(0,4294967295)

local function records(max)
  return function(v)
    if type(v)~="table" or #v>max then return false end
    for _,mon in ipairs(v) do
      if not known(mon) or not integer(mon.hp,0,1000) or type(mon.pp)~="table" then return false end
    end
    return true
  end
end

local function caught(mon) return records(1)({mon}) end

local function boarders(v)
  if type(v)~="table" then return false end
  if v.mons==nil then return true end
  if type(v.mons)~="table" or #v.mons>2 then return false end
  for _,mon in ipairs(v.mons) do
    if not known(mon) or mon.egg or #mon.moves>4 then return false end
  end
  return true
end

-- p.level and so on repeat the starter's record.
local function starter(v,p)
  if not v then return true end
  if v~=152 and v~=155 and v~=158 then return false end
  if not integer(p.level,1,100) or not integer(p.experience,0,2000000)
      or not integer(p.maxHp,1,1000) or not integer(p.hp,0,p.maxHp)
      or type(p.pp)~="table" then return false end
  for _,left in pairs(p.pp) do if not integer(left,0,64) then return false end end
  return true
end

local directions={up=true,down=true,left=true,right=true}

-- What a save holds, by name:
--   default  what an absent value stands for. Profile.get answers with it.
--   valid    whether a value can be used. Without it the value is only looked
--            at where it is used, by code that copes with anything.
--   always   every save has it, so prepare fills it in.
--   strict   a bad value refuses the save, because replacing it would lose
--            progress. Any other bad value is put aside and the game goes on.
--   needed   strict, and it can't be absent either.
--   kind     the type a mod has to keep. must is the same in words.
-- The place, engine, version and schema are the first questions of refusal.
-- A name that isn't listed is kept as it is: a later version may know it.
local fields={
  -- the player
  dir={needed=true,valid=function(v) return directions[v]==true end},
  sprite={needed=true,kind="number",valid=function(v) return v==Actors.male or v==Actors.female end},
  name={needed=true,kind="string",valid=text},
  wins={needed=true,kind="number",valid=whole(0,2147483647)},
  starter={strict=true,valid=starter},
  -- Later field versions store flags in a way this one can't know about.
  fieldVersion={strict=true,valid=whole(1,2)},
  party={always=true,strict=true,default={},valid=records(6)},
  box={always=true,strict=true,default={},valid=records(540)},
  daycare={strict=true,valid=boarders},
  money={always=true,default=3000,valid=whole(0,999999)},
  savings={default=0,valid=whole(0,999999)},
  badges={always=true,default=0,valid=whole(0,16)},
  trainerId={always=true,default=0,valid=whole(0,65535)},
  secretId={valid=whole(0,65535)},
  started={always=true,default="--",valid=text},
  playtime={always=true,default=0,valid=function(v) return type(v)=="number" and v>=0 end},
  settings={always=true,default={},valid=typed("table")},
  clock={valid=whole(0,2^52)},
  friendshipSteps={valid=whole(0,127)},
  poisonSteps={valid=whole(0,3)},
  repel={valid=whole(0,250)},
  flute={valid=whole(1,2)}, -- the Black or the White one
  y={kind="number",valid=finite},
  ropeExit={valid=shape({map=whole(0,65535),x=whole(0,65535),z=whole(0,65535)})},
  -- Kurt holds one kind of Apricorn.
  kurt={valid=shape({apricorn=whole(0,6),quantity=whole(1,99)})},
  phoneOrder={valid=typed("table")},
  accessories={default={},valid=typed("table")},
  apricorns={default={},valid=typed("table")},
  trees={default={},valid=typed("table")},
  -- The day of the drawing, once the clock has been set back.
  lottery={valid=text},
  radioX={valid=finite},
  radioY={valid=finite},

  -- Where warps to 4095 lead: {map,warp,x,z,dir}. warp counts from zero.
  dynamicWarp={valid=shape({map=whole(0,65535),warp=whole(0,65535)},{x=whole(0,65535),z=whole(0,65535),
      dir=function(v) return directions[v]==true or integer(v,0,3) end}),
    must="must have a map and a warp number"},
  -- The oldest team first. total also counts those that made room.
  hallOfFame={default={total=0,teams={}},valid=shape({total=whole(0,9999),
      teams=list(30,shape({mons=list(6,shape({species=Species.known,level=whole(1,100)},
        {form=whole(0,31),pid=natural,otId=whole(0,65535),otSecret=whole(0,65535),nickname=text,ot=text,
          moves=list(4,MoveList.stored)}))},{date=text}))}),
    must="must hold a total and up to 30 teams"},
  -- By species, in the order they were first seen. Genders as in Identity.
  seenGenders={default={},valid=bySpecies(list(2,whole(0,1))),must="must list 0 and 1 by species"},
  seenForms={default={},valid=bySpecies(list(28,whole(0,31))),must="must list forms by species"},
  -- Flags of the foreign languages in which each species was caught, and the
  -- personality of the first Spinda met.
  dexLanguages={default={},valid=bySpecies(list(5,whole(0,5))),must="must list languages by species"},
  -- What Chatot was taught to say, see Chatot.lua.
  chatot={valid=function(v) return require("src.core.game4.Chatot").valid(v) end,must="must be 1000 bytes in hexadecimal"},
  spinda={valid=whole(0,4294967295),must="must be a personality"},
  caughtForms={default={},valid=bySpecies(list(28,whole(0,31))),must="must list forms by species"},
  -- The items of the Bag in the player's order. See Inventory.list.
  bagOrder={valid=list(600,ItemList.stored),must="must be a list of items"},
  registered={default={},valid=list(2,ItemList.stored),must="must be a list of up to 2 items"},
  coins={default=0,valid=whole(0,50000),must="must be 0 to 50000"},
  -- GAME_STAT_* by number.
  records={default={},valid=keyed(0,148,whole(0,999999999)),must="must be counts by number"},
  -- kind is 0 to 11 for items 137 to 148. A message is a bank, 0 to 4, its
  -- number and the words that go into it.
  mailbox={default={},valid=list(20,shape({kind=whole(0,11)},{author=text,gender=whole(0,2),otId=whole(0,65535),
      icons=list(3,shape({species=pictured},{form=whole(0,31)})),
      messages=list(3,shape({bank=whole(0,4),number=whole(0,65535)},{words=list(2,whole(0,65535))}))})),
    must="must be a list of up to 20 letters"},
  -- Sayings that people taught the player to use in letters, from 0.
  sayings={default={},valid=list(32,whole(0,31)),must="must be a list of up to 32 sayings"},
  -- pots by number, 1 to 4. time is when they were last looked at.
  berryPots={default={pots={}},valid=shape({pots=keyed(1,4,shape({berry=whole(1,64)},{stage=whole(0,5),
      minutes=natural,drain=natural,yield=natural,regrown=natural,water=whole(0,100),health=whole(0,5),
      mulch=whole(0,4)}))},{time=whole(0,2^52)}),
    must="must hold up to 4 pots"},
  safari={default={},valid=shape({},{balls=whole(0,30),steps=natural,active=whole(1,2),
      levels=keyed(0,11,whole(0,255)),unlock=whole(0,4),told=natural,passed=whole(0,255),
      sets=list(2,list(6,shape({area=whole(0,11)},{objects=list(30,shape({id=whole(0,23),
        x=whole(0,255),y=whole(0,255),z=whole(0,255)}))})))}),
    must="is not a Safari Zone"},
  -- The bins of the switches, counted from zero, and how many gates are off.
  vermilionGym={valid=shape({first=whole(0,14),second=whole(0,14),open=whole(0,2)}),must="must hold two bins and 0 to 2 gates"},
  -- See Calls.memory and Swarm.lua.
  phone={default={},valid=shape({},{seeking=keyed(0,74,typed("boolean")),gifts=keyed(0,74,whole(1,65535)),
      recent=keyed(0,2,list(4,whole(0,74))),areas=list(12,whole(0,11)),
      kenji=shape({},{wait=whole(0,65535),active=typed("boolean"),day=text}),
      mom=shape({},{given=keyed(0,8,typed("boolean")),queue=list(5,list(2,whole(1,65535)))})}),
    must="is not what the phone remembers"},
  swarm={default={},valid=shape({},{on=typed("boolean"),seed=natural,day=text}),must="is not an outbreak"},
  -- What a photo was taken of. It is drawn again each time. state is 0 to 3:
  -- on foot, on the Bicycle, on the water, in the costume. Species 0 is an Egg.
  photos={default={},valid=list(36,shape({map=whole(0,65535),x=whole(0,65535),z=whole(0,65535)},
      {icon=whole(0,9),subject=whole(0,65535),hide=list(2,whole(0,65535)),state=whole(0,3),nick=text,
      year=whole(1970,9999),month=whole(1,12),day=whole(1,31),hour=whole(0,23),min=whole(0,59),
      mons=list(6,shape({species=pictured},{form=whole(0,31),shiny=typed("boolean"),gender=whole(0,2)}))})),
    must="must be a list of up to 36 photos"},
  -- owned counts each seal. A capsule, 1 to 12, has up to 8 with their places.
  seals={default={owned={},capsules={}},valid=shape({owned=keyed(1,80,whole(1,99)),
      capsules=keyed(1,12,list(8,shape({id=whole(1,80),x=whole(0,255),y=whole(0,255)})))}),
    must="must hold owned seals and capsules"},
  -- The accessories themselves are in p.accessories.
  fashion={default={backdrops={},pictures={}},valid=shape({backdrops=list(18,whole(0,17)),
      pictures=keyed(1,11,typed("table"))}),
    must="must hold backdrops and pictures"},
  -- The signature on the Trainer Card, a bit for each of its dots, and when
  -- the player first entered the Hall of Fame.
  signature={valid=function(v) return type(v)=="string" and #v==3072 and not v:find("[^0-9a-f]") end,
    must="must be 3072 digits"},
  debut={valid=function(v) return type(v)=="string" and v:match("^%d+%-%d%d%-%d%d %d%d:%d%d$")~=nil end,
    must="must be a date and a time"},
  -- The card the Pokégear was last closed with: settings, radio, map or phone.
  gearCard={default=3,valid=whole(0,3),must="must be 0 to 3"},
  -- The Pokégear's background, and what is written on its map by the numbers
  -- of the places.
  gearSkin={default=0,valid=whole(0,5),must="must be 0 to 5"},
  mapMarks={default={},valid=keyed(0,65535,shape({icons=keyed(1,4,whole(0,7)),words=keyed(1,4,whole(0,65534))})),
    must="must be marks and words by place"},
  -- What event Ribbons say, by Ribbons.event.
  eventRibbons={default={},valid=keyed(0,13,whole(0,255)),must="must be numbers to 255 by Ribbon"},
  -- The Apriblender, see Aprijuice.lua.
  aprijuice={default={servings=0,queue={},since=0,aged=0,progress=0,news=0,mildness=0,flavors={0,0,0,0,0}},
    valid=function(v) return require("src.core.game4.Aprijuice").valid(v) end,must="must be what the Apriblender holds"},
  pokeathlon={default={points=0},valid=function(v) return require("src.core.game4.pokeathlon.Save").valid(v) end,
    must="must hold up to 99999 points and sound records"},
  -- See field/BugContest.lua. The rest of the party is in it meanwhile.
  contest={strict=true,kind="table",valid=shape({balls=whole(0,20),elapsed=whole(0,20),day=whole(0,6),
      slot=whole(1,6),held=records(5),opponents=list(5,shape({id=whole(0,9),species=Species.known,
        score=whole(0,65535)}))},{national=typed("boolean"),caught=caught,placement=whole(0,3),
      ranking=list(6,whole(0,5)),prize=whole(0,536),score=whole(0,65535)})},
  previousMap={valid=whole(0,65535)},
  nationalDex={valid=typed("boolean")},
  mapUnlock={default=0,valid=whole(0,255)},
  wallpapers={valid=keyed(0,7,typed("boolean"))},
  -- Of the 18 Boxes, where they are no longer as in the beginning: up to
  -- eight letters, and which of the 24 wallpapers.
  boxNames={valid=keyed(1,18,function(v)
    return type(v)=="string" and v:find("%S")~=nil and select(2,v:gsub("[^\128-\191]",""))<=8
  end),must="must name the Boxes 1 to 18 with up to 8 letters"},
  boxWallpapers={valid=keyed(1,18,whole(0,23)),must="must be 0 to 23 for the Boxes 1 to 18"},
  groups={valid=keyed(0,5,shape({name=text},{leader=text,gender=whole(0,2),id=whole(0,4294967295)}))},
  -- The Vs. Recorder: its colours and the saved Battle Video.
  recorder={default={scheme=0},valid=function(v) return require("src.core.game4.recorder.Save").valid(v) end,
    must="must be what the Vs. Recorder keeps"},
  -- frontier/Save.lua tells what the numbers stand for. Each place looks at
  -- the challenge that waits for itself.
  frontier={default={points=0},valid=shape({points=whole(0,9999)},{stats=keyed(0,143,whole(0,9999)),
      flags=keyed(0,35,typed("boolean")),rounds=keyed(0,6,whole(0,65534)),seed=whole(0,4294967295),
      species=typed("table"),challenge=typed("table"),
      wifi=function(v) return require("src.core.game4.frontier.Wifi").valid(v) end}),
    must="must hold 0 to 9999 points and records by number"},
  -- The Global Terminal: the Pokémon others hear about, the greeting before a
  -- wireless battle and the home on Geonet.
  favourite={valid=shape({species=pictured},{form=whole(0,255),egg=typed("boolean")})},
  greeting={valid=shape({bank=whole(0,4),number=whole(0,65535),words=list(2,whole(0,65535))})},
  geonet={valid=shape({country=whole(0,255),region=whole(0,255)})},
  globalTerminal={strict=true,kind="table",
    valid=function(v) return require("src.online.global.State").valid(v,caught) end},
  -- See MysteryGift.lua: what ever came, and the slots of the Wonder Cards and
  -- of what the deliveryman has.
  mysteryGift={default={received={},cards={},gifts={}},valid=shape({received=keyed(0,2047,typed("boolean")),
      cards=keyed(1,3,shape({id=whole(0,2047)},{date=text,gift=typed("table")})),
      gifts=keyed(1,8,shape({id=whole(0,2047)},{card=whole(1,3),gift=typed("table")}))}),
    must="must hold what was received, up to 3 cards and up to 8 gifts"},

  -- Sayings that people taught the player to use in letters, from 0.

  -- Values that had to be left out: see aside.
  setAside={kind="table",valid=typed("table")},
}
for _,name in ipairs({"vars","flags","inventory","taken","trainers","contacts","seen","caught"}) do
  fields[name]={always=true,strict=true,default={},kind="table",valid=typed("table")}
end
for _,name in ipairs({"meta","badgeSet","roamers"}) do
  fields[name]={strict=true,kind="table",valid=typed("table")}
end
-- Travel, Egg, Roster and the Gyms look after the first of these themselves.
-- The rest only say whether something was given or done, or are plain text.
for _,name in ipairs({"travel","song","bikeSteps","eggSteps","calls","activeBox","azaleaGym","ecruteakGym",
    "blackthornGym","recalled",
    "level","experience","maxHp","hp","pp","actors","options","modData","liftUp","run","spawn","day",
    "friendName","rivalName","avatar","avatarClass","eggReturned","towerCleared","delivered","escapeRope",
    "bag","trainerCard","canSave","optionsButton","dex","gear","mapCard","radioCard","shoes","saveMoney"}) do
  fields[name]={}
end
Profile.fields=fields

local function copy(value)
  if type(value)~="table" then return value end
  local out={}
  for key,inner in pairs(value) do out[key]=copy(inner) end
  return out
end

-- A field's value, or what its absence stands for. Asking for a table puts it
-- in the save, so that what is added to it stays.
function Profile.get(p,name)
  if p[name]==nil then
    local default=fields[name].default
    if type(default)~="table" then return default end
    p[name]=copy(default)
  end
  return p[name]
end

local function readable(p)
  for name,field in pairs(fields) do
    local value=p[name]
    if value==nil then
      if field.needed then return false end
    elseif (field.needed or field.strict) and not field.valid(value,p) then return false end
  end
  return true
end

-- prepare drops what it can't use. A save that is opened keeps it here, and
-- gets it back from a version that can use it.
local function aside(p)
  local kept=type(p.setAside)=="table" and p.setAside or {}
  for name,value in pairs(kept) do
    local field=fields[name]
    if p[name]==nil and field and field.valid and field.valid(value,p) then p[name],kept[name]=value,nil end
  end
  for name,field in pairs(fields) do
    local value=p[name]
    if value~=nil and field.valid and not field.valid(value,p) then kept[name]=value end
  end
  p.setAside=next(kept)~=nil and kept or nil
end

-- Why a save can't be continued, or nil when it can. A map without its data
-- counts as a missing place.
function Profile.refusal(world, p, expectedVersion)
  if type(p)~="table" then return "unreadable" end
  local version=Cart.normalizeVersion(expectedVersion or world.cart and world.cart.version)
  if p.engine~="game4" or p.version~=version or p.schema~=1 then return "content" end
  -- prepare drops a height that isn't a number, like other small values.
  -- Someone who saved on the water stands on it again.
  -- That can be the bed of a lake that has drained.
  local before=world.player
  world.player=p
  if world.reshape then pcall(world.reshape,world,"saved") end
  local ok,free=pcall(world.canStand,world,p.map,p.x,p.z,p.liftUp,
    {y=finite(p.y) and p.y or nil,travel=p.travel=="surf" and "surf" or nil})
  world.player=before
  if not ok or not free then return "place" end
  if not readable(p) then return "content" end
end

function Profile.valid(world, p, expectedVersion)
  return Profile.refusal(world,p,expectedVersion)==nil
end

-- Finds the save that SaveData.load would pick, without its repairs: those
-- write to the slot. Returns whether the slot has any files, then the save and
-- the contents of a main file that had to be passed over for it.
local function peek(main)
  local fs=SaveData.persistenceFs()
  local occupied,damaged=false,nil
  for _,name in ipairs({main,main..".tmp",main..".bak"}) do
    if fs.getInfo(name) then
      occupied=true
      local ok,body=pcall(fs.read,name)
      -- A file that can't be read now may be fine later, so don't pass it
      -- over for an older copy.
      if not ok or type(body)~="string" then return true end
      local save=SaveSerializer.decode(body)
      if save then return true,save,damaged end
      if name==main and body~="" then damaged=body end
    end
  end
  return occupied
end

-- Recovery writes over the main file. It may be damaged, or come from a
-- version with another format, so its contents get a file of their own.
local function setAside(main, body)
  local fs=SaveData.persistenceFs()
  for i=1,100 do
    local name=main..".damaged"..(i>1 and i or "")
    if not fs.getInfo(name) then return fs.write(name,body) and fs.read(name)==body end
    if fs.read(name)==body then return true end
  end
end

-- What a Pokémon has of a mod that is off: its moves, and what it holds.
local function strip(mon,items)
  MoveList.drop(mon)
  if type(mon)=="table" and ItemList.lost(mon.item) then
    items[#items+1]={id=mon.item,count=1,from="item"}
    mon.item=nil
    if mon.species==493 then mon.form=nil end -- Arceus, whose form is its plate's
  end
end

-- Who takes part in the Bug-Catching Contest or is at the Global Terminal.
local function away(p,items)
  local contest,terminal=p.contest,p.globalTerminal
  if type(contest)=="table" then
    for _,mon in ipairs(type(contest.held)=="table" and contest.held or {}) do strip(mon,items) end
    strip(contest.caught,items)
  end
  for _,slot in ipairs({"gts","talk"}) do
    local held=type(terminal)=="table" and terminal[slot]
    if type(held)=="table" then strip(held.mon,items) end
  end
end

-- Items whose mod is off wait in orphaned.items, and those whose mod is back
-- return to the Bag.
local function stow(p,items)
  for i=#items,1,-1 do
    local row=items[i]
    if type(row)=="table" and ItemList.added(row.id) and require("src.core.game4.Inventory").add(p,row.id,row.count) then table.remove(items,i) end
  end
  for key,count in pairs(p.inventory) do
    local id=tonumber(key)
    if ItemList.lost(id) then
      items[#items+1]={id=id,count=count,from="inventory"}
      p.inventory[key]=nil
    end
  end
  for _,name in ipairs({"bagOrder","registered"}) do
    local list=p[name]
    for i=type(list)=="table" and #list or 0,1,-1 do if ItemList.lost(list[i]) then table.remove(list,i) end end
  end
end

-- As on the other games (SaveData.lua), Pokémon whose mod is off wait in
-- orphaned.mons and go to the Boxes once their species is back.
function Profile.reclaim(p)
  if type(p)~="table" or p.engine~="game4" then return end
  local items=type(p.orphaned)=="table" and type(p.orphaned.items)=="table" and p.orphaned.items or {}
  local waiting=type(p.orphaned)=="table" and type(p.orphaned.mons)=="table" and p.orphaned.mons or {}
  local out,starter={},false
  for _,records in ipairs({p.party or {},p.box or {},type(p.daycare)=="table" and p.daycare.mons or {}}) do
    for i=type(records)=="table" and #records or 0,1,-1 do
      local species=type(records[i])=="table" and records[i].species
      if integer(species,Species.FIRST,Species.MAX) and not Species.known(species) then
        out[#out+1]=table.remove(records,i)
      else
        if species and records[i].isStarter then starter=true end
        strip(records[i],items)
      end
    end
  end
  if type(p.inventory)=="table" then stow(p,items) end
  for _,mon in ipairs(waiting) do
    if type(mon)=="table" and Species.known(mon.species) then strip(mon,items) end
    if type(p.box)=="table" and #p.box<540 and known(mon) then
      mon.pcSlot=nil
      -- Another one was made for a party that was left empty.
      if starter then mon.isStarter=nil end
      p.box[#p.box+1]=mon
    else out[#out+1]=mon end
  end
  away(p,items)
  p.orphaned=(#out>0 or #items>0) and {mons=out,items=#items>0 and items or nil} or nil
end

local function settle(world, p)
  world:setPlayer(p)
  world:resetObjects(p.map)
  world:restore(p.map,p.actors)
end

-- Opens the active slot. Returns the save and where it was recovered from, or
-- nil and why an occupied slot was refused. Nothing is written until the save
-- has passed every check, including a trial run of rehearse on a spare copy.
function Profile.open(world, rehearse, version)
  local ver = Cart.normalizeVersion(version or world.cart and world.cart.version)
  local main=SaveData.saveFilename(ver)
  local occupied,spare,damaged=peek(main)
  local refused
  if occupied then
    Profile.reclaim(spare)
    local ran=type(spare)=="table" and pcall(settle,world,spare)
    refused=Profile.refusal(world,spare,ver)
    -- Continuing brings the starter's own record up to date, so look again.
    -- Otherwise the next save could be one that can't be opened.
    if not refused and not (ran and pcall(rehearse,spare) and readable(spare)) then refused="content" end
    if not refused and damaged then
      local ran,kept=pcall(setAside,main,damaged)
      if not (ran and kept) then refused="unreadable" end
    end
    if not refused then
      local ok,save,recovered=pcall(SaveData.load,ver)
      if ok and type(save)=="table" then
        save.options=nil
        Profile.reclaim(save)
        aside(save)
        settle(world,save)
        Profile.prepare(save)
        return save,recovered
      end
      refused="unreadable"
    end
  end
  world:setPlayer(nil)
  return nil,refused
end

-- The registered slots, and the one the next launch will open.
local live=SaveData.live
local slots=live.registry

-- Options that couldn't be written still name the slot used before. Correct
-- them after a save that worked, or the next launch won't open that save.
function Profile.keepSlot(version)
  local ver=Cart.normalizeVersion(version)
  local id,list,active=live.activeSlot(ver),slots(ver)
  if active==id then return end
  for _,listed in ipairs(list) do
    if listed==id then return live.setActiveSlot(ver,id) end
  end
end

-- Saves in a slot without any files, so that a new adventure can't land on a
-- refused save. The slot becomes the active one only once it holds the save:
-- whatever stops the game before that, the next launch opens the old slot.
function Profile.saveApart(p)
  local ver=Cart.normalizeVersion(p.version)
  local folder="saves/"..live.key(ver).."/"
  -- A slot's files can outlive its registration, so look before using it.
  for _=1,100 do
    local id=live.createSlot(ver)
    if not id then return false end
    SaveData.invalidateOptionsCache()
    local listed=slots(ver)
    -- Without its registration nobody would find the save again.
    if listed[#listed]~=id then return false end
    if not peek(folder..id..".lua") then
      p.meta=p.meta or SaveData.buildMeta()
      SaveData.stampCart(p.meta)
      local ran,ok=pcall(live.writeSlot,ver,id,p)
      if ran and ok then
        live.setActiveSlot(ver,id)
        pcall(SaveData.stampCartSlot)
        -- Mods look their stored data up by slot.
        if p.meta.playthroughId then pcall(live.slotPlaythroughId,ver,id,p) end
        return true
      end
      live.deleteSlot(ver,id)
      if not ran then error(ok,0) end
      return false
    end
  end
  return false
end

-- The next slot after the active one that has files, or nil.
function Profile.nextSlot(version)
  local ver=Cart.normalizeVersion(version)
  local folder="saves/"..live.key(ver).."/"
  local active,list,at=live.activeSlot(ver),slots(ver),0
  for i,id in ipairs(list) do if id==active then at=i end end
  for i=1,#list do
    local id=list[(at+i-1)%#list+1]
    if id~=active and peek(folder..tostring(id)..".lua") then return id end
  end
end

-- Badges are earned in any order, so the set decides what they unlock.
-- p.badges stays the count shown on the Trainer Card and used by Marts.
function Profile.hasBadge(p,id)
  return p.badgeSet~=nil and p.badgeSet[tostring(id)]==true
end

function Profile.giveBadge(p,id)
  if Profile.hasBadge(p,id) then return end
  p.badgeSet=p.badgeSet or {}
  p.badgeSet[tostring(id)]=true
  p.badges=p.badges+1
end

-- Fly's towns from New Bark to Ecruteak, in the order they are reached: the
-- numbers that spawn_warp.c gives them (the names in flypoints.h are shifted).
local towns={11,12,13,14,16,18}
-- How far along someone has come who has a Badge, was healed in a Center
-- (p.spawn), or has been to a place, by the header's section.
local byBadge={["0"]=3,["1"]=4,["2"]=5,["3"]=6}
local bySpawn={[2]=2,[3]=3,[28]=3,[4]=4,[6]=5,[8]=6}
local bySection={[127]=2,[178]=2,[179]=2,[128]=3,[204]=3,[180]=3,[210]=3,[181]=3,[184]=3,[129]=4,[211]=4,
  [214]=4,[182]=4,[131]=5,[208]=5,[183]=5,[207]=5,[185]=5,[133]=6,[206]=6}

-- Whether the player has been to one of Fly's towns, 0 to 41. A first visit
-- sets flag 0x9B0 plus the number. Saves from before that have no such flags,
-- but these towns can only be reached one after the other.
function Profile.visited(p,town)
  if p.flags[tostring(0x9B0+town)] then return true end
  local reached=1
  local function been(step) reached=math.max(reached,step or 1) end
  local function place(map) been(Maps[map] and bySection[Maps[map].section]) end
  for id,step in pairs(byBadge) do if Profile.hasBadge(p,id) then been(step) end end
  been(bySpawn[p.spawn])
  place(p.map)
  if p.ropeExit then place(p.ropeExit.map) end
  for key in pairs(p.taken) do place(tonumber(key:match("^%d+"))) end
  for step=1,reached do if towns[step]==town then return true end end
  return false
end

-- Whether the player is the original Trainer. Only traded Pokémon carry
-- the name and number of someone else.
function Profile.owns(p,record)
  return record.otId==nil or (record.otId==p.trainerId and record.ot==p.name)
end

function Profile.prepare(p)
  for name,field in pairs(fields) do
    local value=p[name]
    if field.strict or field.needed then
      -- Continue has refused these if they are bad, except in a mod's hands.
      if field.always and type(value)~="table" then p[name]=copy(field.default) end
    else
      if value~=nil and field.valid and not field.valid(value,p) then value=nil end
      if value==nil and field.always then value=copy(field.default) end
      p[name]=value
    end
  end
  -- Saves from before Azalea only counted the first Johto Badge.
  if type(p.badgeSet)~="table" then p.badgeSet=p.badges>0 and {["0"]=true} or {} end
  p.badges=0
  for i=0,15 do if Profile.hasBadge(p,i) then p.badges=p.badges+1 end end
  -- Calls are phone triggers still to come.
  local calls={}
  for i=0,12 do
    if type(p.calls)=="table" and p.calls[tostring(i)] then calls[tostring(i)]=1 end
  end
  p.calls=calls
  Travel.prepare(p)
  for i,max in ipairs({2,1,1,1,1,19}) do
    if not integer(p.settings[i],0,max) then p.settings[i] = i==1 and 1 or 0 end
  end
end

return Profile
