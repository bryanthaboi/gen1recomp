-- Everything that fits nowhere else.
local TypeList = require("src.core.game4.TypeList")
local Abilities = require("src.core.game4.battle.Abilities")
local Carry = require("src.core.game4.battle.Carry")
local Data = require("src.core.game4.battle.Data")
local Moves = require("src.core.game4.battle.Moves")
local Shiny = require("src.core.game4.battle.Shiny")
local Types = require("src.core.game4.battle.Types")
local Wards = require("src.core.game4.battle.Wards")
local Words = require("src.core.game4.battle.Words")
local floor, max, min = math.floor, math.max, math.min

local copied={"species","primary","secondary","attack","defense","specialAttack","specialDefense",
  "speed","ability","secondAbility","weight","yield","form"}
-- What Worry Seed and Power Trick changed before belongs to the old self.
local kept={"bornAbility","tricked"}
local function transform(a)
  local user,target=a.user,a.target
  if user.volatile.original or target.volatile.original then return "Failed.",796 end
  local original={moves=user.moves,pp=user.pp,ivs=user.ivs or user.iv}
  -- For Hidden Power.
  if original.ivs then user.ivs=target.ivs or target.iv or user.ivs end
  for _,key in ipairs(copied) do original[key],user[key]=user[key],target[key] end
  original.form=original.form or 0
  for _,key in ipairs(kept) do original[key],user[key]=user[key],nil end
  -- The colours are copied too.
  local player=a.battle and a.battle.player
  original.shiny,user.shiny=Shiny.of(player,user),Shiny.of(player,target)
  -- So is the shape, and what a male or a female looks like.
  original.female,user.female=user.female or false,target.female
  user.volatile.shape=target.volatile.shape
  user.volatile.spots=target.pid
  user.volatile.original=original
  -- Its new moves are neither disabled nor used yet.
  user.volatile.disabled,user.volatile.disableTurns,user.volatile.used=nil,nil,nil
  require("src.core.game4.battle.Entry").again(a.battle,user)
  user.stages,user.moves,user.pp={},{},{}
  for k,v in pairs(target.stages) do user.stages[k]=v end
  for i,mv in ipairs(target.moves) do
    local copy={}
    for k,v in pairs(mv) do copy[k]=v end
    copy.maxPP=min(5,mv.maxPP)
    user.moves[i]=copy
    if copy.key then user.pp[copy.key]=copy.maxPP end
  end
  return user.name.." transformed into "..target.name.."!",345,user,target.name
end

local function mimic(a)
  local user=a.user
  local id=tonumber(a.target.volatile.lastMove)
  if user.volatile.original or user.volatile.mimic or Wards.covers(a.target) or not id or Moves.noMimic[id] or not a.opts.cart
      or Moves.known(user,id) then return "Failed.",796 end
  local slot
  for i,mv in ipairs(user.moves or {}) do
    if mv.id==a.move.id then slot=i; break end
  end
  if not slot then return "Failed.",796 end
  local move=Data.move(a.opts.cart,id,{})
  move.maxPP=min(5,move.maxPP)
  local old=user.moves[slot]
  user.volatile.mimic={slot=slot,move=old,key=old.key,pp=user.pp[old.key],copyKey=move.key}
  user.moves[slot]=move
  user.pp[move.key]=move.maxPP
  return user.name.." learned "..move.name.."!",836,user,move.name
end

-- Sketch keeps what it copies, with all its PP, after the battle too.
local unsketched={[165]=true,[166]=true,[448]=true}
local function sketch(a)
  local user,id=a.user,a.target.volatile.shown
  local slot
  for i,mv in ipairs(user.moves) do if mv.id==a.move.id then slot=i break end end
  if not slot or not id or not a.opts.cart or unsketched[id] or Moves.known(user,id) or user.volatile.original
      or Wards.covers(a.target) then return "Failed.",796 end
  local move=Data.move(a.opts.cart,id,{})
  user.pp[user.moves[slot].key]=nil
  user.moves[slot],user.pp[move.key]=move,move.maxPP
  local side,place=nil,nil
  if a.battle then side,place=a.battle:position(user) end
  local record=side==1 and a.battle:recordAt(side,place)
  if record and record.moves then
    record.moves[slot]=id
    if record.ppUps then record.ppUps[tostring(a.move.id)]=nil end
  end
  return user.name.." sketched "..move.name.."!",Words.move(a.opts.cart,385,user,id),user
end

-- ------- another type

local function become(a,kind)
  local user=a.user
  user.volatile.born=user.volatile.born or {user.primary,user.secondary}
  user.primary,user.secondary=kind,kind
  return user.name.." changed its type!",
    {id=178,of=user,names={user.name,a.opts.cart and Data.message(a.opts.cart,735,kind) or ""}},user
