-- What a held item does in battle. The numbers of the effects are
-- HOLD_EFFECT_* of the cartridge's item data, and Holding.lua knows who holds
-- what. Berries and herbs go by the STEAL_EFFECT_* that Fling and Pluck use.
local Abilities = require("src.core.game4.battle.Abilities")
local Data = require("src.core.game4.battle.Data")
local Holding = require("src.core.game4.battle.Holding")
local Words = require("src.core.game4.battle.Words")
local HeldItems = {hold=Holding.hold}
local floor, max, min = math.floor, math.max, math.min
-- Ailments needs Damage, which needs this.
local function ailments() return require("src.core.game4.battle.Ailments") end

local function part(amount,divisor) return max(1,floor(amount/divisor)) end

-- "{mon} ... {item}", and whatever else follows.
local function tell(a,number,mon,id,...)
  a.say("",{id=number,of=mon,names={mon.name,Holding.name(a.opts.cart,id),...}},mon)
end

-- ------- damage. Damage.lua asks these in the order of CalcMoveDamage.

-- Type-boosting hold effects (HOLD_EFFECT_STRENGTHEN_*), e.g. Miracle Seed
-- (74), Poison Barb (80), Charcoal (84), SilverPowder (57), and the plates.
local strengthens = {
  [57]=6,[68]=8,[72]=4,[73]=5,[74]=12,[75]=17,[76]=1,[77]=13,[78]=11,
  [79]=2,[80]=3,[81]=15,[82]=7,[83]=14,[84]=10,[85]=16,[86]=0,
}
for i,kind in ipairs(Holding.plates) do strengthens[125+i]=kind end
-- The orbs of Giratina, Dialga and Palkia: the species and its two types.
local orbs={[2]={487,7,16},[3]={483,16,8},[4]={484,16,11}}
local LIGHT_BALL, PIKACHU = 71, 25

function HeldItems.power(a,power)
  local user,held,kind=a.user,Holding.held(a.user),a.kind
  if not held then return power end
  local effect,orb=held.effect,orbs[held.effect]
  if strengthens[effect]==kind
      or orb and user.species==orb[1] and (kind==orb[2] or kind==orb[3])
      or effect==94 and a.move.category==0 or effect==95 and a.move.category==1 then -- Muscle Band, Wise Glasses
    return floor(power*(100+held.amount)/100)
  end
  return effect==LIGHT_BALL and user.species==PIKACHU and power*2 or power
end

-- Soul Dew, which doesn't work in the Battle Frontier.
local latis={[380]=true,[381]=true}
local function dewy(a,mon,effect) return effect==60 and latis[mon.species] and not (a.battle and a.battle.frontier) end
local CLAMPERL, DITTO = 366, 132
function HeldItems.attack(a,value)
  local held,species=Holding.held(a.user),a.user.species
  if not held then return value end
  local effect=held.effect
  if a.special then
    if effect==125 or dewy(a,a.user,effect) then return floor(value*15/10) end -- Choice Specs
    return effect==61 and species==CLAMPERL and value*2 or value -- DeepSeaTooth
  end
  if effect==55 then return floor(value*15/10) end -- Choice Band
  return effect==91 and (species==104 or species==105) and value*2 or value -- Thick Club
end
function HeldItems.defense(a,value)
  local held,species=Holding.held(a.target),a.target.species
  if not held then return value end
  local effect=held.effect
  if not a.special then return effect==90 and species==DITTO and value*2 or value end -- Metal Powder
  if dewy(a,a.target,effect) then return floor(value*15/10) end
  return effect==62 and species==CLAMPERL and value*2 or value -- DeepSeaScale
end

-- Life Orb and Metronome come after a critical hit, Expert Belt after the types.
function HeldItems.boosts(a,damage)
  local orb,count=Holding.has(a.user,98),Holding.has(a.user,105) and a.user.volatile.repeats
  if orb then damage=floor(damage*(100+orb)/100) end
  return count and floor(damage*(10+count.turns)/10) or damage
