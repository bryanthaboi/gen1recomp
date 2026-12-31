-- What the computer decides for the trainers, for roaming Pokémon and for a
-- partner: to switch, to use an item or which move, and who comes next. Other
-- wild Pokémon just use any move. The moves are picked by the cartridge's own
-- script (AIScript.lua); everything else follows trainer_ai.c.
-- A choice only looks at the battle and never changes it, except for
-- mon.volatile.seen, what the computer has seen of a Pokémon since it came in:
-- moves (numbers, in the order it saw them), ability, item, previous (the last
-- move, if it worked), hit and by (the move that last hit it, and whose).
local ItemList = require("src.core.game4.ItemList")
local Abilities = require("src.core.game4.battle.Abilities")
local Estimate = require("src.core.game4.battle.Estimate")
local Holding = require("src.core.game4.battle.Holding")
local Script = require("src.core.game4.battle.AIScript")
local Types = require("src.core.game4.battle.Types")
local Words = require("src.core.game4.battle.Words")
local ModBattle = require("src.mods.gen4.Battle")
local AI = {}
local floor, max = math.floor, math.max
local STRUGGLE,CURSE=165,109
local ROAMER,PAIR=29,7 -- bits of the script's flags

AI.seen,AI.place=Script.seen,Script.place

-- ------- what it gets to see

-- After a move: whether it worked, and whom it hit.
function AI.used(user,target,move,worked)
  local id=move.id or STRUGGLE
  Script.seen(user).previous=worked and id or nil
  if target and target~=user then
    local seen=Script.seen(target)
    seen.hit,seen.by=id,user
  end
end
-- Something kept it from using one on target.
function AI.idle(user,target)
  Script.seen(user).previous=nil
  if target then Script.seen(target).hit=nil end
end
-- What hit someone no longer counts once it has had its own turn.
function AI.acted(user) Script.seen(user).hit=nil end

-- A message on the screen gives away an ability or an item it names with
-- whoever has it. values are the names in it.
function AI.heard(battle,values)
  if type(values)~="table" or #values<2 or not battle.trainer and not battle.roamerId then return end
  local named={}
  for i=1,#values do if values[i] then named[values[i]]=true end end
  for _,place in ipairs(battle:places()) do
    local mon=place.mon
    if named[mon.name] then
      if named[Words.abilityName(battle.cart,mon.ability)] then Script.seen(mon).ability=mon.ability end
      local item=Holding.of(battle,mon)
      if item and named[Holding.name(battle.cart,item)] then Script.seen(mon).item=item end
    end
  end
end

