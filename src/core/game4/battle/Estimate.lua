-- What the computer thinks an attack would do. It works this out by itself,
-- without the random spread and critical hits, and also for Pokémon that are
-- not out. Flags say how a type fares: super, weak (not very effective), none
-- (no effect), and lifted, risen and wonder for what Levitate, Magnet Rise
-- and Wonder Guard keep off. (trainer_ai.c, battle_util.c)
local DSHooks = require("src.mods.DSHooks")
local Abilities = require("src.core.game4.battle.Abilities")
local Damage = require("src.core.game4.battle.Damage")
local Data = require("src.core.game4.battle.Data")
local Field = require("src.core.game4.battle.Field")
local Holding = require("src.core.game4.battle.Holding")
local Types = require("src.core.game4.battle.Types")
local Estimate = {}
local floor, max, min = math.floor, math.max, math.min
local ADAPTABILITY,NORMALIZE,MOLD_BREAKER,TINTED_LENS,FILTER,SOLID_ROCK=91,96,104,110,111,116
local EXPERT_BELT,IRON_BALL=96,106 -- hold effects
local STRUGGLE=165

-- The defending types in the order the original goes through them, because
-- every step rounds. Normal and Fighting against Ghost come last.
local order={
  [0]={5,8,7},{0,15,3,2,14,6,5,17,8,7},{13,12,1,6,5,8},{12,3,4,5,7,8},{10,13,12,3,2,6,5,8},{10,15,1,4,2,6,8},
  {10,12,1,3,2,14,7,17,8},{0,14,17,8,7},{10,11,13,15,5,8},{},{10,11,12,15,6,5,16,8},{10,11,12,4,5,16},
  {10,11,12,3,4,2,6,5,16,8},{11,13,12,4,2,16},{1,3,14,17,8},{11,12,15,4,2,16,8,10},{16,8},{1,14,7,17,8},
}
local chart={}
for kind,list in pairs(order) do
  chart[kind]={}
  for i,t in ipairs(list) do
    chart[kind][i]={t,Types.multiplier(kind,{primary=t,secondary=t,volatile={},ability=0})}
  end
end