end

local function conversion(a)
  local user,kinds=a.user,{}
  if Abilities.of(user)==Abilities.MULTITYPE then return "Failed.",796 end
  for _,mv in ipairs(user.moves) do
    local kind=mv.type==9 and (Types.is(user,7) and 7 or 0) or mv.type
    if mv.id~=160 and not Types.is(user,kind) then kinds[#kinds+1]=kind end
  end
  if #kinds==0 then return "Failed.",796 end
  return become(a,kinds[a.random(#kinds)])
end

-- A type that takes the last attack well.
local function conversion2(a)
  local user,taken,kinds=a.user,a.user.volatile.taken,{}
  if not taken or Abilities.of(user)==Abilities.MULTITYPE or Carry.kind(taken.by)=="charge" then return "Failed.",796 end
  for kind=0,TypeList.MAX do
    local stand={primary=kind,secondary=kind,volatile={},ability=0}
    if TypeList.names[kind] and kind~=9 and not Types.is(user,kind) and Types.multiplier(taken.type,stand)<1 then kinds[#kinds+1]=kind end
  end
  if #kinds==0 then return "Failed.",796 end
  return become(a,kinds[a.random(#kinds)])
end

-- Both by the ground fought on, plain first (battle.terrain).
local grounds={[0]=4,4,12,12,5,5,15,11,15,0,4,2,0}
local nature={[0]=89,89,402,402,157,157,59,56,58,161,426,403,161}
local function terrain(a) return min(12,a.battle and a.battle.terrain or 0) end

local function camouflage(a)
  local kind=grounds[terrain(a)]
  if Abilities.of(a.user)==Abilities.MULTITYPE or Types.is(a.user,kind) then return "Failed.",796 end
  return become(a,kind)
end

-- ------- moves that use another one. The battle plays the move.

-- Metronome, Mirror Move, Sleep Talk, Assist, Me First and Copycat.
local callers={[118]=true,[119]=true,[214]=true,[274]=true,[382]=true,[383]=true}
-- Whether Metronome could have come up with it, and nothing on the field
-- forbids it.
local function callable(user,id)
  local why=Wards.refuses(user,{id=id})
  return not callers[id] and not (Moves.noMetronome or {})[id] and why~=1001 and why~=1057
end

-- What Mirror Move doesn't use, by effect.
local unmirrored={[9]=true,[57]=true,[82]=true,[90]=true,[95]=true,[254]=true}
local function mirrorMove(a)
  local copied,id=a.user.volatile.copied,nil
  if copied then
    -- When an opponent has made way it is one of the moves of the others.
    local list={}
    for _,mon in ipairs(a.battle and a.battle:mons() or {}) do list[#list+1]=copied.by[mon] end
    id=copied.last or list[1] and list[a.random(#list)]
  end
  if not id or not a.opts.cart or unmirrored[Data.move(a.opts.cart,id,{}).effect] then
    return "Mirror Move failed!",798
  end
  return "","metronome",a.user,id
end

-- What the others in the party know.
local function assist(a)
  local battle,user,list=a.battle,a.user,{}
  if not battle then return "Failed.",796 end
  local party,own=battle:partyOf(user)
  for i,mon in ipairs(party) do
    if i~=own and not mon.egg then
      for _,mv in ipairs(mon.moves or {}) do
        local id=type(mv)=="table" and mv.id or mv
        if callable(user,id) then list[#list+1]=id end
      end
    end
  end
  if #list==0 then return "Failed.",796 end
  return "","metronome",user,list[a.random(#list)]
end

local function copycat(a)
  local id=a.battle and a.battle.field.lastUsed
  if not id or not callable(a.user,id) then return "Failed.",796 end
  return "","metronome",a.user,id
end

local unborrowed={[89]=true,[105]=true,[144]=true,[170]=true,[267]=true}
local function meFirst(a)
  local target=a.target
  local move=target.volatile.pending
  for _,mv in ipairs(move and target.volatile.encore and target.moves or {}) do
    if mv.key==target.volatile.encore then move=mv end
  end
  if not move or not move.id or move.power==0 or callers[move.id] or unborrowed[move.effect] then return "Failed.",796 end
  a.user.volatile.hasty=true -- half as strong again
  return "","metronome",a.user,move.id
end

-- Whoever moves in its sleep is said to sleep first, and then to use the move.
local function asleep(a)
  if a.opts.alreadySpent then return end
  return "",{id=299,lines={{a.user.name.." is fast asleep.",299,a.user}},instead=true,again=true}
end

-- Sleep Talk leaves out what takes two turns and what needs to be awake.
local waking={[26]=true,[39]=true,[75]=true,[145]=true,[151]=true,[155]=true,[159]=true,[170]=true,
  [255]=true,[256]=true,[263]=true,[267]=true,[272]=true}
local function sleepTalk(a)
  local user,list=a.user,{}
  if user.status~="sleep" then return "Failed.",796 end
  local words,first=asleep(a)
  if words then return words,first end
  local blocked=require("src.core.game4.battle.Choice").blocked
  for _,mv in ipairs(user.moves) do
    if not callers[mv.id] and not waking[mv.effect] and not blocked(user,mv) then list[#list+1]=mv.id end
  end
  if #list==0 then return "Failed.",796 end
  return "",{lines={},calls=list[a.random(#list)]}
end

local function naturePower(a)
  local id,cart=nature[terrain(a)],a.opts.cart
  return "It turned into another move!",
    {lines={{"",{id=490,names={a.move.name,Words.moveName(cart,id)}}}},calls=id}
end

-- Whether mon still has its turn before it.
local function waits(battle,mon)
  for _,action in ipairs(battle.actions) do if action.move and action.user==mon then return true end end
  return false
end

-- Mud Sport and Water Sport.
local function sport(key,words,id)
  return {status=function(a)
    if a.user.volatile[key] then return "Failed.",796 end
    a.user.volatile[key]=true
    return words,id
  end}
end

local function flinch(a,says)
  if Abilities.of(a.target,a.user)~=Abilities.INNER_FOCUS then a.target.volatile.flinch=true
  elseif says then return "It won't flinch.",Words.ability(a.opts.cart,737,a.target),a.target end
end

return {
  [7]={selfKO=true,before=function(a)
    local damp=a.opts.dampMon or Abilities.damp(a.user,a.target)
    if damp then return "Prevented.",628,damp end
    if not a.opts.deferSelfKO then a.user.hp=0 end
  end,power=function(a,power)
    a.crumbles=true -- half of the target's Defense
    return power
  end},
  [9]={status=mirrorMove},
  [30]={status=conversion},
  [34]={hit=function(a) -- Pay Day
    if a.damage<=0 or a.target.volatile.shielded then return end
    a.opts.payDay=5*a.user.level
    a.line={"Coins were scattered everywhere!",818}
  end},
  [57]={status=transform,missed=function() return "Failed.",796 end},
  [82]={status=mimic},
  [83]={status=function(a) -- Metronome. The battle plays the move.
    return "Waggled a finger.","metronome",a.user,Moves.metronome(a.user,a.random,function(id)
      local why=Wards.refuses(a.user,{id=id})
      return why==1001 or why==1057
    end)
  end},
  [85]={status=function() return "Nothing happened.",795 end}, -- Splash
  [92]={asleep=true,after=flinch,before=function(a) -- Snore
    if a.user.status~="sleep" then return "Failed.",796 end
    return asleep(a)
  end},
  [93]={status=conversion2},
  [95]={status=sketch},
  [97]={asleep=true,status=sleepTalk},
  [158]={before=function(a) -- Fake Out, on the first turn out
    local volatile,battle=a.user.volatile,a.battle
    if battle and volatile.arrived and battle.turns-volatile.arrived>1 then return "Failed.",796 end
  end,after=function(a) return flinch(a,true) end},
  [173]={status=naturePower},
  [176]={status=function(a)
    local partner=a.opts.partner
    -- Too late for one that has had its turn, and one of the two is enough.
    if not partner or partner.hp<=0 or a.battle and not waits(a.battle,partner)
        or partner.volatile.helped or a.user.volatile.helped then return "Failed.",796 end
    partner.volatile.helped=true
    return a.user.name.." is ready to help "..partner.name.."!",503,partner
  end},
  [180]={status=assist},
  [201]=sport("mud","Electric power fell.",587),
  [210]=sport("water","Fire power fell.",588),
  [213]={status=camouflage},
  [241]={status=meFirst},
  [242]={status=copycat},
  [246]={before=function(a) -- Last Resort, when all the others were used
    local used,count=a.user.volatile.used or {},0
    for _,mv in ipairs(a.user.moves) do
      if mv.effect~=246 and used[mv.key] then count=count+1 end
    end
    if #a.user.moves<2 or count<#a.user.moves-1 then return "Failed.",796 end
  end},
  [254]={hit=function(a) -- Struggle. Rules sees to the one that has no record
    a.user.hp=max(0,a.user.hp-max(1,floor(a.user.maxHp/4)))
    return a.user.name.." is hit with recoil!",279,a.user
  end},
}
