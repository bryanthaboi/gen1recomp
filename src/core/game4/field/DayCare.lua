-- The Route 34 Day Care, after get_egg.c and scrcmd_daycare.c. p.daycare.mons
-- holds up to two ordinary records, oldest first, each counting its steps.
-- p.daycare.egg is the personality of an Egg waiting to be collected.
local DSHooks=require("src.mods.DSHooks")
local Runtime=require("src.mods.Runtime")
local Actors = require("src.core.game4.Actors")
local Binary = require("src.import.gen5.Binary")
local Egg = require("src.core.game4.field.Egg")
local Forms = require("src.core.game4.Forms")
local Identity = require("src.core.game4.Identity")
local Inventory = require("src.core.game4.Inventory")
local Machines = require("src.core.game4.Machines")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Shiny = require("src.core.game4.battle.Shiny")
local DayCare = {}
local floor = math.floor

local ditto, everstone, lightBall, voltTackle = 132, 229, 236, 344
local pichu, manaphy, phione = 172, 490, 489
local griseousOrb = 112
local dittoGroup, noGroup = 13, 15
-- Species that lay Eggs of one of two species: with bit 15 of the
-- personality set, the second.
local twins = {[29]=32,[314]=313}
-- sIncenseMons: without its incense, a baby's parent species hatches.
local incense = {[360]={255,202},[298]={254,183},[439]={314,122},[438]={315,185},
  [446]={316,143},[458]={317,226},[406]={318,315},[440]={319,113},[433]={320,358}}
-- Power Bracer to Power Weight pass on one stat for certain.
local power = {[289]=1,[290]=2,[291]=4,[292]=5,[293]=3,[294]=0}
local yard = {250,251} -- obj_daycare_poke_1 and 2
local man, eggCall = "6", "5" -- his phone number, CALL_TRIGGER_DAYCARE_HAS_EGG
local attraction = {[0]=3,[20]=2,[50]=1,[70]=0}
local called, subscribed = tostring(0x992), tostring(0x99E)

local function integer(n,min,max)
  return type(n)=="number" and n%1==0 and n>=min and n<=max
end

local function sound(record)
  if type(record)~="table" or record.egg or not integer(record.species,1,493)
      or not integer(record.level,1,100) or type(record.moves)~="table" then return false end
  for _,id in ipairs(record.moves) do if not integer(id,1,467) then return false end end
  return #record.moves<=4
end

