-- The end of a turn, in the cartridge's three parts (battle_controller_player.c:
-- UpdateFieldCondition, UpdateMonCondition and UpdateFieldConditionExtra). The
-- first and the last are about the field. In between everyone has all of its
-- steps, the fastest first, before the next one's begin. Each step is shown
-- on its own, and whoever faints in it is counted out before the next.
local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Carry = require("src.core.game4.battle.Carry")
local Field = require("src.core.game4.battle.Field")
local HeldItems = require("src.core.game4.battle.HeldItems")
local Holding = require("src.core.game4.battle.Holding")
local Types = require("src.core.game4.battle.Types")
local Words = require("src.core.game4.battle.Words")
local DSHooks=require("src.mods.DSHooks")
local DSStatus=require("src.mods.DSStatus")
local Residual = {}
local floor, max, min = math.floor, math.max, math.min

local function part(mon,divisor) return max(1,floor(mon.maxHp/divisor)) end
local function unhurt(mon) return Abilities.of(mon)==Abilities.MAGIC_GUARD end

-- Counts down key and says whether it has just run out.
local function expires(volatile,key,companion)
  volatile[key]=volatile[key]-1
  if volatile[key]>0 then return false end
  volatile[key]=nil
  if companion then volatile[companion]=nil end
  return true
end

-- What only lasts for one turn, and the counts nobody is told about.
function Residual.clear(mon)
  local v=mon.volatile
  v.roost,v.flinch,v.hurt,v.protected,v.enduring,v.helped,v.followed,v.shielded=nil,nil,nil,nil,nil,nil,nil,nil
  v.struck,v.hasty,v.coated,v.snatching,v.pivoting=nil,nil,nil,nil,nil
  for _,key in ipairs({"guard","charged"}) do
    if v[key] then v[key]=v[key]>1 and v[key]-1 or nil end
  end
  if v.aim then
    v.aim.turns=v.aim.turns-1
    if v.aim.turns<=0 then v.aim=nil end
  end
end

-- mon looks at its Berry or herb, as it also does after every action.
local function look(c,mon)
  local old=mon.hp
  local a={battle=c.battle,random=c.random,opts={cart=c.cart}}
  function a.say(words,id)
    c.tell(mon,old,words,id)
    old=mon.hp
  end
  HeldItems.look(a,mon)
end

-- Leftovers and Black Sludge.
local function nibble(c,mon)
  local sludge=Holding.has(mon,109)~=nil
  if not sludge and not Holding.has(mon,69) then return end
  local old,name=mon.hp,Holding.name(c.cart,mon.holds.id)
  if sludge and not Types.is(mon,3) then
    if unhurt(mon) then return end
    mon.hp=max(0,old-part(mon,8))
    c.tell(mon,old,mon.name.." is hurt by its item!",1132,name)
  elseif old<mon.maxHp then
    mon.hp=min(mon.maxHp,old+part(mon,16))
    c.tell(mon,old,mon.name.." restored a little HP.",908,name)
  end
end

-- The orbs and Sticky Barb harm their holder (TryHeldItemNegativeEffect).
local orbs={[100]={"toxic",1168},[101]={"burn",1171}}
local function harm(c,mon)
  local held=Holding.held(mon)
  local orb=held and orbs[held.effect]
  if orb then
    if (Field.state(mon).safeguard or 0)<=0 and Ailments.afflict(mon,orb[1],c.random,nil,"self",c.weather) then
      c.tell(mon,mon.hp,mon.name.." fell ill.",orb[2],Holding.name(c.cart,held.id))
    end
  elseif held and held.effect==116 and not unhurt(mon) then
    local old=mon.hp
    mon.hp=max(0,old-part(mon,held.amount))
    c.tell(mon,old,mon.name.." is hurt by its item!",1132,Holding.name(c.cart,held.id))
  end
end

-- What roots, Aqua Ring and drained HP give someone with a Big Root.
local function rooted(mon,amount)
  local root=Holding.has(mon,124)
  return root and floor(amount*(100+root)/100) or amount
end

