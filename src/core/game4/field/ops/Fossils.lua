-- Pewter's museum and what lies around it: fossils (429, 432, 433), the four
-- meteorites of Route 3 (518) and the keys of events (546).
local Inventory=require("src.core.game4.Inventory")
local Roster=require("src.core.game4.battle.Roster")

-- sFossilPokemonMap. The order counts: one fossil is offered at a time, the
-- first of the list first.
local fossils={{103,142},{101,138},{102,140},{99,345},{100,347},{104,410},{105,408}}
local deoxys=386
-- What the two events of Nintendo's leave in 0x4043 and 0x4044. The Enigma
-- Stone of the Mystery Gifts brings the first, and Steven with it. Nothing
-- brings the second.
local keys={[0]=0x06F2,0xAD7C}

return {ops={
  [429]={"CountFossils","h",run=function(s,to)
    local total=0
    for _,row in ipairs(fossils) do total=total+Inventory.count(s.p,row[1]) end
    s:set(to,total)
  end},
  [432]={"GetFossilPokemon","hh",run=function(s,to,item)
    local species=0
    for _,row in ipairs(fossils) do if row[1]==s:get(item) then species=row[2] end end
    s:set(to,species)
  end},
  -- The first fossil by which that many have been counted, and its place.
  [433]={"GetFossilMinimumAmount","hhh",run=function(s,to,place,amount)
    local total,needed=0,s:get(amount)
    s:set(to,0);s:set(place,0)
    for i,row in ipairs(fossils) do
      total=total+Inventory.count(s.p,row[1])
      if total>=needed then s:set(to,row[1]);s:set(place,i-1);return end
    end
  end},
  [518]={"SetPartyDeoxysForm","h",run=function(s,form)
    form=s:get(form)
    for _,record in ipairs(s.p.party) do
      if record.species==deoxys and not record.egg then
        record.form=form>0 and form or nil
        Roster.recount(s.cart,record)
        s.p.seen[tostring(deoxys)],s.p.caught[tostring(deoxys)]=true,true
      end
    end
  end},
  [546]={"CheckEventKey","bh",run=function(s,key,to) s:set(to,s:get(0x4043+key)==keys[key]) end},
}}
