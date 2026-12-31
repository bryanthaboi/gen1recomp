-- Day Care eggs. Overlay 21 +0x3b7ec compares two parents, +0x3b95c rolls
-- for an egg on each step and +0x3b9f4 builds the egg.
local Species=require("src.core.game5.Species")
local Binary=require("src.import.gen5.Binary")
local Inventory=require("src.core.game5.Inventory")
local Party=require("src.core.game5.Party")
local Identity=require("src.core.game5.Identity")
local Rng=require("src.core.game5.Rng")
local DSHooks=require("src.mods.DSHooks")
local dice=require("src.core.game5.battle.Random").dice
local Breeding={ditto=132,name=650}

-- Overlay 21 +0x52a30 lists the held items in personal data order.
local power={[294]=1,[289]=2,[290]=3,[291]=5,[292]=6,[293]=4}
-- Overlay 21 +0x52a60: baby species, incense, species without it.
local incense={{298,254,183},{360,255,202},{439,314,122},{438,315,185},{446,316,143},
  {458,317,226},{406,318,315},{440,319,113},{433,320,358}}
local keepsForm={[412]=true,[413]=true,[422]=true,[423]=true,[550]=true}

local function chance(n) return dice(0,n-1) end

local function pair(p,a,b)
  local other=Identity.origin(p,a)~=Identity.origin(p,b)
  if a.id==b.id then return other and 70 or 50 end
  return other and 50 or 20
end

function Breeding.native(data,p,a,b)
  if not a or not b then return 0 end
  local x,y=data:personal(a.id,a.form).groups,data:personal(b.id,b.form).groups
  for i=1,2 do if x[i]==15 or y[i]==15 then return 0 end end
  local one,two=a.id==Breeding.ditto,b.id==Breeding.ditto
  if one and two then return 0 end
  if one or two then return pair(p,a,b) end
  if a.gender==nil or b.gender==nil or a.gender==b.gender then return 0 end
  for _,left in ipairs(x) do
    for _,right in ipairs(y) do
      if left==right then return pair(p,a,b) end
    end
  end
  return 0
end

function Breeding.compatibility(data,p,a,b,step)
  return DSHooks.compatibility(p,a,b,Breeding.native(data,p,a,b),a and b and a.id==b.id,step)
end

-- The second parent decides the species unless it is a Ditto.
local function arrange(a,b)
  if a.gender==1 then a,b=b,a end
  if b.gender==0 then a,b=b,a end
  if a.id==Breeding.ditto and b.gender==nil then a,b=b,a end
  return a,b
end

local function species(data,a,b)
  local lead=b.id==Breeding.ditto and a or b
  local first=lead.id
  if Species.added(first) then first=require("src.core.ds.FirstStage")(data.cart,"a/0/1/9",first,Species.list(),Species.LAST) end
  local id=first
  if not Species.added(id) then id=Binary.reader(data.cart:member("a/0/2/0",id)).u16(0) end
  if first==29 or first>=32 and first<=34 then id=chance(2)==0 and 29 or 32
  elseif first==313 or first==314 then id=313+chance(2)
  elseif first==490 then id=489 end
  for _,row in ipairs(incense) do
    if id==row[1] and a.item~=row[2] and b.item~=row[2] then id=row[3] break end
  end
  return id,keepsForm[lead.id] and lead.form or nil
end

local function nature(a,b,egg)
  local one,two=a.item==229,b.item==229
  if not one and not two or chance(2)==0 then return end
  if one and two then one=chance(2)==0 end
  egg.nature=(one and a or b).nature or 0
end

local function ability(data,a,b,egg)
  local slot=1
  local slots=data:personal(b.id,b.form).abilities
  local current=b.ability and b.ability~=0 and b.ability or slots[b.abilitySlot or 1]
  for i=1,3 do if slots[i]==current then slot=i break end end
  local roll,out=chance(100)
  if slot==1 then out=roll<80 and 1 or 2
  elseif slot==2 then out=roll<20 and 1 or 2
  else out=roll<20 and 1 or roll<40 and 2 or 3 end
  if a.id==Breeding.ditto or b.id==Breeding.ditto then out=1+chance(2) end
  -- Overlay 21 0x021c43a0, ARM9 0x020193c0.
  if out==3 then egg.abilitySlot=Identity.slot(data:personal(egg.id,egg.form),egg.pid,true) end
  Identity.formless(data,egg)
end

local function value(mon,i) return mon.ivs and mon.ivs[i] or mon.iv or 0 end

local function inherit(a,b,egg)
  local from,count={},0
  local first,second=power[a.item],power[b.item]
  if first and second then
    if chance(2)==0 then second=nil else first=nil end
  end
  if first then from[first],count=a,1 elseif second then from[second],count=b,1 end
  while count<3 do
    local i,parent=1+chance(6),chance(2)==0 and a or b
    if not from[i] then from[i],count=parent,count+1 end
  end
  for i,parent in pairs(from) do egg.ivs[i]=value(parent,i) end
  egg.iv=egg.ivs[1]
