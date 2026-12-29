-- Professor Oak: how full the Pokédex is (243 to 246), what he says to it
-- (248), and whether the two Pokémon that he looks for are here (836).
local Cart = require("src.import.gen4.Cart")
local Actors=require("src.core.game4.Actors")
local Binary=require("src.import.gen5.Binary")

-- GetOakJohtoDexRating and GetOakNationalDexRating: the most caught for each
-- line. first is the line of the lowest, full the one for a complete Pokédex.
local ratings={
  [0]={first=28,full=22,9,19,34,49,64,79,94,109,124,139,154,169,184,199,214,229,244,253},
  {first=46,full=24,100,150,200,250,300,350,400,435,465,475,483},
}
-- Nobody has to have these.
local mythical={[151]=true,[251]=true,[385]=true,[386]=true,[489]=true,[490]=true,[491]=true,[492]=true,[493]=true}

local function count(s,kind,johto,rated)
  local numbers,n=johto and Binary.reader(s.cart:member("a/1/3/8",0)),0
  for species=1,493 do
    local id=tostring(species)
    if s.p[kind][id] and s.p.seen[id] and (not johto or numbers.u16(2*species)~=0)
        and not (rated and mythical[species]) then n=n+1 end
  end
  return n
end
local function counts(kind,johto) return function(s,to) s:set(to,count(s,kind,johto)) end end

return {ops={
  [243]={"CountJohtoDexSeen","h",run=counts("seen",true)},
  [244]={"CountJohtoDexOwned","h",run=counts("caught",true)},
  [245]={"CountNationalDexSeen","h",run=counts("seen")},
  [246]={"CountNationalDexOwned","h",run=counts("caught")},
  -- 0 asks about Johto, anything else about everywhere. The last line of each
  -- is said differently to a girl, and has a fanfare of its own.
  [248]={"GetDexEvalResult","bhh",run=function(s,kind,line,fanfare)
    local rating=ratings[kind==0 and 0 or 1]
    local owned=count(s,"caught",kind==0,true)
    for i,most in ipairs(rating) do
      if owned<=most then
        s:set(line,rating.first+i-1);s:set(fanfare,1194)
        return
      end
    end
    s:set(line,rating.full+(s.p.sprite==Actors.female and 1 or 0));s:set(fanfare,1199)
  end},
  -- Kyogre from HeartGold and Groudon from SoulSilver, neither from an Egg.
  -- metGame is the number of the game one was met in, and only there if that
  -- was another one than this.
  [836]={"CheckKyogreGroudonInParty","h",run=function(s,to)
    local own = Cart.gameVersionId(s.cart)
    local kyogre,groudon=false,false
    for _,mon in ipairs(s.p.party) do
      if not mon.egg and (mon.eggLocation or 0)==0 then
        local met = mon.metGame or own
        kyogre=kyogre or mon.species==382 and met==7
        groudon=groudon or mon.species==383 and met==8
      end
    end
    s:set(to,kyogre and groudon)
  end},
}}