-- One Pokémon's own steps. c has cart, random, weather, battle, foes,
-- sower(mon), who gains from Leech Seed, everyone(), turn and
-- tell(mon,old,words,id,...): mon had old HP, and what follows id are more
-- names.
local function own(c,mon)
  local v=mon.volatile
  local tell,cart=c.tell,c.cart
  local function lose(amount,words,id,...)
    local old=mon.hp
    mon.hp=max(0,old-amount)
    tell(mon,old,mon.name.." "..words,id,...)
    return mon.hp>0
  end
  -- Roots and Aqua Ring, which Heal Block stops.
  local function regain(words,id,...)
    if mon.hp>=mon.maxHp then return end
    if v.healBlock then return tell(mon,mon.hp,mon.name.." was prevented from healing.",1054,Words.moveName(cart,377)) end
    local old=mon.hp
    mon.hp=min(mon.maxHp,old+rooted(mon,part(mon,16)))
    tell(mon,old,words,id,...)
  end
  if v.rooted then regain(mon.name.." absorbed nutrients with its roots!",539) end
  if v.ring then regain("Aqua Ring restored "..mon.name.."'s HP!",1030,Words.moveName(cart,392)) end
  local ability=Abilities.of(mon)
  if ability==Abilities.SPEED_BOOST and (mon.stages.speed or 0)<6 and v.arrived~=c.turn then
    mon.stages.speed=(mon.stages.speed or 0)+1
    tell(mon,mon.hp,mon.name.."'s Speed rose.",622,Words.abilityName(cart,ability),c.speed)
  elseif ability==Abilities.SHED_SKIN and mon.status and c.random(10)<=3 then
    local label=Words.condition(cart,mon.status)
    Ailments.cure(mon)
    tell(mon,mon.hp,mon.name.." recovered.",717,Words.abilityName(cart,ability),label)
  end
  look(c,mon)
  nibble(c,mon)
  if mon.hp==0 then return end
  local sower=v.seeded and c.sower(mon)
  if sower and sower.hp>0 and not unhurt(mon) then
    local old,sowed=mon.hp,sower.hp
    mon.hp=max(0,old-part(mon,8))
    local gain=rooted(sower,old-mon.hp)
    local ooze=Abilities.of(mon)==Abilities.LIQUID_OOZE
    if not ooze and not sower.volatile.healBlock then sower.hp=min(sower.maxHp,sowed+gain) end
    if ooze and not unhurt(sower) then sower.hp=max(0,sowed-gain) end
    c.other,c.otherOld=sower,sowed
    if ooze then tell(mon,old,"It sucked up the liquid ooze!",720)
    elseif sower.volatile.healBlock then
      tell(mon,old,sower.name.." was prevented from healing.",{id=1054,of=sower,names={sower.name,Words.moveName(cart,377)}})
    else tell(mon,old,mon.name.."'s health was sapped.",296) end
    c.other,c.otherOld=nil,nil
    if ooze and unhurt(sower) then
      tell(sower,sowed,sower.name.." wasn't hurt.",{id=727,of={sower,mon},
        names={sower.name,Words.abilityName(cart,sower.ability),mon.name,Words.abilityName(cart,mon.ability)}})
    end
    if mon.hp==0 then return end
  end
  if Ailments.poisoned(mon) then
    if mon.status=="toxic" then v.toxic=min(15,(v.toxic or 0)+1) end
    if ability==Abilities.POISON_HEAL then
      if mon.hp<mon.maxHp then
        local old=mon.hp
        mon.hp=min(mon.maxHp,old+part(mon,8))
        tell(mon,old,mon.name.." restored HP.",635,Words.abilityName(cart,ability))
      end
    elseif not unhurt(mon) and not lose(mon.status=="toxic" and part(mon,16)*v.toxic or part(mon,8),
        "is hurt by poison.",73) then return end
  end
  if mon.status=="burn" and not unhurt(mon) and not lose(max(1,floor(part(mon,8)/(ability==Abilities.HEATPROOF and 2 or 1))),
      "is hurt by its burn.",95) then return end
  local was=mon.hp
  local texts=DSStatus.residual(c.battle,mon)
  if mon.hp~=was and #texts==0 then texts[1]="" end
  for _,text in ipairs(texts) do
    tell(mon,was,text,{text=text})
    was=mon.hp
  end
  if mon.hp==0 then return end
  if v.nightmare then
    if mon.status~="sleep" then v.nightmare=nil
    elseif not unhurt(mon) and not lose(part(mon,4),"is locked in a nightmare.",414) then return end
  end
  if v.cursed and not unhurt(mon) and not lose(part(mon,4),"is hurt by the curse.",424) then return end
  if v.wrap then
    local held=Words.moveName(cart,v.wrapMove or 35)
    if expires(v,"wrap","wrapMove") then v.wrapper=nil tell(mon,mon.hp,mon.name.." was freed.",265,held)
    elseif not unhurt(mon) and not lose(part(mon,16),"is hurt by "..(held~="" and held or "Wrap")..".",262,held) then return end
  end
  if mon.status=="sleep" and not unhurt(mon) then
    for _,foe in ipairs(c.foes(mon)) do
      if Abilities.of(foe)==Abilities.BAD_DREAMS then
        local old=mon.hp
        mon.hp=max(0,old-part(mon,8))
        tell(mon,old,mon.name.." is tormented.",{id=1121,of={foe,mon},
          names={foe.name,Words.abilityName(cart,Abilities.BAD_DREAMS),mon.name}})
        if mon.hp==0 then return end
      end
    end
  end
  Carry.tire(c,mon)
  if v.disableTurns and expires(v,"disableTurns","disabled") then
    tell(mon,mon.hp,mon.name.." is no longer disabled.",369)
  end
  if v.encore then
    local stillHas
    for _,mv in ipairs(mon.moves or {}) do
      if mv.key==v.encore and (mon.pp[v.encore] or 0)>0 then stillHas=true; break end
    end
    v.encoreTurns=stillHas and v.encoreTurns or 1
    if expires(v,"encoreTurns","encore") then tell(mon,mon.hp,mon.name.."'s encore ended.",375) end
  end
  if v.taunt and expires(v,"taunt") then
    tell(mon,mon.hp,mon.name.."'s Taunt wore off!",1257,Words.moveName(cart,269))
  end
  if v.risen and expires(v,"risen") then
    tell(mon,mon.hp,mon.name.."'s electromagnetism wore off!",1039)
  end
  if v.healBlock and expires(v,"healBlock") then
    tell(mon,mon.hp,mon.name.."'s Heal Block wore off!",1060,Words.moveName(cart,377))
  end
  if v.embargo and expires(v,"embargo") then
    tell(mon,mon.hp,mon.name.." can use items again.",1138)
  end
  if v.yawn and expires(v,"yawn") and Ailments.afflict(mon,"sleep",c.random,nil,"self",c.weather) then
    tell(mon,mon.hp,mon.name.." fell asleep.",47)
  end
  look(c,mon)
  harm(c,mon)
