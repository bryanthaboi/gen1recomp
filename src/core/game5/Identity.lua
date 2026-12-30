local Species = require("src.core.game5.Species")
local bit=require("bit")
local Rng=require("src.core.game5.Rng")
local dice=require("src.core.game5.battle.Random").dice
local DSHooks=require("src.mods.DSHooks")
local Runtime=require("src.mods.Runtime")
local Identity={}
local bxor=bit.bxor
local floor=math.floor

local function halves(n) return floor(n/65536)%65536,n%65536 end
local function fixed(ratio) return ratio==0 or ratio>=254 end

function Identity.owner(p) return (p.trainerId or 0)%65536+(p.secretId or 0)*65536 end

function Identity.origin(p,mon)
  if not mon.otId then return Identity.owner(p) end
  if mon.otId>65535 then return mon.otId end
  return mon.otId+(mon.otSecret or 0)*65536
end

function Identity.own(p,mon)
  return mon.otId==nil or mon.otId==p.trainerId and (mon.otSecret==nil or mon.otSecret==(p.secretId or 0))
end

-- pokeblack/asm/unk_02017BC8.s:417
function Identity.sparkles(owner,pid)
  local a,b=halves(owner)
  local c,d=halves(pid)
  return bxor(bxor(a,b),bxor(c,d))<8
end

function Identity.shine(p,mon,owner)
  owner=owner or Identity.owner(p)
  local shiny=Identity.sparkles(owner,mon.pid)
  local game=DSHooks.owner(p)
  if DSHooks.live(game) and Runtime.wantsHook("shiny.roll") then
    shiny=Runtime.call("shiny.roll",function() return shiny end,{species=mon.id,def={id=mon.id},
      level=mon.level,personality=mon.pid,ivs=mon.ivs and {unpack(mon.ivs)},otId=owner%65536,otSecretId=floor(owner/65536)})
  end
  mon.shiny=shiny and true or nil
end

local function flip(pid,at) return floor(pid/at)%2==1 and pid-at or pid+at end

-- ARM9 0x020186c8.
function Identity.roll(owner,ratio,gender,ability,mode)
  local pid
  if gender==2 then pid=Rng.random(0)
  else
    local upper=floor(Rng.random(0)/256)*256
    local low=fixed(ratio) and 8 or ratio
    if gender==0 then low=low+Rng.random(254-low)
    else low=Rng.random(low-(fixed(ratio) and 0 or 1))+1 end
    pid=upper+low
  end
  if mode==1 then
    local a,b=halves(owner)
    pid=pid%256+bxor(bxor(a,b),pid%256)*65536
  elseif mode==0 and Identity.sparkles(owner,pid) then pid=flip(pid,0x10000000) end
  if floor(pid/65536)%2~=ability then pid=flip(pid,65536) end
  return pid
end

-- ARM9 0x0201862c.
function Identity.exchange(owner,ratio,gender)
  local a,b=halves(owner)
  local upper=bit.band(bxor(a,b),0xff00)
  local low=fixed(ratio) and 0 or gender==1 and ratio-1 or ratio
  return bxor(upper,0xff00)*65536+low
end

function Identity.ability(species,slot)
  local id=species.abilities[slot]
  return id and id~=0 and id or species.abilities[1]
end

-- ARM9 0x02017c50.
function Identity.slot(species,pid,hidden)
  if hidden and species.abilities[3]~=0 then return 3 end
  return floor(pid/65536)%2==1 and species.abilities[2]~=0 and 2 or 1
end

-- ARM9 0x0201761c.
function Identity.formless(data,mon)
  if not mon.form or mon.abilitySlot==3 then return end
  local first=Identity.ability(data:personal(mon.id),mon.abilitySlot)
  if first~=Identity.ability(data:personal(mon.id,mon.form),mon.abilitySlot) then mon.ability=first end
end

local function percent() return floor(Rng.random(65535)/656) end

-- Overlay 21 0x021a9828.
function Identity.lead(b,p)
  local mon=p.party[1]
  if not mon or mon.egg then return {} end
  local ability=require("src.core.game5.battle.Gear").ability(b,mon)
  if ability==14 then return {finds=true} end
  if ability==56 then return percent()<67 and mon.gender and {gender=1-mon.gender} or {} end
  if ability==28 and percent()>=50 then return {nature=mon.nature or 0} end
  return {}
