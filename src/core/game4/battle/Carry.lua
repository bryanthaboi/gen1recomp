-- What a Pokémon carries over from one move or one turn to the next.
-- mon.volatile.rolling is the move it is locked into: {move=,turn=} and
--   kind    nil for Rollout, "charge", "bide", "rampage", "uproar", "recharge"
--   left    turns that are left
--   away    where it is out of reach: "air", "ground", "water" or "gone"
--   place   {side,slot} a two-turn move was aimed at
--   stored, by   the damage Bide has taken and who dealt the last of it
-- mon.volatile.struck is the damage taken this turn: [attacker]=true for all
-- who dealt some, and last, physical and special as {by=,amount=}.
-- mon.volatile also has shown, the last move it was seen to use, copied, what
-- Mirror Move would use, taken, the {move=,type=} Conversion 2 goes by, used,
-- the moves it has used by key, cuts, the count of Fury Cutter, and hasty,
-- for the move Me First has borrowed.
-- battle.field.lastUsed is the last move anyone was seen to use.
local Abilities = require("src.core.game4.battle.Abilities")
local Damage = require("src.core.game4.battle.Damage")
local Field = require("src.core.game4.battle.Field")
local HeldItems = require("src.core.game4.battle.HeldItems")
local Stats = require("src.core.game4.battle.Stats")
local Wards = require("src.core.game4.battle.Wards")
local Words = require("src.core.game4.battle.Words")
local Carry = {}
local floor, max = math.floor, math.max

-- ------- being locked into a move

function Carry.kind(mon)
  local rolling=mon.volatile.rolling
  return rolling and rolling.kind
end

-- Something kept it from going on.
function Carry.stop(mon) mon.volatile.rolling,mon.volatile.cuts=nil,nil end

function Carry.recharges(mon)
  if Carry.kind(mon)~="recharge" then return false end
  Carry.stop(mon)
  return true
end

-- A slip of the cartridge: whoever raged and now does something else keeps
-- only the rage, and loses every other mark of that kind, good or bad
-- (BT_STATE_RAGE writes status2 &= STATUS2_RAGE).
local marks={"confused","flinch","uproar","wrap","wrapMove","wrapper","infatuated","focus","substitute","bond",
  "trapped","captor","nightmare","cursed","identified","curled","tormented"}
function Carry.relent(mon)
  Carry.stop(mon)
  for _,mark in ipairs(marks) do mon.volatile[mark]=nil end
end

-- ------- out of reach

-- Effects that reach someone up in the air, under the ground or in the water.
-- Those marked 2 also hit twice as hard.
local reach={
  air={[146]=2,[149]=2,[152]=1,[207]=1},
  ground={[126]=2,[147]=2},
  water={[257]=2,[261]=2},
  gone={},
}
-- RANGE_* of moves that are aimed at someone.
local aimed={[0]=true,[1]=true,[2]=true,[4]=true,[8]=true,[1024]=true}
function Carry.aims(move) return aimed[move.target or 0]==true end

function Carry.away(mon)
  local rolling=mon.volatile.rolling
  return rolling and rolling.away
end

function Carry.hides(a)
  -- a.stored is the energy of Bide, whose record says it is for the user.
  local away=a.target~=a.user and (Carry.aims(a.move) or a.stored) and Carry.away(a.target)
  return away and not reach[away][a.move.effect] or false
end

-- The power of a move against someone it is good at finding.
function Carry.deep(a,power)
  local away=Carry.away(a.target)
  return away and reach[away][a.move.effect]==2 and power*2 or power
end

-- ------- damage taken

-- Called with what a hit took from the target itself.
function Carry.struck(a,lost)
  local volatile,user=a.target.volatile,a.user
  if lost<=0 or a.target==user then return end
  local struck=volatile.struck or {}
  local entry={by=user,amount=lost}
  volatile.struck=struck
  struck[user],struck.last,struck[a.special and "special" or "physical"]=true,entry,entry
  if Carry.kind(a.target)=="bide" then
    volatile.rolling.stored,volatile.rolling.by=(volatile.rolling.stored or 0)+lost,user
    volatile.rolling.from=a.battle and {a.battle:position(user)} or nil
  end
