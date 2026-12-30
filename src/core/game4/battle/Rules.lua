-- One Pokémon using one move on another, and the way to everything the rest
-- of the game asks about battles. The parts have their own files: Data (the
-- cartridge), Stats, Types, Abilities, Ailments, HeldItems, Damage, Effects,
-- Residual (end of turn), Choice (which move) and Obedience.
local AI = require("src.core.game4.battle.AI")
local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Carry = require("src.core.game4.battle.Carry")
local Choice = require("src.core.game4.battle.Choice")
local Damage = require("src.core.game4.battle.Damage")
local Data = require("src.core.game4.battle.Data")
local Effects = require("src.core.game4.battle.Effects")
local Field = require("src.core.game4.battle.Field")
local HeldItems = require("src.core.game4.battle.HeldItems")
local Holding = require("src.core.game4.battle.Holding")
local Moves = require("src.core.game4.battle.Moves")
local Obedience = require("src.core.game4.battle.Obedience")
local Residual = require("src.core.game4.battle.Residual")
local Stats = require("src.core.game4.battle.Stats")
local Types = require("src.core.game4.battle.Types")
local Wards = require("src.core.game4.battle.Wards")
local Words = require("src.core.game4.battle.Words")
local DSHooks = require("src.mods.DSHooks")
local ModBattle = require("src.mods.gen4.Battle")
local DSStatus = require("src.mods.DSStatus")
local floor, max, min = math.floor, math.max, math.min

local Rules = {
  message=Data.message,name=Data.name,statName=Data.statName,learnset=Data.learnset,learn=Data.learn,
  move=Data.move,mon=Data.mon,hold=HeldItems.hold,stat=Stats.stat,turnSpeed=Stats.turnSpeed,
  boost=Stats.boost,multiplier=Types.multiplier,grounded=Field.grounded,weather=Abilities.weather,
  magnitude=Damage.magnitude,metronomeMove=Moves.metronome,moveBlocked=Choice.blocked,
  available=Choice.available,enemy=Choice.move,isPlayerOT=Obedience.owns,
  obedienceLevel=Obedience.level,disobey=Obedience.refuse,residual=Residual.run,
}

-- Whether mon can't leave, and the opponent whose ability is the reason. flee
-- is for running away, which Run Away and a Smoke Ball always allow. A Shed
-- Shell lets its holder change places.
function Rules.trappedBy(mon,foes,flee)
  local ability=Abilities.of(mon)
  if flee and (ability==Abilities.RUN_AWAY or Holding.has(mon,63))
      or not flee and Holding.has(mon,123) then return false end
  for _,foe in ipairs(foes and (foes.hp and {foes} or foes) or {}) do
    local theirs=foe.hp>0 and Abilities.of(foe)
    if theirs==Abilities.SHADOW_TAG and ability~=Abilities.SHADOW_TAG
        or theirs==Abilities.ARENA_TRAP and Field.grounded(mon)
        or theirs==Abilities.MAGNET_PULL and Types.is(mon,8) then return true,foe end
  end
  return mon.volatile.trapped~=nil or mon.volatile.wrap~=nil or mon.volatile.rooted~=nil
end

-- What a lost battle costs (CalcMoneyLoss): the highest level times four, times
-- the factor for the number of Badges.
local penalty={[0]=2,4,6,9,12,16,20,25,30}
function Rules.fine(p)
  local level=1
  for _,record in ipairs(p.party or {}) do
    if not record.egg then level=max(level,record.level) end
  end
  return min(p.money or 0,level*4*penalty[min(8,p.badges or 0)])
end

