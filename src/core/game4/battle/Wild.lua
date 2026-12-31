-- Land encounter roll from field/encounter_check.c. The field supplies
-- the encounter archive member and how the player reached the tile.
local ItemList = require("src.core.game4.ItemList")
local Cart = require("src.import.gen4.Cart")
local Binary = require("src.import.gen5.Binary")
local Roster = require("src.core.game4.battle.Roster")
local BugContest = require("src.core.game4.field.BugContest")
local Roamer = require("src.core.game4.field.Roamer")
local Unown = require("src.core.game4.Unown")
local Zone = require("src.core.game4.safari.Zone")
local Wild = {}
local floor, min = math.floor, math.min

local thresholds = {20,40,50,60,70,80,85,90,94,98,99,100}
local surfThresholds = {60,90,95,99,100}
-- For each rod: where its rate and its five slots are, and the slot that
-- another species, at 0xC0, takes at night.
local rods = {{rate=3,slots=0x80},{rate=4,slots=0x94,night=3},{rate=5,slots=0xA8,night=1}}
local rodThresholds = {40,70,85,95,100}
local opposite = {up="down",down="up",left="right",right="left"}
-- Four steps must pass after a warp or battle before the next one.
local inhibited = 3

-- Repeated about-faces on encounter tiles raise the first roll.
local function turning(count)
  return count>=4 and 60 or count>=3 and 40 or count>=2 and 30 or 0
end

local doubles = {[71]=true,[99]=true,[35]=true} -- Arena Trap, No Guard, Illuminate
local halves = {[73]=true,[95]=true,[1]=true}   -- White Smoke, Quick Feet, Stench
local raises = {[55]=true,[72]=true,[46]=true}  -- Hustle, Vital Spirit, Pressure
local scares = {[51]=true,[22]=true}            -- Keen Eye, Intimidate
local bites = {[60]=true,[21]=true}             -- Sticky Hold, Suction Cups

-- What plays on the radio while the player walks, by song. The numbers from
-- 1300 are the old versions that the GB Sounds bring.
local shows={[1099]="lullaby",[1100]="march",[1311]="lullaby",[1312]="march",
  [1169]="hoenn",[1170]="sinnoh"}
-- Where a land table keeps the two species that a Sound brings in the place
-- of slots 2 and 3, and of 4 and 5.
local sounds={hoenn=0x5C,sinnoh=0x60}

-- flute: 1 is the Black Flute and 2 the White one, until the next warp.
local function rate(base,ability,item,weather,flute)
  if doubles[ability] then base=min(100,base*2)
  elseif halves[ability] or ability==81 and weather==5 then base=floor(base/2) end -- Snow Cloak in snow
  if flute==1 then base=floor(base/2) elseif flute==2 then base=base+floor(base/2) end
  item=ItemList.base(item)
  if item==224 or item==320 then base=floor(base*2/3) end -- Cleanse Tag, Pure Incense
  return base
end

local function hasType(cart,species,kind)
  local data=cart:member("a/0/0/2",species)
  return data:byte(7)==kind or data:byte(8)==kind
end

