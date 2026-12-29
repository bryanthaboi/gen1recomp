-- The cartridge's own script for choosing moves: a list of numbers in which
-- every command is followed by its arguments (see TrainerAI.lua). It looks at
-- one move of the attacker against one target and changes that move's score.
-- c has battle, words, at (where it reads), attacker and target (numbers of
-- places: 0 the player's first, 1 the opponent's first, 2 and 3 the second
-- ones), slot and move, scores, rolls and loaded, the number a command leaves
-- for the next one.
local Abilities = require("src.core.game4.battle.Abilities")
local Estimate = require("src.core.game4.battle.Estimate")
local Holding = require("src.core.game4.battle.Holding")
local Script = {}
local band, lshift = bit.band, bit.lshift
local floor, max, min = math.floor, math.max, math.min

-- ------- the battle in the original's numbers

-- An empty place, which reads as all zeros.
local nobody={hp=0,maxHp=1,level=0,stages={},volatile={},moves={},pp={},ability=0,primary=0,secondary=0,
  attack=0,defense=0,speed=0,specialAttack=0,specialDefense=0,weight=0,species=0}

function Script.at(battle,place) return battle:monAt(place%2+1,floor(place/2)+1) or nobody end
local at=Script.at
function Script.place(battle,mon)
  local side,slot=battle:position(mon)
  return side and side-1+2*(slot-1)
end

-- What the computer has seen of a Pokémon since it came in.
function Script.seen(mon)
  mon.volatile.seen=mon.volatile.seen or {moves={}}
  return mon.volatile.seen
end

local conditions={poison=0x8,burn=0x10,freeze=0x20,paralyze=0x40}
-- mon can also be one that waits in the party.
local function condition(mon)
  if mon.status=="sleep" then return max(1,min(7,mon.sleep or 1)) end
  if mon.status=="toxic" then return 0x80+0x100*min(15,mon.volatile and mon.volatile.toxic or 0) end
  return conditions[mon.status] or 0
end

local function sum(list)
  local value=0
  for flag,there in pairs(list) do if there then value=value+flag end end
  return value
end

-- STATUS2_*
local function state(battle,mon)
  local v=mon.volatile
  local rolling=v.rolling
  local kind,left=rolling and rolling.kind,rolling and rolling.left or 1
  local love=v.infatuated and Script.place(battle,v.infatuated)
  return sum({[min(7,v.confused or 0)]=true,[0x8]=v.flinch,[0x10*min(7,left)]=kind=="uproar",
    [0x100*min(3,left)]=kind=="bide",[0x400*min(3,left)]=kind=="rampage",[0x1000]=rolling and kind~="recharge",
    [0x2000]=v.wrap,[love and 0x10000*2^love or 0]=love,[0x100000]=v.focus,[0x200000]=v.original,
    [0x400000]=kind=="recharge",[0x800000]=v.rage,[0x1000000]=v.substitute,[0x2000000]=v.bond,
    [0x4000000]=v.trapped,[0x8000000]=v.nightmare,[0x10000000]=v.cursed,[0x20000000]=v.identified,
    [0x40000000]=v.curled,[0x80000000]=v.tormented})
end

-- MOVE_EFFECT_FLAG_*
local function marks(_,mon)
  local v=mon.volatile
  local away=v.rolling and v.rolling.away
  return sum({[0x4]=v.seeded,[0x8]=v.aim,[0x20]=v.perish,[0x40]=away=="air",[0x80]=away=="ground",
    [0x100]=v.minimized,[0x200]=v.charged,[0x400]=v.rooted,[0x800]=v.yawn,[0x2000]=v.imprisoning,
    [0x4000]=v.grudge,[0x10000]=v.mud,[0x20000]=v.water,[0x40000]=away=="water",[0x200000]=v.suppressed,
    [0x400000]=v.eyed,[0x800000]=mon.tricked,[0x1000000]=v.ring,[0x2000000]=v.healBlock,[0x4000000]=v.embargo,
    [0x8000000]=v.risen,[0x20000000]=away=="gone",[0x40000000]=v.imprisoning})
end

