-- Pokérus (pokemon.c), record.pokerus. The upper half of the number is the
-- strain, the lower half the days it is still contagious. Without days left it
-- is over, but the strain stays for good: such a Pokémon can't catch it again
-- and keeps on gaining twice the effort values.
local DSHooks=require("src.mods.DSHooks")
local Runtime=require("src.mods.Runtime")
local Pokerus={}
local floor=math.floor

-- 0 to n-1. Tests choose for themselves.
Pokerus.roll=function(n) return math.random(0,n-1) end

local function strain(record) return floor((record.pokerus or 0)/16) end
local function days(record) return (record.pokerus or 0)%16 end

function Pokerus.contagious(record) return days(record)>0 end
function Pokerus.over(record) return days(record)==0 and strain(record)>0 end
-- Contagious or over it.
function Pokerus.had(record) return (record.pokerus or 0)>0 end

local function infected(game,party,slot,source)
  if not (DSHooks.live(game) and Runtime.wants("pokerus.infected")) then return end
  local mon=party[slot]
  Runtime.emit("pokerus.infected",{party=party,slot=slot,mon=mon,strain=strain(mon),days=days(mon),source=source})
end

-- BattleControllerPlayer_AfterBattle, however the battle ended. Three in 65536
-- bring it to one of the party, though never to an Egg.
local function appear(party,game)
  local roll=Pokerus.roll(65536)
  if roll~=0x4000 and roll~=0x8000 and roll~=0xC000 then return end
  local hatched=false
  for _,record in ipairs(party) do hatched=hatched or not record.egg end
  if not hatched then return end
  local record,slot
  repeat slot=Pokerus.roll(#party)+1;record=party[slot] until not record.egg
  if Pokerus.had(record) then return end
  local kind
  repeat kind=Pokerus.roll(256) until kind%8>0
  if kind>=16 then kind=kind%8 end
  -- One to four days, by the strain.
  record.pokerus=kind*16+kind%4+1
  infected(game,party,slot,"contracted")
end

-- One time in three it goes to the neighbours, with the same days left. Who
-- gets it from the one in front doesn't pass it on until the next time.
local function spread(party,game)
  if Pokerus.roll(3)~=0 then return end
  local i=1
  while i<=#party do
    if days(party[i])>0 then
      local before,after=party[i-1],party[i+1]
      if before and strain(before)==0 then
        before.pokerus=party[i].pokerus
        infected(game,party,i-1,"spread")
      end
      if after and strain(after)==0 then
        after.pokerus=party[i].pokerus
        i=i+1
        infected(game,party,i,"spread")
      end
    end
    i=i+1
  end
end

function Pokerus.afterBattle(party,game)
  appear(party,game)
  spread(party,game)
end

-- Party_UpdatePokerus. In a Box time stands still.
function Pokerus.pass(party,count)
  for _,record in ipairs(party) do
    local left=days(record)
    if left>0 then
      record.pokerus=strain(record)*16+((left<count or count>4) and 0 or left-count)
      if record.pokerus==0 then record.pokerus=16 end
    end
  end
end

return Pokerus
