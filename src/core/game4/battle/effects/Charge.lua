-- Moves that take a turn to get ready, those that need one to recover, and
-- the ones that strike two turns later.
local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Carry = require("src.core.game4.battle.Carry")
local DSHooks = require("src.mods.DSHooks")
local Holding = require("src.core.game4.battle.Holding")
local MoveList = require("src.core.game4.MoveList")
local Stats = require("src.core.game4.battle.Stats")
local Words = require("src.core.game4.battle.Words")
local CHARGES_AT_ONCE = 99 -- the hold effect of a Power Herb

-- What a move says while its user gets ready, by its effect.
local ready={[39]=211,[151]=214,[145]=217,[75]=220,[155]=223,[256]=226,[255]=229,[263]=232,[272]=1082}

-- away is where the user waits for the second turn, tuck what else the first
-- one does and skip whether there is no need for it.
local function charge(entry,away,tuck,skip)
  function entry.before(a)
    local user,volatile=a.user,a.user.volatile
    local rolling,now=volatile.rolling,a.battle and a.battle.turns
    -- The second turn. Every target of a move with several gets here.
    if rolling and rolling.kind=="charge" and (not now or rolling.turn~=now) then
      volatile.rolling,volatile.released=nil,now or true
      return
    end
    if volatile.released==(now or true) then return end
    if skip and skip(a) then return end
    if rolling then return "",{lines={},instead=true} end
    if a.battle and not DSHooks.charges(a.battle,user,a.target,a.move,a.opts.called) then
      volatile.released=now or true
      return
    end
    local first={user.name.." is getting ready!",{id=ready[a.move.effect],names=user.name,of=user},user}
    local lines={first}
    if tuck and Stats.boost(user,"defense",1) then lines[2]={"",750,user,"defense"} end
    local item=Holding.works(a.opts.cart,a.battle,user)
    if item and item.effect==CHARGES_AT_ONCE then
      local name=Holding.name(a.opts.cart,Holding.spend(a.opts.cart,a.battle,user))
      lines[#lines+1]={"It was fully charged at once!",{id=1251,names={user.name,name},of=user},user}
      -- Then it is used like any other.
      volatile.released=now or true
      return first[1],{id=first[2].id,lines=lines,instead=true,again=true}
    end
    volatile.rolling={kind="charge",turn=now or 1,move=a.move,away=away,
      place=a.battle and {a.battle:position(a.target)}}
    return first[1],{id=first[2].id,lines=lines,instead=true}
  end
  return entry
end

-- Hyper Beam and its kind.
local function tire(a)
  a.user.volatile.rolling={kind="recharge",turn=1,move=a.move}
end

local function flinch(a)
  if Abilities.of(a.target,a.user)~=Abilities.INNER_FOCUS then a.target.volatile.flinch=true end
end

local function foresee(a)
  if not a.battle then return "Failed.",796 end
  local side,slot=a.battle:position(a.target)
  local state=a.battle.sides[side].state
  state.foretold=state.foretold or {}
  if state.foretold[slot] then return "Failed.",796 end
  local from,place=a.battle:position(a.user)
  state.foretold[slot]={turns=3,move=a.move,damage=Carry.foresee(a),user=a.user,side=from,slot=place}
  local doom=MoveList.base(a.move.id)==353
  return a.user.name.." foresaw an attack!",{id=doom and 478 or 472,of=a.user,
    names={a.user.name,doom and Words.moveName(a.opts.cart,a.move.id) or nil}}
end

return {
  [39]=charge({critical=true}), -- Razor Wind
  [75]=charge({critical=true,after=flinch}), -- Sky Attack
  [80]={hit=tire},
  [145]=charge({},nil,true), -- Skull Bash
  [148]={before=foresee},
  [151]=charge({},nil,nil,function(a) return a.weather=="sun" end), -- Solar Beam
  [155]=charge({},"air"), -- Fly
  [255]=charge({},"water"), -- Dive
  [256]=charge({},"ground"), -- Dig
  [263]=charge({after=function(a) return Ailments.give(a,"paralyze") end},"air"), -- Bounce
  [272]=charge({lifts=true,hit=function(a) -- Shadow Force
    if not a.target.volatile.protected then return end
    a.target.volatile.protected=nil
    return "It broke through "..a.target.name.."'s protection!",1243,a.target
  end},"gone"),
}