local function above(n) return (n or 0)>0 end
-- SIDE_CONDITION_*
local function ground(battle,place)
  local s=battle.sides[place%2+1].state
  local coming=false
  for _,blow in pairs(s.foretold or {}) do coming=coming or blow~=nil end
  return sum({[1]=above(s.reflect),[2]=above(s.lightScreen),[4]=above(s.spikes),[8]=above(s.safeguard),[0x10]=coming,
    [0x20]=s.wishes and next(s.wishes)~=nil,[0x40]=above(s.mist),[0x80]=above(s.stealthRock),[0x100]=above(s.tailwind),
    [0x400]=above(s.toxicSpikes),[0x1000]=above(s.luckyChant)})
end

-- FIELD_CONDITION_*
local function over(battle)
  local weather,loud=battle.weather,false
  for _,mon in ipairs(battle:mons()) do loud=loud or mon.volatile.uproar end
  return sum({[1]=weather=="rain",[4]=weather=="sand",[0x10]=weather=="sun",[0x40]=weather=="hail",[0x100]=loud,
    [0x1000]=above(battle.field.gravity),[0x8000]=weather=="fog",[0x10000]=above(battle.field.trickRoom)})
end

-- Everyone in the party a place belongs to who is not out at this place, or
-- with both not at the one beside it either. Eggs don't count.
function Script.bench(battle,place,both)
  local list,side,slot={},place%2+1,floor(place/2)+1
  local trainer,own,other=battle:trainerAt(side,slot),battle:indexAt(side,slot),battle.double and battle:indexAt(side,3-slot)
  local party,shift=battle.player.party,0
  if side==1 and trainer then party,shift=trainer.party,6 elseif side==2 then party=battle.trainer and battle.trainer.party or {} end
  local owner=side==2 and battle.trainer and battle.trainer.owner
  for i,mon in ipairs(party) do
    local index=i+shift
    if index~=own and not (both and index==other) and not mon.egg and (not owner or owner[i]==slot) then
      list[#list+1]={index=index,mon=mon}
    end
  end
  return list
end

-- Stat stages run from 0 to 12 there.
local stats={[0]="hp","attack","defense","speed","specialAttack","specialDefense","accuracy","evasion"}
local function stage(mon,stat) return (mon.stages[stats[stat]] or 0)+6 end

-- The numbers of the moves in its four places.
local function known(mon)
  local list={}
  for i=1,4 do list[i]=mon.moves[i] and mon.moves[i].id or 0 end
  return list
end
Script.known=known

-- ------- reading

local function take(c)
  local value=c.words[c.at]
  c.at=c.at+1
  return value
end
-- The last argument of a condition is how far to jump when it holds.
local function branch(c,yes)
  local far=take(c)
  if yes then c.at=c.at+far end
end

-- Whom a command is about.
local function number(c)
  local who=take(c)
  local place=(who==1 or who==3) and c.attacker or c.target
  return who>=2 and bit.bxor(place,2) or place,who
end
local function whom(c)
  local place,who=number(c)
  return at(c.battle,place),place,who
end
local function record(c,id) return Estimate.move(c.battle.cart,id or c.move) end

-- The numbers after a table's two arguments, up to -1.
local function listed(c)
  local from=take(c)
  local far=take(c)
  local i=c.at+from
  while c.words[i]~=-1 do
    if c.words[i]==c.loaded then return true,far end
    i=i+1
  end
  return false,far
end

local ops={}
Script.ops=ops
local function op(from,fn) ops[from]=fn end

-- Comes in fours or in twos: less, greater, equal, different.
local tests={function(a,b) return a<b end,function(a,b) return a>b end,function(a,b) return a==b end,function(a,b) return a~=b end}

for i,test in ipairs(tests) do
  op(i-1,function(c) local n=take(c) branch(c,test(c.battle.random(256)-1,n)) end)
  op(i+4,function(c)
    local mon,n=whom(c),take(c)
    branch(c,test(floor(mon.hp*100/mon.maxHp),n))
  end)
  op(i+16,function(c) local n=take(c) branch(c,test(c.loaded,n)) end)
  op(i+48,function(c)
    local mon,stat,n=whom(c),take(c),take(c)
    branch(c,test(stage(mon,stat),n))
  end)
end

op(4,function(c) c.scores[c.slot]=max(0,c.scores[c.slot]+take(c)) end)

local function masked(from,value)
  op(from,function(c) local _,place=whom(c) local mask=take(c) branch(c,band(value(c,place),mask)~=0) end)
  op(from+1,function(c) local _,place=whom(c) local mask=take(c) branch(c,band(value(c,place),mask)==0) end)
end
masked(9,function(c,place) return condition(at(c.battle,place)) end)
masked(11,function(c,place) return state(c.battle,at(c.battle,place)) end)
masked(13,function(c,place) return marks(c.battle,at(c.battle,place)) end)
masked(15,function(c,place) return ground(c.battle,place) end)

op(21,function(c) local mask=take(c) branch(c,band(c.loaded,mask)~=0) end)
op(22,function(c) local mask=take(c) branch(c,band(c.loaded,mask)==0) end)
op(23,function(c) local n=take(c) branch(c,c.move==n) end)
op(24,function(c) local n=take(c) branch(c,c.move~=n) end)
op(25,function(c) local yes,far=listed(c) if yes then c.at=c.at+far end end)
op(26,function(c) local yes,far=listed(c) if not yes then c.at=c.at+far end end)

local function armed(c)
  for _,id in ipairs(known(at(c.battle,c.attacker))) do
    if id~=0 and record(c,id).power>0 then return true end
  end
  return false
end
op(27,function(c) branch(c,armed(c)) end)
op(28,function(c) branch(c,not armed(c)) end)

op(29,function(c) c.loaded=c.battle.turns-1 end)
-- A slip of the original: 7 gives the same as 5.
op(30,function(c)
  local which=take(c)
  if which==4 then c.loaded=record(c).type return end
  local place=(which==1 or which==3 or which==6 or which==8) and c.attacker or c.target
  local mon=at(c.battle,which>4 and bit.bxor(place,2) or place)
  c.loaded=(which==2 or which==3 or which==8) and mon.secondary or mon.primary
end)
op(31,function(c) c.loaded=record(c).power end)

-- ------- damage

local function all(c,vary)
  local user=at(c.battle,c.attacker)
  return Estimate.all(c.battle,user,at(c.battle,c.target),known(user),nil,vary and c.rolls or nil)
end
-- 0 when nothing is known about its damage, 2 when no other move does more.
op(32,function(c)
  local vary=take(c)==1
  if not Estimate.counts(record(c)) then c.loaded=0 return end
  local list,most=all(c,vary)
  c.loaded=list[c.slot]>=most and 2 or 1
end)
op(33,function(c) c.loaded=Script.seen(whom(c)).previous or 0 end)
op(34,function(c) local n=take(c) branch(c,c.loaded==n) end)
op(35,function(c) local n=take(c) branch(c,c.loaded~=n) end)

-- 0 if the attacker goes first, 1 if the target does, 2 for a lost toss.
local function race(c)
  local battle=c.battle
  local one,other=battle:_speed(at(battle,c.attacker)),battle:_speed(at(battle,c.target))
  if one==other then return battle.random(2)==1 and 0 or 2 end
  return (one>other)~=above(battle.field.trickRoom) and 0 or 1
end
op(36,function(c) local n=take(c) branch(c,race(c)==n) end)
op(37,function(c) local n=take(c) branch(c,race(c)~=n) end)

op(38,function(c)
  local _,place=whom(c)
  c.loaded=0
  for _,other in ipairs(Script.bench(c.battle,place,true)) do
    if other.mon.hp>0 then c.loaded=c.loaded+1 end
  end
end)
op(39,function(c) c.loaded=c.move end)
op(40,function(c) c.loaded=record(c).effect end)

-- ------- abilities

local trappers={[23]=true,[42]=true,[71]=true} -- Shadow Tag, Magnet Pull and Arena Trap show at once
local function born(c,mon)
  if mon==nobody then return 0,0 end
  local data=c.battle.cart:member("a/0/0/2",mon.species)
  return data:byte(23),data:byte(24)
end
-- What it can be, as long as it hasn't shown.
op(41,function(c)
  local mon,_,who=whom(c)
  local seen=Script.seen(mon)
  if mon.volatile.suppressed then c.loaded=0
  elseif who==1 or who==3 then c.loaded=mon.ability
  elseif seen.ability then c.loaded=seen.ability
  elseif trappers[mon.ability] then c.loaded=mon.ability
  else
    local one,other=born(c,mon)
    if one~=0 and other~=0 then c.loaded=c.battle.random(2)==2 and one or other
    else c.loaded=one~=0 and one or other end
  end
end)
-- 0 for no, 1 for yes and 2 when it could be.
op(83,function(c)
  local mon,_,who=whom(c)
  local wanted=take(c)
  local seen=Script.seen(mon)
  local has
  if mon.volatile.suppressed then has=0
  elseif who==1 or who==3 then has=mon.ability
  elseif seen.ability then has=seen.ability
  elseif trappers[mon.ability] then has=mon.ability
  else
    local one,other=born(c,mon)
    if one~=0 and other~=0 then has=one~=wanted and other~=wanted and one or 0
    else has=one~=0 and one or other end
  end
  c.loaded=has==0 and 2 or has==wanted and 1 or 0
end)
op(108,function(c) c.loaded=Abilities.of((whom(c))) end)

-- ------- types

-- 40 is neutral. The bonus for its own type only counts with nothing else.
local plain={[120]=80,[240]=160,[30]=20,[15]=10}
local function effectiveness(c,id)
  local battle,move=c.battle,record(c,id)
  local user,target=at(battle,c.attacker),at(battle,c.target)
  local value,flags=Estimate.against(battle,user,target,move,Estimate.kind(battle,user,move),40)
  return Estimate.immune(flags) and 0 or plain[value] or value
end
op(42,function(c)
  c.loaded=0
  for _,id in ipairs(known(at(c.battle,c.attacker))) do
    if id~=0 then c.loaded=max(c.loaded,effectiveness(c,id)) end
  end
end)
op(43,function(c) local n=take(c) branch(c,effectiveness(c)==n) end)

local function ailing(c,yes)
  local _,place=whom(c)
  local mask,found=take(c),false
  for _,other in ipairs(Script.bench(c.battle,place,true)) do
    if other.mon.hp>0 and (band(condition(other.mon),mask)~=0)==yes then found=true end
  end
  branch(c,found)
end
op(44,function(c) ailing(c,true) end)
op(45,function(c) ailing(c,false) end)
local weathers={sun=1,rain=2,sand=3,hail=4,fog=5}
op(46,function(c) c.loaded=weathers[c.battle.weather] or 0 end)
op(47,function(c) local n=take(c) branch(c,record(c).effect==n) end)
op(48,function(c) local n=take(c) branch(c,record(c).effect~=n) end)

-- Whether the move is enough. Without a number for its damage neither holds.
local function finishes(c)
  local vary=take(c)==1
  if not Estimate.counts(record(c)) then return nil end
  local user,target=at(c.battle,c.attacker),at(c.battle,c.target)
  return target.hp<=Estimate.damage(c.battle,user,target,record(c),nil,vary and c.rolls[c.slot] or 100)
end
op(53,function(c) local yes=finishes(c) branch(c,yes==true) end)
op(54,function(c) local yes=finishes(c) branch(c,yes==false) end)

-- ------- moves someone has

-- Its own and its partner's are known, the opponents' as far as they were
-- used.
local function has(c,wanted,byEffect)
  local mon,_,who=whom(c)
  if who==3 and (mon.hp<=0 or byEffect) then return false end
  for _,id in ipairs((who==1 or who==3) and known(mon) or Script.seen(mon).moves) do
    if id~=0 and (byEffect and record(c,id).effect or id)==wanted then return true end
  end
  return false
end
local function asks(from,byEffect)
  for i=0,1 do
    op(from+i,function(c)
      local start=c.at
      local wanted=c.words[start+1]
      local yes=has(c,wanted,byEffect)
      c.at=start+2
      branch(c,yes==(i==0))
    end)
  end
end
asks(55,false)
asks(57,true)

op(59,function(c)
  local mon=whom(c)
  local what=take(c)
  branch(c,(what==0 and mon.volatile.disabled or what==1 and mon.volatile.encore) and true or false)
end)
op(60,function(c)
  local what,volatile=take(c),at(c.battle,c.attacker).volatile
  branch(c,tonumber(what==0 and volatile.disabled or what==1 and volatile.encore or nil)==c.move)
end)
op(61,function(c) c.flee,c.done=true,true end)
-- The original never gets past these two. No trainer's script has them.
op(62,function(c) c.done=true end)
op(63,function(c) c.done=true end)

-- ------- items

op(64,function(c) c.loaded=Holding.of(c.battle,(whom(c))) or 0 end)
local function shown(c,mon,place)
  if place%2==c.attacker%2 then return Holding.of(c.battle,mon) or 0 end
  return Script.seen(mon).item or 0
end
op(65,function(c)
  local mon,place=whom(c)
  local item=Holding.data(c.battle.cart,place==c.attacker and Holding.of(c.battle,mon) or Script.seen(mon).item)
  c.loaded=item and item.effect or 0
end)
op(66,function(c) c.loaded=(whom(c)).gender or 2 end)
op(67,function(c) c.loaded=((whom(c)).volatile.arrived or c.battle.turns)>=c.battle.turns-1 and 1 or 0 end)
op(68,function(c) local store=(whom(c)).volatile.stock c.loaded=store and store.count or 0 end)
op(69,function(c)
  local battle=c.battle
  c.loaded=not battle.trainer and (battle.roamerId and 0x100 or 0) or battle.partner and 0x4B
    or battle.trainer.partnerTrainer and 0x13 or battle.double and 3 or 1
end)
op(70,function(c)
  local _,place=whom(c)
  c.loaded=c.battle.spent and c.battle.spent[2*(place%2+1)+floor(place/2)+1] or 0
end)
op(71,function(c) c.loaded=record(c,c.loaded).type end)
op(72,function(c) c.loaded=record(c,c.loaded).power end)
op(73,function(c) c.loaded=record(c,c.loaded).effect end)
op(74,function(c) c.loaded=(whom(c)).volatile.protectChain or 0 end)

op(75,function(c)
  local far=take(c)
  c.stack[#c.stack+1]=c.at
  c.at=c.at+far
end)
op(76,function(c) branch(c,true) end)
op(77,function(c)
  local back=table.remove(c.stack)
  if back then c.at=back else c.done=true end
end)
op(78,function(c)
  local how,one,other=take(c),at(c.battle,c.attacker).level,at(c.battle,c.target).level
  branch(c,how==0 and one>other or how==1 and one<other or how==2 and one==other)
end)
op(79,function(c) branch(c,at(c.battle,c.target).volatile.taunt~=nil) end)
op(80,function(c) branch(c,at(c.battle,c.target).volatile.taunt==nil) end)
op(81,function(c) branch(c,c.attacker%2==c.target%2) end)
op(82,function(c)
  local mon=whom(c)
  local kind=take(c)
  c.loaded=(mon.primary==kind or mon.secondary==kind) and 1 or 0
end)
op(84,function(c) local mon=whom(c) branch(c,mon.volatile.kindled==true) end)
op(85,function(c)
  local mon,place=whom(c)
  local item=take(c)
  branch(c,shown(c,mon,place)==item)
end)
op(86,function(c) local mask=take(c) branch(c,band(over(c.battle),mask)~=0) end)
op(87,function(c)
  local _,place=whom(c)
  local s=c.battle.sides[place%2+1].state
  c.loaded=(take(c)==4 and s.spikes or s.toxicSpikes) or 0
end)

local function lacking(c,test)
  local _,place=whom(c)
  local found=false
  for _,other in ipairs(Script.bench(c.battle,place)) do found=found or test(other.mon) end
  branch(c,found)
end
op(88,function(c) lacking(c,function(mon) return mon.hp~=mon.maxHp end) end)
-- Someone's record in the party has the numbers of its moves, not the moves.
op(89,function(c)
  lacking(c,function(mon)
    for _,entry in ipairs(mon.moves or {}) do
      local id=type(entry)=="table" and entry.id or entry
      local ups=mon.ppUps and mon.ppUps[tostring(id)] or 0
      local base=record(c,id).maxPP
      local most=type(entry)=="table" and entry.maxPP or base+floor(base*min(3,ups)/5)
      if (mon.pp and mon.pp[tostring(id)] or most)<most then return true end
    end
    return false
  end)
end)
op(90,function(c)
  local item=Estimate.held(c.battle,(whom(c)))
  c.loaded=item and item.fling or 0
end)
op(91,function(c) c.loaded=at(c.battle,c.attacker).pp[tostring(c.move)] or 0 end)
op(92,function(c)
  local mon=whom(c)
  local used,count=0,#mon.moves
  for _ in pairs(mon.volatile.used or {}) do used=used+1 end
  branch(c,count>1 and used>=count-1)
end)
op(93,function(c) c.loaded=record(c).category end)
op(94,function(c) c.loaded=record(c,Script.seen(at(c.battle,c.target)).previous or 0).category end)
-- Those who have fainted come last.
op(95,function(c)
  local mon=whom(c)
  local list=c.battle:_bySpeed()
  c.loaded=#list
  for i,other in ipairs(list) do if other==mon then c.loaded=i-1 end end
end)
op(96,function(c) c.loaded=max(0,c.battle.turns-1-((whom(c)).volatile.arrived or c.battle.turns)) end)

-- ------- comparing

-- A reserve is weighed with the stats of the one that is out.
op(97,function(c)
  local vary=take(c)==1
  local battle=c.battle
  local user,target=at(battle,c.attacker),at(battle,c.target)
  local _,most=all(c,vary)
  local found=false
  for _,other in ipairs(Script.bench(battle,c.attacker)) do
    local mon=other.mon
    if mon.hp>0 and not found then
      local copy=setmetatable({moves=mon.moves,item=mon.item or 0,strengthens=mon.strengthens,ability=mon.ability},{__index=user})
      local _,best=Estimate.all(battle,copy,target,known(mon),mon.ivs or mon.iv,vary and c.rolls or nil)
      found=best>most
    end
  end
  branch(c,found)
end)
op(98,function(c) branch(c,Script.super(c.battle,at(c.battle,c.attacker))) end)
op(99,function(c)
  local mon=whom(c)
  local vary=take(c)==1
  local battle=c.battle
  local user=at(battle,c.attacker)
  local _,most=all(c,vary)
  local move=record(c,Script.seen(mon).previous or 0)
  -- A slip of the original: this too is worked out against the target.
  local damage=mon~=nobody and Estimate.damage(battle,mon,at(battle,c.target),move,user.ivs or user.iv,
    vary and c.rolls[c.slot] or 100) or 0
  branch(c,damage>most)
end)
op(100,function(c)
  c.loaded=0
  for _,value in pairs((whom(c)).stages) do c.loaded=c.loaded+max(0,value) end
end)
op(101,function(c)
  local mon=whom(c)
  local stat=take(c)
  c.loaded=stage(mon,stat)-stage(at(c.battle,c.attacker),stat)
end)
for i,test in ipairs({tests[1],tests[2],tests[3]}) do
  op(101+i,function(c)
    local mon=whom(c)
    local stat=stats[take(c)]
    branch(c,test(at(c.battle,c.attacker)[stat],mon[stat]))
  end)
end
op(105,function(c)
  local vary=take(c)==1
  if not Estimate.counts(record(c)) then c.loaded=0 return end
  local list,most=all(c,vary)
  local partner=at(c.battle,bit.bxor(c.attacker,2))
  local _,other=0,0
  if partner.hp>0 then
    _,other=Estimate.all(c.battle,partner,at(c.battle,c.target),known(partner),nil,vary and c.rolls or nil)
  end
  c.loaded=list[c.slot]>=max(most,other) and 2 or 1
end)
op(106,function(c) local mon=whom(c) branch(c,mon.hp<=0) end)
op(107,function(c) local mon=whom(c) branch(c,mon.hp>0) end)

-- Whether it has a move that is very effective against an opponent. Without
-- sometimes that settles it; with it each one is overlooked now and then.
function Script.super(battle,user,sometimes)
  local place=Script.place(battle,user)
  local facing=bit.bxor(place,1)
  for _,other in ipairs(battle.double and {facing,bit.bxor(facing,2)} or {facing}) do
    local target=at(battle,other)
    if target.hp>0 then
      for _,id in ipairs(known(user)) do
        local move=Estimate.move(battle.cart,id)
        if id~=0 then
          local _,flags=Estimate.against(battle,user,target,move,Estimate.kind(battle,user,move),0)
          if flags.super and (not sometimes or battle.random(10)>1) then return true end
        end
      end
    end
  end
  return false
end

-- Reads the script of one flag from its start until it is done with a move.
function Script.run(c,from)
  c.at,c.stack,c.loaded,c.done=from,{},c.loaded or 0,false
  for _=1,20000 do
    if c.done then return end
    local command=take(c)
    ops[command](c)
  end
  error("The trainer script doesn't end")
end

-- Flags as a number: whether bit i is set.
function Script.flag(flags,i) return band(flags,lshift(1,i))~=0 end

Script.nobody=nobody
return Script
