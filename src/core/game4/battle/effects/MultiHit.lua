-- Attacks that strike several times or hold on to their target.
local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Carry = require("src.core.game4.battle.Carry")
local Damage = require("src.core.game4.battle.Damage")
local Data = require("src.core.game4.battle.Data")
local Forms = require("src.core.game4.Forms")
local Holding = require("src.core.game4.battle.Holding")
local MoveList = require("src.core.game4.MoveList")

local floor = math.floor

local function two() return 2 end
local bindText = {[20]=235,[35]=248,[83]=242,[128]=255,[250]=242,[328]=245,[463]=1247}

local function hold(a)
  local target=a.target
  if target.hp<=0 or target.volatile.wrap then return end
  target.volatile.wrap,target.volatile.wrapMove=Holding.has(a.user,114) and 6 or a.random(4)+2,a.move.id -- Grip Claw
  target.volatile.wrapper=a.user
  return "Trapped.",bindText[MoveList.base(a.move.id)],target
end

-- Beat Up: everyone in the party who is healthy, and the user in any case,
-- hits once with their own Attack.
local function gang(a)
  local battle,user=a.battle,a.user
  local party,own={},nil
  if battle then party,own=battle:partyOf(user) end
  local list={}
  for i,mon in ipairs(party) do
    if i==own then list[#list+1]=user
    elseif mon.hp>0 and not mon.egg and not mon.status then list[#list+1]=mon end
  end
  return #list>0 and list or {user}
end

local beatUp={quiet=true,silent=true,hits=function(a)
  a.gang=gang(a)
  return #a.gang
end,power=function(a,power)
  local mon,cart=a.gang[a.strike],a.opts.cart
  local name=mon.nickname and mon.nickname~="" and mon.nickname or mon.name
    or cart and Data.message(cart,237,mon.species) or ""
  a.say(name.."'s attack!",{id=481,names=name,of=a.user},a.user)
  return power
end,damage=function(a)
  local mon,cart=a.gang[a.strike],a.opts.cart
  if not cart then return 1 end
  local attack,defense=Forms.personal(cart,mon):byte(2),Forms.personal(cart,a.target):byte(3)
  a.critical=Damage.critical(a)
  local value=floor(floor(attack*a.move.power*(floor(mon.level*2/5)+2)/defense)/50)+2
  value=value*(a.critical and (Abilities.of(a.user)==Abilities.SNIPER and 3 or 2) or 1)
  if a.user.volatile.helped then value=floor(value*1.5) end
  return math.max(1,floor(value*(84+a.random(16))/100))
end}

return {
  [29]={hits=function(a)
    if Abilities.of(a.user)==Abilities.SKILL_LINK then return 5 end
    local roll=a.random(4)
    return roll>2 and a.random(4)+1 or roll+1
  end},
  [42]={hit=hold},
  [44]={hits=two},
  [77]={hits=two,after=function(a) return Ailments.give(a,"poison") end},
  [104]={hits=function() return 3 end,aims=true,power=function(a) return 10*a.strike end}, -- Triple Kick
  [154]=beatUp,
  [261]={hit=hold,power=Carry.deep}, -- Whirlpool
}