end

local conditions={{"reflect",115,288},{"lightScreen",113,288},{"mist",54,288},{"safeguard",219,203},
  {"tailwind",366,1232},{"luckyChant",381,1085}}

-- Whoever stands in slot of a side has a wish come true.
local function grant(c,battle,side,slot)
  local wishes=battle.sides[side].state.wishes
  local wish=wishes and wishes[slot]
  if not wish then return end
  wish.turns=wish.turns-1
  if wish.turns>0 then return end
  wishes[slot]=nil
  local mon=battle:monAt(side,slot)
  if not mon or mon.hp<=0 then return end
  c.say({id=533+battle:side(mon),names=wish.name})
  if mon.volatile.healBlock then
    return c.tell(mon,mon.hp,"",1054,Words.moveName(c.cart,377))
  end
  local old=mon.hp
  mon.hp=min(mon.maxHp,old+floor(mon.maxHp/2))
  c.tell(mon,old,mon.name.." regained health!",old<mon.hp and 184 or 187)
end

local function weather(c,battle,order)
  local field,kind=battle.field,battle.weather
  if not kind then return end
  if field.weatherTurns then
    field.weatherTurns=field.weatherTurns-1
    if field.weatherTurns<=0 then
      battle.weather,field.weatherTurns=nil,nil
      return c.say({id=Field.ends[kind]})
    end
  end
  c.say({id=Field.goesOn[kind]})
  for _,mon in ipairs(order) do
    local counts=Field.weather(battle)
    if mon.hp>0 and counts then
      local change,why=Field.exposure(mon,counts)
      local old,name=mon.hp,Words.abilityName(c.cart,mon.ability)
      if why=="cure" then
        local label=Words.condition(c.cart,mon.status)
        Ailments.cure(mon)
        c.tell(mon,old,"",717,name,label)
      elseif change>0 and old<mon.maxHp then -- Heal Block doesn't stop these
        mon.hp=min(mon.maxHp,old+change)
        c.tell(mon,old,"",635,name)
      elseif change<0 and not unhurt(mon) then
        mon.hp=max(0,old+change)
        if why=="weather" then
          c.tell(mon,old,"",{id=285,of=mon,names={Words.moveName(c.cart,counts=="sand" and 201 or 258),mon.name}})
        else c.tell(mon,old,"",mon.ability==Abilities.DRY_SKIN and 1090 or 1096,name) end
      end
    end
  end
