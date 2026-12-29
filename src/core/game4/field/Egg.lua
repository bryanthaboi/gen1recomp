-- Eggs the player carries, after get_egg.c HandleDaycareStep and
-- hatch_egg_task.c. An Egg is an ordinary party or Box record with egg=true
-- and eggCycles, the cycles it still needs. p.eggSteps counts the steps of
-- the cycle in progress and is shared by every Egg in the party.
local Records = require("src.core.game4.Records")
local DSHooks = require("src.mods.DSHooks")
local Identity = require("src.core.game4.Identity")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Memo = require("src.core.game4.summary.Memo")
local Seen = require("src.core.game4.dex.Seen")
local Shiny = require("src.core.game4.battle.Shiny")
local Egg = {}

local togepi, extrasensory = 175, 326
local mrPokemon, gifts = 2013, 2000 -- met locations of gift Eggs
local manaphy, ranger = 490, 3001 -- and that of a Pokémon Ranger game
local magmaArmor, flameBody = 40, 49
local elmFlag = "2435" -- FLAG_SYS_HATCHED_TOGEPI_EGG

-- sEggCycleSpecialDates, month*100+day. Cycles are 230 steps on these days.
-- The first entry was meant for New Year's Day but is 12 January.
local holidays = {}
for _,day in ipairs({112,214,303,401,501,611,707,821,907,928,1031,1121,1214,1224,1225}) do
  holidays[day]=true
end

local function byte(n)
  return type(n)=="number" and n%1==0 and n>=0 and n<=255
end

local function personal(cart,species,at)
  return cart:member("a/0/0/2",species):byte(at+1)
end

-- Personality decides the gender, as for every other Pokémon.
local function personality(cart,record)
  if not record.pid then
    local id=Identity.new(cart,record.species)
    record.pid,record.ivs=id.pid,record.ivs or id.ivs
  end
  local ratio=personal(cart,record.species,16)
  record.gender=ratio==255 and 2 or (ratio==254 or record.pid%256<ratio) and 1 or 0
end

local function fromMrPokemon(cart,record)
  record.gift,record.eggLocation="togepi",mrPokemon
  if record.species~=togepi then return end
  local moves=record.moves or Rules.learnset(cart,togepi,1)
  for _,id in ipairs(moves) do if id==extrasensory then return end end
  moves[math.min(4,#moves+1)]=extrasensory
  record.moves=moves
end

-- Saves from before hatching have Eggs with a species and nothing else. The
-- only Togepi Egg they can hold is Mr. Pokémon's.
function Egg.prepare(cart,p)
  if not byte(p.eggSteps) then p.eggSteps=0 end
  for _,records in ipairs({p.party or {},p.box or {}}) do
    for _,record in ipairs(records) do
      if record.egg and not byte(record.eggCycles) then
        record.eggCycles=personal(cart,record.species,17)
        if not record.pid then
          personality(cart,record)
          if record.species==togepi then fromMrPokemon(cart,record) end
        end
      end
    end
  end
end

-- Puts an Egg in the party, or returns nil when there is no room. Only the
-- species is needed. Anything else already set is kept, so the Day Care can
-- decide the pid, ivs, moves and form. 2000 is the Day-Care Couple.
function Egg.receive(cart,p,record)
  if #p.party>=6 then return end
  record.egg,record.level,record.ball=true,1,4
  record.eggLocation=record.eggLocation or gifts
  record.eggCycles=personal(cart,record.species,17)
  Memo.egg(record)
  personality(cart,record)
  p.party[#p.party+1]=record
  Roster.prepare(cart,p)
  return record
end

-- place is the script's index into the gift locations.
function Egg.make(cart,p,species,gift,place)
  if #p.party>=6 then return end
  species=DSHooks.gift(DSHooks.owner(p),{species=species,level=1,isEgg=true}).species
  local record={species=species,eggLocation=gifts+(place or 0)}
  if gift=="togepi" then fromMrPokemon(cart,record) end
  return Egg.receive(cart,p,record)
end

function Egg.give(cart,p,species,gift,place)
  local egg=Egg.make(cart,p,species,gift,place)
  DSHooks.eggCreated(p,egg)
  return egg
end

local function warmth(cart,p)
  for _,record in ipairs(p.party) do
    if not record.egg then
      local ability=record.ability or personal(cart,record.species,22)
      if ability==magmaArmor or ability==flameBody then return 2 end
    end
  end
  return 1
end

-- One completed step. True when an Egg hatches. An Egg hatches at the end of
-- the cycle after its count reaches zero and stays at zero until it does, so
-- one that couldn't hatch comes due again a cycle later.
local function limit(date)
  date=date or os.date("*t")
  return holidays[date.month*100+date.day] and 230 or 255
end

function Egg.left(cart,p,record,date)
  local cycle=limit(date)
  local now=p.eggSteps or 0
  local first=now<cycle and cycle-now or 256+cycle-now
  return first+math.ceil(record.eggCycles/warmth(cart,p))*cycle
end

function Egg.step(cart,p,date)
  p.eggSteps=((p.eggSteps or 0)+1)%256
  if p.eggSteps~=limit(date) then return false end
  p.eggSteps=0
  local cycles=warmth(cart,p)
  for _,record in ipairs(p.party) do
    if record.egg then
      if record.eggCycles==0 then return true end
      record.eggCycles=record.eggCycles-(record.eggCycles>=cycles and cycles or 1)
    end
  end
  return false
end

function Egg.due(p)
  for i,record in ipairs(p.party) do
    if record.egg and record.eggCycles==0 then return record,i end
  end
end

-- HatchEggMon and the trainer memo: a level 1 Pokémon in a Poké Ball with
-- the Egg's personality and moves. The species joins the Pokédex. A Manaphy
-- from a Pokémon Ranger game is never shiny: its personality rolls on.
function Egg.open(cart,p,record)
  while record.species==manaphy and record.eggLocation==ranger and Shiny.native(p,record) do
    local high,low=math.floor(record.pid/65536),record.pid%65536
    record.pid=(high*1812433253%65536*65536+low*1812433253+1)%4294967296
  end
  record.egg,record.eggCycles=nil,nil
  record.level,record.ball,record.friendship=1,4,120
  record.hp,record.status,record.sleep,record.experience=nil,nil,nil,nil
  Memo.met(p,record)
  record.metLevel=0
  if record.gift=="togepi" then p.flags[elmFlag]=true end
  Roster.prepare(cart,p)
  Seen.catch(p,record)
end

-- Returns the screen that shows the first due Egg hatching, or nil.
function Egg.hatch(game,done)
  local record=Egg.due(game.player)
  if not record then return end
  Records.add(game.player,12) -- src/field/field_control.c:754
  Records.score(game.player,15)
  return require("src.core.game4.field.Hatch").new(game,record,done)
end

return Egg
