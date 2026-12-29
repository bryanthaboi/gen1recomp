-- Which Pokémon have the other colours. It follows from the personality number
-- and the number of the Trainer who caught it first (BoxMonIsShiny). Nothing
-- of it is saved, so a Pokémon stays as it is in the Box and after a trade.
--
-- The number of the original Trainer has a hidden upper half. The port has
-- only the half that the Trainer Card shows, so the other one counts as 0,
-- which leaves the odds as they are: 8 in 65536. Mystery Gifts keep theirs in
-- otSecret, or their fixed personalities would give the wrong colours.
local bit=require("bit")
local DSHooks=require("src.mods.DSHooks")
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
  return Shiny.check((mon.otSecret or 0)*65536+(mon.otId or player and player.trainerId or 0),mon.pid)
end

function Shiny.of(player,mon)
  local shiny=Shiny.native(player,mon)
  local game=DSHooks.owner(player)
  if not mon or mon.shiny~=nil or not mon.pid or not (DSHooks.live(game) and Runtime.wantsHook("shiny.roll")) then return shiny end
  local species=mon.species
  return Runtime.call("shiny.roll",function() return shiny end,{species=species,def={id=species},level=mon.level,
    personality=mon.pid,ivs=mon.ivs and {unpack(mon.ivs)},otId=mon.otId or player.trainerId,otSecretId=mon.otSecret or 0}) and true or false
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
  random=random or math.random
  local Abilities=require("src.core.game4.battle.Abilities")
  local Identity=require("src.core.game4.Identity")
  local Roster=require("src.core.game4.battle.Roster")
  local otId=player.trainerId or 0
  local lead=player.party and player.party[1]
  local mon=lead and not lead.egg and lead.species and Roster.mon(cart,lead)
  local ability=mon and Abilities.of(mon)
  local ratio=cart:member("a/0/0/2",species):byte(17)
  local gender,nature
  local id=Identity.new(cart,species,random)
  if ability==Abilities.CUTE_CHARM and ratio>0 and ratio<254 and random(0,2)>0 then
    if mon.gender==0 or mon.gender==1 then gender=1-mon.gender end
  elseif ability==Abilities.SYNCHRONIZE and random(0,1)==0 then nature=Identity.nature(lead) end
  if plain and gender then
    -- GenPersonalityByGenderAndNature: the smallest number that will do.
    id.pid=random(0,24)+(gender==0 and 25*(math.floor(ratio/25)+1) or 0)
    id.gender=gender
    return id
  end
  local function perfect() for i=1,6 do if id.ivs[i]==31 then return true end end end
  if plain and tries and tries>1 and not perfect() then
    return Shiny.identity(cart,player,species,random,plain,tries-1)
  end
  if plain and not nature then return id end
  repeat id.pid=plain and random(0,65535)*65536+random(0,65535) or Shiny.personality(otId,random)
  until (not gender or Identity.gender(cart,species,id.pid)==gender)
    and (not nature or id.pid%25==nature)
  id.gender=Identity.decide(cart,species,id.pid)
  return id
end

-- The red star of the summary (PokemonSummary_UpdateMarkingSprites).
function Shiny.star(cart)
  local Art=require("src.core.game4.UiArt")
  return Art.tiles(cart,"a/0/3/9",58,Art.member(cart,"a/1/6/2",61),1,1,{palette=2})
end

return Shiny
