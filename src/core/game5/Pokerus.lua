-- ARM9 0x0201b038 to 0x0201b2b4. The upper half of the number is the strain,
-- the lower half the days it is still contagious.
local DSHooks=require("src.mods.DSHooks")
local Runtime=require("src.mods.Runtime")
local Pokerus={}
local floor=math.floor

Pokerus.roll=require("src.core.game5.Rng").random

-- Saves made before the strains only say that the Pokémon had it.
function Pokerus.of(mon) return mon.pokerus==true and 16 or mon.pokerus or 0 end

local function days(mon) return Pokerus.of(mon)%16 end
local function strain(mon) return floor(Pokerus.of(mon)/16) end

function Pokerus.valid(value)
  return value==nil or type(value)=="boolean"
    or type(value)=="number" and value%1==0 and value>=0 and value<=255
end

function Pokerus.contagious(mon) return days(mon)>0 end
function Pokerus.over(mon) return days(mon)==0 and strain(mon)>0 end

-- Script command 0x100, overlay 10 0x021b627c.
function Pokerus.inParty(party)
  for _,mon in ipairs(party) do if Pokerus.of(mon)>0 then return true end end
  return false
end

local function infected(g,party,slot,source)
  if not (DSHooks.live(g) and Runtime.wants("pokerus.infected")) then return end
  local mon=party[slot]
  Runtime.emit("pokerus.infected",{party=party,slot=slot,mon=mon,strain=strain(mon),days=days(mon),source=source})
end

-- ARM9 0x0201b038
local function appear(party,g)
  local roll=Pokerus.roll(65536)
  if roll~=0x4000 and roll~=0x8000 and roll~=0xc000 then return end
  local hatched=false
  for _,mon in ipairs(party) do hatched=hatched or not mon.egg end
  if not hatched then return end
  local mon,slot
  repeat slot=Pokerus.roll(#party)+1 mon=party[slot] until not mon.egg
  if Pokerus.of(mon)>0 then return end
  local kind
  repeat kind=Pokerus.roll(256) until kind%8>0
  if kind>=16 then kind=kind%8 end
  mon.pokerus=kind*16+kind%4+1
  infected(g,party,slot,"contracted")
end

-- ARM9 0x0201b170
local function spread(party,g)
  if Pokerus.roll(3)~=0 then return end
  local i=1
  while i<=#party do
    local mon=party[i]
    if days(mon)>0 then
      local before,after=party[i-1],party[i+1]
      if before and strain(before)==0 then
        before.pokerus=mon.pokerus
        infected(g,party,i-1,"spread")
      end
      if after and strain(after)==0 then
        after.pokerus=mon.pokerus
        i=i+1
        infected(g,party,i,"spread")
      end
    end
    i=i+1
  end
end

-- Overlay 92 0x021b9694
function Pokerus.fought(g)
  appear(g.player.party,g)
  spread(g.player.party,g)
end

-- ARM9 0x0201b100
function Pokerus.passed(party,count)
  for _,mon in ipairs(party) do
    local left=days(mon)
    if left>0 then
      local value=(left<count or count>4) and strain(mon)*16 or Pokerus.of(mon)-count
      mon.pokerus=value==0 and 16 or value
    end
  end
end

return Pokerus