end

local function knows(mon,id)
  for _,move in ipairs(mon.moves) do if move.id==id then return true end end
  return false
end

local function add(data,egg,id)
  if id==0 or knows(egg,id) then return end
  if #egg.moves==4 then table.remove(egg.moves,1) end
  egg.moves[#egg.moves+1]={id=id,pp=data:move(id).pp}
end

local function moves(data,a,b,egg)
  local list=data.cart:member("a/1/2/3",egg.id)
  local r=#list>1 and Binary.reader(list)
  if r then
    for _,move in ipairs(a.moves) do
      for i=1,r.u16(0) do
        if r.u16(i*2)==move.id then add(data,egg,move.id) break end
      end
    end
  end
  for _,row in ipairs(data:personal(egg.id,egg.form).learn) do
    if knows(a,row.id) and knows(b,row.id) then add(data,egg,row.id) end
  end
  for _,move in ipairs(a.moves) do
    for item=328,626 do
      if Inventory.info(data.cart,item).machine==move.id then
        if Inventory.learns(data.cart,egg.id,item) then add(data,egg,move.id) end
        break
      end
    end
  end
  if egg.id==172 and (a.item==236 or b.item==236) then add(data,egg,344) end
end

-- An egg has no usable HP until it hatches. Its friendship byte counts
-- the remaining cycles of personal data byte 19.
function Breeding.wrap(data,egg)
  egg.egg,egg.hp=true,0
  egg.friendship=data:personal(egg.id,egg.form).hatch
  return egg
end

function Breeding.create(data,a,b,p)
  a,b=arrange(a,b)
  local id,form=species(data,a,b)
  local owner=Identity.owner(p)
  local pid=Rng.random(4294967295)
  -- Overlay 21 0x021c4030.
  if (a.language or 2)~=(b.language or 2) then
    for _=1,5 do
      if Identity.sparkles(owner,pid) then break end
      pid=Rng.random(4294967295)
    end
  end
  local egg=data:mon(id,1,nil,form,pid)
  nature(a,b,egg)
  ability(data,a,b,egg)
  inherit(a,b,egg)
  egg.maxHp=data:stat(egg,1)
  moves(data,a,b,egg)
  return Breeding.laid(p,Breeding.wrap(data,egg),60002),b,a
end

function Breeding.laid(p,egg,place)
  local date=require("src.core.game5.Clock").date(p)
  egg.eggLocation,egg.eggOn=place,{date.year%100,date.month,date.day}
  Identity.shine(p,egg)
  return egg
end

function Breeding.hatch(data,p,egg,g)
  egg.egg,egg.friendship=nil,120
  -- ARM9 0x02017bb0.
  egg.otId,egg.otSecret,egg.otName,egg.otGender=nil,nil,nil,nil
  Identity.met(g,p,egg)
  Identity.shine(p,egg)
  egg.maxHp=data:stat(egg,1)
  egg.hp=egg.maxHp
  Party.register(p,egg)
end

-- Overlay 21 +0x2b2c and +0x2bd0: 257 steps make one cycle, two cycles
-- at a time with Magma Armor or Flame Body in the party.
local function warmth(g)
  local Rules=require("src.core.game5.battle.Gear")
  for _,mon in ipairs(g.player.party) do
    if not mon.egg then
      local id=Rules.ability(g.battle,mon)
      if id==40 or id==49 then return 2 end
    end
  end
  return 1
end

function Breeding.left(g,egg)
  if egg.friendship==0 then return 0 end
  local s=g.player.services
  return math.ceil(egg.friendship/warmth(g))*257-(s and s.hatchSteps or 0)
end

local function cycle(g,s)
  s.hatchSteps=(s.hatchSteps or 0)+1
  if s.hatchSteps<=256 then return end
  s.hatchSteps=0
  local down=warmth(g)
  for _,mon in ipairs(g.player.party) do
    if mon.egg then mon.friendship=math.max(0,mon.friendship-down) end
  end
end

function Breeding.step(g,s)
  s.eggSteps=(s.eggSteps or 0)+1
  if s.eggSteps>16 then
    s.eggSteps=0
    if #s.care==2 and chance(1600)<Breeding.compatibility(g.battle.data,g.player,s.care[1].mon,s.care[2].mon,true) then
      s.eggWaiting=true
      if #g.player.party<6 then
        g.player.vars=g.player.vars or {}
        g.player.vars[0x4139]=1
      end
    end
  end
  cycle(g,s)
end

-- Slot of the first egg that is ready, counted from one.
function Breeding.ready(p)
  for i,mon in ipairs(p.party) do
    if mon.egg and mon.friendship==0 then return i end
  end
end

return Breeding