end

-- The last damage of a kind that came from an opponent who still stands.
function Carry.taken(mon,kind,battle)
  local entry=mon.volatile.struck and mon.volatile.struck[kind]
  if not entry or entry.by.hp<=0 then return nil end
  if battle and (not battle:position(entry.by) or battle:isAlly(entry.by)==battle:isAlly(mon)) then return nil end
  return entry
end

local answers={[89]="physical",[144]="special",[227]="last"}
-- Whom a move goes back to, for those that answer an attack.
function Carry.culprit(user,move,battle)
  local rolling=user.volatile.rolling
  if move.effect==26 then -- whoever stands where the last hit came from
    local by,from=rolling and rolling.by,rolling and rolling.from
    if by and battle and from and from[1] then by=battle:monAt(from[1],from[2]) end
    return by and by.hp>0 and by or nil
  end
  local entry=answers[move.effect] and Carry.taken(user,answers[move.effect],battle)
  return entry and entry.by
end

-- ------- what was used

-- After a move whose user was seen to use it. failed is whether it came to
-- nothing.
function Carry.used(battle,user,target,move,failed)
  if battle and battle.field then battle.field.lastUsed=move.id end
  user.volatile.shown=move.id
  if target==user or not Carry.aims(move) then return end
  if floor((move.flags or 0)/16)%2==1 then
    local copied=target.volatile.copied or {by={}}
    copied.last,copied.by[user],target.volatile.copied=move.id,move.id,copied
  end
  target.volatile.taken=not failed and {move=move,type=move.type,by=user} or nil
end

-- ------- noise

-- The message when an uproar keeps mon awake.
function Carry.noise(mon)
  if Abilities.of(mon)==Abilities.SOUNDPROOF then return nil end
  for _,other in ipairs(Field.over(mon).loud or {}) do
    if other.hp>0 and other.volatile.uproar then return mon.volatile.uproar and 323 or 326 end
  end
end

