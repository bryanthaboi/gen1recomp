-- Which Pokémon have the other colours. It follows from the personality number
-- and the number of the Trainer who caught it first (BoxMonIsShiny). Nothing
-- of it is saved, so a Pokémon stays as it is in the Box and after a trade.
local bit=require("bit")
local DSHooks=require("src.mods.DSHooks")
local Rng=require("src.core.game4.Rng")
local Runtime=require("src.mods.Runtime")
local bxor,band,bor=bit.bxor,bit.band,bit.bor
local floor=math.floor
local Shiny={}

local function halves(n) return floor(n/65536)%65536,n%65536 end

function Shiny.check(otId,pid)
  local a,b=halves(otId)
  local c,d=halves(pid)
  return bxor(bxor(a,b),bxor(c,d))<8
end

-- mon is a record or a Pokémon in battle. Someone else's has an otId. Those
-- of trainers never have the other colours, and their shiny says so.
function Shiny.native(player,mon)
  if not mon then return false end
  if mon.shiny~=nil then return mon.shiny end
  if not mon.pid then return false end
  if not mon.otId and player then return Shiny.check((player.secretId or 0)*65536+(player.trainerId or 0),mon.pid) end
  return Shiny.check((mon.otSecret or 0)*65536+(mon.otId or 0),mon.pid)
end

function Shiny.of(player,mon)
  local shiny=Shiny.native(player,mon)
  local game=DSHooks.owner(player)
  if not mon or mon.shiny~=nil or not mon.pid or not (DSHooks.live(game) and Runtime.wantsHook("shiny.roll")) then return shiny end
  local species=mon.species
  return Runtime.call("shiny.roll",function() return shiny end,{species=species,def={id=species},level=mon.level,
    personality=mon.pid,ivs=mon.ivs and {unpack(mon.ivs)},otId=mon.otId or player.trainerId,otSecretId=mon.otId and (mon.otSecret or 0) or player.secretId or 0}) and true or false
end

-- GenerateShinyPersonality: 0 to 7 in the lowest bits of both halves, and
-- above them bits that differ only where those of the Trainer's number do.
function Shiny.personality(otId,random)
  random=random or math.random
  local a,b=halves(otId)
  local differ=floor(bxor(a,b)/8)
  local low,high=random(0,7),random(0,7)
  for i=0,12 do
    local coin,value=random(0,1),2^(i+3)
    if band(differ,2^i)~=0 then
      if coin==1 then low=bor(low,value) else high=bor(high,value) end
    elseif coin==1 then low,high=bor(low,value),bor(high,value) end
  end
  return high*65536+low
end

-- What Identity.new gives, for a wild Pokémon that has to have the other
-- colours, or with plain for any other (generateWildShinyAndAddToParty and
-- generateWildMonAndAddToParty). Cute Charm in front looks for the other
-- gender 2 times in 3, and Synchronize for its own nature every second time.
-- An Egg in front has no Ability. tries is for the Safari Zone and the
-- Bug-Catching Contest: up to so many are made for one with a perfect IV, and
-- the last one is taken anyway. What Cute Charm brings has only one.
function Shiny.identity(cart,player,species,random,plain,tries)
  random=random or Rng.random
  local Abilities=require("src.core.game4.battle.Abilities")
  local Identity=require("src.core.game4.Identity")
  local Roster=require("src.core.game4.battle.Roster")
  local otId=(player.secretId or 0)*65536+(player.trainerId or 0)
  local lead=player.party and player.party[1]
  local mon=lead and not lead.egg and lead.species and Roster.mon(cart,lead)
  local ability=mon and Abilities.of(mon)
  local ratio=cart:member("a/0/0/2",species):byte(17)
  local gender,nature
  if ability==Abilities.CUTE_CHARM and ratio>0 and ratio<254 and random(0,2)>0 then
    if mon.gender==0 or mon.gender==1 then gender=1-mon.gender end
  end
  if not plain then
    if ability==Abilities.SYNCHRONIZE and random(0,1)==0 then nature=Identity.nature(lead) end
    local pid
    repeat pid=Shiny.personality(otId,random)
    until (not gender or Identity.gender(cart,species,pid)==gender) and (not nature or pid%25==nature)
    return Identity.new(cart,species,random,pid)
  end
  -- src/field/encounter_check.c:733
  local function natured()
    if ability==Abilities.SYNCHRONIZE and random(0,1)==0 then return Identity.nature(lead) end
    return random(0,24)
  end
  if gender then
    -- GenPersonalityByGenderAndNature: the smallest number that will do.
    local id=Identity.new(cart,species,random,natured()+(gender==0 and 25*(math.floor(ratio/25)+1) or 0))
    id.gender=gender
    return id
  end
  local id
  for _=1,tries or 1 do
    nature=natured()
    local pid
    repeat pid=Identity.word(random) until pid%25==nature
    id=Identity.new(cart,species,random,pid)
    for i=1,6 do if id.ivs[i]==31 then return id end end
  end
  return id
end

-- The red star of the summary (PokemonSummary_UpdateMarkingSprites).
function Shiny.star(cart)
  local Art=require("src.core.game4.UiArt")
  return Art.tiles(cart,"a/0/3/9",58,Art.member(cart,"a/1/6/2",61),1,1,{palette=2})
end

return Shiny
