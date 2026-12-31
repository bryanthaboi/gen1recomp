-- Moves that heal, or that leave one Pokémon with a condition.
local DSStatus = require("src.mods.DSStatus")
local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Carry = require("src.core.game4.battle.Carry")
local Field = require("src.core.game4.battle.Field")
local MoveList = require("src.core.game4.MoveList")
local Moves = require("src.core.game4.battle.Moves")
local Types = require("src.core.game4.battle.Types")
local Wards = require("src.core.game4.battle.Wards")
local Words = require("src.core.game4.battle.Words")
local floor, max, min = math.floor, math.max, math.min

local function failed() return "Failed.",796 end

-- Spit Up and Swallow use up the stockpile and what it did for the stats.
local function unload(mon,store)
  mon.volatile.stock=nil
  for _,stat in ipairs({"defense","specialDefense"}) do
    mon.stages[stat]=max(-6,(mon.stages[stat] or 0)-store[stat])
  end
end

local function gain(mon,amount)
  local old=mon.hp
  mon.hp=min(mon.maxHp,old+max(1,floor(amount)))
  if old==mon.hp then return "HP is full.",187,mon end
  return "Recovered HP.",184,mon
end
local function heal(a) return gain(a.user,a.user.maxHp/2) end

-- What the sky makes of Morning Sun, Synthesis and Moonlight.
local function bask(a)
  local most=a.user.maxHp
  if not a.weather then return gain(a.user,most/2) end
  return gain(a.user,a.weather=="sun" and most*20/30 or most/4)
end

local function condition(kind)
  return {condition=kind,status=function(a)
    local target=a.target
    -- Thunder Wave is the only one whose type counts.
    if (a.move.type==13 or a.move.id==86) and Types.multiplier(a.move.type,target,a.user)==0 then return "No effect.",27,target end
    local id=Ailments.refusal(target,kind,a.user,nil,a.weather)
    if id then return Ailments.refused(a,kind,id) end
    return Ailments.give(a,kind)
  end}
end

local function yawn(a)
  local target=a.target
  if Abilities.prevents(target,"sleep",a.user,a.weather) then
    return "No effect.",Words.ability(a.opts.cart,734,target),target
  end
  if Wards.covers(target) or Carry.noise(target) or target.status then return failed() end
  if (Field.state(target).safeguard or 0)>0 then return "No effect.",200,target end
  if a.unseen or target.volatile.yawn then return failed() end
  target.volatile.yawn=2
  return target.name.." grew drowsy.",545
end

local function rest(a)
  local user=a.user
  -- Leaf Guard has no say here.
  if Abilities.prevents(user,"sleep",nil,nil) then
    return "No effect.",Words.ability(a.opts.cart,329,user),user
  end
  if user.status=="sleep" then return "Already asleep.",57,user end
  local noise=Carry.noise(user)
  if noise then return "It's too loud to sleep.",noise,user end
  if user.hp>=user.maxHp then return "HP is full.",187,user end
  local ill=user.status~=nil
  Ailments.cure(user)
  user.hp,user.status,user.sleep=user.maxHp,"sleep",2
  user.volatile.toxic=nil
  return Words.several({{user.name.." went to sleep!",ill and 208 or 205,user},{"Recovered HP.",184,user}})
end

local function disable(a)
  local target=a.target
  local volatile=target.volatile
  local last=volatile.lastMove
  if not last or volatile.disabled or (target.pp[last] or 0)<=0 then return failed() end
  volatile.disabled,volatile.disableTurns=last,a.random(4)+3
  return target.name.."'s move was disabled!",366,target,tonumber(last)
end

local function encore(a)
  local target=a.target
  local volatile=target.volatile
  local last,found=volatile.lastMove,nil
  for _,mv in ipairs(target.moves or {}) do
    if mv.key==last then found=mv; break end
  end
  if volatile.encore or not found or Moves.noEncore[found.id] or (target.pp[last] or 0)<=0 then return failed() end
  volatile.encore,volatile.encoreTurns=last,a.random(5)+3
  return target.name.." received an encore!",372,target
end

local function attract(a)
  local target=a.target
  if Abilities.prevents(target,"love",a.user) then return "No effect.",647,target end
  if target.volatile.infatuated or not Ailments.opposite(a.user,target) then return failed() end
  target.volatile.infatuated=a.user
  a.charmed={target,a.user}
  return target.name.." fell in love!",162,target
end

-- ------- abilities

-- The Griseous Orb keeps its holder's ability as it is.
local function orbed(mon) return mon.holds~=nil and mon.holds.id==112 end

