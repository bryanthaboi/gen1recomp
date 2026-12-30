local Species = require("src.core.game5.Species")
local Ids=require("src.mods.UnifiedIds")
local copy=require("src.mods.Merge").deepCopy
local Records={}
local banks={species=70,item=54,move=203}
local character=require("src.core.game5.Text").character
local male,female=character(0x246d),character(0x246e)

-- Resolve only the IDs actually seen by the player, using the same
-- English message banks as the cartridge's species, bag and move menus.
local names=setmetatable({},{__mode="k"})
function Records.lookup(game,kind,number)
  if not number or number==0 then return end
  local text=game.text
  local cache=names[text]
  if not cache then
    cache={species={},item={},move={}}
    names[text]=cache
  end
  local row=cache[kind][number]
  if not row then
    local name=text:get(banks[kind],number):gsub(male,"♂"):gsub(female,"♀")
    row={name=name,id=Ids.spell(name)}
    cache[kind][number]=row
  end
  local words=text.cart and text.cart.words and text.cart.words[banks[kind]]
  return row.id,words and words[number] or row.name
end

local statuses={"PAR","SLP","FRZ","BRN","PSN","TOX"}
local codes={paralyze=1,sleep=2,freeze=3,burn=4,poison=5,toxic=6}
local limits={species=649,item=626,move=559}

function Records.name(game,kind,number)
  if number<1 or number>limits[kind] and not (kind=="species" and Species.added(number)) then return end
  return (Records.lookup(game,kind,number))
end

local numbers=setmetatable({},{__mode="k"})
function Records.number(game,kind,id)
  local cache=numbers[game.text]
  if not cache then cache={}; numbers[game.text]=cache end
  if not cache[kind] then
    cache[kind]={}
    for number=1,limits[kind] do
      local name=Records.name(game,kind,number)
      if name and not cache[kind][name] then cache[kind][name]=number end
    end
  end
  return cache[kind][id]
end

-- The ID of a species that a mod added, or takes it back without one.
function Records.set(game,number,id)
  local old=Records.name(game,"species",number)
  Records.number(game,"species","")
  local cache=numbers[game.text].species
  if old and cache[old]==number then cache[old]=nil end
  names[game.text].species[number]=id and {name=game.text:get(banks.species,number),id=id} or nil
  if id then cache[id]=number end
end

local function member(game,m)
  local species,name=Records.lookup(game,"species",m.id)
  local data=game.battle.data
  local moves={}
  for i,move in ipairs(m.moves) do
    moves[i]={id=Records.lookup(game,"move",move.id),pp=move.pp,maxPp=game.battle:move(move.id).pp,ppUps=0}
  end
  local special=data:stat(m,5)
  return {species=species,name=m.nickname or name,nickname=m.nickname,
    item=Records.lookup(game,"item",m.item),level=m.level,
    hp=m.hp,maxHp=m.maxHp,status=statuses[m.status],isEgg=m.isEgg==true or m.egg==true,moves=moves,
    shiny=m.shiny==true,
    stats={hp=m.maxHp,attack=data:stat(m,2),defense=data:stat(m,3),speed=data:stat(m,4),
      special=special,specialAttack=special,specialDefense=data:stat(m,6)}}
end

function Records.read(game,m)
  local out=member(game,m)
  out.native=copy(m)
  return out
end

local function learn(data,rows)
  local moves={}
  for i,row in ipairs(rows) do
    local pp=data:move(row.id).pp
    if row.ups>0 then error("Black and White keep no PP Ups",0) end
    if row.maxPp and row.maxPp~=pp then error("maxPp follows the move",0) end
    if row.pp and row.pp>pp then error("invalid move PP",0) end
    moves[i]={id=row.id,pp=row.pp or pp}
  end
  return moves
end