-- What keeps the user from moving this turn, in the order of the original
-- (BattleControllerPlayer_CheckAttackerStatus). lines collects what is said
-- about one that goes on, like the ones of Rules.attack. It is for the move
-- as well: name is what else the message has to say.
local function stopped(user,random,move,lines,battle)
  local volatile,effect=user.volatile,Effects.of(move)
  local function say(...) lines[#lines+1]={...} end
  local function bound(early)
    local can,texts=DSStatus.beforeMove(battle,user,early)
    local last=not can and (table.remove(texts) or "")
    for _,text in ipairs(texts or {}) do say(text,{text=text},user) end
    return last
  end
  if user.status=="sleep" and Carry.noise(user) then
    Ailments.cure(user)
    say("The uproar woke up "..user.name.."!",305,user)
  end
  if user.status=="sleep" then
    user.sleep=(user.sleep or 1)-(Abilities.of(user)==Abilities.EARLY_BIRD and 2 or 1)
    if user.sleep>=0 then
      if not (effect and effect.asleep) then return " is fast asleep.",299 end
    else
      user.sleep,user.status,volatile.nightmare=nil,nil,nil
      say(user.name.." woke up!",302,user)
    end
  end
  if user.status=="freeze" then
    if random(5)==1 then
      user.status=nil
      say(user.name.." thawed out!",114,user)
    elseif not (effect and effect.thaws) then return " is frozen.",111 end
  end
  local why=bound(true)
  if why then return why,{text=why} end
  if Abilities.loafs(user,battle) then return " is loafing around!",832 end
  if Carry.recharges(user) then return " must recharge!",360 end
  if volatile.flinch then
    volatile.flinch=nil
    -- Entry.lua says so after this message.
    if Abilities.of(user)==Abilities.STEADFAST and Stats.boost(user,"speed",1) then volatile.steadied=true end
    return " flinched.",181
  end
  local prevented=Choice.prevented(user,move)
  if prevented then return " can't use "..move.name..".",prevented,move.name end
  if (volatile.confused or 0)>0 then
    volatile.confused=volatile.confused-1
    if volatile.confused==0 then
      volatile.confused=nil
      say(user.name.." snapped out of confusion!",153,user)
    else
      say(user.name.." is confused!",150,user)
      if random(2)==1 then
        local hurt=Damage.own(user,battle,battle and Field.weather(battle))
        local loss,hung=HeldItems.holdsOn(user,max(1,floor(hurt*(84+random(16))/100)),random,battle)
        user.hp=max(0,user.hp-loss)
        return " hurt itself in confusion.",797,nil,hung
      end
    end
  end
  if user.status=="paralyze" and Abilities.of(user)~=Abilities.MAGIC_GUARD and random(4)==1 then
    return " is paralyzed.",130
  end
  local love=volatile.infatuated
  if love and love.hp<=0 then volatile.infatuated=nil
  elseif love then
    say(user.name.." is in love with "..love.name.."!",Words.pair(165,user,love),user)
    if random(2)==1 then return " is immobilized by love.",172 end
  end
  why=bound(false)
  if why then return why,{text=why} end
  if user.status=="freeze" then
    user.status=nil
    say(user.name.." was defrosted!",{id=117,names={user.name,move.name},of=user},user)
  end
end

-- Looks at a user before its move is carried out. Returns why it stops, and
-- maybe a line that comes after that.
function Rules.statusCheck(user,random,move,lines,battle)
  local why,reason,name,rest=stopped(user,random,move,lines or {},battle)
  if not why then return nil end
  Carry.stop(user)
  return type(reason)=="table" and why or user.name..why,reason,name,rest
end

-- The attack didn't land. miss is what that does to the user.
local function failed(a,...)
  a.failed=true
  Carry.stop(a.user)
  a.say(...)
  if a.effect and a.effect.miss then a.effect.miss(a) end
end

-- Whether the accuracy roll fails. Triple Kick makes it for every kick.
local function misses(a)
  if Carry.hides(a) and not Abilities.certain(a) then return true end
  local accuracy=a.move.accuracy
  if a.effect and a.effect.accuracy then
    local words,id,mon,value
    accuracy,words,id,mon,value=a.effect.accuracy(a,accuracy)
    if not accuracy then a.say(words,id,mon,value) return true,true end
  end
  local own=a.move.accuracy
  return not DSHooks.accuracy(a.battle,a.user,a.target,a.move,function(move)
    local value=move.accuracy~=own and move.accuracy or accuracy
    return value<=0 or Abilities.certain(a) or a.random(100)<=HeldItems.aim(a,Abilities.chance(a,value))
  end)
end

-- Shown once, after the first message about a single hit and after the last
-- of several.
local function effectiveness(a)
  if a.endured then a.say(a.target.name.." endured the hit!",445,a.target) a.endured=nil end
  if a.clung then HeldItems.clung(a) end
  if a.effect and a.effect.silent then return end
  if a.multiple>1 then a.say("Super effective!",780) elseif a.multiple<1 then a.say("Not very effective.",779) end
end

-- The extra effect. Shield Dust only keeps off what is aimed at its owner.
local function secondary(a)
  local effect,chance=a.effect,a.move.chance or 0
  if not effect or not (effect.after or effect.own) then return end
  local reaches=a.target.hp>0 and not Wards.covers(a.target) and (chance<=0 or Abilities.of(a.target,a.user)~=Abilities.SHIELD_DUST)
  if not effect.own and not reaches then return end
  if chance>0 and not a.comesUp() then return end
  if effect.own and a.user.hp>0 then a.say(effect.own(a)) end
  if effect.after and reaches then a.say(effect.after(a)) end
end

-- After a status move come Synchronize and what everyone holds, behind what
-- the move itself has said.
local function follow(a,words,id,mon,value)
  local calls=type(id)=="string" or type(id)=="table" and (id.calls or id.again or id.instead)
  if a.move.category~=2 or a.failed or calls then return words,id,mon,value end
  local before,at=#a.lines,a.now()
  HeldItems.after(a)
  if #a.lines==before or not words then return words,id,mon,value end
  local lines=type(id)=="table" and id.lines or {{words,id,mon,value}}
  for i,line in ipairs(lines) do
    line.at=at
    table.insert(a.lines,before+i,line)
  end
end

local function lent(a,move)
  local own=a.move
  if move==own then return Damage.roll(a),a.critical,a.multiple end
  if move.power~=own.power then a.power=max(0,floor(a.power*move.power/max(1,own.power))) end
  if move.category~=own.category then
    a.special=move.category==1
    Damage.basis(a)
  end
  if move.type~=own.type then a.kind,a.multiple=move.type,Types.multiplier(move.type,a.target,a.user) end
  a.move=move
  local damage=Damage.roll(a)
  a.move=own
  return damage,a.critical,a.multiple
end

-- One hit and everything that follows from it, in the order the messages
-- come (battle_controller_player.c: AfterDamage). several is whether the move
-- has more hits than one. Returns false if it could not hit after all.
local function hit(a,several,last)
  local user,target,move,effect=a.user,a.target,a.move,a.effect
  local ready,words,id,mon,value=Damage.ready(a)
  if not ready then a.say(words,id,mon,value) return false end
  local damage
  damage,a.critical,a.multiple=DSHooks.damage(a.battle,user,target,move,function(m) return lent(a,m) end)
  local lost=Wards.take(a,damage)
  target.hp=target.hp-lost
  DSHooks.damageDealt(a.battle,user,target,move,lost,a.critical,a.multiple)
  a.dealt[#a.dealt+1]=lost
  if lost>0 then target.volatile.hurt=true end
  local tally=user.volatile.tally
  if tally then
    tally.dealt=tally.dealt+a.damage
    if not target.volatile.shielded then tally.landed=true end
  end
  if lost>0 then a.landed=true end
  Carry.struck(a,lost)
  if a.size then a.say("",448,nil,a.size) a.size=nil end
  if a.critical then
    a.say("",774)
    if target.hp>0 and Abilities.of(target)==Abilities.ANGER_POINT and target.stages.attack~=6 then
      target.stages.attack=6
      a.say("",1093,target,"attack")
    end
  end
  if not several then effectiveness(a) end
  if not move.key then -- Struggle
    user.hp=max(0,user.hp-max(1,floor(user.maxHp/4)))
    a.say(user.name.." is hit with recoil!",279,user)
  elseif effect and effect.hit then
    a.say(effect.hit(a))
    if a.line then a.say(a.line[1],a.line[2],a.line[3]) a.line=nil end
  end
  secondary(a)
  if effect and effect.landed and lost>0 and target.hp>0 then effect.landed(a) end
  if lost>0 and target.hp>0 and target.volatile.rage and Stats.boost(target,"attack",1) then a.say("",363,target) end
  if not Wards.covers(target) then a.say(Abilities.touched(a)) end
  if several and (last or target.hp<=0 or user.hp<=0) then effectiveness(a) end
  HeldItems.struck(a)
  HeldItems.after(a,true)
  return true
end

-- Whether the attack can't do anything to its target, and why. That is said
-- of one that missed, too (subscript_0007).
local function unhurt(a)
  local user,target=a.user,a.target
  a.multiple=Types.multiplier(a.move.type,target,user)
  if a.multiple==0 then
    Carry.stop(user)
    local words,id,mon=Abilities.untouched(a)
    failed(a,words or "No effect.",id or 27,mon or target)
    return true
  end
  local words,id,mon=Abilities.guarded(a)
  if words then failed(a,words,id,mon) return true end
end

-- The attack landed. A move that hits several times goes on until someone
-- faints or its user falls asleep.
local function strike(a)
  local user,target,effect=a.user,a.target,a.effect
  if effect and effect.reaches then effect.reaches(a) end
  if unhurt(a) then return end
  local words,id,mon=Abilities.takes(a)
  if words then return words,id,mon end
  local hits,landed=effect and effect.hits and effect.hits(a),0
  for i=1,hits or 1 do
    a.strike=i
    if i>1 and effect.aims and misses(a) then effectiveness(a) break end
    if not hit(a,hits~=nil,i==hits) then return end
    landed=i
    if target.hp<=0 or user.hp<=0 or user.status=="sleep" then break end
  end
  if hits and not effect.quiet then a.say("",46,nil,landed) end
  if a.move.type==10 and a.landed and target.hp>0 and target.status=="freeze" then
    target.status=nil
    a.say(target.name.." thawed out!",114,target)
  end
end

local function carryOut(a)
  local user,target,move,effect=a.user,a.target,a.move,a.effect
  if effect and effect.before then
    local words,id,mon,value=effect.before(a)
    if words then return words,id,mon,value end
    move=a.move
  end
  if move.key and move.type>0 and Abilities.of(user)==Abilities.NORMALIZE then
    move=setmetatable({type=0},{__index=move})
    a.move=move
  end
  local rod=a.battle and Abilities.draws(a.battle,user,target,move)
  if rod then
    a.say(rod.name.." took the attack!",Words.ability(a.opts.cart,724,rod),rod)
    target,a.target,a.opts.drawn=rod,rod,rod
    a.opts.shown={user=user,target=rod,from=#a.lines}
  end
  -- Pursuit gets whoever is leaving, without fail.
  if a.opts.switching then return strike(a) end
  -- Soundproof is told before anything else that keeps the move off.
  if target~=user and Abilities.deaf(target,move,user) then
    return failed(a,"Blocked by Soundproof.",689,target,move.name)
  end
  if target~=user and target.volatile.protected and move.protectable and not (effect and effect.lifts) then
    return failed(a,target.name.." protected itself!",15,target)
  end
  if effect and effect.fails and effect.fails(a) then return failed(a,"Failed.",796) end
  local missed,refused=misses(a)
  if refused then return end
  if missed then
    a.unseen=true
    if effect and effect.missed then return failed(a,effect.missed(a)) end
    if move.category~=2 and target~=user and not Carry.hides(a) and unhurt(a) then return end
    -- Moves aimed at several name the one that got away.
    if move.target==4 or move.target==8 then return failed(a,"Missed!",{id=12,lines={{"",24,target}}},target) end
    return failed(a,"Missed!",12,user)
  end
  if move.category~=2 then return strike(a) end
  local words,id,mon=Abilities.takes(a)
  if words then return words,id,mon end
  if effect and effect.status then return effect.status(a) end
  return "Nothing happened.",795
end

-- Once the last target has been dealt with. Someone else may have used the
-- move by then. A battle counts out the fallen first (Upkeep:_settleUp).
-- Hitting nothing but substitutes is not enough.
local function finish(a,...)
  local tally=a.user.volatile.tally
  if tally and not a.opts.more then
    a.user.volatile.tally=nil
    if tally.landed and not a.user.volatile.pivoting then
      if a.battle then a.battle.toll={user=a.user,target=a.target,move=a.move,dealt=tally.dealt}
      else HeldItems.finish(a,tally.dealt) end
    end
  end
  return ...
end
-- The same when the last target was gone before its turn came.
function Rules.close(battle,user,target,move)
  finish({battle=battle,user=user,target=target,move=move,opts={}})
end

-- Whose arrow the battle draws for a stat that moved.
local arrows={[750]=true,[753]=true,[762]=true,[765]=true}
-- Turns what was said into what Rules.attack returns.
local function outcome(a,...)
  local lines=a.lines
  if #lines==0 then return ... end
  a.say(...)
  local words,id,about={},nil,nil
  -- What Magic Coat, Snatch and Bide say first doesn't decide.
  local from=a.opts.shown and a.opts.shown.from or a.instead and 1 or 0
  for i,line in ipairs(lines) do
    words[#words+1]=line[1]~="" and line[1] or nil
    local number=line[2]
    if type(number)=="table" then number=number.id end
    if i==from+1 then id=number end
    -- The arrow is drawn on whoever's stats moved.
    if arrows[number] and not about and i>from then id,about=number,line[3] end
  end
  local first=lines[1]
  local variant=a.broke and 1 or nil -- Brick Break through a screen
  local own=about and about~=(id<760 and a.user or a.target)
  -- Sticky Hold after an attack doesn't make it one that did nothing.
  local late=id==714 and #a.dealt>0
  if late then id=nil end
  if #lines==1 and not own and not variant and not a.instead and not late then
    return first[1],first[2],first[3],first[4]
  end
  return table.concat(words," "),
    {id=id,lines=lines,dealt=a.dealt,about=about,variant=variant,instead=a.instead},first[3],first[4]
end

-- weather can also be a table of options with it: cart, battle, trainer (the
-- opponent has one), partner, spread, switching, skipStatus, alreadySpent,
-- dampMon, deferSelfKO, magnitudePower, spreadFollowup (not the first target),
-- more (nor the last) and onUse. Pay Day adds payDay to it, drawn is who drew
-- the move away with Lightningrod,
-- shown is who really used the move, on whom and as what if that changed, and
-- said and dealt are lines and dealt as below, however many there are.
-- Returns English words, the message number, who it is about and a value. The
-- number is false when the move was not used at all, and the reason follows.
-- When there was more than one message it is {id=,lines=,dealt=}: lines has
-- those four for each message, id is the one that decides about the picture
-- (nil for none in particular) and dealt is the damage of each hit. Effects.lua
-- has what else it can say.
function Rules.attack(user,target,m,random,weather)
  local opts=type(weather)=="table" and weather or {weather=weather}
  local volatile=user.volatile
  local a={user=user,target=target,move=m,random=random,opts=opts,battle=opts.battle,
    effect=Effects.of(m) or ModBattle.effect(opts.battle,m),weather=Abilities.weather(opts.weather,user,target),lines={},dealt={}}
  -- at is how far the attack had come by then, for the screen (see Pages.lua).
  function a.now()
    local at={hits=#a.dealt,seen={}}
    -- Magic Coat and Snatch bring in others along the way.
    for _,mon in ipairs({user,target,a.user,a.target}) do at.seen[mon]={hp=mon.hp,status=Ailments.shown(mon)} end
    return at
  end
  function a.say(...)
    if (...) then
      local line={...}
      line.at=a.now()
      a.lines[#a.lines+1]=line
    end
  end
  opts.said,opts.dealt=a.lines,a.dealt
  function a.misses() return misses(a) end
  -- Rolls the chance in the move's record, which Serene Grace doubles.
  function a.comesUp()
    return random(100)<=m.chance*(Abilities.of(user)==Abilities.SERENE_GRACE and 2 or 1)
  end
  if m.effect~=81 then volatile.rage=nil end
  if not (a.effect and a.effect.chain) then volatile.protectChain=nil end
  if not (a.effect and a.effect.cuts) then volatile.cuts=nil end
  local rolling=volatile.rolling and volatile.rolling.move==m
  if not opts.skipStatus then
    local why,reason,name=Rules.statusCheck(user,random,m,nil,opts.battle)
    if why then return why,false,reason,name end
  end
  if m.key and not rolling and not opts.alreadySpent then
    if (user.pp[m.key] or 0)<=0 then return m.name.." is out of PP.",false,823 end
    user.pp[m.key]=max(0,user.pp[m.key]-Abilities.cost(opts.battle,user,target,m))
    volatile.lastMove=m.key
    volatile.used=volatile.used or {} -- for Last Resort
    volatile.used[m.key]=true
  end
  if not opts.alreadySpent then HeldItems.count(user,m,rolling) end
  if not opts.spreadFollowup then volatile.tally={dealt=0} end
  -- The move was used even if it misses. Status and PP refusals stop above.
  if opts.onUse then opts.onUse() end
  opts.shown=Carry.divert(a)
  local words,id,mon,value=outcome(a,finish(a,follow(a,carryOut(a))))
  if a.move~=m and not opts.shown then opts.shown={user=user,target=target,move=a.move} end
  if not (type(id)=="table" and id.instead) then
    Carry.used(opts.battle,user,target,m,a.failed or id==796)
    if opts.battle then AI.used(user,target,m,not a.failed) end
  end
  if not opts.alreadySpent then
    if a.failed or id==796 then HeldItems.uncount(user,m) end
    if user.hp>0 then Holding.bind(user,m) end
  end
  return user.name.." used "..m.name.."! "..(words or ""),id,mon,value
end

return Rules