end

-- A function that returns what happens next, or nothing when the turn is
-- over: message as in Effects.lua, user (whose HP was old), other and
-- otherOld for the one that gained them.
function Residual.steps(battle)
  local cart,field=battle.cart,battle.field
  local c={cart=cart,battle=battle,random=battle.random,turn=battle.turns}
  c.speed=battle:_statName("speed")
  function c.say(message) coroutine.yield({message=message}) end
  function c.tell(mon,old,words,id,...)
    coroutine.yield({words=words,message=type(id)=="table" and id
      or {id=id,names={mon.name,...},of=id~=720 and mon or nil},
      user=mon,old=old,other=c.other,otherOld=c.otherOld})
  end
  function c.foes(mon) return battle:mons(battle:isAlly(mon) and 2 or 1) end
  function c.sower(mon)
    local place=mon.volatile.seeded
    if place==true or not place[1] then return c.foes(mon)[1] end
    return battle:monAt(place[1],place[2])
  end
  -- Sorted once: the cartridge last does that before the end of the turn.
  local order=battle:_bySpeed()
  function c.everyone() return order end
  -- A wish and a foretold attack wait for a place. They run out there even if
  -- whoever stood on it has just fallen, and are lost.
  local spots,seen={},{}
  for _,mon in ipairs(order) do
    local side,slot=battle:position(mon)
    seen[side*2+slot]=true spots[#spots+1]={side=side,slot=slot}
  end
  for _,side in ipairs(battle.order) do
    for slot=1,2 do
      if not seen[side*2+slot] then spots[#spots+1]={side=side,slot=slot} end
    end
  end
  return coroutine.wrap(function()
    for _,row in ipairs(conditions) do
      for side=1,2 do
        local state=battle.sides[side].state
        if state[row[1]] and expires(state,row[1]) then
          c.say({id=row[3]+side-1,names=Words.moveName(cart,row[2])})
        end
      end
    end
    for _,place in ipairs(spots) do grant(c,battle,place.side,place.slot) end
    weather(c,battle,order)
    if field.gravity and expires(field,"gravity") then c.say({id=1004}) end
    for _,mon in ipairs(order) do
      if mon.hp>0 then
        c.weather=Field.weather(battle)
        own(c,mon)
      end
    end
    for _,place in ipairs(spots) do Carry.foretold(c,battle,place.side,place.slot) end
    for _,mon in ipairs(order) do
      local count=mon.volatile.perish
      if mon.hp>0 and count then
        local old=mon.hp
        if count==0 then mon.hp,mon.volatile.perish=0,nil else mon.volatile.perish=count-1 end
        c.tell(mon,old,"",439,tostring(count))
      end
    end
    if field.trickRoom and expires(field,"trickRoom") then c.say({id=1076}) end
    for _,row in ipairs(DSHooks.residuals(battle,battle.weather,battle.turns,battle:mons())) do
      local mon=row.mon
      if mon.hp>0 then
        local old=mon.hp
        mon.hp=max(0,old-row.amount)
        coroutine.yield({words=row.message or "",user=mon,old=old})
      end
    end
    for _,mon in ipairs(battle:mons()) do Residual.clear(mon) end
  end)
end

-- The same for one Pokémon outside a battle. opponent gains from Leech Seed.
-- Returns the first message: English words, its number and one more name.
function Residual.run(mon,random,opponent,weather)
  local first
  own({random=random,weather=weather or nil,foes=function() return {opponent} end,
    sower=function() return opponent end,everyone=function() return {mon,opponent} end,
    tell=function(_,_,words,id,...) first=first or {words,type(id)=="table" and id.id or id,...} end},mon)
  Residual.clear(mon)
  if first then return first[1],first[2],first[3] end
end

return Residual
