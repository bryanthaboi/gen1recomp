-- The Frontier's trainers and the Pokémon they pick from (battle_tower_setup.c
-- and frontier_trainers.c). A trainer has a list of ready-made sets. A set has
-- a species, four moves, an item, a nature and the stats it was trained in.
-- What comes out of here in "mons" is small enough for a save:
--   {set=,species=,form=,item=,moves={4},pid=,otId=,iv=,mask=,friendship=}
local bit = require("bit")
local Binary = require("src.import.gen5.Binary")
local Rules = require("src.core.game4.battle.Rules")
local Stats = require("src.core.game4.battle.Stats")
local Trainers = {partners=300,palmer={305,306}}
local floor, min = math.floor, math.min

local names,intros=27,724
local cached=setmetatable({},{__mode="k"})
local function store(cart)
  cached[cart]=cached[cart] or {trainers={},sets={}}
  return cached[cart]
end

function Trainers.record(cart,id)
  local known=store(cart).trainers
  if not known[id] then
    local data,sets=Binary.reader(cart:member("a/2/0/2",id)),{}
    for i=1,data.u16(2) do sets[i]=data.u16(2+2*i) end
    local class=data.u16(0)
    known[id]={id=id,class=class,name=Rules.message(cart,names,id),
      title=Rules.message(cart,730,class),sets=sets}
  end
  return known[id]
end

function Trainers.set(cart,id)
  local known=store(cart).sets
  if not known[id] then
    local data,moves=Binary.reader(cart:member("a/2/0/3",id)),{}
    for i=1,4 do moves[i]=data.u16(2*i) end
    known[id]={species=data.u16(0),moves=moves,mask=data.u8(10),nature=data.u8(11),
      item=data.u16(12),form=data.u16(14)}
  end
  return known[id]
end

-- The three things a trainer says: 0 before, 1 after winning, 2 after losing.
function Trainers.says(cart,id,which) return Rules.message(cart,intros,id*3+which) end

-- FrontierTrainer_GetClassSprite
function Trainers.sprite(cart,class)
  local list=Binary.reader(cart:table("frontier.trainerSprites"))
  for at=0,list.size-4,4 do
    if list.u16(at)==class then return list.u16(at+2) end
  end
  return 3
end

function Trainers.iv(id)
  for _,row in ipairs({{100,3},{120,6},{140,9},{160,12},{180,15},{200,18},{220,21}}) do
    if id<row[1] then return row[2] end
  end
  return 31
end

function Trainers.banned(cart,species,form)
  local list=Binary.reader(cart:table("frontier.banned"))
  for at=0,list.size-2,2 do if list.u16(at)==species then return true end end
  return species==172 and form==1 -- the Pichu with the spiky ear
end

-- ------- picking sets

local function has(list,value)
  for _,entry in ipairs(list or {}) do if entry==value then return true end end
  return false
end