end

-- Overlay 21 0x021a9cac with the table at 0x021d8dcc.
local rates={{50,5,1},{60,20,5}}
local function carried(species,finds,dark)
  local items=species.items
  if items[1]==items[2] then return items[1] end
  local row=rates[finds and 2 or 1]
  local roll,sum=percent(),0
  for i=1,3 do
    sum=sum+(i==3 and not dark and 0 or row[i])
    if roll<sum then return items[i] end
  end
  return 0
end

-- Overlay 21 0x021a96b8 and 0x021a9d30.
function Identity.wild(b,p,id,level,form,o)
  o=o or {}
  local lead=o.lead or Identity.lead(b,p)
  local species=b.data:personal(id,form)
  local ratio=species.genderRatio or 0
  local gender=fixed(ratio) and 2 or o.gender or lead.gender or 2
  local owner=Identity.owner(p)
  local pid=Identity.roll(owner,ratio,gender,2,o.plain and 0 or 2)
  if not o.plain then
    local a,c=halves(owner)
    local high,low=halves(pid)
    local odd=(a+c+low)%2==1
    if odd~=(high>=32768) then pid=flip(pid,0x80000000) end
  end
  local mon=b.data:mon(id,level,nil,form,pid)
  if o.hidden then mon.abilitySlot=Identity.slot(species,pid,true) end
  Identity.formless(b.data,mon)
  if lead.nature then mon.nature=lead.nature end
  local item=o.bare and 0 or carried(species,lead.finds,o.dark)
  mon.item=item~=0 and item or nil
  Identity.shine(p,mon)
  return mon
end

function Identity.encounter(b,o,second)
  local found=second and o.second or not second and o.species and o
  local id,level,form
  if found then id,level,form=found.species,found.level,found.form
  else id,level,form=b.data:wildSlot(dice(100),o.area,o.method,b.season) end
  if not id then return end
  o.lead=o.lead or Identity.lead(b,b.p)
  return Identity.wild(b,b.p,id,level,form,{lead=o.lead,gender=o.gender,hidden=o.hidden and not second,
    plain=o.plain,bare=o.bare,dark=o.method==2})
end

function Identity.gift(b,p,id,level,form,o)
  o=o or {}
  local species=b.data:personal(id,form)
  local owner=Identity.owner(p)
  local pid=Rng.random(0)
  if o.gender or o.ability or o.mode then
    pid=Identity.roll(owner,species.genderRatio or 0,o.gender or 2,o.ability or 2,o.mode or 2)
  end
  local mon=b.data:mon(id,level,nil,form,pid)
  Identity.formless(b.data,mon)
  Identity.shine(p,mon)
  return mon
end

local function whole(n,high) return type(n)=="number" and n%1==0 and n>=0 and n<=high end

function Identity.prepare(data,p,mon)
  if type(mon)~="table" or mon.pid~=nil or not Species.known(mon.id) then return end
  local species=data:personal(mon.id,mon.form)
  local slot=mon.abilitySlot==2 and 1 or 0
  mon.pid=Identity.roll(Identity.origin(p,mon),species.genderRatio or 0,mon.gender or 2,slot,mon.shiny and 1 or 0)
end

function Identity.restore(data,p)
  local function each(list) for _,mon in pairs(list or {}) do Identity.prepare(data,p,mon) end end
  each(p.party)
  for _,box in pairs(p.boxes or {}) do each(box) end
  each(p.battleBox and p.battleBox.mons)
  local s=p.services
  if s then
    for _,entry in pairs(s.care or {}) do Identity.prepare(data,p,entry.mon) end
    for _,entry in pairs(s.roamers or {}) do Identity.prepare(data,p,entry.mon) end
  end
end

function Identity.place(g,p)
  local field=g and g.field
  local zone=field and field.zone and field:zone(p.map)
  return zone and zone.place or 0
end

function Identity.met(g,p,mon)
  local date=require("src.core.game5.Clock").date(p)
  mon.metOn={date.year%100,date.month,date.day}
  mon.metLocation=Identity.place(g,p)
  mon.metLevel=mon.level
end

return Identity