end
function HeldItems.settles(a,damage)
  local belt=a.multiple>1 and Holding.has(a.user,96)
  return belt and floor(damage*(100+belt)/100) or damage
end

-- Metronome counts how often in a row its holder uses the same move. One that
-- goes on by itself doesn't count, nor does one that fails.
function HeldItems.count(mon,move,goesOn)
  local volatile=mon.volatile
  if not Holding.has(mon,105) then volatile.repeats=nil return end
  if goesOn then return end
  local repeats=volatile.repeats
  if repeats and repeats.move==move.id then repeats.turns=min(10,repeats.turns+1)
  else volatile.repeats={move=move.id,turns=0} end
end
function HeldItems.uncount(mon,move)
  local repeats=mon.volatile.repeats
  if repeats and repeats.move==move.id and repeats.turns>0 and not mon.volatile.rolling then
    repeats.turns=repeats.turns-1
  end
end

-- Stages of critical hits: Scope Lens, Razor Claw, Lucky Punch and Stick.
function HeldItems.critical(mon)
  local held=Holding.held(mon)
  local effect=held and held.effect
  return effect==67 and 1 or effect==89 and mon.species==113 and 2 or effect==92 and mon.species==83 and 2 or 0
end

-- The rest of BattleSystem_CheckMoveHit, after Abilities.chance.
function HeldItems.aim(a,value)
  local user,target=a.user,a.target
  local powder,wide,zoom=Holding.has(target,48),Holding.has(user,93),Holding.has(user,104)
  if powder then value=floor(value*(100-powder)/100) end
  if wide then value=floor(value*(100+wide)/100) end
  -- Zoom Lens helps against someone who has had their turn.
  if zoom and a.battle and not target.volatile.pending then value=floor(value*(100+zoom)/100) end
  if user.volatile.focused then -- Micle Berry, once
    user.volatile.focused=nil
    value=floor(value*120/100)
  end
  local field=target.side and target.side.field
  if field and (field.gravity or 0)>0 then value=floor(value*10/6) end
  return value
end

-- Berries that halve a super effective attack, from Occa (19) to Babiri, and
-- Chilan for any Normal one.
local soothes={[19]=10,[20]=11,[21]=13,[22]=12,[23]=15,[24]=1,[25]=3,[26]=4,[27]=2,[28]=14,[29]=6,[30]=5,[31]=7,
  [32]=16,[33]=17,[34]=8,[35]=0}
function HeldItems.soothes(a,damage)
  local target=a.target
  local held=Holding.held(target)
  if not held or soothes[held.effect]~=a.move.type or a.move.type~=0 and a.multiple<=1
      or not a.move.key or a.effect and a.effect.damage then return damage end
  a.say("",{id=1131,names={Holding.name(a.opts.cart,held.id),a.move.name}},target)
  Holding.spend(a.opts.cart,a.battle,target)
  return part(damage,2)
end

-- Focus Band by chance, Focus Sash with full HP. Every hit asks, whether it
-- would knock the target out or not, and from then on the target keeps its
-- last HP for the rest of the move (BattleControllerPlayer_HpCalc).
function HeldItems.clings(a)
  local target=a.target
  local band=Holding.has(target,65)
  if band and a.random(100)<=band or Holding.has(target,103) and target.hp==target.maxHp then
    a.clinging=target.holds.id
  end
  return a.clinging
end
function HeldItems.clung(a)
  local id=a.clung
  a.clung=nil
  if not id then return end
  local sash=Holding.has(a.target,103)
  tell(a,912,a.target,id)
  if sash then Holding.spend(a.opts.cart,a.battle,a.target) end
end