-- Repairs a saved Day Care and never discards a readable Pokémon.
function DayCare.prepare(cart,p)
  local care=type(p.daycare)=="table" and p.daycare or {}
  local mons={}
  for _,record in ipairs(type(care.mons)=="table" and care.mons or {}) do
    if sound(record) and #mons<2 then
      if not integer(record.boarded,0,4294967295) then record.boarded=0 end
      if type(record.pp)~="table" then record.pp={} end
      Identity.prepare(cart,record)
      mons[#mons+1]=record
    end
  end
  p.daycare={mons=mons}
  if integer(care.egg,1,4294967295) and DayCare.compatibility(cart,p)>0 then p.daycare.egg=care.egg end
end

function DayCare.state(p)
  local care=p.daycare
  if care.egg then return 1 end
  return #care.mons>0 and #care.mons+1 or 0
end

local function name(cart,record)
  if record.nickname and record.nickname~="" then return record.nickname end
  return Rules.message(cart,237,record.species)
end

-- Each step is a point of experience. Returns the level and the experience.
local function grown(cart,record)
  local personal=cart:member("a/0/0/2",record.species)
  local growth=Binary.reader(cart:member("a/0/0/3",personal:byte(20)))
  local level,limit=record.level,growth.u32(400)
  local experience=record.experience or growth.u32(level*4)
  if level>=100 then return level,experience end
  experience=math.min(limit,experience+record.boarded)
  while level<100 and experience>=growth.u32((level+1)*4) do level=level+1 end
  return level,experience
end

function DayCare.growth(cart,p,index)
  local record=p.daycare.mons[index]
  return record and (grown(cart,record))-record.level or 0
end

function DayCare.price(cart,p,index)
  return 100*(DayCare.growth(cart,p,index)+1)
end

-- A boarding Pokémon keeps its item, moves and PP. Its health and status
-- are not kept: it comes back rested, as from a Box.
function DayCare.put(cart,p,slot)
  local care=p.daycare
  local record=p.party[slot]
  if #care.mons>=2 or not sound(record) then return end
  Identity.prepare(cart,record)
  table.remove(p.party,slot)
  record.boarded,record.mood,record.juice=0,nil,nil
  record.status,record.sleep=nil,nil
  care.mons[#care.mons+1]=record
  -- With the last Chatot in the party its saying is gone.
  local chatot
  for _,mon in ipairs(p.party) do chatot=chatot or mon.species==441 and not mon.egg end
  if not chatot then p.chatot=nil end
  Roster.prepare(cart,p)
  return record
end

local function known(record,id)
  for _,move in ipairs(record.moves) do if move==id then return true end end
end

-- Append a move, or drop the first one. There is no choice, and even a move
-- from a Hidden Machine can go.
local function learn(record,id)
  if known(record,id) then return end
  if #record.moves>=4 then
    local key=tostring(table.remove(record.moves,1))
    record.pp[key]=nil
    if record.ppUps then record.ppUps[key]=nil end
  end
  record.moves[#record.moves+1]=id
  record.pp[tostring(id)]=nil
end

function DayCare.take(cart,p,index)
  local care=p.daycare
  local record=care.mons[index]
  if not record or #p.party>=6 then return end
  local level,experience=grown(cart,record)
  for at=record.level+1,level do
    for _,id in ipairs(Rules.learnset(cart,Forms.index(record.species,record.form),at,at-1)) do learn(record,id) end
  end
  table.remove(care.mons,index)
  record.level,record.experience=level,experience
  record.boarded,record.hp,record.maxHp,record.pcSlot=nil,nil,nil,nil
  p.party[#p.party+1]=record
  Roster.prepare(cart,p)
  return record
end

local function groups(cart,record)
  return cart:member("a/0/0/2",record.species):byte(21,22)
end

-- The chance in 100 of an Egg every 256 steps.
local function chance(cart,p)
  local a,b=p.daycare.mons[1],p.daycare.mons[2]
  if not a or not b then return 0 end
  local a1,a2=groups(cart,a)
  local b1,b2=groups(cart,b)
  if a1==noGroup or b1==noGroup or a1==dittoGroup and b1==dittoGroup then return 0 end
  local strangers=(a.otId or p.trainerId)~=(b.otId or p.trainerId)
  if a1==dittoGroup or b1==dittoGroup then return strangers and 50 or 20 end
  if a.gender==b.gender or a.gender==2 or b.gender==2 then return 0 end
  if a1~=b1 and a1~=b2 and a2~=b1 and a2~=b2 then return 0 end
  if a.species==b.species then return strangers and 70 or 50 end
  return strangers and 50 or 20
end

local public={[0]=0,[20]=51,[70]=254}
function DayCare.compatibility(cart,p,step)
  local native=chance(cart,p)
  local a,b=p.daycare.mons[1],p.daycare.mons[2]
  local shared=public[native] or a.species==b.species and 177 or 128
  local game=DSHooks.owner(p)
  if not (a and b and DSHooks.live(game) and Runtime.wantsHook("breeding.compatibility")) then return native,shared end
  local value=DSHooks.whole(Runtime.call("breeding.compatibility",function() return shared end,
    {data=game.data,mon1=a,mon2=b,dayCare=step==true}),0,255)
  if not value or value==shared then return native,shared end
  return (value==0 or value==255) and 0 or value<70 and 20 or value<230 and 50 or 70,value
end

-- An Everstone passes on its holder's nature about half of the time.
local function personality(p,random)
  local mons,holders=p.daycare.mons,{}
  for i=1,2 do if mons[i].item==everstone then holders[#holders+1]=mons[i] end end
  local parent=holders[#holders==2 and random(0,1)+1 or 1]
  local function roll() return random(0,65535)*65536+random(0,65535) end
  if not parent or random(0,65535)>=32767 then return roll() end
  local pid
  for _=1,2401 do
    pid=roll()
    if pid~=0 and pid%25==parent.pid%25 then break end
  end
  return pid
end

-- One step of the player's. True when the couple has just found an Egg.
function DayCare.step(cart,p,random)
  random=random or math.random
  local care=p.daycare
  if not care then return false end
  for _,record in ipairs(care.mons) do record.boarded=record.boarded+1 end
  if care.egg or #care.mons<2 or care.mons[2].boarded%256~=255 then return false end
  if DayCare.compatibility(cart,p,true)<=floor(random(0,65535)*100/65535) then return false end
  local egg=personality(p,random)
  if egg==0 then return false end
  care.egg=egg
  -- The old man rings once before he is asked to, and later only if asked.
  if p.contacts[man] and (not p.flags[called] or p.flags[subscribed]) then p.calls[eggCall]=1 end
  return true
end

-- Daycare_GetEggSpecies. Ditto stands in for whichever parent is missing.
local function parents(cart,p)
  local mons=p.daycare.mons
  local mother,father
  for i=1,2 do
    if mons[i].species==ditto then mother,father=mons[3-i],mons[i]
    elseif mons[i].gender==1 then mother,father=mons[i],mons[3-i] end
  end
  local species=cart:baby(mother.species)
  if twins[species] and floor(p.daycare.egg/32768)%2==1 then species=twins[species] end
  if species==manaphy then species=phione end
  local need=incense[species]
  if need and mother.item~=need[1] and father.item~=need[1] then species=need[2] end
  if father.species==ditto and mother.gender~=1 then mother,father=father,mother end
  return species,mother,father
end

local function iv(record,stat)
  return record.ivs and record.ivs[stat+1] or record.iv or 15
end

-- Three different stats come from the parents, the rest are its own.
local function inheritStats(p,ivs,random)
  local mons,left=p.daycare.mons,{0,1,2,3,4,5}
  local holders={}
  for i=1,2 do if power[mons[i].item] then holders[#holders+1]=mons[i] end end
  local first=holders[#holders==2 and random(0,1)+1 or 1]
  local count=3
  if first then
    local stat=power[first.item]
    ivs[stat+1]=iv(first,stat)
    table.remove(left,stat+1)
    count=2
  end
  for _=1,count do
    local stat=table.remove(left,random(1,#left))
    ivs[stat+1]=iv(mons[random(0,1)+1],stat)
  end
end

local function allLevels(cart,species)
  local data,ids=Binary.reader(cart:member("a/0/3/3",species)),{}
  for at=0,data.size-2,2 do
    local entry=data.u16(at)
    if entry==65535 then break end
    ids[entry%512]=true
  end
  return ids
end

-- InheritMoves: from the father, moves only parents can pass on, then those
-- from machines the baby can use. Then level-up moves both parents know.
local function inheritMoves(cart,egg,mother,father)
  local special={}
  for _,id in ipairs(cart:eggMoves(egg.species)) do special[id]=true end
  for _,id in ipairs(father.moves) do if special[id] then learn(egg,id) end end
  local personal=Forms.personal(cart,egg)
  for _,id in ipairs(father.moves) do
    for i,move in ipairs(Machines) do
      if move==id and floor(personal:byte(29+floor((i-1)/8))/2^((i-1)%8))%2==1 then learn(egg,id) end
    end
  end
  local levels=allLevels(cart,Forms.index(egg.species,egg.form))
  for _,id in ipairs(father.moves) do
    if levels[id] and known(mother,id) then learn(egg,id) end
  end
end

function DayCare.forget(p)
  p.daycare.egg,p.eggSteps=nil,0
end

-- PRandom, which makes one personality from another.
local function another(pid)
  local low,high=pid%65536,floor(pid/65536)
  return (low*1812433253+high*1812433253%65536*65536+1)%4294967296
end

-- Parents from two countries: up to four more chances of the other colors.
local function worldwide(p)
  local pid,mons=p.daycare.egg,p.daycare.mons
  if (mons[1].language or 2)==(mons[2].language or 2) then return pid end
  for _=1,4 do
    if Shiny.check(p.trainerId or 0,pid) then break end
    pid=another(pid)
  end
  return pid
end

-- GiveEggToPlayer. The Egg is made when it is collected, from the parents
-- as they are now and the personality decided when it was found.
function DayCare.give(cart,p,random)
  random=random or math.random
  if not p.daycare.egg or #p.party>=6 then return end
  local species,mother,father=parents(cart,p)
  local compatibility=Runtime.wants("breeding.egg_created") and select(2,DayCare.compatibility(cart,p))
  local egg=Egg.make(cart,p,species)
  egg.pid=worldwide(p)
  local bred=egg.species==species
  egg.gender=Identity.decide(cart,egg.species,egg.pid,1)
  egg.form=bred and mother.form or nil
  egg.ivs={}
  for i=1,6 do egg.ivs[i]=random(0,31) end
  inheritStats(p,egg.ivs,random)
  if bred then inheritMoves(cart,egg,mother,father) end
  if bred and species==pichu and (mother.item==lightBall or father.item==lightBall) then learn(egg,voltTackle) end
  egg.hp,egg.maxHp=nil,nil
  Roster.prepare(cart,p)
  DayCare.forget(p)
  Egg.created(p,egg,mother,father,compatibility or nil)
  return egg
end

-- The boarders in their pen. Drawn from the save, so they are placed anew
-- each time the room is shown and after one is taken home.
function DayCare.show(game)
  local p=game.player
  local objects=game.world:allObjects(p.map)
  for i=#objects,1,-1 do
    if objects[i].id==yard[1] or objects[i].id==yard[2] then table.remove(objects,i) end
  end
  for i,record in ipairs(p.daycare.mons) do
    local sprite=Actors.follower(record.species,record.form,record.gender)
    objects[#objects+1]={id=yard[i],sprite=sprite,shiny=Shiny.of(p,record),x=6+2*i,z=1+4*i,dir="down",movement=11,
      type=0,flag=0,script=0,range=0,param0=2,param1=0,param2=0}
  end
end

local function count(p)
  local total=Roster.eligibleCount(p)
  for _,record in ipairs(p.box) do if not record.egg then total=total+1 end end
  return total
end

-- What the man (6) or the lady (7) says on the phone: a list of messages,
-- each with the name and the number of levels it mentions.
function DayCare.phone(cart,p,contact,female,inside)
  local mons,lines=p.daycare.mons,{}
  local function add(index,...) lines[#lines+1]={index,...} end
  if contact==6 then
    add(2)
    if p.daycare.egg then add(3);return lines end
    add(4+#mons,mons[1] and name(cart,mons[1]),mons[2] and name(cart,mons[2]))
    if #mons==2 then add(7+attraction[DayCare.compatibility(cart,p)]) end
    add(11)
    return lines
  end
  if inside then add(female and 2 or 1);return lines end
  add(female and 4 or 3)
  if #mons==0 then add(10);return lines end
  add(5)
  for i,record in ipairs(mons) do
    local levels=DayCare.growth(cart,p,i)
    if levels>0 then add(6,name(cart,record),levels) end
  end
  add(#mons==1 and #lines>2 and 8 or 9)
  return lines
end

function DayCare.command(s,op,a,b,c,d)
  local p,cart=s.p,s.cart
  p.daycare=p.daycare or {mons={}}
  local mons=p.daycare.mons
  if op==312 then
    for i,record in ipairs(mons) do s.buffers[i]=name(cart,record) end
    if mons[1] then s.buffers[3]=mons[1].ot or p.name end
  elseif op==313 then s:set(a,DayCare.state(p))
  elseif op==358 then s:set(a,count(p))
  elseif op==361 then
    local record=DayCare.take(cart,p,s:get(b)+1)
    if record then s.buffers[1]=name(cart,record) end
    s:set(a,record and record.species or 0)
  elseif op==365 then DayCare.forget(p)
  elseif op==366 then DayCare.give(cart,p)
  elseif op==367 or op==371 then
    local index=s:get(b)+1
    if not mons[index] then return s:set(a,0) end
    local value=op==367 and DayCare.price(cart,p,index) or DayCare.growth(cart,p,index)
    s.buffers[1],s.buffers[2]=name(cart,mons[index]),tostring(value)
    s:set(a,value)
  elseif op==372 then
    local last=mons[#mons]
    s.buffers[1]=last and name(cart,last)
    s:set(a,last and last.species or 0)
  elseif op==373 then
    DayCare.put(cart,p,s:get(a)+1)
    DayCare.show(s.game)
  elseif op==385 then
    local record=mons[s:get(d)+1]
    if not record then return end
    local nidoran=(record.species==29 or record.species==32) and not record.nickname
    s.buffers[s:get(a)+1]=name(cart,record)
    s.buffers[s:get(b)+1]=tostring((grown(cart,record)))
    s.buffers[s:get(c)+1]=(nidoran or record.gender==2) and "" or s.game.dialogue:message(40,55+record.gender)
  elseif op==387 then
    s:set(a,attraction[DayCare.compatibility(cart,p)])
  elseif op==388 then s:set(a,p.daycare.egg~=nil)
  elseif op==690 then
    -- DaycareSanitizeMon: this one item can't be left there.
    local record=p.party[s:get(a)+1]
    local held=record and record.item==griseousOrb
    local kept=held and not Inventory.add(p,griseousOrb,1)
    if held and not kept then record.item=nil end
    if record and not kept then
      if (record.form or 0)>0 then Forms.rotom(cart,record,0,0) end
      if record.species==487 then Forms.held(cart,record) end
      Forms.fold(cart,record)
    end
    s:set(b,kept and 255 or 0)
  elseif op==715 then DayCare.show(s.game)
  end
end

return DayCare