-- BattleTower_GenerateFrontierMons: no species twice, none that is in species.
-- An item that is there already, or in items, is refused fifty times. After
-- that anything goes and all of them get other items (the second answer).
-- roll answers with 0 to 65535.
function Trainers.pick(cart,id,count,roll,species,items)
  local sets,picked,failed=Trainers.record(cart,id).sets,{},0
  while #picked<count do
    local candidate=sets[roll()%256%#sets+1]
    local set=Trainers.set(cart,candidate)
    local same,item=has(species,set.species),false
    for _,other in ipairs(picked) do
      other=Trainers.set(cart,other)
      if other.species==set.species then same=true end
      if other.item~=0 and other.item==set.item then item=true end
    end
    item=item or set.item~=0 and has(items,set.item)
    if not same then
      if failed<50 and item then failed=failed+1 else picked[#picked+1]=candidate end
    end
  end
  return picked,failed>=50
end

-- FrontierTrainer_PickMonSets, for the other places: no species or item twice.
-- Those in species and items are only avoided for the first fifty tries.
function Trainers.pickOther(cart,id,count,roll,species,items)
  local sets,picked,tries=Trainers.record(cart,id).sets,{},0
  while #picked<count do
    local candidate=sets[roll()%#sets+1]
    local set,same=Trainers.set(cart,candidate),false
    for _,other in ipairs(picked) do
      other=Trainers.set(cart,other)
      if other.species==set.species or other.item==set.item then same=true end
    end
    if not same then
      if tries<50 and (has(species,set.species) or has(items,set.item)) then tries=tries+1
      else picked[#picked+1]=candidate end
    end
  end
  return picked,tries>=50
end

-- ------- making the Pokémon

local function shiny(otId,pid)
  local a,b=otId%65536,floor(otId/65536)
  local c,d=pid%65536,floor(pid/65536)
  return bit.bxor(a,b,c,d)<8
end

-- how: iv, otId, pid (rolled if absent), slot from 0 and replace for the item
-- that takes the place of the set's own.
function Trainers.mon(cart,setId,how,roll)
  local set=Trainers.set(cart,setId)
  local mon={set=setId,species=set.species,form=set.form,item=set.item,moves={},
    iv=how.iv or 0,mask=set.mask,friendship=255,otId=how.otId}
  if how.replace then
    mon.item=Binary.reader(cart:table("tower.replacements")).u16(how.slot%4*2)
  end
  for i,move in ipairs(set.moves) do
    mon.moves[i]=move
    if move==218 then mon.friendship=0 end -- Frustration
  end
  mon.pid=how.pid
  if not mon.pid or mon.pid==0 then
    repeat
      local low=roll()
      mon.pid=low+roll()*65536
    until mon.pid%25==set.nature and not shiny(mon.otId,mon.pid)
  end
  return mon
end

function Trainers.number(roll)
  local low=roll()
  return low+roll()*65536
end

-- The sets, their owner's number and the Pokémon, in the order the original
-- asks for its numbers. keep is for a team that was made before.
function Trainers.team(cart,id,count,roll,species,items)
  local sets,replace=Trainers.pick(cart,id,count,roll,species,items)
  local otId,mons=Trainers.number(roll),{}
  for i,set in ipairs(sets) do
    mons[i]=Trainers.mon(cart,set,{iv=Trainers.iv(id),otId=otId,slot=i-1,replace=replace},roll)
  end
  return mons,replace
end

function Trainers.evs(mask)
  local count,evs=0,{}
  for i=0,5 do if floor(mask/2^i)%2==1 then count=count+1 end end
  for i=0,5 do evs[i+1]=floor(mask/2^i)%2==1 and min(255,floor(510/count)) or 0 end
  return evs
end

-- One of them ready to fight. level is 50 in all five places (120 in the
-- original stands for it, and 121 for 100).
function Trainers.fighter(cart,mon,level)
  local ids={}
  for i,id in ipairs(mon.moves) do if id~=0 then ids[#ids+1]=id end end
  local out=Rules.mon(cart,mon.species,level or 50,nil,ids,mon.iv,nil,mon.form)
  out.pid,out.iv,out.form=mon.pid,mon.iv,mon.form>0 and mon.form or nil
  Stats.count(cart,out,mon.iv,Trainers.evs(mon.mask),mon.pid%25)
  if mon.pid%2==1 and out.secondAbility~=0 then out.ability=out.secondAbility end
  local ratio=cart:member("a/0/0/2",mon.species):byte(17)
  out.gender=ratio==255 and 2 or (ratio==254 or ratio~=0 and mon.pid%256<ratio) and 1 or 0
  out.female,out.friendship,out.shiny=out.gender==1,mon.friendship,false
  out.item=mon.item~=0 and mon.item or nil
  Rules.hold(cart,out,out.item)
  return out
end

-- The same as a party's record, for places that lend it to the player.
function Trainers.record50(cart,mon,level)
  local fighter=Trainers.fighter(cart,mon,level)
  local ids={}
  for i,move in ipairs(fighter.moves) do ids[i]=move.id end
  return {species=mon.species,form=mon.form>0 and mon.form or nil,level=level or 50,
    experience=fighter.growth.u32((level or 50)*4),moves=ids,pp={},pid=mon.pid,otId=mon.otId,
    iv=mon.iv,evs=Trainers.evs(mon.mask),item=fighter.item,gender=fighter.gender,
    friendship=mon.friendship,hp=fighter.maxHp,maxHp=fighter.maxHp}
end

-- As Trainer.load makes them for a battle (see Fight.lua).
function Trainers.opponent(cart,id,mons,level)
  local record=Trainers.record(cart,id)
  local out={id=id,class=record.class,name=record.name,title=record.title,party={},items={},
    wins=Trainers.says(cart,id,1),loses=Trainers.says(cart,id,2)}
  for i,mon in ipairs(mons) do out.party[i]=Trainers.fighter(cart,mon,level) end
  return out
end

return Trainers