-- The same when mon is about to hurt itself in confusion (CheckHoldOnWith1HP).
-- Returns what it loses and, if the item made a difference, a line about it.
function HeldItems.holdsOn(mon,loss,random,battle)
  local line
  local a={target=mon,random=random,battle=battle,opts={cart=battle and battle.cart},say=function(...) line={...} end}
  local id=HeldItems.clings(a)
  if not id or loss<mon.hp then return loss end
  a.clung=id
  HeldItems.clung(a)
  return mon.hp-1,line
end

-- ------- what an item does to whoever eats it or gets it thrown at them

local cures={[1]={"paralyze",875},[2]={"sleep",887},[3]={"poison",878},[4]={"burn",881},[5]={"freeze",884}}
local raises={[16]="attack",[17]="defense",[18]="speed",[19]="specialAttack",[20]="specialDefense"}
local hurts={[27]="paralyze",[28]="poison",[29]="toxic",[30]="burn"}
local order={"attack","defense","speed","specialAttack","specialDefense"}
-- Which flavour a nature dislikes: attack spicy, Defense sour, Speed sweet,
-- Sp. Atk dry, Sp. Def bitter (sFlavorPreferencesByNature).
local flavours={[0]=11,15,13,12,14}
local function dislikes(mon,flavour)
  local nature=(mon.pid or 0)%25
  local up,down=floor(nature/5),nature%5
  return up~=down and flavours[down]==flavour
end

local function ill(mon,kind) return mon.status==kind or kind=="poison" and mon.status=="toxic" end