function Records.write(game,m,wanted)
  local data=game.battle.data
  if wanted.species or wanted.level then
    local full=m.hp==m.maxHp
    if wanted.species then
      m.id,m.form,m.ability=wanted.species,nil,nil
      local ratio=data:personal(m.id).genderRatio or 0
      if ratio==255 then m.gender=nil
      elseif ratio==254 or ratio==0 then m.gender=ratio==254 and 1 or 0
      elseif m.gender==nil then m.gender=0 end
    end
    m.level=wanted.level or m.level
    m.exp=data:personal(m.id,m.form).exp[m.level]
    m.maxHp=data:stat(m,1)
    m.hp=full and m.maxHp or math.min(m.hp,m.maxHp)
  end
  if wanted.item~=nil then m.item=wanted.item or nil end
  if wanted.nickname then m.nickname=wanted.nickname~="" and wanted.nickname or nil end
  if wanted.moves then m.moves=learn(data,wanted.moves) end
  if wanted.status~=nil then
    m.status=codes[wanted.status]
    m.sleepTurns=m.status==2 and 2 or nil
  end
  if wanted.hp then
    if wanted.hp>m.maxHp then error("hp exceeds maxHp",0) end
    m.hp=wanted.hp
  end
end

local types=require("src.mods.UnifiedBattle").TYPES
Records.categories={[0]="status","physical","special"}
Records.moveFields={type="kind",category="category",power="power",accuracy="accuracy",
  priority="priority",pp="pp"}
Records.types={}
for i,name in pairs(types) do if i~=9 then Records.types[i>9 and i-1 or i]=name end end

Records.evolutions={
  "EVO_FRIENDSHIP", "EVO_FRIENDSHIP_DAY", "EVO_FRIENDSHIP_NIGHT", "EVO_LEVEL",
  "EVO_TRADE", "EVO_TRADE_ITEM", "EVO_TRADE_SPECIES", "EVO_STONE",
  "EVO_LEVEL_ATK_GT_DEF", "EVO_LEVEL_ATK_EQ_DEF", "EVO_LEVEL_ATK_LT_DEF",
  "EVO_LEVEL_PID_LO", "EVO_LEVEL_PID_HI", "EVO_LEVEL_NINJASK", "EVO_LEVEL_SHEDINJA",
  "EVO_BEAUTY", "EVO_STONE_MALE", "EVO_STONE_FEMALE", "EVO_ITEM_DAY", "EVO_ITEM_NIGHT",
  "EVO_HAS_MOVE", "EVO_OTHER_PARTY_MON", "EVO_LEVEL_MALE", "EVO_LEVEL_FEMALE",
  "EVO_CORONET", "EVO_ETERNA", "EVO_ROUTE217" }
Records.evolutionItems={EVO_TRADE_ITEM=true, EVO_STONE=true, EVO_STONE_MALE=true,
  EVO_STONE_FEMALE=true, EVO_ITEM_DAY=true, EVO_ITEM_NIGHT=true}

function Records.species(game,number,form)
  local row=game.battle.data:personal(number,form)
  local base=row.base
  local id,name=Records.lookup(game,"species",number)
  return {id=id,num=number,name=name,
    types={Records.types[row.kind],row.secondary~=row.kind and Records.types[row.secondary] or nil},
    baseStats={hp=base[1],attack=base[2],defense=base[3],speed=base[4],
      specialAttack=base[5],specialDefense=base[6]},
    catchRate=row.catch,baseExp=row.yield}
end

function Records.place(game,mon)
  local b=game.battle
  local function slot(list,active,odd)
    for i,member in ipairs(list and #list>0 and list or {active}) do
      if member==mon then return 2*((b.lanes and b.lanes[mon] or i)-1)+odd end
    end
  end
  local function index(team)
    for i,member in ipairs(team or {}) do if member==mon then return i end end
  end
  local own=slot(b.allies,b.hero,0)
  if own then return own,index(b.p and b.p.party) end
  local other=slot(b.enemies,b.foe,1)
  if other then return other,index(b.foes) end
end

function Records.create(game,species,level)
  return game.battle.data:mon(species,level,15)
end

function Records.status(mon) return statuses[mon.status] end
Records.member=member

function Records.party(game)
  local p=require("src.core.game5.Lifecycle").adventure(game)
  if not p then return nil,"no adventure is open" end
  if type(p.party)~="table" or #p.party>6 then return nil,"party unavailable" end
  local result={}
  for i=1,#p.party do
    local ok,row=pcall(member,game,p.party[i])
    if not ok then return nil,"party unavailable" end
    result[i]=row
  end
  return result
end

return Records
