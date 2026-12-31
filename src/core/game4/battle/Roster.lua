-- Only scalar data, move IDs and PP cross the save boundary. Reconstruct
-- combat stats and learnsets from the cartridge when a member is sent out.
local ItemList = require("src.core.game4.ItemList")
local Species = require("src.core.game4.Species")
local Records = require("src.core.game4.Records")
local Binary = require("src.import.gen5.Binary")
local Forms = require("src.core.game4.Forms")
local Identity = require("src.core.game4.Identity")
local Maps = require("src.core.game4.Maps")
local Pokerus = require("src.core.game4.field.Pokerus")
local Rules = require("src.core.game4.battle.Rules")
local Stats = require("src.core.game4.battle.Stats")
local Unown = require("src.core.game4.Unown")
local DSHooks = require("src.mods.DSHooks")
local Roster = {}
local floor, max, min = math.floor, math.max, math.min
local legacy = setmetatable({}, {__mode="k"})

-- What a Pokémon learned in battle only shows once its stats are worked out
-- again, at the next level for one. Until then counted has what it knew before.
local function learned(record)
  if Identity.validEvs(record.counted) then return record.counted end
  return Identity.validEvs(record.evs) and record.evs or nil
end

function Roster.friendship(cart,record)
  return record.friendship or cart:member("a/0/0/2",record.species or record.starter):byte(19) or 0
end

function Roster.mon(cart,record)
  local species,level = record.species or record.starter,record.level or 5
  local mon = Rules.mon(cart,species,level,record.pp,record.moves,record.ivs or record.iv,record.ppUps,record.form)
  if record.ability and record.ability>0 then mon.ability=record.ability
  elseif record.pid and mon.secondAbility~=0 and record.pid%2==1 then mon.ability=mon.secondAbility end
  mon.pid,mon.ivs,mon.form,mon.language=record.pid,record.ivs,record.form,record.language
  mon.ot,mon.otId,mon.otSecret,mon.otGender=record.ot,record.otId,record.otSecret,record.otGender
  if record.gender==0 or record.gender==1 or record.gender==2 then mon.gender=record.gender
  elseif record.gender=="female" then mon.gender=1
  elseif record.gender=="male" then mon.gender=0
  elseif record.gender=="none" then mon.gender=2 end
  mon.female=mon.gender==1
  mon.evs=learned(record)
  Stats.count(cart,mon,record.ivs or record.iv,mon.evs,Identity.nature(record))
  mon.friendship = Roster.friendship(cart,record)
  mon.hp = max(0,min(mon.maxHp,record.hp or mon.maxHp))
  mon.status,mon.sleep,mon.nickname = record.status,record.sleep,record.nickname
  if record.nickname and record.nickname~="" then mon.name=record.nickname end
  if record.egg then
    mon.egg,mon.name=true,Rules.message(cart,237,494) or "Egg"
  end
  mon.experience = record.experience or mon.growth.u32(level*4)
  Rules.hold(cart,mon,record.item)
  return mon
end