-- Static and Magnet Pull favor a matching type half of the time.
local function attracted(cart,species,ability,random,count)
  local kind=ability==42 and 8 or ability==9 and 13
  if not kind or random(2)~=1 then return end
  local found={}
  for slot=0,count-1 do
    local sp=species(slot)
    if sp>0 and hasType(cart,sp,kind) then found[#found+1]=slot end
  end
  if #found>0 and #found<count then return found[random(#found)] end
end

-- The water's five slots hold the highest and lowest level and the species.
local function swimmer(cart,table,at,thresholds,ability,random,night)
  local function species(slot)
    return slot==night and table.u16(0xC0) or table.u16(at+slot*4+2)
  end
  local slot=attracted(cart,species,ability,random,5)
  if not slot then
    local roll=random(100)
    slot=0
    while slot<4 and roll>thresholds[slot+1] do slot=slot+1 end
  end
  local sp=species(slot)
  if sp==0 then return nil end
  local a,b=table.u8(at+slot*4),table.u8(at+slot*4+1)
  local lo,hi=a<=b and a or b,a<=b and b or a
  local lv=lo+random(hi-lo+1)-1
  if raises[ability] and random(2)==2 then lv=hi end
  return sp,lv
end

-- A strong first Pokémon keeps weak ones away half of the time.
local function scared(lead,level,random)
  return scares[lead.ability] and lead.level>5 and level<=lead.level-5 and random(2)==1
end

-- The Safari Zone has tables of its own. how: 0 grass, 1 water, 2 to 4 the rods.
local function safari(cart,random,hour,how,context)
  local p=context.safari
  return Zone.wild(cart,p,p.x,p.z,random,hour,how,context,{attracted=attracted,scared=scared,raises=raises})
end

-- context: running, bike, surf, veryTall, turns, lead={ability,level,item}, repel (minimum level),
-- radio (march, lullaby, hoenn or sinnoh), weather, flute, contest (the player, in the
-- Bug-Catching Contest), safari (the player, in the Safari Zone).
-- Without one this is an ordinary walking step.
function Wild.roll(cart,table,random,hour,context)
  context=context or {}
  local surf=context.surf==true
  local lead=context.lead or {ability=0} -- Eggs have no ability
  local base=(context.running or context.bike or surf) and 40 or 20
  local bonus=not surf and (context.veryTall and 40 or context.bike and 30) or 0
  local radio=context.radio
  local tune=radio=="march" and 25 or radio=="lullaby" and -25 or 0
  -- The cartridge counts in a byte. The lullaby takes 25 from the 20 of someone
  -- who walks, which wraps around to a certain first roll.
  local chance=min(100,(base+bonus+turning(context.turns or 0)+tune)%256)
  local encounterRate=rate(table.u8(surf and 1 or 0),lead.ability,lead.item,context.weather,context.flute)
  if encounterRate==0 or random(100)>chance or random(100)>encounterRate then return nil end
  if context.roamers and #context.roamers>0 and random(2)==2 then
    local picked=#context.roamers>1 and context.roamers[random(#context.roamers)] or context.roamers[1]
    if context.repel and context.repel>picked.record.level then return nil end
    return picked.record.species,picked.record.level,picked.record,picked.id
  end
  if context.contest then return BugContest.wild(cart,context.contest,random,context) end
  if context.safari then return safari(cart,random,hour,surf and 1 or 0,context) end
  local sp,lv
  if surf then
    sp,lv=swimmer(cart,table,100,surfThresholds,lead.ability,random)
    if not sp then return nil end
  else
    local period=(hour<4 or hour>=20) and 2 or hour<10 and 0 or 1
    local sound=sounds[radio]
    local function species(slot)
      if sound and slot>=2 and slot<=5 then return table.u16(sound+floor(slot/2-1)*2) end
      return table.u16(20+period*24+slot*2)
    end
    local function level(slot) return table.u8(8+slot) end
    local slot=attracted(cart,species,lead.ability,random,12)
    if not slot then
      local roll=random(100)
      slot=0
      while roll>thresholds[slot+1] do slot=slot+1 end
    end
    if raises[lead.ability] and random(2)==2 then
      for i=0,11 do
        if species(i)==species(slot) and level(i)>level(slot) then slot=i end
      end
    end
    sp,lv=species(slot),level(slot)
  end
  if scared(lead,lv,random) then return nil end
  if context.repel and context.repel>lv then return nil end
  return sp,lv
end

function Wild.pool(table,hour,rod)
  local row,out,before=rods[rod],{},0
  if table.u8(row.rate)==0 then return out end
  local night=(hour<4 or hour>=20) and row.night
  for slot=0,4 do
    local at=row.slots+4*slot
    local a,b=table.u8(at),table.u8(at+1)
    out[slot+1]={species=slot==night and table.u16(0xC0) or table.u16(at+2),minLevel=min(a,b),
      maxLevel=math.max(a,b),chance=rodThresholds[slot+1]-before}
    before=rodThresholds[slot+1]
  end
  return out
end

function Wild.slots(table,surf,hour,out)
  local bounds=surf and surfThresholds or thresholds
  local period=(hour<4 or hour>=20) and 2 or hour<10 and 0 or 1
  local before=0
  for i,bound in ipairs(bounds) do
    local species=table.u16(surf and 100+(i-1)*4+2 or 20+period*24+(i-1)*2)
    if species>0 then out[species]=(out[species] or 0)+bound-before end
    before=bound
  end
  return table.u8(surf and 1 or 0)
end

function Wild.bites(table,random,rod,context)
  local chance=table.u8(rods[rod].rate)
  if chance==0 then return false end
  chance=chance+(context and context.bonus or 0)
  if bites[(context and context.lead or {ability=0}).ability] then chance=chance*2 end
  return random(100)<=chance
end

-- One cast with rod 1 to 3 (Old, Good, Super). context: lead as above, and the
-- bonus that the partner's friendship adds to the rod's rate. Repel and items
-- make no difference to what bites.
function Wild.fish(cart,table,random,hour,rod,context)
  local lead,row=context and context.lead or {ability=0},rods[rod]
  if not Wild.bites(table,random,rod,context) then return nil end
  if context and context.safari then return safari(cart,random,hour,1+rod,context) end
  local sp,lv=swimmer(cart,table,row.slots,rodThresholds,lead.ability,random,
    (hour<4 or hour>=20) and row.night)
  if not sp or scared(lead,lv,random) then return nil end
  return sp,lv
end

-- Battle:start calls this once it knows the ground. Fishing leaves game.hooked,
-- because its battle is on the water wherever the player stands: that decides
-- about Dusk and Dive Balls and moves such as Secret Power, and battle.fishing
-- about the Lure Ball.
function Wild.reset(game)
  game.wild={steps=0,turns=0,dir=game.player and game.player.dir}
  local battle=game.hooked and game.battle
  if battle then battle.fishing,battle.terrain,battle.tile=true,7,16 end
  game.hooked=nil
end

-- The first Pokémon as far as encounters care, or nil for an Egg.
function Wild.lead(game)
  local first=game.player.party and game.player.party[1]
  if not first or first.egg then return end
  local ability=first.ability
  if not ability or ability<=0 then
    local data=game.cart:member("a/0/0/2",first.species)
    local a1,a2=data:byte(23) or 0,data:byte(24) or 0
    ability=(first.pid and a2~=0 and first.pid%2==1) and a2 or a1
  end
  return {level=first.level,item=first.item,ability=ability}
end

-- Encounter tile kinds from metatile_behavior.c: tall grass (2), very tall
-- grass (3), cave floor (8) and the bridges of caves (114) on land;
-- river/pond/sea water (16, 18, 21, 42) while surfing.
function Wild.eligible(attr,surf)
  local kind=attr and attr%256
  if surf then return kind==16 or kind==18 or kind==21 or kind==42 end
  return kind==2 or kind==3 or kind==8 or kind==114
end

-- What the radio plays, or nil. A song that isn't the radio's ends it.
function Wild.radio(game)
  local audio=game.audio
  local id=audio and (type(audio.queue)=="table" and audio.queue.id or audio.id)
  return id and shows[id]
end

-- Call once per completed step, before looking for an encounter. Returns
-- nil inside the grace period. Game4:place clears game.wild on every warp.
function Wild.step(game,running)
  local p=game.player
  -- The edge of a map starts the grace period over, as warps do.
  if game.wild and (game.wild.map or p.map)~=p.map then game.wild.steps,game.wild.turns=0,0 end
  if not game.wild then Wild.reset(game) end
  local wild=game.wild
  wild.map=p.map
  wild.steps=wild.steps+1
  if wild.steps<=inhibited or BugContest.expired(p) then return end
  local surf=p.travel=="surf"
  local attr=game.world:tile(p.map,p.x,p.z)
  if not Wild.eligible(attr,surf) or not Unown.stirs(p) then return end
  local kind=attr%256
  if wild.dir and opposite[p.dir]==wild.dir then wild.turns=wild.turns+1 end
  wild.dir=p.dir
  local healthy=p.party and p.party[Roster.first(p) or 1]
  return {running=running,bike=p.travel=="bike" or nil,surf=surf or nil,
    veryTall=not surf and kind==3 or nil,turns=wild.turns,lead=Wild.lead(game),
    repel=(p.repel or 0)>0 and healthy and healthy.level or nil,
    roamers=Roamer.atMap(p,p.map),radio=Wild.radio(game),flute=p.flute,
    weather=game.world.weather and game.world:weather(p.map),contest=BugContest.active(p) and p or nil,
    safari=Zone.active(p) and p or nil}
end

-- Encounter table reader for a land bank in the imported archive.
function Wild.table(cart,bank)
  return Binary.reader(cart:member(Cart.encounterArchive(cart),bank))
end

return Wild
