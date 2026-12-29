-- Moves that only change stats.
local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Types = require("src.core.game4.battle.Types")
local Wards = require("src.core.game4.battle.Wards")
local Words = require("src.core.game4.battle.Words")
local floor, max, min = math.floor, math.max, math.min

local function failed() return "Failed.",796 end
local function stage(mon,stat) return mon.stages[stat] or 0 end

-- Moves one stat and returns the message, and then whether it moved. A drop
-- from someone else can be kept off; what a Pokémon does to itself can't.
local function shift(a,mon,stat,by)
  local id=by<0 and mon~=a.user and Abilities.keepsStat(mon,stat,a.user)
  if id==669 then return {"No effect.",Words.ability(a.opts.cart,669,mon),mon} end
  if id then return {"No effect.",id,mon,stat} end
  local old=stage(mon,stat)
  if by<0 and old<=-6 then return {"No further change.",145,mon,stat} end
  if by<0 and mon~=a.user and Wards.covers(mon) then return {failed()} end
  if by>0 and old>=6 then return {"No further change.",142,mon,stat} end
  mon.stages[stat]=max(-6,min(6,old+by))
  return {mon.name.."'s "..stat..(by>0 and " rose." or " fell."),
    by==1 and 750 or by>1 and 753 or by==-1 and 762 or 765,mon,stat},true
end

-- A raise is for the user, a drop for the target.
local function change(stat,by)
  return {change={stat,by},status=function(a)
    return unpack((shift(a,by>0 and a.user or a.target,stat,by)))
  end}
end