local function swapSkills(a)
  local user,target=a.user,a.target
  for _,mon in ipairs({user,target}) do
    if orbed(mon) or mon.ability==Abilities.WONDER_GUARD or mon.ability==Abilities.MULTITYPE then return failed() end
  end
  local mine=user.ability
  Abilities.change(user,target.ability)
  Abilities.change(target,mine)
  return user.name.." swapped abilities with its target!",559,user
end

local function rolePlay(a)
  local copied=a.target.ability
  if copied==0 or copied==Abilities.WONDER_GUARD or copied==Abilities.MULTITYPE
      or a.user.ability==Abilities.MULTITYPE or orbed(a.user) or orbed(a.target) then return failed() end
  Abilities.change(a.user,copied)
  return a.user.name.." copied "..a.target.name.."'s ability!",{id=523,of={a.user,a.target},
    names={a.user.name,a.target.name,Words.abilityName(a.opts.cart,copied)}},a.user
end

-- ------- for the whole team or later

-- Heal Bell and Aromatherapy cure the party as well as who is out. A partner
-- has a party of its own, whose places count on from 7, and each of two
-- trainers only cures their own.
local function ring(a)
  local bell=MoveList.base(a.move.id)==215
  local lines={{"The team was cured.",bell and 821 or 592}}
  local battle,deaf,side,slot=a.battle,{},nil,nil
  if battle then side,slot=battle:position(a.user) end
  -- The user speaks up before its partner.
  for _,mon in ipairs({a.user,side and battle:_partner(a.user) or nil}) do
    if bell and Abilities.of(mon,a.user)==Abilities.SOUNDPROOF then
      if side then deaf[battle:indexAt(battle:position(mon))]=true end
      lines[#lines+1]={"Blocked by Soundproof.",Words.ability(a.opts.cart,689,mon,a.move.name),mon}
    else Ailments.cure(mon) end
  end
  if not side then return Words.several(lines) end
  local with=battle:controls(side,slot)=="partner"
  local team=side==2 and battle.trainer or with and battle.partner or side==1 and battle.player or {}
  local owner=side==2 and team.owner
  for i,record in ipairs(team.party or {}) do
    if not deaf[with and i+6 or i] and (not owner or owner[i]==owner[battle:indexAt(side,slot)]) then
      record.status,record.sleep=nil,nil
      DSStatus.cure(record)
    end
  end
  return Words.several(lines)
end

local function perish(a)
  local lines,any={{"All who hear the song will faint in three turns!",822}},false
  for _,mon in ipairs(a.battle and a.battle:_bySpeed() or {a.user,a.target}) do
    if mon.hp<=0 then -- has nothing to lose
    elseif Abilities.of(mon,a.user)==Abilities.SOUNDPROOF then
      lines[#lines+1]={"Blocked by Soundproof.",Words.ability(a.opts.cart,689,mon,a.move.name),mon}
    elseif not mon.volatile.perish then mon.volatile.perish,any=3,true end
  end
  if not any then return failed() end
  return Words.several(lines)
end

-- Healing Wish and Lunar Dance. The battle lets the next one in at once.
local function sacrifice(a)
  local battle=a.battle
  if not battle or not battle:_hasReserve(a.user) then return failed() end
  local side,slot=battle:position(a.user)
  battle.sides[side].state.blessing={slot=slot,move=MoveList.base(a.move.id)}
  a.user.hp=0
  return a.user.name.." gave itself up."
end

-- Leech Seed feeds whoever stands where its user does now. It never misses,
-- it is evaded.
local function seed(a)
  local target=a.target
  if Wards.covers(target) then return failed() end
  if Types.is(target,12) then return "No effect.",27,target end
  if a.unseen or target.volatile.seeded then return target.name.." evaded the attack!",293,target end
  local side,slot
  if a.battle then side,slot=a.battle:position(a.user) end
  target.volatile.seeded={side,slot or 1}
  return target.name.." was seeded!",290,target
end

-- Moves that only say that they failed when they miss.
local function shy(status) return {status=status,missed=failed} end

-- A turn's worth of something on its user or target, which can't be doubled.
local function mark(key,value,id,words,own)
  return {status=function(a)
    local mon=own and a.user or a.target
    if mon.volatile[key] then return failed() end
    mon.volatile[key]=value
    return mon.name.." "..words,id,mon
  end}
end

return {
  [1]=condition("sleep"),
  [32]={status=heal},
  [33]=condition("toxic"),
  [37]={status=rest},
  [47]={status=function(a) -- Focus Energy
    if a.user.volatile.focus then return failed() end
    a.user.volatile.focus=true
    return "Critical-hit chance rose.",276,a.user
  end},
  [49]={status=function(a) return Ailments.confuse(a) end},
  [66]=condition("poison"),
  [67]=condition("paralyze"),
  [84]={status=seed,missed=seed},
  [86]={status=disable},
  [90]={status=encore},
  [91]={status=function(a) -- Pain Split
    local user,target=a.user,a.target
    if Wards.covers(target) then return failed() end
    local half=floor((user.hp+target.hp)/2)
    user.hp,target.hp=min(user.maxHp,half),min(target.maxHp,half)
    return "The battlers shared their pain!",820
  end},
  [94]=shy(function(a) -- Lock-On and Mind Reader, through the next turn
    if Wards.covers(a.target) then return failed() end
    a.user.volatile.aim={at=a.target,turns=2}
    return a.user.name.." took aim at "..a.target.name.."!",Words.pair(378,a.user,a.target)
  end),
  [98]={status=function(a) -- Destiny Bond
    a.user.volatile.bond=true
    return a.user.name.." is trying to take its foe with it!",388,a.user
  end},
  [100]={status=function(a) -- Spite
    local target=a.target
    local key=target.volatile.lastMove
    if not key or (target.pp[key] or 0)<=0 then return failed() end
    local amount=min(4,target.pp[key])
    target.pp[key]=target.pp[key]-amount
    return "PP decreased.",398,target,amount
  end},
  [102]={status=ring},
  [106]=shy(function(a) -- Mean Look
    if a.target.volatile.trapped or Wards.covers(a.target) then return failed() end
    a.target.volatile.trapped,a.target.volatile.captor=true,a.user
    return a.target.name.." cannot escape.",408,a.target
  end),
  [107]={before=function(a) -- Nightmare fails before Protect is asked
    local target=a.target
    if target.status~="sleep" or target.volatile.nightmare or Wards.covers(target) then return failed() end
  end,status=function(a)
    a.target.volatile.nightmare=true
    return a.target.name.." began having a nightmare!",411,a.target
  end},
  [113]={status=function(a)
    a.target.volatile.identified=true
    return a.target.name.." was identified.",432
  end},
  [114]={status=perish},
  [120]={status=attract},
  [132]={status=bask},
  [160]={status=function(a) -- Stockpile remembers which stats it really raised
    local user=a.user
    local store=user.volatile.stock or {count=0,defense=0,specialDefense=0}
    if store.count>=3 then return "It can't stockpile any more!",320,user end
    user.volatile.stock,store.count=store,store.count+1
    local lines={{user.name.." stockpiled!",317,user,tostring(store.count)}}
    for _,stat in ipairs({"defense","specialDefense"}) do
      local old=user.stages[stat] or 0
      if old<6 then
        user.stages[stat],store[stat]=old+1,store[stat]+1
        lines[#lines+1]={"",750,user,stat}
      else lines[#lines+1]={"",142,user,stat} end
    end
    return Words.several(lines)
  end},
  [161]={full=true,before=function(a) -- Spit Up
    local store=a.user.volatile.stock
    if not store then return "It failed to spit up a thing!",814 end
    -- It is gone whether the attack lands or not.
    a.store=store.count
    unload(a.user,store)
  end,power=function(a) return a.store*100 end,hit=function(a)
    a.line={"The stockpile wore off!",994,a.user}
  end,miss=function(a) a.say("The stockpile wore off!",994,a.user) end},
  [162]={status=function(a) -- Swallow
    local user=a.user
    local store=user.volatile.stock
    if not store then return "It failed to swallow a thing!",815 end
    unload(user,store)
    return Words.several({{gain(user,user.maxHp/2^(3-store.count))},{"The stockpile wore off!",994,user}})
  end},
  [165]={status=function(a) -- Torment
    if a.target.volatile.tormented then return failed() end
    a.target.volatile.tormented=true
    return a.target.name.." was subjected to Torment!",494,a.target
  end},
  [167]=condition("burn"),
  [175]={status=function(a)
    if a.target.volatile.taunt then return failed() end
    a.target.volatile.taunt=a.random(3)+2
    return a.target.name.." fell for the taunt!",500,a.target
  end},
  [178]=shy(rolePlay),
  [179]={status=function(a) -- Wish comes true for whoever is in this place then
    local battle=a.battle
    if battle then
      local side,slot=battle:position(a.user)
      local state=battle.sides[side].state
      state.wishes=state.wishes or {}
      if state.wishes[slot] then return failed() end
      state.wishes[slot]={turns=2,name=a.user.name}
    end
    return a.user.name.." made a wish!",530,a.user
  end},
  [181]=mark("rooted",true,536,"planted its roots!",true),
  [187]={status=yawn,missed=yawn},
  [191]=shy(swapSkills),
  [192]={status=function(a) -- Imprison, if any opponent has a move of its own
    local shared
    for _,foe in ipairs(a.battle and a.battle:mons(a.battle:isAlly(a.user) and 2 or 1) or {a.target}) do
      for _,mv in ipairs(foe.moves or {}) do shared=shared or Moves.known(a.user,mv.id) end
    end
    if a.user.volatile.imprisoning or not shared then return failed() end
    a.user.volatile.imprisoning=true
    if a.battle then
      local state=a.battle:sideAgainst(a.user).state
      state.sealed=state.sealed or {}
      state.sealed[#state.sealed+1]=a.user
    end
    return a.user.name.." sealed the opponent's moves!",562,a.user
  end},
  [193]={status=function(a) -- Refresh
    if not a.user.status or a.user.status=="sleep" or a.user.status=="freeze" then return failed() end
    Ailments.cure(a.user)
    return a.user.name.."'s status returned to normal!",491,a.user
  end},
  [194]={status=function(a) -- Grudge
    a.user.volatile.grudge=true
    return a.user.name.." wants the foe to bear a grudge!",565,a.user
  end},
  [199]={status=function(a) return Ailments.confuse(a) end}, -- Teeter Dance
  [214]={status=function(a) -- Roost puts a Flying type on the ground
    local old=a.user.hp
    local words,id,mon=heal(a)
    if a.user.hp>old then a.user.volatile.roost=true end
    return words,id,mon
  end},
  [216]={status=function(a) -- Miracle Eye
    a.target.volatile.eyed=true
    return a.target.name.." was identified.",432
  end},
  [220]={status=sacrifice},
  [232]={fails=function(a) return Wards.covers(a.target) end,status=function(a) -- Embargo
    local target=a.target
    if target.volatile.embargo or target.volatile.hurried or target.ability==Abilities.MULTITYPE
        or target.holds and target.holds.id==112 then return failed() end -- the Griseous Orb
    a.target.volatile.embargo=5
    return a.target.name.." can't use items anymore!",1135,a.target
  end},
  [234]={before=function(a) -- Psycho Shift
    if not a.user.status or a.target.status then return failed() end
  end,status=function(a)
    local kind,target=a.user.status,a.target
    local id=Ailments.refusal(target,kind,a.user,nil,a.weather)
    if id then return Ailments.refused(a,kind,id) end
    local words,text,mon=Ailments.give(a,kind)
    Ailments.cure(a.user)
    return words,text,mon
  end},
  [236]={status=function(a) -- Heal Block
    if a.target.volatile.healBlock or Wards.covers(a.target) then return "No effect.",1235,a.target end
    a.target.volatile.healBlock=5
    return a.target.name.." was prevented from healing!",1051,a.target
  end},
  [238]={status=function(a) -- Power Trick
    local user=a.user
    user.attack,user.defense,user.tricked=user.defense,user.attack,not user.tricked or nil
    return user.name.." switched its Attack and Defense!",1009,user
  end},
  [239]={status=function(a) -- Gastro Acid
    local target=a.target
    if Wards.covers(target) or target.volatile.suppressed or target.ability==Abilities.MULTITYPE then return failed() end
    target.volatile.suppressed=true
    return target.name.."'s ability was suppressed!",1012,target
  end},
  [247]={status=function(a) -- Worry Seed
    local target=a.target
    if Wards.covers(target) or target.ability==Abilities.TRUANT or target.ability==Abilities.MULTITYPE or orbed(target) then return failed() end
    Abilities.change(target,Abilities.INSOMNIA)
    return target.name.." acquired Insomnia!",Words.ability(a.opts.cart,1021,target),target
  end},
  [251]=mark("ring",true,1027,"surrounded itself with a veil of water!",true),
  [252]={status=function(a) -- Magnet Rise
    local user=a.user
    if user.volatile.risen or user.volatile.rooted or Abilities.of(user)==Abilities.LEVITATE then return failed() end
    user.volatile.risen=5
    return user.name.." levitated on electromagnetism!",1033,user
  end},
  [270]={status=sacrifice},
}