function Roster.store(record,mon)
  local orig=mon.volatile.original
  local species=orig and orig.species or mon.species
  local pp=orig and orig.pp or mon.pp
  local moves=orig and orig.moves or mon.moves
  local mimic=not orig and mon.volatile.mimic
  if mimic then
    local savedPP={}
    for k,v in pairs(mon.pp or {}) do
      if k~=mimic.copyKey then savedPP[k]=v end
    end
    savedPP[mimic.key]=mimic.pp
    pp=savedPP
  end
  record.species,record.level,record.maxHp,record.hp = species,mon.level,mon.maxHp,mon.hp
  record.status,record.sleep,record.pp = mon.status,mon.sleep,pp
  record.experience = mon.experience or mon.growth.u32(mon.level*4)
  if not record.moves then
    record.moves = {}
    for i,m in ipairs(moves) do
      local actual=mimic and mimic.slot==i and mimic.move or m
      record.moves[#record.moves+1] = actual.id
    end
  end
end

local function register(p, mon) require("src.core.game4.dex.Seen").catch(p,mon) end

-- Keep the old starter-only fields readable without changing the order of
-- the party. In particular switching in battle must not rewrite p.starter.
local function findStarter(p)
  for _,record in ipairs(p.party) do if record.isStarter then return record end end
  for _,record in ipairs(p.box or {}) do if record.isStarter then return record end end
  for _,record in ipairs(p.daycare and p.daycare.mons or {}) do if record.isStarter then return record end end
end

function Roster.sync(p)
  local record=findStarter(p)
  if not record then return end
  p.hp,p.maxHp,p.level,p.experience,p.pp=record.hp,record.maxHp,record.level,record.experience,record.pp
  legacy[p]={hp=p.hp,level=p.level,experience=p.experience,pp=p.pp}
end

function Roster.prepare(cart,p)
  p.party,p.box=p.party or {},p.box or {}
  p.seen,p.caught=p.seen or {},p.caught or {}
  -- Only a save without a party needs its starter made. With one, a starter
  -- that isn't there has left, and another of its species must not replace it.
  if #p.party==0 and p.starter and not findStarter(p) then
    p.party[1]={species=p.starter,isStarter=true,level=p.level or 5,experience=p.experience,hp=p.hp,pp=p.pp}
  end
  local function share(record,mon)
    -- A save can be older than a rule about stats. It keeps its share of HP.
    if record.hp and record.maxHp and record.hp>0 and record.maxHp>0 and record.maxHp~=mon.maxHp then
      mon.hp=max(1,min(mon.maxHp,math.ceil(record.hp*mon.maxHp/record.maxHp)))
    end
  end
  for _,record in ipairs(p.party) do
    if record.isStarter and legacy[p] then
      for key,prior in pairs(legacy[p]) do
        if p[key]~=prior and record[key]==prior then record[key]=p[key] end
      end
    end
    if not record.maxHp then record.counted=nil end
    local mon=Roster.mon(cart,record)
    share(record,mon)
    Roster.store(record,mon)
    -- An older save keeps what it says of the Pokédex.
    if not record.egg and not p.caught[Species.key(record.species)] then register(p,mon) end
  end
  -- Elsewhere HP can only differ for what those rules are about.
  for _,records in ipairs({p.box,p.daycare and p.daycare.mons or {}}) do
    for _,record in ipairs(records) do
      if record.maxHp and not record.egg and (record.evs or record.species==292) then
        local mon=Roster.mon(cart,record)
        share(record,mon)
        record.hp,record.maxHp=mon.hp,mon.maxHp
      end
    end
  end
  if p.starter and not p.caught[tostring(p.starter)] then register(p,{species=p.starter}) end
  Roster.sync(p)
  return p.party
end

function Roster.heal(cart,p)
  Roster.prepare(cart,p)
  for _,record in ipairs(p.party) do
    if not record.egg then
      record.hp,record.status,record.sleep,record.pp=record.maxHp,nil,nil,{}
      Roster.store(record,Roster.mon(cart,record))
    end
  end
  Roster.sync(p)
end

function Roster.eligible(record)
  return record and not record.egg and record.hp>0
end

function Roster.eligibleCount(p)
  local count=0
  for _,record in ipairs(p and p.party or {}) do
    if Roster.eligible(record) then count=count+1 end
  end
  return count
end

function Roster.first(p,exclude)
  for i,record in ipairs(p.party) do
    if Roster.eligible(record) and (not exclude or not exclude[i]) then return i end
  end
end

function Roster.hasSpace(p)
  return #p.party<6 or #p.box<540
end

-- Saves are dense. Preserve assigned cells, then place new records in
-- the first vacant cell starting in the active Box and wrapping at 18.
function Roster.boxSlots(p)
  assert(#p.box<=540,"Johto storage capacity exceeded")
  local box=p.activeBox
  if type(box)~="number" or box%1~=0 or box<1 or box>18 then box=1 end
  local slots={}
  for _,record in ipairs(p.box) do
    local s=record.pcSlot
    if type(s)=="number" and s%1==0 and s>=1 and s<=540 and not slots[s] then
      slots[s]=record
    else record.pcSlot=nil end
  end
  local cursor=(box-1)*30+1
  for _,record in ipairs(p.box) do
    if not record.pcSlot then
      while slots[cursor] do cursor=cursor%540+1 end
      record.pcSlot,slots[cursor]=cursor,record
    end
  end
  return slots,box
end

function Roster.catch(p,mon,ball,claim)
  if not Roster.hasSpace(p) then return end
  local orig=mon.volatile.original
  local species=orig and orig.species or mon.species
  local moves=orig and orig.moves or mon.moves
  local record = {ball=ball,pid=mon.pid,gender=mon.gender,item=mon.item}
  if ball==497 then record.friendship=200 end -- Friend Ball
  local ivs=orig and orig.ivs or mon.ivs
  if type(ivs)=="table" then
    record.ivs={ivs[1],ivs[2],ivs[3],ivs[4],ivs[5],ivs[6]}
  end
  Roster.store(record,mon)
  register(p,{species=species,gender=mon.gender,form=orig and orig.form or not orig and mon.form or nil})
  require("src.core.game4.summary.Memo").met(p,record)
  if species==Unown.species and not orig then
    record.form=mon.form
    Unown.catch(p,mon.form)
  else
    -- What a battle does to a form ends with it (volatile.shape).
    local form=Forms.valid(species,orig and orig.form or not orig and mon.form or 0)
    record.form=form>0 and form or nil
  end
  if #p.party>=6 and claim and claim(record) then return record,false,true end
  local target = #p.party<6 and p.party or p.box
  target[#target+1]=record
  if target==p.box then
    Roster.boxSlots(p)
    p.activeBox=math.ceil(record.pcSlot/30)
    record.hp,record.status,record.sleep=record.maxHp,nil,nil
    for _,move in ipairs(moves) do record.pp[move.key]=move.maxPP end
  end
  return record,target==p.box
end

function Roster.keep(battle,ball)
  local p,foe=battle.player,battle.foe
  local original=foe.volatile.original
  local first=not p.caught[Species.key(original and original.species or foe.species)]
  local record,boxed,claimed=Roster.catch(p,foe,ball,function(record)
    return DSHooks.partyFull(battle,record,foe.name)
  end)
  -- src/battle/battle_util.c:5236
  if record then record.metTerrain=battle.terrain end
  battle.claimed=claimed
  if record then Records.add(p,10) end -- src/battle/battle_command.c:6989
  if claimed then DSHooks.caught(battle,record,ball,first,nil,nil,"mod")
  elseif record then
    local box=boxed and math.ceil(record.pcSlot/30) or nil
    DSHooks.caught(battle,record,ball,first,box,box and (record.pcSlot-1)%30+1 or #p.party)
  end
  return record,boxed
end

-- CalcMonStats for what is kept: everything learned counts from now on, and
-- HP grows by as much as its highest value. A fainted Pokémon stays fainted.
function Roster.recount(cart,record)
  local hp,old=record.hp,record.maxHp or 0
  record.counted=nil
  local mon=Roster.mon(cart,record)
  if not hp or old==0 then mon.hp=mon.maxHp
  elseif hp>0 then mon.hp=mon.species==292 and 1 or max(1,min(mon.maxHp,hp+max(0,mon.maxHp-old))) end
  Roster.store(record,mon)
  return mon
end

-- MonApplyFriendshipMod and ApplyMonMoodModifier: what an event does below 100
-- points, below 200 and from there on, and to the mood.
local feelings={
  level={5,3,2,40},league={3,2,1,50},machine={1,1,0,40},faint={-1,-1,-1,-80},
  outclassed={-5,-5,-10,-100},poison={-5,-5,-10,-50},
}
-- points can also be the number itself. An item brings its own.
function Roster.befriend(cart,p,record,event,mood,why)
  if record.egg then return end
  local now=Roster.friendship(cart,record)
  local points=event
  if type(event)=="string" then
    local row=feelings[event]
    points,mood=row[now<100 and 1 or now<200 and 2 or 3],row[4]
  end
  if points>0 then
    if record.ball==11 then points=points+1 end -- Luxury Ball
    local map=p and Maps[p.map]
    if record.eggLocation and map and record.eggLocation==map.section then points=points+1 end
    if ItemList.base(record.item)==218 then points=floor(points*150/100) end -- Soothe Bell
  end
  record.friendship=max(0,min(255,now+points))
  if mood then record.mood=max(-127,min(127,(record.mood or 0)+mood)) end
  DSHooks.befriended(DSHooks.owner(p),record,type(event)=="string" and event or why or "script",now,record.friendship)
  return record.friendship~=now
end

-- BattleScript_CalcEffortValues. Each stat takes what the opponent leaves,
-- and an item that trains one adds to it. 255 is the most for one, 510 for all.
local trains={[294]=1,[289]=2,[290]=3,[293]=4,[291]=5,[292]=6} -- Power Weight and the others
function Roster.train(cart,record,species)
  local data=Binary.reader(cart:member("a/0/0/2",species))
  local yield=data.size>11 and data.u16(10) or 0
  local old=Identity.validEvs(record.evs) and record.evs or {0,0,0,0,0,0}
  local evs,total,grew={},0,false
  for i=1,6 do evs[i]=old[i]; total=total+old[i] end
  for i=1,6 do
    if total>=510 then break end
    local gain=floor(yield/4^(i-1))%4
    if trains[ItemList.base(record.item)]==i then gain=gain+4 end
    if Pokerus.had(record) then gain=gain*2 end
    if ItemList.base(record.item)==215 then gain=gain*2 end -- Macho Brace
    gain=min(gain,510-total,255-evs[i])
    if gain>0 then evs[i],total,grew=evs[i]+gain,total+gain,true end
  end
  if not grew then return end
  if not record.counted then
    record.counted={}
    for i=1,6 do record.counted[i]=old[i] end
  end
  record.evs=evs
end

-- Pokemon_TryLevelUp: one level, if there is EXP for it. The caller has the
-- stats from before and after it, and deals with the moves.
function Roster.levelUp(cart,p,record)
  if record.egg or record.level>=100 then return end
  local before=Roster.mon(cart,record)
  if record.experience<before.growth.u32((record.level+1)*4) then return end
  record.level=record.level+1
  Roster.befriend(cart,p,record,"level")
  return before,Roster.recount(cart,record)
end

-- MonTryLearnMoveOnLevelUp: the moves of exactly this level it doesn't know.
function Roster.newMoves(cart,record)
  local list={}
  for _,id in ipairs(Rules.learnset(cart,Forms.index(record.species,record.form),record.level,record.level-1)) do
    local known=false
    for _,existing in ipairs(record.moves) do if existing==id then known=true end end
    if not known then list[#list+1]=id end
  end
  return list
end

local hmMoves = {[15]=true,[19]=true,[57]=true,[70]=true,[127]=true,[249]=true,[250]=true,[431]=true}
function Roster.replace(cart,record,index,id)
  local previous=record.moves[index]
  if not previous or hmMoves[previous] then return false end
  local key=tostring(previous)
  record.pp[key]=nil
  if record.ppUps then record.ppUps[key]=nil end
  record.moves[index]=id
  Rules.move(cart,id,record.pp)
  DSHooks.learned(nil,record,id)
  return true
end

return Roster