-- Several of the user's stats by one. One that is at its limit says nothing.
local function raise(...)
  local stats={...}
  return {change={stats[1],1},status=function(a)
    local lines={}
    for _,stat in ipairs(stats) do
      local line,moved=shift(a,a.user,stat,1)
      if moved then lines[#lines+1]=line end
    end
    if #lines==0 then return "No further change.",768,a.user end
    return Words.several(lines)
  end}
end

-- Drops for the target. Only the first says why it didn't work.
local function lower(a,by,...)
  local lines={}
  for i,stat in ipairs({...}) do
    local line,moved=shift(a,a.target,stat,by)
    if i==1 or moved then lines[#lines+1]=line end
  end
  return Words.several(lines)
end

local curl=change("defense",1)
local defend=curl.status
function curl.status(a)
  a.user.volatile.curled=true -- doubles Rollout
  return defend(a)
end

local shrink=change("evasion",1)
local dodge=shrink.status
function shrink.status(a)
  a.user.volatile.minimized=true -- doubles Stomp
  return dodge(a)
end

local function curse(a)
  local user,target=a.user,a.target
  if Types.is(user,7) then
    if target.volatile.cursed or Wards.covers(target) then return failed() end
    user.hp=max(0,user.hp-floor(user.maxHp/2))
    target.volatile.cursed=true
    return target.name.." was cursed.",417
  end
  return Words.several({(shift(a,user,"speed",-1)),(shift(a,user,"attack",1)),(shift(a,user,"defense",1))})
end

-- Swagger and Flatter. A stat that can't go up is passed over.
local function provoke(stat,by)
  return function(a)
    local target=a.target
    local confused=(target.volatile.confused or 0)>0
    local most=stage(target,stat)>=6
    if Wards.covers(target) or most and confused then return failed() end
    local lines={}
    if not most then lines[1]=shift(a,target,stat,by) end
    if not confused then lines[#lines+1]={Ailments.confuse(a)} end
    return Words.several(lines)
  end
end

local function tickle(a)
  if stage(a.target,"attack")<=-6 and stage(a.target,"defense")<=-6 then
    return "No further change.",771,a.target
  end
  if a.unseen then return failed() end
  return lower(a,-1,"attack","defense")
end

local all={"attack","defense","speed","specialAttack","specialDefense","accuracy","evasion"}
local function trade(id,stats)
  return {status=function(a)
    local one,other=a.user.stages,a.target.stages
    for _,stat in ipairs(stats) do one[stat],other[stat]=other[stat],one[stat] end
    return "Stat changes were switched.",id,a.user
  end}
end

return {
  [10]=change("attack",1),
  [11]=change("defense",1),
  [13]=change("specialAttack",1),
  [16]=change("evasion",1),
  [18]=change("attack",-1),
  [19]=change("defense",-1),
  [20]=change("speed",-1),
  [23]=change("accuracy",-1),
  [24]=change("evasion",-1),
  [25]={status=function(a) -- Haze
    for _,mon in ipairs(a.battle and a.battle:mons() or {a.user,a.target}) do
      mon.stages,mon.volatile.focus={},nil
    end
    return "All stat changes were eliminated!",817
  end},
  [50]=change("attack",2),
  [51]=change("defense",2),
  [52]=change("speed",2),
  [53]=change("specialAttack",2),
  [54]=change("specialDefense",2),
  [58]=change("attack",-2),
  [59]=change("defense",-2),
  [60]=change("speed",-2),
  [62]=change("specialDefense",-2),
  [108]=shrink,
  [109]={status=curse},
  [118]={status=provoke("attack",2)},
  [142]={status=function(a) -- Belly Drum
    local user,half=a.user,floor(a.user.maxHp/2)
    if stage(user,"attack")>=6 or user.hp<=half then return failed() end
    user.hp,user.stages.attack=user.hp-half,6
    return user.name.." cut its own HP and maximized its Attack!",449,user
  end},
  [143]={status=function(a) -- Psych Up
    a.user.stages={}
    for stat,by in pairs(a.target.stages) do a.user.stages[stat]=by end
    a.user.volatile.focus=a.user.volatile.focus or a.target.volatile.focus
    return "Stat changes were copied.",Words.pair(452,a.user,a.target)
  end},
  [156]=curl,
  [166]={status=provoke("specialAttack",1)},
  [168]={status=function(a) -- Memento
    local target=a.target
    a.user.hp=0
    if stage(target,"attack")<=-6 and stage(target,"specialAttack")<=-6 then return failed() end
    if Wards.covers(target) then return "It had no effect.",607 end
    if stage(target,"attack")<=-6 then return lower(a,-2,"specialAttack") end
    return lower(a,-2,"attack","specialAttack")
  end},
  [174]={status=function(a)
    a.user.volatile.charged=2
    return Words.several({{a.user.name.." began charging power!",487,a.user},
      (shift(a,a.user,"specialDefense",1))})
  end},
  [205]={status=tickle,missed=tickle},
  [206]=raise("defense","specialDefense"),
  [208]=raise("attack","defense"),
  [211]=raise("specialAttack","specialDefense"),
  [212]=raise("attack","speed"),
  [226]={status=function(a) -- Acupressure
    local mon,low=a.opts.partner and a.move.target==512 and a.target or a.user,{}
    if Wards.covers(mon) then return failed() end
    for _,stat in ipairs(all) do if stage(mon,stat)<6 then low[#low+1]=stat end end
    if #low==0 then return failed() end
    return unpack((shift(a,mon,low[a.random(#low)],2)))
  end},
  [243]=trade(1015,{"attack","specialAttack"}),
  [244]=trade(1018,{"defense","specialDefense"}),
  [250]={status=function(a) -- Heart Swap
    local one,other=a.user.volatile,a.target.volatile
    one.focus,other.focus=other.focus,one.focus
    return trade(1024,all).status(a)
  end,missed=failed},
  [265]={status=function(a) -- Captivate
    local target=a.target
    if Abilities.of(target,a.user)==Abilities.OBLIVIOUS then return "No effect.",714,target end
    if not Ailments.opposite(a.user,target) then return "No effect.",1235,target end
    return unpack((shift(a,target,"specialAttack",-2)))
  end},
}