-- The user begins one. field.loud only grows; noise looks at who is still at it.
function Carry.roar(a)
  a.user.volatile.uproar=true
  local field=a.battle and a.battle.field
  if field then
    field.loud=field.loud or {}
    field.loud[#field.loud+1]=a.user
  end
end

-- ------- the end of a turn. c is what Residual.lua has for its steps.

-- Uproars and rampages. A step that stops them early says nothing, but an
-- uproar always tells how it goes on.
function Carry.tire(c,mon)
  local volatile=mon.volatile
  local rolling=volatile.rolling
  if volatile.uproar then
    for _,other in ipairs(c.everyone()) do
      if other.hp>0 and other.status=="sleep" and Abilities.of(other)~=Abilities.SOUNDPROOF then
        require("src.core.game4.battle.Ailments").cure(other)
        c.tell(other,other.hp,"The uproar woke up "..other.name.."!",305)
      end
    end
    local on=rolling and rolling.kind=="uproar"
    if on then rolling.left=rolling.left-1 end
    if on and rolling.left>0 then
      return c.tell(mon,mon.hp,mon.name.." is making an uproar!",311)
    end
    volatile.uproar=nil
    if on then Carry.stop(mon) end
    return c.tell(mon,mon.hp,mon.name.." calmed down.",314)
  end
  if not rolling or rolling.kind~="rampage" then return end
  rolling.left=rolling.left-1
  if rolling.left>0 then return end
  Carry.stop(mon)
  if (volatile.confused or 0)>0 or Abilities.prevents(mon,"confusion") then return end
  volatile.confused=c.random(4)+1
  c.tell(mon,mon.hp,mon.name.." became confused due to fatigue!",338)
end

-- Future Sight and Doom Desire reach the place they were aimed at. state is
-- that of its side.
function Carry.foretold(c,battle,side,slot)
  local mon=battle:monAt(side,slot)
  local coming=battle.sides[side].state.foretold
  local blow=coming and coming[slot]
  if not blow then return end
  blow.turns=blow.turns-1
  if blow.turns>0 then return end
  coming[slot]=nil
  if not mon or mon.hp<=0 then return end
  -- Whoever stands where it came from now takes the aim.
  local user=battle:monAt(blow.side,blow.slot) or blow.user
  local first={mon.name.." took the attack!",Words.move(c.cart,475,mon,blow.move.id),mon}
  local a={user=user,target=mon,move=blow.move,random=battle.random,battle=battle,
    opts={cart=c.cart},weather=Field.weather(battle),lines={first},multiple=1}
  function a.say(...) a.lines[#a.lines+1]={...} end
  local old=mon.hp
  if not Abilities.certain(a) and c.random(100)>HeldItems.aim(a,Abilities.chance(a,blow.move.accuracy)) then a.say("But it failed!",796)
  else
    mon.hp=old-Wards.take(a,blow.damage)
    mon.volatile.shielded=nil
    if a.clung then HeldItems.clung(a) end
    if mon.hp>0 and mon.hp<old and mon.volatile.rage and Stats.boost(mon,"attack",1) then a.say("",363,mon) end
  end
  c.tell(mon,old,first[1],{id=475,lines=a.lines})
end

-- The damage is settled when the move is used: no critical hit, and the type
-- only makes it stronger.
function Carry.foresee(a)
  local copy=setmetatable({type=-1},{__index=a.move})
  local b={user=a.user,target=a.target,move=copy,random=a.random,opts={},weather=a.weather,battle=a.battle,
    multiple=1,element=a.move.type,effect={damage=function() end}}
  Damage.ready(b)
  return max(1,Damage.roll(b))
end

-- ------- Magic Coat and Snatch

-- A move that comes back at its user, or that another Pokémon takes for
-- itself: the two change places in the attack. Returns whom it is now, with
-- the HP both have before it, and how many messages came first.
function Carry.divert(a)
  local user,target,flags=a.user,a.target,a.move.flags or 0
  local by,id
  if target~=user and target.hp>0 and target.volatile.coated and floor(flags/4)%2==1 then
    by,id=target,Words.move(a.opts.cart,574,user,a.move.id)
    by.volatile.coated=nil
  elseif a.battle and floor(flags/8)%2==1 then
    local waiting={}
    for _,mon in ipairs(a.battle:mons()) do
      if mon~=user and mon.volatile.snatching then waiting[#waiting+1]=mon end
    end
    by=waiting[1]
    if not by then return nil end
    -- Sorting can use up random numbers, so only for a choice.
    if waiting[2] and a.battle:_faster(waiting[2],by) then by=waiting[2] end
    id=Words.pair(580,by,user)
    by.volatile.snatching=nil
  else return nil end
  a.say(by.name.." changed where the move went!",id,by)
  a.user,a.target=by,a.move.target==512 and by or user
  return {user=a.user,target=a.target,old=a.user.hp,oldTarget=a.target.hp,from=1}
end

-- ------- Baton Pass

local passed={"confused","focus","substitute","trapped","captor","cursed","seeded","aim","perish","rooted","mud","water",
  "suppressed","ring","healBlock","embargo","risen"}
-- What the next one takes over from mon, which is about to leave. Those it
-- had trapped or that aimed at it now have the next one before them.
function Carry.pass(battle,mon)
  local kept={from=mon,stages=mon.stages,volatile={},tricked=mon.tricked,others=battle:mons()}
  for _,key in ipairs(passed) do kept.volatile[key]=mon.volatile[key] end
  return kept
end
function Carry.receive(mon,kept)
  for _,other in ipairs(kept.others) do
    local volatile=other.volatile
    if volatile.captor==kept.from then volatile.captor=mon end
    if volatile.aim and volatile.aim.at==kept.from then volatile.aim={at=mon,turns=2} end
  end
  mon.stages=kept.stages
  for key,value in pairs(kept.volatile) do mon.volatile[key]=value end
  if kept.tricked then mon.attack,mon.defense,mon.tricked=mon.defense,mon.attack,true end -- Power Trick
end

return Carry
