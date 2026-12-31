-- The kinds of wild encounter and the rate of each, overlay 21 0x021a9f40.
local Repel=require("src.core.game5.Repel")
local BlackCity=require("src.core.game5.field.BlackCity")
local DSHooks=require("src.mods.DSHooks")
local DSFishing=require("src.mods.DSFishing")
local Wild={}

-- Overlay 21 0x021a9828.
local doubled={[35]=true,[71]=true,[99]=true}
local halved={[1]=true,[73]=true,[95]=true}
local anglers={[21]=true,[60]=true}
-- Overlay 21 0x021a94e2.
local calming={[224]=true,[320]=true}

-- Overlay 21 0x021a94b0.
function Wild.rate(g,rate,fishing)
  local lead=g.player.party[1]
  if not lead or lead.egg or rate<1 then return rate end
  local ability=require("src.core.game5.battle.Gear").ability(g.battle,lead)
  if fishing then
    if anglers[ability] then rate=rate*2 end
    return math.min(100,rate)
  end
  local weather=require("src.core.game5.field.Weather").current(g)
  if doubled[ability] then rate=rate*2
  elseif halved[ability] or ability==8 and (weather==3 or weather==12)
    or ability==81 and (weather==1 or weather==4 or weather==5) then rate=math.floor(rate/2) end
  if calming[lead.item] then rate=math.floor(rate*2/3) end
  return math.min(100,rate)
end

local function options(g,method,cave)
  local zone=g.field:zone(g.player.map)
  if not zone then return end
  local o={area=zone.encounter,method=method,cave=cave,
    season=g.season or g.player.season or (os.date("*t").month-1)%4+1}
  -- White Forest has no static encounter table. Both the encounter rate
  -- and the available species depend on who currently lives there.
  if zone.id==BlackCity.woods then
    local city=g.player.services and g.player.services.city
    if not city or not city.forest or method~=1 and method~=2 and method~=4 then return end
    o.rate=BlackCity.encounterRate(g.cart,city)
    o.roll=function() return BlackCity.encounterSlot(g.cart,city,method) end
  elseif not o.area then return end
  return o
end

local function rateFor(g,o)
  return o.rate or g.battle:rate(o.area,o.method,o.season) or 0
end

-- The slot and level are drawn once, before anything else is generated.
local function slot(g,o)
  if o.species then return true end
  if o.roll then o.species,o.level,o.form=o.roll()
  else o.species,o.level,o.form=g.battle.data:wildSlot(math.random(100),o.area,o.method,o.season) end
  return o.species~=nil
end

local tables={"grass","darkGrass","rustlingGrass","water","ripplingWater","fishing","ripplingFishing"}

local function hunt(g,o,terrain,appears,kind)
  if not DSHooks.hunting(g) then return appears() end
  local id,level,form=DSHooks.encounter(g,"ZONE_"..g.field:zone(g.player.map).id,terrain,function()
    if appears() and slot(g,o) then return o.species,o.level,o.form end
  end,kind,tables[o.method])
  o.species,o.level,o.form=id,level,form
  return id~=nil
end

local function roaming(g,o)
  local Roamers=require("src.core.game5.field.Roamers")
  local roamer=Roamers.encounter(g)
  if not roamer then return end
  o.mon,o.flees,o.paired,o.second=roamer.mon,true,false,nil
  Roamers.met(g,roamer)
end

-- One step in grass, in a cave or on the water.
function Wild.step(g)
  local method,cave=g.field:encounterMethod(g.player)
  local o=method and options(g,method,cave)
  if not o then return end
  local rate=Wild.rate(g,rateFor(g,o))
  if hunt(g,o,method==4 and "water" or "land",function()
    return rate>0 and math.random(100)<=rate and Repel.allow(g,o) and (not o.roll or slot(g,o))
  end) then
    o.roll,o.rate=nil,nil
    roaming(g,o)
    return o
  end
end

-- Mode 1 takes the special tables and always finds something.
function Wild.special(g,method)
  local _,cave=g.field:encounterMethod(g.player)
  local o=options(g,method,cave)
  if not o or rateFor(g,o)<1 then return end
  o.paired=false
  if hunt(g,o,method==5 and "water" or "land",function() return slot(g,o) end) then
    o.roll,o.rate=nil,nil
    return o
  end
end

-- Mode 2 calls a Pokémon with Sweet Scent or Honey.
function Wild.lure(g)
  local method,cave=g.field:encounterMethod(g.player)
  local o=method and options(g,method,cave)
  if not o or rateFor(g,o)<1 then return end
  if hunt(g,o,method==4 and "water" or "land",function() return slot(g,o) end,"sweet_scent") then
    o.roll,o.rate=nil,nil
    roaming(g,o)
    return o
  end
end

-- Overlay 21 0x021aa180.
function Wild.fish(g,special)
  local method=special and 7 or 6
  local o=options(g,method)
  if not o then return end
  local rate=g.battle:rate(o.area,method,o.season) or 0
  if rate<1 then return end
  rate=Wild.rate(g,rate,true)
  o.paired=false
  local function bites() return special or math.random(0,99)<=rate end
  if hunt(g,o,"water",function()
    local id,level=DSFishing.cast(g,"SUPER_ROD","ZONE_"..g.field:zone(g.player.map).id,
      function() return g.battle.data:wildSlots(o.area,method,o.season) end,math.random,function()
        if bites() and slot(g,o) then return o.species,o.level end
      end,bites)
    if id~=o.species then o.form=nil end
    o.species,o.level=id,level
    return id~=nil
  end,"fishing") then return o end
end

return Wild
