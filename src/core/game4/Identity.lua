-- Each Pokémon's personality number, and what follows from it. Nature is its
-- remainder by 25 and gender comes from the low byte (pokemon.c). Records from
-- older saves have none and are given one once, keeping what they do have.
local DSHooks = require("src.mods.DSHooks")
local Rng = require("src.core.game4.Rng")
local Identity = {}

-- src/pokemon.c:188
function Identity.word(random)
  local low=random(0,65535)
  return low+random(0,65535)*65536
end
local word=Identity.word

-- src/pokemon.c:229
function Identity.ivs(random)
  local ivs={}
  for word=0,1 do
    local roll=random(0,65535)
    for i=1,3 do ivs[word*3+i]=math.floor(roll/32^(i-1))%32 end
  end
  return ivs
end

-- 0 male, 1 female, 2 neither. The ratio is byte 16 of the personal data.
function Identity.gender(cart,species,pid)
  local ratio=cart:member("a/0/0/2",species):byte(17)
  if ratio==255 then return 2 end
  return (ratio==254 or pid%256<ratio) and 1 or 0
end

function Identity.decide(cart,species,pid,level)
  return DSHooks.gender(species,level,cart:member("a/0/0/2",species):byte(17),pid,Identity.gender(cart,species,pid))
end

-- ivs are HP, Attack, Defense, Speed, Special Attack and Special Defense.
function Identity.new(cart,species,random,pid)
  random=random or Rng.random
  pid=pid or word(random)
  return {pid=pid,gender=Identity.decide(cart,species,pid),ivs=Identity.ivs(random)}
end

local function valid(pid)
  return type(pid)=="number" and pid%1==0 and pid>=0 and pid<4294967296
end

-- What has been learned in battle for each stat, in the order of ivs. A record
-- without evs has none. record.counted has them as they were when its stats
-- were last worked out, if a battle changed them since (see Roster.recount).
function Identity.validEvs(evs)
  if type(evs)~="table" or #evs~=6 then return false end
  local total=0
  for i=1,6 do
    local ev=evs[i]
    if type(ev)~="number" or ev%1~=0 or ev<0 or ev>255 then return false end
    total=total+ev
  end
  return total<=510
end

-- 0 to 24. The follower also keeps it in record.nature, which decides the
-- personality of a record that has none.
function Identity.nature(record)
  return record.pid and record.pid%25 or record.nature or 0
end

local names={male=0,female=1,none=2}
function Identity.prepare(cart,record,random)
  random=random or math.random
  local ivs=record.ivs
  if ivs~=nil then
    local good=type(ivs)=="table" and #ivs==6
    for i=1,good and 6 or 0 do
      good=good and type(ivs[i])=="number" and ivs[i]%1==0 and ivs[i]>=0 and ivs[i]<=31
    end
    if not good then record.ivs=nil end
  end
  if record.evs~=nil and not Identity.validEvs(record.evs) then record.evs=nil end
  local nature=record.nature
  if nature~=nil and (type(nature)~="number" or nature%1~=0 or nature<0 or nature>24) then record.nature=nil end
  for _,key in ipairs({"cool","beauty","cute","smart","tough","sheen"}) do
    local value=record[key]
    if value~=nil and (type(value)~="number" or value%1~=0 or value<0 or value>255) then record[key]=nil end
  end
  local gender=names[record.gender] or record.gender
  if not valid(record.pid) then
    local pid
    -- A gender the species cannot have never matches, so stop looking.
    for _=1,2000 do
      pid=word(random)
      if record.nature then pid=pid-pid%25+record.nature end
      if pid<4294967296 and (gender==nil or Identity.gender(cart,record.species,pid)==gender) then break end
    end
    record.pid=pid%4294967296
    gender=nil
  end
  if gender~=0 and gender~=1 and gender~=2 then gender=Identity.decide(cart,record.species,record.pid,record.level) end
  record.gender=gender
end

return Identity