-- It has four places for the moves of an opponent and fills the first empty
-- one, once for every time it thinks about it.
local function note(target)
  local seen=Script.seen(target)
  local last=seen.previous
  if not last or #seen.moves>=4 then return end
  for _,id in ipairs(seen.moves) do if id==last then return end end
  seen.moves[#seen.moves+1]=last
end

-- ------- choosing a move

local function opposite(place) return bit.bxor(place,1) end
local function across(battle,place)
  return battle.double and {opposite(place),bit.bxor(opposite(place),2)} or {opposite(place)}
end

local flagged=setmetatable({},{__mode="k"})
-- The script's parts a trainer goes by, one bit for each.
function AI.flags(cart,trainer)
  if trainer.flags then return trainer.flags end
  if not trainer.id then return 0 end
  flagged[cart]=flagged[cart] or {}
  local list=flagged[cart]
  if not list[trainer.id] then
    local a,b,c,d=cart:member("a/0/5/5",trainer.id):byte(13,16)
    list[trainer.id]=a+b*2^8+c*2^16+d*2^24
  end
  return list[trainer.id]
end

-- Scores every move against one target. usable says which slots it can use.
-- Returns the scores, or nothing and true if it would rather run.
local function weigh(battle,flags,attacker,target,usable)
  local cart=battle.cart
  local ai=cart:trainerAI()
  local user=Script.at(battle,attacker)
  local c={battle=battle,words=ai.words,attacker=attacker,target=target,scores={},rolls={}}
  for i=1,4 do c.scores[i]=usable[i] and 100 or 0 end
  for i=1,4 do c.rolls[i]=100-(battle.random(16)-1) end
  if attacker%2~=target%2 then note(Script.at(battle,target)) end
  local moves=Script.known(user)
  for part=0,31 do
    if Script.flag(flags,part) then
      for slot=1,4 do
        local move=user.moves[slot]
        if move and (user.pp[move.key] or 0)>0 then
          c.slot,c.move=slot,moves[slot]
          Script.run(c,ai.entries[part])
          if c.flee then return nil,true end
        else c.scores[slot]=0 end
      end
    end
  end
  if user~=Script.nobody and attacker%2~=target%2 then ModBattle.score(battle,user,Script.at(battle,target),usable,c.scores) end
  return c.scores
end

-- The best of them. Equal ones are drawn for, even if there is only one.
local function best(battle,user,scores)
  local most,list=scores[1],{1}
  for slot=2,4 do
    if user.moves[slot] then
      if scores[slot]==most then list[#list+1]=slot
      elseif scores[slot]>most then most,list=scores[slot],{slot} end
    end
  end
  return list[battle.random(#list)],most
end

-- One against one, or a roaming Pokémon.
local function single(battle,flags,attacker,usable)
  local scores,flee=weigh(battle,flags,attacker,attacker%2==1 and 0 or 1,usable)
  if flee then return nil,nil,true end
  return best(battle,Script.at(battle,attacker),scores),Script.at(battle,attacker%2==1 and 0 or 1)
end

-- With two on each side it also thinks about its own partner, as long as that
-- is as good as doing nothing.
local function double(battle,flags,attacker,usable)
  local user=Script.at(battle,attacker)
  local slots,values={},{}
  for target=0,3 do
    if target==attacker or Script.at(battle,target).hp<=0 then values[target]=-1
    else
      local scores,flee=weigh(battle,flags,attacker,target,usable)
      if flee then return nil,nil,true end
      slots[target],values[target]=best(battle,user,scores)
      if target%2==attacker%2 and values[target]<100 then values[target]=-1 end
    end
  end
  local most,list=values[0],{0}
  for target=1,3 do
    if values[target]==most then list[#list+1]=target
    elseif values[target]>most then most,list=values[target],{target} end
  end
  local target=list[battle.random(#list)]
  local slot=slots[target]
  if not slot then return nil end
  local move=user.moves[slot]
  if move.target==512 and target%2==0 or move.effect==CURSE and not Types.is(user,7) then target=attacker end
  return slot,Script.at(battle,target)
end

-- What mon does: one of its moves and whom that is for. usable are the moves
-- nothing keeps it from (see Choice.available), which may be Struggle. The
-- third result is true for one that flees instead.
function AI.move(battle,mon,usable)
  local place=AI.place(battle,mon)
  if not usable[1].key then return usable[1] end
  local side,slot=place%2+1,floor(place/2)+1
  local trainer=battle:trainerAt(side,slot)
  local flags=trainer and AI.flags(battle.cart,trainer) or battle.roamerId and 2^ROAMER or 0
  if battle.double and not Script.flag(flags,PAIR) then flags=flags+2^PAIR end
  local free={}
  for i,move in ipairs(mon.moves) do
    for _,other in ipairs(usable) do free[i]=free[i] or other==move end
  end
  local foes=across(battle,place)
  local foe=Script.at(battle,foes[1])
  if foe.hp<=0 and foes[2] then foe=Script.at(battle,foes[2]) end
  local chosen=ModBattle.brain(battle,mon,foe,free)
  if chosen then return mon.moves[chosen],foe end
  -- The script can favor a move that is refused. Then it thinks again.
  for _=1,20 do
    local index,target,flee=(battle.double and double or single)(battle,flags,place,free)
    if flee then return nil,nil,true end
    if index and free[index] then return mon.moves[index],target end
  end
  return usable[battle.random(#usable)]
end

-- ------- who could come in


-- The ones waiting, in the order the trainer has them. taken are numbers that
-- were chosen already. Places in the party change in battle; nth stays.
local function reserves(battle,place,taken)
  local list={}
  for _,entry in ipairs(Script.bench(battle,place,true)) do
    if entry.mon.hp>0 and not (taken and taken[entry.index]) then list[#list+1]=entry end
  end
  table.sort(list,function(a,b) return (a.mon.nth or a.index)<(b.mon.nth or b.index) end)
  return list
end
AI.reserves=reserves

-- Remembers that order. Called before anyone changes places.
function AI.count(party)
  if party[1] and party[1].nth then return end
  local seen={}
  for i,mon in ipairs(party) do if not seen[mon] then mon.nth,seen[mon]=i,true end end
end

local function flagsAgainst(battle,move,kind,user,target)
  local item=Estimate.held(battle,target)
  return Estimate.flags(battle,move,kind,user.ability,Abilities.of(target),item and item.effect,target.primary,target.secondary)
end

local function moves(battle,mon)
  local list={}
  for _,id in ipairs(Script.known(mon)) do if id~=0 then list[#list+1]=Estimate.move(battle.cart,id) end end
  return list
end

-- An opponent to think about, drawn if there are two.
local function anyone(battle,place)
  local list=across(battle,place)
  local at=list[2] and battle.random(2) or 1
  if Script.at(battle,list[at]).hp<=0 and list[2] then at=3-at end
  return Script.at(battle,list[at])
end

-- BattleAI_PostKOSwitchIn: whoever has the best types and a good move against
-- an opponent, or else the strongest attack. The number of nobody is nil.
-- The original keeps its sums in a byte and works out the attacks as if the
-- one that has just left made them. Both are kept.
function AI.successor(battle,place,taken)
  local list=reserves(battle,place,taken)
  local foe,gone,out=anyone(battle,place),Script.at(battle,place),{}
  while true do
    local most,found=0,nil
    for _,entry in ipairs(list) do
      if not out[entry] then
        local mon=entry.mon
        local value=(Estimate.typed(mon.primary,foe.primary,foe.secondary)
          +Estimate.typed(mon.secondary,foe.primary,foe.secondary))%256
        if value>most then most,found=value,entry end
      end
    end
    if not found then break end
    for _,move in ipairs(moves(battle,found.mon)) do
      if flagsAgainst(battle,move,Estimate.kind(battle,found.mon,move),found.mon,foe).super then return found.index end
    end
    out[found]=true
  end
  local most,value,found=0,0,nil
  for _,entry in ipairs(list) do
    for slot=1,4 do
      local id=Script.known(entry.mon)[slot]
      local move=Estimate.move(battle.cart,id)
      if id~=0 and move.power~=1 then
        value=Estimate.blow(battle,gone,foe,move,move.power,move.type)%256
        local damage,flags=Estimate.against(battle,gone,foe,move,Estimate.kind(battle,entry.mon,move),value)
        value=Estimate.immune(flags) and 0 or damage%256
      end
      if value>most then most,found=value,entry end
    end
  end
  return found and found.index
end

-- The next one for a place, however little speaks for it.
function AI.next(battle,place,taken)
  local index=AI.successor(battle,place,taken)
  if index then return index end
  local first=reserves(battle,place,taken)[1]
  return first and first.index
end

-- ------- whether to switch

-- Each reason returns whom to call in, true for the best one, or nothing.
-- c has battle, place, mon, list (who waits), foes and random (0 to n-1).

-- Only a very effective move hurts Wonder Guard.
local function sealed(c)
  local foe=c.foes[1]
  if c.battle.double or foe.ability~=Abilities.WONDER_GUARD then return end
  if Script.super(c.battle,c.mon) then return end
  for _,entry in ipairs(c.list) do
    for _,move in ipairs(moves(c.battle,entry.mon)) do
      if flagsAgainst(c.battle,move,Estimate.kind(c.battle,entry.mon,move),entry.mon,foe).super and c.random(3)<2 then
        return entry.index
      end
    end
  end
end

-- None of at least two attacks does anything.
local function useless(c)
  local battle,count=c.battle,0
  local one,other=c.foes[1],c.foes[2] or c.foes[1]
  for _,move in ipairs(moves(battle,c.mon)) do
    if move.power>0 then
      count=count+1
      for _,foe in ipairs({one,other}) do
        if foe.hp<=0 then return end
        local _,flags=Estimate.against(battle,c.mon,foe,move,Estimate.kind(battle,c.mon,move),0)
        if not flags.none then return end
      end
    end
  end
  if count<2 then return end
  for pass=1,2 do
    for _,entry in ipairs(c.list) do
      for _,move in ipairs(moves(battle,entry.mon)) do
        if move.power>0 then
          local kind=Estimate.kind(battle,entry.mon,move)
          for _,foe in ipairs({one,other}) do
            if foe.hp>0 then
              local flags=flagsAgainst(battle,move,kind,entry.mon,foe)
              if pass==1 and flags.super and c.random(3)<2 or pass==2 and not next(flags) and c.random(2)==0 then
                return entry.index
              end
            end
          end
        end
      end
    end
  end
end

-- The move that last hit it, if that was an attack.
local function lastHit(c)
  local seen=Script.seen(c.mon)
  local move=seen.hit and Estimate.move(c.battle.cart,seen.hit)
  return move and move.power>0 and move or nil,seen.by
end

local drinks={[10]=Abilities.FLASH_FIRE,[11]=Abilities.WATER_ABSORB,[13]=10} -- 10 is Volt Absorb
-- Someone else would feed on the attack.
local function absorbs(c)
  if Script.super(c.battle,c.mon) and c.random(3)~=0 then return end
  local move=lastHit(c)
  local wanted=move and drinks[move.type]
  if not wanted or Abilities.of(c.mon)==wanted then return end
  for _,entry in ipairs(c.list) do
    if entry.mon.ability==wanted and c.random(2)==1 then return entry.index end
  end
end

-- Someone else shrugs the attack off (sign) and has an answer to it.
local function resists(c,sign,odds)
  local move,by=lastHit(c)
  if not move or not by or not c.battle:position(by) then return end
  local kind=Estimate.kind(c.battle,by,move)
  for _,entry in ipairs(c.list) do
    local mon=entry.mon
    if flagsAgainst(c.battle,move,kind,{ability=Abilities.of(by)},mon)[sign] then
      for _,own in ipairs(moves(c.battle,mon)) do
        if flagsAgainst(c.battle,own,Estimate.kind(c.battle,mon,own),mon,by).super and c.random(odds)==0 then
          return entry.index
        end
      end
    end
  end
end

-- Natural Cure wakes it up on the way out.
local function rests(c)
  local mon=c.mon
  if mon.status~="sleep" or Abilities.of(mon)~=Abilities.NATURAL_CURE or mon.hp<floor(mon.maxHp/2) then return end
  local hit=Script.seen(mon).hit
  if not hit and c.random(2)==1 then return true end
  -- No move at all has no power either.
  if (not hit or Estimate.move(c.battle.cart,hit).power==0) and c.random(2)==1 then return true end
  return resists(c,"none",1) or resists(c,"weak",1) or c.random(2)==1 or nil
end

local function raised(mon)
  local value=0
  for _,stage in pairs(mon.stages) do value=value+max(0,stage) end
  return value
end

-- Whether it can't leave (TrainerAI_ShouldSwitch).
local function stuck(battle,place,mon)
  local volatile=mon.volatile
  if volatile.wrap or volatile.trapped or volatile.rooted then return true end
  for _,other in ipairs(across(battle,place)) do
    local ability=Script.at(battle,other).ability
    if Script.at(battle,other)~=Script.nobody and not Script.at(battle,other).volatile.suppressed
      and (ability==23 or ability==Abilities.ARENA_TRAP) then return true end
  end
  if Types.is(mon,8) then
    for _,other in ipairs(battle:places()) do
      if other.mon~=mon and Abilities.of(other.mon)==42 then return true end -- Magnet Pull
    end
  end
  return false
end

-- Whom to call in instead of mon, or nil to stay.
function AI.switch(battle,mon,taken)
  local place=AI.place(battle,mon)
  if stuck(battle,place,mon) then return nil end
  local c={battle=battle,place=place,mon=mon,list=reserves(battle,place,taken),foes={},
    random=function(n) return battle.random(n)-1 end}
  if not c.list[1] then return nil end
  for i,other in ipairs(across(battle,place)) do c.foes[i]=Script.at(battle,other) end
  local who=mon.volatile.perish==0 or sealed(c) or useless(c) or absorbs(c) or rests(c)
  if not who then
    if Script.super(battle,mon,true) or raised(mon)>=4 then return nil end
    who=resists(c,"none",2) or resists(c,"weak",3)
  end
  if who==true then who=AI.next(battle,place,taken) end
  return who or nil
end

-- ------- items

-- The bit of each condition in an item's record, and what is said about it.
local cured={{"sleep",1,887},{"poison",2,878},{"burn",4,881},{"freeze",8,884},{"paralyze",16,875},{"confusion",32,890}}
local raises={{"attack",16,true},{"defense",17},{"specialAttack",17,true},{"specialDefense",18},{"speed",18,true},{"accuracy",19}}

-- What an item does in the hands of a trainer. heals is how much HP it gives
-- (255 for all of it), cures the condition and its message, raises the stat
-- and by how much, and guard is Guard Spec. Only the first one counts, so a
-- Full Heal is only ever used on someone asleep.
function AI.remedy(cart,id)
  local data=ItemList.data(cart,id)
  if floor(data:byte(20)/4)%2==1 then return {heals=data:byte(28)} end
  for _,row in ipairs(cured) do
    if floor(data:byte(15)/row[2])%2==1 then return {cures=row[1],message=row[3]} end
  end
  for _,row in ipairs(raises) do
    local value=data:byte(row[2])
    value=row[3] and floor(value/16) or value%16
    if value>0 then return {raises=row[1],by=value} end
  end
  return {guard=data:byte(15)>=128}
end

-- The bag at a place. A trainer with two Pokémon out has it twice. A used
-- item leaves a 0, because later ones wait for the party to shrink.
local function bag(battle,slot)
  local trainer=battle:trainerAt(2,slot)
  if not trainer or not trainer.items then return nil end
  if battle.double and not battle.trainer.partnerTrainer then
    trainer.second=trainer.second or {unpack(trainer.items)}
    if slot==2 then return trainer.second end
  end
  return trainer.items
end

AI.FULL_RESTORE=23
-- The item a trainer uses on mon, which leaves the bag, or nil.
function AI.item(battle,mon)
  local side,slot=battle:position(mon)
  if side~=2 or battle.partner or mon.volatile.embargo then return nil end
  local items=bag(battle,slot)
  if not items then return nil end
  local living=mon.hp>0 and 1 or 0
  for _,entry in ipairs(Script.bench(battle,AI.place(battle,mon))) do
    if entry.mon.hp>0 then living=living+1 end
  end
  local low=mon.hp>0 and mon.hp<floor(mon.maxHp/4)
  local fresh=(mon.volatile.arrived or battle.turns)>=battle.turns-1
  for i,id in ipairs(items) do
    if id~=0 and (i==1 or living<=#items-(i-1)) then
      local remedy,use=AI.remedy(battle.cart,id),nil
      if id==AI.FULL_RESTORE then use=low
      elseif remedy.heals then
        use=remedy.heals>0 and mon.hp>0 and (low or mon.maxHp-mon.hp>remedy.heals)
      elseif remedy.cures then
        use=mon.status==remedy.cures or mon.status=="toxic" and remedy.cures=="poison"
          or remedy.cures=="confusion" and (mon.volatile.confused or 0)>0
      elseif fresh then use=remedy.raises or remedy.guard and (battle.sides[2].state.mist or 0)==0 end
      if use then
        items[i]=0
        return id,i
      end
    end
  end
end

function AI.spend(battle,mon,id)
  local side,slot=battle:position(mon)
  if side~=2 or battle.partner or mon.volatile.embargo then return nil end
  for i,held in ipairs(bag(battle,slot) or {}) do
    if held==id and id~=0 then
      bag(battle,slot)[i]=0
      return id,i
    end
  end
end

function AI.keep(battle,mon,id,at)
  local _,slot=battle:position(mon)
  bag(battle,slot)[at]=id
end

return AI