-- kind is a STEAL_EFFECT_*. how is "thrown" for what Fling hits mon with,
-- which also "restores" full HP and can do harm, "held" for what mon used by
-- itself, and nil for what it plucked. Returns whether it did anything.
function HeldItems.feel(a,mon,id,kind,amount,how)
  local cart,volatile=a.opts.cart,mon.volatile
  local thrown=how=="thrown"
  local said=false
  local function told(number,...) said=true tell(a,number,mon,id,...) end
  local function heal(points)
    if mon.hp>=mon.maxHp and not thrown then return false end
    mon.hp=min(mon.maxHp,mon.hp+max(1,floor(points)))
    told(899)
    return true
  end
  local confused=(volatile.confused or 0)>0
  if cures[kind] then
    if ill(mon,cures[kind][1]) then ailments().cure(mon) told(cures[kind][2]) end
  elseif kind==6 then
    local best,most
    for _,mv in ipairs(mon.moves) do
      local missing=(mv.maxPP or 0)-(mon.pp[mv.key] or 0)
      -- Its own holder eats it for the first move that has nothing left.
      if how=="held" then
        if not best and mv.key and (mon.pp[mv.key] or 0)<=0 then best=mv end
      elseif missing>(most or 0) then best,most=mv,missing end
    end
    if best then
      mon.pp[best.key]=min(best.maxPP,mon.pp[best.key]+amount)
      told(902,best.name)
    end
  elseif kind==7 then heal(amount)
  elseif kind==8 then
    if confused then volatile.confused=nil told(890) end
  elseif kind==9 then
    if mon.status and confused then
      ailments().cure(mon)
      volatile.confused=nil
      told(896)
    elseif confused then volatile.confused=nil told(890)
    else
      for _,row in ipairs(cures) do
        if ill(mon,row[1]) then ailments().cure(mon) told(row[2]) break end
      end
    end
  elseif kind==10 then heal(mon.maxHp*amount/100)
  elseif kind>=11 and kind<=15 then
    if heal(mon.maxHp/max(1,amount)) and dislikes(mon,kind) then
      a.say("",{id=594,of=mon,names={Holding.name(cart,id),mon.name,cart and Data.message(cart,639,kind-11) or ""}},mon)
      if not ailments().steady(mon,nil,"self") and (mon.side and mon.side.state.safeguard or 0)<=0 then
        volatile.confused=a.random(4)+1
        a.say("",156,mon)
      end
    end
  elseif raises[kind] then
    local stat=raises[kind]
    if (mon.stages[stat] or 0)<6 then
      mon.stages[stat]=(mon.stages[stat] or 0)+1
      told(756,Data.statName(cart,stat))
    end
  elseif kind==21 then
    if not volatile.focus then volatile.focus=true told(597) end
  elseif kind==22 then
    local open={}
    for _,stat in ipairs(order) do if (mon.stages[stat] or 0)<6 then open[#open+1]=stat end end
    local stat=#open>0 and open[a.random(#open)]
    if stat then
      mon.stages[stat]=min(6,(mon.stages[stat] or 0)+2)
      told(759,Data.statName(cart,stat))
    end
  elseif kind==23 then volatile.focused=true told(1157)
  elseif not how then return false
  elseif kind==24 then
    local low
    for stat,stage in pairs(mon.stages) do if stage<0 then mon.stages[stat],low=0,true end end
    if low then told(905) end
  elseif kind==25 then
    if volatile.infatuated then
      volatile.infatuated=nil
      told(893,Words.condition(cart,"love"))
    end
  elseif not thrown or Abilities.of(mon,a.user)==Abilities.SHIELD_DUST then return false
  elseif kind==26 then
    if Abilities.of(mon,a.user)~=Abilities.INNER_FOCUS then volatile.flinch=true end
  elseif hurts[kind] then a.say(ailments().give(a,hurts[kind])) end
  return said
end

-- Which of those a held item brings about, by HOLD_EFFECT_*.
local kinds={[1]=7,[5]=1,[6]=2,[7]=3,[8]=4,[9]=5,[10]=6,[11]=8,[12]=9,[13]=10,[14]=11,[15]=12,[16]=13,[17]=14,
  [18]=15,[36]=16,[37]=17,[38]=18,[39]=19,[40]=20,[41]=21,[42]=22,[44]=23,[49]=24,[54]=25}

-- Below a fourth of its HP, or below half for a glutton.
function HeldItems.pinched(mon,amount)
  if Abilities.of(mon)==Abilities.GLUTTONY then amount=floor(amount/2) end
  return mon.hp<=floor(mon.maxHp/max(1,amount))
end

-- mon looks at what it holds and uses it up if there is a reason to
-- (TryUseHeldItem). a is an attack, or has as much of one as this needs:
-- opts.cart, battle, random and say. Returns whether it did.
function HeldItems.look(a,mon)
  if mon.hp<=0 then return false end
  local held=Holding.held(mon)
  local kind=held and kinds[held.effect]
  if not kind then return false end
  if kind==7 or kind>=10 and kind<=15 then
    if mon.hp>floor(mon.maxHp/2) then return false end
  elseif kind>=16 and kind<=23 and not HeldItems.pinched(mon,held.amount) then return false end
  if not HeldItems.feel(a,mon,held.id,kind,held.amount,"held") then return false end
  Holding.spend(a.opts.cart,a.battle,mon)
  return true
end

-- After every action, everyone looks. Returns what to say, and who each
-- message is about.
function HeldItems.check(battle)
  local messages,mons={},{}
  local a={battle=battle,random=battle.random,opts={cart=battle.cart}}
  function a.say(words,id,mon,value)
    messages[#messages+1]=battle:_line(id,words,mon,value)
    mons[#mons+1]=mon
  end
  local before=#messages
  for _,mon in ipairs(battle:mons()) do HeldItems.look(a,mon) end
  if #messages>before then
    battle:_save()
    if battle.audio then battle.audio:effect("heal") end
  end
  return messages,mons
end

-- ------- after a hit

-- King's Rock and Razor Fang, for the moves that say they go with them.
function HeldItems.struck(a)
  local target,chance=a.target,Holding.has(a.user,56)
  if chance and a.damage>0 and target.hp>0 and not target.volatile.shielded and floor((a.move.flags or 0)/32)%2==1
      and a.random(100)<=chance and Abilities.of(target,a.user)~=Abilities.INNER_FOCUS then
    target.volatile.flinch=true
  end
end

-- What the target holds against whoever hit it (CheckItemEffectOnHit).
local function answers(a)
  local user,target,battle,cart=a.user,a.target,a.battle,a.opts.cart
  local held=Holding.held(target)
  if not held or user==target or a.damage<=0 or target.volatile.shielded or target.volatile.substitute then return end
  local effect=held.effect
  if effect==116 then -- Sticky Barb changes hands
    if user.hp>0 and a.move.contact and a.move.effect~=188
        and not Holding.of(battle,user) and not Holding.knocked(battle,user) then
      Holding.take(cart,battle,target)
      Holding.give(cart,battle,user,held.id)
    end
  elseif effect==46 and a.move.category==0 or effect==47 and a.move.category==1 then
    if user.hp<=0 or Abilities.of(user)==Abilities.MAGIC_GUARD then return end
    user.hp=max(0,user.hp-part(user.maxHp,held.amount))
    a.say("",{id=1160,of={user,target},names={user.name,target.name,Holding.name(cart,held.id)}},target)
    Holding.spend(cart,battle,target)
  elseif effect==43 and a.multiple>1 and target.hp>0 and target.hp<target.maxHp then -- Enigma Berry
    target.hp=min(target.maxHp,target.hp+part(target.maxHp,held.amount))
    tell(a,899,target,held.id)
    Holding.spend(cart,battle,target)
  end
end

-- Destiny Knot. a.charmed has who fell in love and with whom.
local function ties(a)
  local pair=a.charmed
  a.charmed=nil
  if not pair or not Holding.has(pair[1],108) then return end
  local mon,other,cart=pair[1],pair[2],a.opts.cart
  if other.hp<=0 or other.volatile.infatuated then return end
  local id=mon.holds.id
  if Abilities.prevents(other,"love") then
    a.say("",{id=1147,of=other,names={other.name,Words.abilityName(cart,other.ability),Holding.name(cart,id)}},other)
  elseif ailments().opposite(mon,other) then
    other.volatile.infatuated=mon
    a.say("",{id=1150,of={mon,other},names={mon.name,Holding.name(cart,id),other.name}},mon)
  end
end

-- All of it, once the move itself has had its say (AfterMoveEffects). hit is
-- whether it was an attack that landed.
function HeldItems.after(a,hit)
  if a.user.volatile.pivoting then return hit and HeldItems.depart(a) end
  if a.opts.switching then return answers(a) end
  a.say(Abilities.echo(a))
  ties(a)
  HeldItems.look(a,a.user)
  if a.target~=a.user then
    HeldItems.look(a,a.target)
    if hit then answers(a) end
  end
end

-- U-turn sees to one item on the way out, the last of these that would do
-- something (CheckItemEffectOnUTurn).
function HeldItems.depart(a)
  local user,target=a.user,a.target
  local held,mine=Holding.held(target),Holding.held(user)
  local effect=held and held.effect
  local hit=not target.volatile.shielded and a.damage>0
  if hit and (effect==116 and not Holding.of(a.battle,user) and not Holding.knocked(a.battle,user)
      or effect==46 and Abilities.of(user)~=Abilities.MAGIC_GUARD) then return answers(a) end
  local tally=user.volatile.tally
  if mine and tally and tally.landed then HeldItems.finish(a,tally.dealt) end
end

-- When the last target has been dealt with: Shell Bell, and what Life Orb
-- costs. dealt is the damage of the whole move.
function HeldItems.finish(a,dealt)
  local user=a.user
  if user.hp<=0 or a.move.category==2 then return end
  local bell=Holding.has(user,88)
  if bell and dealt>0 and user.hp<user.maxHp and user~=a.target then
    user.hp=min(user.maxHp,user.hp+part(dealt,bell))
    tell(a,908,user,user.holds.id)
  end
  if Holding.has(user,98) and Abilities.of(user)~=Abilities.MAGIC_GUARD then
    user.hp=max(0,user.hp-part(user.maxHp,10))
  end
end

return HeldItems