-- With the matchups that mods changed.
local function versus(kind)
  local own,out=DSHooks.matchups(kind),{}
  if not own then return chart[kind] or out end
  for _,row in ipairs(chart[kind] or {}) do
    local times=own[row[1]] or row[2]
    if times~=1 then out[#out+1]={row[1],times} end
    own[row[1]]=nil
  end
  for t=0,31 do if own[t] and own[t]~=1 then out[#out+1]={t,own[t]} end end
  return out
end

local records=setmetatable({},{__mode="k"})
-- A move's record. Number 0, an empty place, has one too. Shared.
function Estimate.move(cart,id)
  records[cart]=records[cart] or {}
  local list=records[cart]
  list[id]=list[id] or Data.move(cart,id,{})
  return list[id]
end

-- What mon holds, if it is any use to it.
local function held(battle,mon) return Holding.works(battle.cart,battle,mon) end
Estimate.held=held
local function effectOf(battle,mon)
  local item=held(battle,mon)
  return item and item.effect
end

local function heavy(battle,mon)
  return (battle.field.gravity or 0)>0 or mon.volatile.rooted or effectOf(battle,mon)==IRON_BALL
end
-- The ability of someone under attack, which Mold Breaker ignores.
local function guard(user,target) return Abilities.of(user)==MOLD_BREAKER and 0 or Abilities.of(target) end

-- Divides without ending at nothing (DamageDivide).
local function share(value,by) return value==0 and 0 or max(1,floor(value/by)) end

local function tell(flags,times,power)
  if times==0 then flags.none,flags.super,flags.weak=true,nil,nil
  elseif power then
    if times>1 then if flags.weak then flags.weak=nil else flags.super=true end
    elseif flags.super then flags.super=nil else flags.weak=true end
  end
end

-- These only strike on their second turn, which Wonder Guard waits for.
local delayed={[26]=true,[39]=true,[75]=true,[145]=true,[151]=true,[155]=true,[255]=true,[256]=true,[263]=true,[273]=true}

-- BattleSystem_ApplyTypeEffectiveness: what the types make of the damage, and
-- the flags. kind is the type if the move has another than usual, 0 if not.
-- fixed is for damage that no type changes.
function Estimate.against(battle,user,target,move,kind,damage,fixed)
  local flags={}
  if move.id==STRUGGLE then return damage,flags end
  local mine,theirs=Abilities.of(user),guard(user,target)
  if mine==NORMALIZE then kind=0 elseif kind==0 then kind=move.type end
  local volatile,power=target.volatile,move.power>0
  if not fixed and Types.is(user,kind) then damage=mine==ADAPTABILITY and damage*2 or floor(damage*15/10) end
  local low=heavy(battle,target)
  if kind==4 and theirs==Abilities.LEVITATE and not low then flags.lifted=true
  elseif kind==4 and volatile.risen and not low then flags.risen=true
  else
    local seen=volatile.identified or mine==Abilities.SCRAPPY
    for _,row in ipairs(versus(kind)) do
      local t,times=row[1],row[2]
      local skip=t==2 and (volatile.roost or kind==4 and low) or t==17 and kind==14 and volatile.eyed
        or t==7 and seen and (kind==0 or kind==1)
      if (t==target.primary or t==target.secondary) and not skip then
        if not fixed then damage=share(damage*times*10,10) end
        tell(flags,times,power)
      end
    end
  end
  if theirs==Abilities.WONDER_GUARD and not delayed[move.effect] and not flags.super and power then flags.wonder=true
  elseif fixed then flags.super,flags.weak=nil,nil
  elseif flags.super then
    if theirs==FILTER or theirs==SOLID_ROCK then damage=share(damage*3,4) end
    local item=held(battle,user)
    if item and item.effect==EXPERT_BELT then damage=floor(damage*(100+item.amount)/100) end
  elseif flags.weak and mine==TINTED_LENS then damage=damage*2 end
  return damage,flags
end

function Estimate.immune(flags) return flags.none or flags.lifted or flags.risen or flags.wonder end

-- CalcTypeEffectivenessFlags: the same question about anyone, from abilities
-- and types alone. The power doesn't matter here.
function Estimate.flags(battle,move,kind,mine,theirs,item,primary,secondary)
  local flags={}
  if move.id==STRUGGLE then return flags end
  if mine==NORMALIZE then kind=0 elseif kind==0 then kind=move.type end
  if mine==MOLD_BREAKER then theirs=0 end
  local low=(battle.field.gravity or 0)>0 or item==IRON_BALL
  if kind==4 and theirs==Abilities.LEVITATE and not low then flags.none=true
  else
    for _,row in ipairs(versus(kind)) do
      local t,times=row[1],row[2]
      local skip=t==2 and kind==4 and low or t==7 and mine==Abilities.SCRAPPY and (kind==0 or kind==1)
      if (t==primary or t==secondary) and not skip then tell(flags,times,true) end
    end
  end
  if theirs==Abilities.WONDER_GUARD and not delayed[move.effect] and not flags.super then flags.none=true end
  if flags.none then flags.super,flags.weak=nil,nil end
  return flags
end

-- 40 for a type that is as good as any other (CalculateTypeEffectiveness).
function Estimate.typed(kind,primary,secondary)
  local value=40
  for _,row in ipairs(versus(kind)) do
    if row[1]==primary or row[1]==secondary then value=floor(value*row[2]) end
  end
  return value
end

-- ------- moves whose type or power depends on something

-- The type of each plate, from HOLD_EFFECT_ARCEUS_FIRE (126) on.
local plates={10,11,13,12,15,1,3,4,2,14,6,5,7,16,17,8}
local weathers={rain=11,sand=5,sun=10,hail=15}

local function bits(ivs,shift)
  local sum=0
  for i=1,6 do
    local iv=type(ivs)=="table" and (ivs[i] or 15) or tonumber(ivs) or 15
    sum=sum+floor(iv/shift)%2*2^(i-1)
  end
  return sum
end
local function ivs(mon) return mon.ivs or mon.iv end

-- The type a move has for this Pokémon, or 0 if it is the usual one
-- (TrainerAI_MoveType). genes are someone else's IVs, if those are to count.
function Estimate.kind(battle,mon,move,genes)
  local effect=move.effect
  if effect==222 then -- Natural Gift
    local item=held(battle,mon)
    return item and item.gift>0 and item.type or 0
  elseif effect==268 then -- Judgment
    local item=held(battle,mon)
    return item and plates[item.effect-125] or 0
  elseif effect==135 then -- Hidden Power
    local kind=floor(bits(genes or ivs(mon),1)*15/63)+1
    return kind>=9 and kind+1 or kind
  elseif effect==203 then return weathers[Field.weather(battle)] or 0 end -- Weather Ball
  return 0
end

local function friendship(battle,mon)
  local side,slot=battle:position(mon)
  local record=side==1 and battle:recordAt(side,slot) or nil
  return record and record.friendship or mon.friendship or battle.cart:member("a/0/0/2",mon.species):byte(19)
end

-- By effect: the power, or the damage and true if that is all there is to it.
local special={
  [222]=function(battle,user) local item=held(battle,user) return item and item.gift or 0 end, -- Natural Gift
  [268]=function(_,_,_,move) return move.power end,
  [135]=function(_,_,_,_,genes) return floor(bits(genes,2)*40/63)+30 end,
  [219]=function(battle,user,target) -- Gyro Ball
    return min(150,1+floor(25*battle:_speed(target)/max(1,battle:_speed(user))))
  end,
  [41]=function() return 40,true end,
  [87]=function(_,user) return user.level,true end,
  [88]=function(battle,user) return floor(user.level*(battle.random(11)+4)/10),true end, -- Psywave
  [121]=function(battle,user) return floor(friendship(battle,user)*10/25) end,
  [123]=function(battle,user) return floor((255-friendship(battle,user))*10/25) end,
  [130]=function() return 20,true end,
  [196]=function(_,_,target) return Damage.byWeight(target) end,
}

-- The original doesn't work out what these do.
local unknown={[7]=true,[8]=true,[39]=true,[75]=true,[80]=true,[145]=true,[151]=true,[161]=true,[170]=true,[182]=true,
  [190]=true,[248]=true,[269]=true}
function Estimate.counts(move)
  return special[move.effect]~=nil or move.id~=0 and move.power>1 and not unknown[move.effect]
end

-- ------- damage

local function same(n) return n end
local function silent() end

-- Everyone a move would hit shares the damage.
local function several(battle,user,target,move)
  if not battle.double then return false end
  if move.target==4 then return battle:_partner(target)~=nil end
  return move.target==8 and #battle:mons()-(user.hp>0 and 1 or 0)>=2
end

-- CalcMoveDamage: before types. The attack is marked a.estimate, for what
-- only counts when it really happens.
function Estimate.blow(battle,user,target,move,power,kind)
  -- Without a type of its own nothing is added for the same type. The item
  -- goes with it, because it is not on the field.
  local item=Holding.of(battle,user)
  local proxy=setmetatable({primary=-1,secondary=-1,item=item or 0,holds=Holding.record(battle.cart,item) or false},{__index=user})
  local side=target.side
  local screens=move.effect~=186 and target -- Brick Break
    or setmetatable({side={field=side and side.field,state={}}},{__index=target})
  local a={user=proxy,target=target,move=setmetatable({power=power,type=kind},{__index=move}),random=same,
    battle=battle,opts={cart=battle.cart,battle=battle,trainer=battle.trainer~=false,spread=several(battle,user,target,move)},
    effect={full=true},weather=Field.weather(battle),multiple=1,estimate=true,lines={},dealt={},say=silent}
  Damage.ready(a)
  a.target=screens
  if move.effect==7 then a.defense=max(1,floor(a.defense/2)) end -- Explosion
  return Damage.roll(a)
end

-- TrainerAI_CalcDamage. genes are the IVs that count and percent the roll.
function Estimate.damage(battle,user,target,move,genes,percent)
  genes=genes or ivs(user)
  local kind,power,all=Estimate.kind(battle,user,move,genes),nil,nil
  if special[move.effect] then power,all=special[move.effect](battle,user,target,move,genes) end
  if not power or power==0 then power=move.power end
  local damage=all and power or Estimate.blow(battle,user,target,move,power,
    Abilities.of(user)==NORMALIZE and 0 or kind~=0 and kind or move.type)
  local flags
  damage,flags=Estimate.against(battle,user,target,move,kind,damage,all)
  if Estimate.immune(flags) then return 0 end
  return share(damage*percent,100)
end

-- What each of the moves (numbers) would do, and the most any of them does.
-- rolls has the percentages, one for each place, or is nil for the full ones.
function Estimate.all(battle,user,target,moves,genes,rolls)
  local list,most={},0
  for i=1,4 do
    local move=Estimate.move(battle.cart,moves[i] or 0)
    list[i]=Estimate.counts(move) and Estimate.damage(battle,user,target,move,genes,rolls and rolls[i] or 100) or 0
    most=max(most,list[i])
  end
  return list,most
end

return Estimate
