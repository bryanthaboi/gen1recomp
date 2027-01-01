-- Singles battles. A battle script yields at
-- each message or choice, so an input can never advance two prompts at once.
local DSMenus = require("src.mods.DSMenus")
local Data = require("src.core.game5.battle.Data")
local Sound = require("src.core.game5.battle.Sound")
local Motion = require("src.core.game5.battle.Motion")
local Message = require("src.core.game5.battle.Message")
local Gauge = require("src.core.game5.battle.Gauge")
local Arena = require("src.core.game5.battle.Arena")
local Theme = require("src.core.game5.battle.Theme")
local Timing = require("src.core.game5.battle.Timing")
local MoveScene = require("src.core.game5.battle.MoveScene")
local Capture = require("src.core.game5.battle.Capture")
local Tutorial = require("src.core.game5.battle.Tutorial")
local Rules = require("src.core.game5.battle.Rules")
local Lines = require("src.core.game5.battle.Lines")
local Formation = require("src.core.game5.battle.Formation")
local Rewards = require("src.core.game5.battle.Rewards")
local Balls = require("src.core.game5.battle.Balls")
local Items = require("src.core.game5.battle.Items")
local BattleBag = require("src.core.game5.battle.BattleBag")
local BattleParty=require("src.core.game5.battle.BattleParty")
local Press=require("src.core.game5.battle.Press")
local TrainerAI = require("src.core.game5.battle.TrainerAI")
local Events = require("src.core.game5.BattleEvents")
local Identity = require("src.core.game5.Identity")
local DSHooks = require("src.mods.DSHooks")
local DSMechanics = require("src.mods.DSMechanics")
local ModBattle = require("src.mods.gen5.Battle")
local DSStatus = require("src.mods.DSStatus")
local Random = require("src.core.game5.battle.Random")
local dice = Random.dice
local Battle = {}
Battle.__index = Battle

function Battle.new(cart)
  return setmetatable({cart=cart, data=Data.new(cart)},Battle)
end

function Battle:mon(id,level,iv,form) return self.data:mon(id,level,iv,form) end
function Battle:valid(mon) return self.data:valid(mon) end
function Battle:name(id,form) return self.data:personal(id,form).name end
function Battle:move(id) return self.data:move(id) end
function Battle:rate(area,method,season) return self.data:rate(area,method,season) end

function Battle:progress(mon)
  if mon.level==100 then return 1 end
  local exp=self.data:personal(mon.id,mon.form).exp
  return math.min(1,(mon.exp-exp[mon.level])/(exp[mon.level+1]-exp[mon.level]))
end

function Battle:heal(p)
  for _,mon in ipairs(p.party) do
    if not mon.egg then mon.hp=mon.maxHp end
    mon.status,mon.sleepTurns=nil,nil
    for _,move in ipairs(mon.moves) do move.pp=self.data:pp(move) end
  end
end

function Battle:label(mon)
  if mon.egg then return self.data.text:get(70,650) end
  return mon.nickname or self:name(mon.id,mon.form)
end

-- The battle banks supply complete phrases (including separate own, wild
-- and opponent variants). Word slots are local to the individual message.
function Battle:msg(bank,id,...)
  local slots={...}
  local line=self.data.text:get(bank,id):gsub("{be01:0}\n?",bank==204 and "\f" or ""):gsub("{be%x%x:%d+}","")
  return (line:gsub("{%x+:(%d+)}",function(n) return tostring(assert(slots[tonumber(n)+1])) end))
end

-- Facility rosters name their trainers in bank 11 instead of bank 190.
function Battle:owner(trainer)
  return trainer.name or self:msg(190,trainer.id),self:msg(191,trainer.class)
end

local function wording(b,mon)
  if mon==b.hero or b.used[mon] then return 0 end
  return b.trainer and 2 or 1
end

local function phrase(b,id,mon)
  return b:msg(14,id+wording(b,mon),b:label(mon))
end

-- With more than two on the field the line names whom the move hit.
local function effective(b,strong,hit)
  if b.format==0 then return b:msg(15,strong and 78 or 79) end
  local names={}
  for i,mon in ipairs(hit) do names[i]=b:label(mon) end
  return b:msg(14,(strong and 6 or 15)+3*(#names-1)+wording(b,hit[1]),unpack(names))
end

-- BTLV_GAUGE_UpdateLowHpBgm checks the gauge once its HP animation
-- finishes. Also check on advance if the player skips the animation.
local function siren(b,on)
  if on~=b.lowHp then
    b.lowHp=on
    b.audio:play(on and Theme.lowHp or b.theme.song)
  end
end

local function gaugeMusic(b)
  local e=b.effect
  if not (b.audio and e) or b.kind=="tutorial" or b.foe.hp==0 then return end
  if e.kind~="hit" and e.kind~="heal" and not (e.kind=="enter" and e.target==b.hero) then return end
  local red=b.hero.hp>0 and b.hero.hp*5<=b.hero.maxHp
  DSHooks.alarm(b,red,function(on) siren(b,on) end)
end

-- The announcement prints before the effect starts, which is time zero.
-- A duration of zero waits for a button.
local function playback(b,e)
  if not e then return b.printed+Message.next/60 end
  local kind=e.kind
  if e.target then e.back=e.target==b.hero end
  if e.move then
    e.lead=not e.again and b.printed+Message.action/60 or nil
    e.scene=MoveScene.open(b,e)
    local blink=e.kind=="hit" and Timing.impact(e,b.p.noScene) or 0
    return math.max(Timing.duration(e,b.p.noScene),blink+Gauge.drain(e)/60)
  end
  if kind=="enter" and not e.firstThrow and not e.wild then e.lead=b.printed+(Message.ball+(e.back and Message.own or 0))/60 end
  if kind=="rotate" then e.lead=Message.fade/60 end
  e.wide=b.format==2 or nil
  if kind=="faint" then
    e.lead=b.printed+Message.faint/60
    e.cry=b.audio and b.audio.faintCry and b.audio:faintCry(e.target.id) or nil
  end
  if kind=="menu" then return e.wait/60 end
  if Tutorial[kind] then return Tutorial[kind].duration/60 end
  if kind=="throw" then
    e.lead=b.printed+Message.action/60
    return Capture.duration(e.shakes,e.critical)/60
  end
  if kind=="learn" or kind=="stats" or kind=="caught" then return 0 end
  if kind=="level" then return b.printed+Message.panel/60 end
  local rest=b.printed+Message.next/60
  if kind=="exp" and b.format~=0 then
    if not Gauge.fielded(b,e.target) then return b.printed+(Message.earn-Message.opening)/60 end
    e.lead=b.printed+Message.exp/60
    return (math.ceil((b:progress(e.target)-e.old)*80)+Message.earn-Message.exp-Message.opening)/60
  end
  if kind=="exp" and e.target==b.hero then
    e.lead=not e.again and b.printed+Message.exp/60 or nil
    return Gauge.earn(b,e)/60
  end
  if kind=="status" and e.changed and not b.p.noScene then
    e.lead=Message.settle/60
    return (e.back and 86 or 59)/60
  end
  if kind=="heal" or kind=="drain" then return math.max(rest,Gauge.drain(e)/60) end
  if e.lead and (kind=="faint" or kind=="rotate" or e.targets) then return Motion.duration(e) end
  return math.max(rest,Motion.duration(e) or 0)
end

local hides={enter=true,release=true,challenge=true,menu=true,tutorialFight=true,tutorialBag=true}
local say
function say(b,text,effect)
  -- The change shows first, then its message.
  if effect and effect.kind=="status" and effect.changed and not b.p.noScene and text~="" then
    b.boxed=nil
    say(b,"",effect)
    return say(b,text)
  end
  if b.mode=="bag" or BattleParty.owns(b.mode) then Press.leave(b) end
  b.mode,b.message,b.effect="message",text,effect
  b.opened=b.boxed and 0 or Message.opening
  b.printed=(effect and (effect.again or effect.kind=="stats") and 0
    or b.opened+Message.length(text,b.p.speed))/60
  b.duration=playback(b,effect)
  b.elapsed=-(effect and effect.lead or 0)
  b.closing=effect and (effect.kind=="hit" or effect.kind=="move" or effect.kind=="throw")
    and Message.next+Message.fade-Message.action or Message.fade
  b.struck=effect and effect.kind=="hit"
  b.boxed=not effect or not (effect.lead or effect.again or hides[effect.kind])
  if effect and (effect.kind=="enter" or effect.kind=="release") then
    for _,mon in ipairs(Motion.members(effect)) do
      b.appeared[mon],b.fallen[mon]=b.age-b.elapsed+Motion.release(effect)+Motion.lag(effect,mon),nil
    end
  end
  Sound.start(b)
  coroutine.yield()
  Sound.finish(b)
  gaugeMusic(b)
  b.blown=effect and effect.scene
  if effect and effect.kind=="faint" and effect.target then b.fallen[effect.target]=true end
  b.effect,b.message=nil,nil
end

local function choose(b,mode,count,cursor)
  local wait=b.boxed and Message.menu or b.struck and Message.struck
  if mode=="commands" and wait then say(b,"",{kind="menu",wait=wait}) end
  b.boxed,b.struck=nil,nil
  local before=b.mode
  if before=="commands" and (mode=="bag" or BattleParty.owns(mode)) then Press.enter(b)
  elseif (before=="bag" or BattleParty.owns(before)) and not (mode=="bag" or BattleParty.owns(mode)) then Press.leave(b,true) end
  b.mode,b.count,b.cursor,b.elapsed=mode,count,cursor or 1,0
  if mode=="bag" then BattleBag.open(b) end
  if BattleParty.owns(mode) then BattleParty.open(b,mode) end
  return coroutine.yield()
end

Battle.say,Battle.choose=say,choose
function Battle:notify(mon,id,effect)
  self:say(phrase(self,id,mon),effect)
end

-- Overlay 94 0x02205340. The question stays up over its two answers.
function Battle:ask(question,first,second,cursor)
  self.question,self.offered=question,first[2]==5 or first[2]==6
  self.picks={{label=self:msg(unpack(first))},{label=self:msg(unpack(second))}}
  local answer=choose(self,"ask",2,cursor)
  self.question,self.picks,self.offered=nil,nil,nil
  return answer==1
end

local yes,no={16,8},{16,9}

-- Text file 204 parts its longer lines with a wait for a button.
local function parts(b,id,...)
  local out={}
  for page in (b:msg(204,id,...).."\f"):gmatch("([^\f]*)\f") do out[#out+1]=page end
  return out
end

local function tell(b,id,effect,...)
  local list=parts(b,id,...)
  for i,page in ipairs(list) do if page~="" then say(b,page,i==#list and effect or nil) end end
end

local function wonder(b,id,...)
  local list=parts(b,id,...)
  for i=1,#list-1 do say(b,list[i]) end
  return b:ask(list[#list],yes,no)
end

local function replaceMove(b,mon,move)
  local name=b:label(mon)
  while true do
    if wonder(b,4,name,move.name) then
      b.learning,b.candidate=mon,move
      local slot=choose(b,"learn",4)
      b.learning,b.candidate=nil,nil
      if slot then
        tell(b,5,nil,name,b:move(mon.moves[slot].id).name)
        return slot
      end
    end
    if wonder(b,7,name,move.name) then return tell(b,8,nil,name,move.name) end
  end
end

local learn
function learn(b,mon,id)
  -- A transformed Pokémon learns for its own moves, not the borrowed ones.
  local lent=b.borrowed and b.borrowed[mon]
  if lent then
    local copied=mon.moves
    mon.moves,b.borrowed[mon]=lent,nil
    learn(b,mon,id)
    mon.moves,b.borrowed[mon]=copied,mon.moves
    return
  end
  for _,known in ipairs(mon.moves) do if known.id==id then return end end
  local move=b:move(id)
  local slot=#mon.moves+1
  local full=slot>4
  if full then
    slot=replaceMove(b,mon,move)
    if not slot then return end
  end
  mon.moves[slot]={id=id,pp=move.pp}
  DSHooks.learned(b.game,mon,id)
  tell(b,full and 6 or 3,{kind="learn"},b:label(mon),move.name)
end

local function levelUp(b,mon)
  local gains,totals={},{}
  for i=1,6 do gains[i]=b.data:stat(mon,i) end
  mon.level=mon.level+1
  Rewards.level(b,mon)
  b.leveled[mon]=true
  for i=1,6 do
    totals[i]=b.data:stat(mon,i)
    gains[i]=totals[i]-gains[i]
  end
  mon.hp,mon.maxHp=mon.hp+gains[1],totals[1]
  local line=b:msg(15,60,b:label(mon),mon.level)
  say(b,line,{kind="level",mon=mon})
  say(b,line,{kind="stats",page=16,values=gains,mon=mon})
  say(b,line,{kind="stats",page=17,values=totals,mon=mon})
  if b.audio then b.audio:effect(1351) end
  if b.format==0 and mon==b.hero and mon.level<100 and b:progress(mon)>0 then
    say(b,"",{kind="exp",target=mon,old=0,again=true})
  end
end

local function grant(b,mon,amount,count,silent)
  if mon.hp<=0 or mon.level>=100 then return end
  local species=b.data:personal(mon.id,mon.form)
  if Rules.held(b,mon)==66 then amount=math.floor(amount*1.5) end
  amount=DSHooks.experience(b,mon,b.foe,count,amount)
  local from,old=mon.level,b:progress(mon)
  mon.exp=math.min(species.exp[100],mon.exp+amount)
  if not silent then say(b,b:msg(15,42,b:label(mon),amount),{kind="exp",target=mon,old=old}) end
  while mon.level<100 and mon.exp>=species.exp[mon.level+1] do
    levelUp(b,mon)
    local list={}
    for _,entry in ipairs(species.learn) do
      if entry.level==mon.level then list[#list+1]=entry.id end
    end
    DSHooks.leveled(b.game,mon,mon.level-1,list)
    for _,id in ipairs(list) do learn(b,mon,id) end
  end
  DSHooks.gained(b,mon,amount,from)
end

local function reward(b)
  if b.facility then return end
  local party,count,shares,sent,holders=b.p.party,0,0,{},{}
  for i,mon in ipairs(party) do
    if mon.hp>0 and mon~=b.foe then
      if b.used[mon] then count,sent[i]=count+1,true end
      if Rules.held(b,mon)==51 then shares,holders[i]=shares+1,true end
    end
  end
  local foe=b.foe
  local base=b.data:personal(foe.id,foe.form).yield*foe.level*(b.trainer and 1.5 or 1)
  local queue={}
  local function give(i,share,among,silent)
    local mon=party[i]
    local scale=((2*foe.level+10)/(foe.level+mon.level+10))^2.5
    queue[#queue+1]={mon=mon,amount=math.floor(math.floor(base*share/5)*scale)+1,count=among,silent=silent}
  end
  DSHooks.award(b,foe,party,sent,holders,function()
    for i in ipairs(party) do
      if sent[i] or holders[i] then
        local share=sent[i] and 1/count or 0
        if shares>0 then share=(share+(holders[i] and 1/shares or 0))/2 end
        give(i,share,count)
      end
    end
  end,function(i,split,silent)
    if party[i].hp>0 then give(i,(shares>0 and 0.5 or 1)/split,split,silent) end
  end)
  for _,row in ipairs(queue) do
    Rewards.effort(b,row.mon,foe)
    grant(b,row.mon,row.amount,row.count,row.silent)
  end
end

local stat=Rules.stat

local function status(b,source,target,move)
  local stages=b.stages[source]
  if move.id==116 then
    stages.focus=true
    say(b,phrase(b,1041,source))
  elseif move.id==316 then
    b.stages[target].identified=true
    say(b,phrase(b,369,target))
  elseif move.id==346 then
    b.waterSport=true
    say(b,b:msg(15,114))
  elseif not Rules.effects(b,source,target,move) then
    say(b,b:msg(15,71))
  end
  Rules.berry(b,source)
  if target~=source then Rules.berry(b,target) end
end

-- What a hit is worked out from.
local function measure(b,source,target,move)
  return {same=Rules.is(b,source,move.kind),effectiveness=Rules.multiplier(b,move,target,source)}
end

local function blow(b,source,target,m,o,crit)
  local set=Rules.isSet(m)
  local critical=not set and crit()
  local power=Rules.power(b,source,target,m,o.effectiveness)
  local offense,defense=Rules.offense(b,source,target,m,critical),Rules.defense(b,source,target,m,critical)
  local amount=math.floor((math.floor(2*source.level/5)+2)*power*offense/defense/50)+2
  local times=critical and (Rules.ability(b,source)==97 and 3 or 2) or 1
  amount=math.floor(amount*times*dice(85,100)/100)
  if o.same then amount=math.floor(amount*(Rules.ability(b,source)==91 and 2 or 1.5)) end
  amount=math.max(1,math.floor(amount*o.effectiveness*(o.spread and 0.75 or 1)))
  return Rules.baseDamage(b,source,target,m,amount,critical),critical,set and 1 or o.effectiveness
end

-- Status moves that someone else takes for themselves or sends back.
local strike
local function diverted(b,source,target,move)
  if move.category~=0 or b.diverted then return false end
  local by,at
  if Rules.flag(move,"snatch") then
    for _,mon in ipairs(Rules.field(b)) do
      if mon~=source and mon.hp>0 and b.stages[mon].snatching then by,at=mon,mon break end
    end
    if by then
      b.stages[by].snatching=nil
      Lines.both(b,"snatched",by,source)
    end
  elseif Rules.flag(move,"reflect") and source~=target and target.hp>0 then
    if b.stages[target].coat then
      by,at=target,source
      Lines.tell(b,"bounced",target,move.name)
    elseif Rules.against(b,source,target)==156 then
      by,at=target,source
      Rules.talents.show(b,target)
      Lines.tell(b,466,target,move.name)
    end
  end
  if not by then return false end
  local s=b.stages[by]
  local action,shown=s.action,s.shown
  b.diverted,s.action,s.shown=true,move,nil
  strike(b,by,at,{id=move.id,pp=1},true,true)
  b.diverted,s.action,s.shown=nil,action,shown
  return true
end

function Battle:blow(source,target,move,critical)
  return (blow(self,source,target,move,measure(self,source,target,move),function() return critical end))
end

function strike(b,source,target,slot,extra,spread,called)
  local move=Rules.prepare(b,source,target,slot,extra,called)
  if not move then return end
  if not extra then Events.moveUsed(b,source,target,move,slot) end
  local action=b:msg(13,3*move.id+wording(b,source),b:label(source))
  local shown=extra and b.stages[source].shown
  b.stages[source].shown=shown
  if b.stages[source].told then action="" end
  local function tell() if not extra and action~="" then say(b,action) end end
  local safe=Rules.shielded(b,source,target,move)
  if safe then
    tell()
    Lines.tell(b,safe,target)
    Rules.missed(b,source,target,move)
    return
  end
  local hits=DSHooks.accuracy(b,source,target,move,function(m)
    return ModBattle.sure(b,move) or Rules.accurate(b,source,target,m)
  end)
  if not hits then
    tell()
    if not ModBattle.missed(b,target,move) then say(b,phrase(b,213,target)) end
    Rules.missed(b,source,target,move)
    return
  end
  if Rules.talents.takes(b,source,target,move,tell) then
    Rules.missed(b,source,target,move,true)
    return
  end
  if move.category==0 then
    if ModBattle.status(b,source,target,slot,move,action) then return end
    if not shown then
      say(b,extra and "" or action,{kind="move",source=source,target=target,move=move,again=extra or nil})
    end
    b.stages[source].shown=true
    if diverted(b,source,target,move) then return end
    if move.effect==67 and Rules.multiplier(b,move,target,source)==0 then b:notify(target,210)
    else status(b,source,target,move) end
    return
  end
  local o=measure(b,source,target,move)
  o.spread=spread
  if not slot then o.same,o.effectiveness=false,1 end
  local effectiveness=o.effectiveness
  if b.judge then b.judge:hit(b.used[source]==true,effectiveness) end
  if effectiveness==0 then
    tell()
    b:notify(target,210)
    Rules.missed(b,source,target,move,true)
    return
  end
  local flinch=false
  for hit=1,Rules.hits(b,source,move) do
    local damage,crit,factor=DSHooks.damage(b,source,target,move,function(m)
      return blow(b,source,target,m,o,function()
        return DSHooks.crit(b,source,m,b.stages[source].focus,function()
          return Rules.critical(b,source,target,m)
        end)
      end)
    end)
    if not Rules.isSet(move) then damage=Rules.items.soften(b,target,move,damage,factor) end
    damage=Rules.absorb(b,source,target,move,damage)
    local old=target.hp
    target.hp=math.max(b.kind=="tutorial" and 1 or 0,old-damage)
    DSHooks.damageDealt(b,source,target,move,old-target.hp,crit,factor)
    if not slot then source.hp=math.max(0,source.hp-math.max(1,math.floor(source.maxHp/4))) end
    say(b,action,{kind="hit",source=source,target=target,old=old,move=move,again=hit>1 or nil})
    if factor~=1 then say(b,effective(b,factor>1,{target})) end
    if crit then say(b,b.format==0 and b:msg(15,81) or phrase(b,384,target),{kind="critical",target=target}) end
    local dealt=old-target.hp
    Rules.afterHit(b,source,target,move,dealt,factor,crit)
    if dealt>0 and target.hp>0 then ModBattle.landed(b,source,target,slot,move,action) end
    if source.hp==0 or target.hp==0 then break end
    if old>target.hp and Rules.flinches(b,source,target,move) then flinch=true end
  end
  if flinch and not b.stages[target].subHit then b.stages[target].startled=true end
  if not spread then Rules.finishMove(b,source,move,target) end
  return b.stages[target].startled,true
end

-- A damaging move on several targets. Allies are hit before foes, and the
-- HP of each side falls together.
local function sweep(b,source,targets,slot,called)
  local flinch,groups,landed={},{{},{}},false
  local move,action
  local function face(target)
    for _,mon in ipairs({source,target}) do
      if b.used[mon] then b.hero=mon else b.foe=mon end
    end
  end
  local function tell() if action then say(b,action) action=nil end end
  for i,target in ipairs(targets) do
    face(target)
    move=Rules.prepare(b,source,target,slot,i>1,called)
    if not move then return flinch,false end
    if i==1 then
      Events.moveUsed(b,source,target,move,slot)
      action=not b.stages[source].told and b:msg(13,3*move.id+wording(b,source),b:label(source)) or nil
    end
    local safe=Rules.shielded(b,source,target,move)
    if safe then
      tell()
      Lines.tell(b,safe,target)
    elseif not DSHooks.accuracy(b,source,target,move,function(m) return Rules.accurate(b,source,target,m) end) then
      tell()
      if not ModBattle.missed(b,target,move) then say(b,phrase(b,213,target)) end
    elseif not Rules.talents.takes(b,source,target,move,tell) then
      local o=measure(b,source,target,move)
      o.spread=true
      if b.judge then b.judge:hit(b.used[source]==true,o.effectiveness) end
      if o.effectiveness==0 then
        tell()
        b:notify(target,210)
      else
        table.insert(groups[b.used[source]==b.used[target] and 1 or 2],{target=target,o=o})
      end
    end
  end
  local line=b:msg(13,3*move.id+wording(b,source),b:label(source))
  local played=false
  local function round(group,again)
    local list,olds={},{}
    for _,row in ipairs(group) do
      local target=row.target
      face(target)
      local damage,crit,factor=DSHooks.damage(b,source,target,move,function(m)
        return blow(b,source,target,m,row.o,function()
          return DSHooks.crit(b,source,m,b.stages[source].focus,function()
            return Rules.critical(b,source,target,m)
          end)
        end)
      end)
      if not Rules.isSet(move) then damage=Rules.items.soften(b,target,move,damage,factor) end
      damage=Rules.absorb(b,source,target,move,damage)
      row.old,row.crit,row.factor=target.hp,crit,factor
      list[#list+1],olds[target]=target,target.hp
      target.hp=math.max(0,target.hp-damage)
      DSHooks.damageDealt(b,source,target,move,row.old-target.hp,crit,factor)
    end
    face(list[1])
    say(b,action or "",{kind="hit",source=source,target=list[1],targets=list,olds=olds,old=olds[list[1]],
      move=move,again=again or not action or nil,follow=played or nil})
    action,played,landed=nil,true,true
    local strong,weak={},{}
    for _,row in ipairs(group) do
      if row.factor>1 then strong[#strong+1]=row.target elseif row.factor<1 then weak[#weak+1]=row.target end
    end
    if strong[1] then say(b,effective(b,true,strong)) end
    if weak[1] then say(b,effective(b,false,weak)) end
    for _,row in ipairs(group) do
      if row.crit then say(b,phrase(b,384,row.target),{kind="critical",target=row.target}) end
    end
    for _,row in ipairs(group) do
      local target=row.target
      face(target)
      local dealt=row.old-target.hp
      Rules.afterHit(b,source,target,move,dealt,row.factor,row.crit)
      if dealt>0 and target.hp>0 then ModBattle.landed(b,source,target,slot,move,line) end
      if dealt>0 and Rules.flinches(b,source,target,move) then b.stages[target].startled=true end
      if b.stages[target].startled then flinch[target]=true end
    end
  end
  for _,group in ipairs(groups) do
    if source.hp==0 or not b.stages[source].action then break end
    if #group>0 then
      for hit=1,Rules.hits(b,source,move) do
        round(group,hit>1)
        for i=#group,1,-1 do if group[i].target.hp==0 then table.remove(group,i) end end
        if #group==0 or source.hp==0 then break end
      end
      Events.faints(b)
      Formation.fall(b)
    end
  end
  if not landed then Rules.missed(b,source,targets[#targets],move) end
  return flinch,landed
end
Battle.sweep=sweep

local spreads={[4]=true,[5]=true,[6]=true,[8]=true}
function Battle:call(source,target,id,slot)
  local move,stages=self:move(id),self.stages[source]
  local outer,choices=stages.action
  if self.format~=0 then choices=Formation.targets(self,source,move)
  elseif move.target==7 or move.target==10 or move.target==12 then choices={source}
  else choices={source==self.hero and self.foe or self.hero} end
  if not spreads[move.target] then
    for _,mon in ipairs(choices) do if mon==target then choices={mon} break end end
    choices={Rules.redirect(self,source,choices[1],move)}
  end
  choices=Formation.once(source,move,choices)
  if #choices>1 and move.category~=0 then
    local _,landed=sweep(self,source,choices,slot or {id=id,pp=1},move)
    if landed then Rules.finishMove(self,source,move) end
    stages.action=outer
    return
  end
  for i,mon in ipairs(choices) do
    if source.hp==0 then break end
    if mon.hp>0 then strike(self,source,mon,slot or {id=id,pp=1},i>1,#choices>1,move) end
  end
  stages.action=outer
end

local function attack(b,...)
  local flinch,landed=strike(b,...)
  Events.faints(b)
  return flinch,landed
end

function Battle:canUse(mon,slot)
  return Rules.canUse(self,mon,slot)
end

local function available(b,mon)
  local list={}
  for _,move in ipairs(mon.moves) do
    if b:canUse(mon,move) then table.insert(list,move) end
  end
  return list
end

local function preferred(b,moves)
  if b.opponent and b.opponent.ai==16 and #moves==2 then
    -- Both rivals use script mask 0x10 (a/1/7/1 member 4). Tackle
    -- gets +1 on turn zero. The stat move gets two independent chances
    -- for +1 as player HP falls. Ties are uniform.
    if b.turn==1 then return moves[1],{[moves[1]]=100,[moves[2]]=99} end
    local percent=math.floor(100*b.hero.hp/b.hero.maxHp)
    if percent<=50 and dice(0,255)>=128 or percent<=25 and dice(0,255)>=128 then
      return moves[2],{[moves[1]]=99,[moves[2]]=100}
    end
  end
  if b.opponent and (b.opponent.ai or 0)>0 and b.opponent.ai~=16 then
    local best,score,values={},-math.huge,{}
    for _,slot in ipairs(moves) do
      local move=b:move(slot.id)
      local power=move.power*Rules.multiplier(b,move,b.hero,b.foe)
      local value=power*(move.accuracy==0 and 100 or math.min(100,move.accuracy))/100
      if move.category~=0 and Rules.useless(b,b.foe,b.hero,move) then value=-1
      elseif move.category==0 then
        value=20
        if move.ailment>0 and not b.hero.status then value=50 end
        if move.heal>0 then value=b.foe.hp*2<=b.foe.maxHp and 110 or -1 end
      elseif power==0 then value=-1
      elseif b.data:personal(b.foe.id,b.foe.form).kind==move.kind then value=value*1.5 end
      values[slot]=value
      if value>score then best,score={},value end
      if value==score then best[#best+1]=slot end
    end
    return best[dice(#best)],values
  end
  return moves[dice(#moves)]
end

local function rivalMove(b)
  local forced=Rules.forced(b,b.foe)
  if forced then return forced end
  local moves=available(b,b.foe)
  if #moves==0 then return nil end
  return ModBattle.pick(b,b.opponent,b.foe,b.hero,preferred(b,moves))
end

local function trainerItem(b)
  if Rules.forced(b,b.foe) then return end
  return TrainerAI.act(b,b.opponent,b.foe,b.enemies or {b.foe})
end

local function decide(b)
  local item,slot
  local function choose()
    item=trainerItem(b)
    slot=not item and rivalMove(b) or nil
    return Formation.choice(b.foe,item,slot)
  end
  if Rules.forced(b,b.foe) then choose() return nil,slot end
  local action=DSHooks.enemyAction(b,b.foe,Formation.choices(b,b.foe),choose)
  if action.changed then return nil,b.foe.moves[action.slot] end
  return item,slot
end

-- A roaming Pokémon leaves on its own turn unless it is trapped.
local function flee(b)
  if not b.flees or b.foe.hp<=0 or b.foe.status==2 or b.foe.status==3 or Rules.trapped(b,b.foe) then return false end
  say(b,b:msg(15,75,b:label(b.foe)),{kind="run"})
  b.fled=true
  return true
end

-- chosen is what the opponent had already picked, and whether it is done.
local function respond(b,mine,chosen)
  if b.foe.hp<=0 or b.hero.hp<=0 then return end
  local item,slot
  if chosen then item,slot=chosen.item,chosen.slot else item,slot=decide(b) end
  Events.turnStarted(b,{mine,item or {source=b.foe,slot=slot,target=b.hero}})
  if chosen and chosen.done then return end
  b.queue,b.acting={},true
  if not item then Rules.ready(b,{{source=b.foe,move=b:move(slot and slot.id or 165)}}) end
  if not flee(b) and not (item and TrainerAI.use(b,item)) then attack(b,b.foe,b.hero,slot) end
end

local function reserve(team,active,random)
  local choices={}
  for i,mon in ipairs(team) do
    if mon.hp>0 and mon~=active then
      if not random then return i end
      choices[#choices+1]=i
    end
  end
  if #choices>0 then return choices[dice(#choices)] end
end

local function sendHero(b,mon,reason)
  local previous=Events.leaving(b,b.hero)
  Rules.leave(b,b.hero)
  b.hero=mon
  b.stages[mon]={}
  DSStatus.returned(mon)
  Events.switched(b,mon,previous,reason)
  if b.foe.hp>0 then b.used[mon]=true end
  say(b,b:msg(15,11,b:label(mon)),{kind="enter",target=mon})
  Rules.enter(b,mon)
end

-- Pursuit catches the one that is being called back.
local function chase(b,source,target,slot)
  b.queue,b.acting,b.fleeing={},true,target
  attack(b,source,target,slot)
  b.fleeing=nil
end

-- before runs once a replacement is chosen and can keep it from coming in.
local function switch(b,forced,free,before)
  local stuck=not forced and not free and Rules.trapped(b,b.hero) and b.hero or nil
  local party=b.p.party
  local first=reserve(party,b.hero)
  if not forced then for i,mon in ipairs(party) do if mon==b.hero then first=i end end end
  repeat
    b.mustPick,b.stuck=forced,stuck
    local index=choose(b,"party",#party,first)
    b.mustPick,b.stuck=nil,nil
    if not index then
      if not forced then return false end
    elseif party[index].hp==0 then
      say(b,b:msg(18,87,b:label(party[index])))
    elseif party[index]==b.hero then
      say(b,b:msg(18,86,b:label(b.hero)))
    elseif party[index].egg then say(b,b:msg(18,89))
    elseif stuck then say(b,b:msg(18,88,b:label(stuck)))
    else
      if not before or before() then sendHero(b,party[index]) end
      return true
    end
  until false
end

local function captureSlot(p)
  if #p.party<6 then return 0,#p.party+1 end
  if not p.boxes then return end
  for box=1,24 do
    for slot=1,30 do
      if not p.boxes[box] or not p.boxes[box][slot] then return box,slot end
    end
  end
end

function Battle:owned(id)
  if self.p.caught and self.p.caught[require("src.core.game5.Species").key(id)] then return true end
  for _,mon in ipairs(self.p.party) do if mon.id==id then return true end end
  return false
end

function Battle:ballCount() return Balls.count(self) end

function Battle:throwBall()
  local b=self
  local foe=b.foe
  local box,slot
  if b.kind~="tutorial" then
    if b.trainer then say(b,b:msg(15,67)) return end
    if b:ballCount()<=0 then return end
    box,slot=captureSlot(b.p)
    if not box then say(b,b:msg(17,45)) return end
  end
  -- The last ball from a stack can change the selection for the next turn.
  local ballId=b.ballId
  local shakes,critical=3,false
  if b.kind~="tutorial" then shakes,critical=Balls.throw(b) end
  b.critical=critical
  DSHooks.ballThrown(b,Balls.item(ballId),foe,shakes==3,shakes)
  local line=b.kind=="tutorial" and b:msg(20,1) or b:msg(15,33,b.p.name,b:msg(54,Balls.item(ballId)))
  say(b,line,{kind="throw",shakes=shakes,critical=critical,ballId=ballId})
  local caught=shakes==3
  if caught then
    b.caught=true
    local newEntry=true
    if b.kind=="wild" then
      Identity.met(b.game,b.p,foe)
      newEntry=not b:owned(foe.id)
      local claimed=box>0 and DSHooks.partyFull(b,foe,b:label(foe))
      if claimed then box,slot=0,nil
      elseif box==0 then
        b.p.party[slot]=foe
      else
        b.p.boxes[box]=b.p.boxes[box] or {}
        b.p.boxes[box][slot]=foe
        b.captureBox,b.captureSlot=box,slot
      end
      if b.p.caught then require("src.core.game5.Party").register(b.p,foe) end
      DSHooks.caught(b,foe,Balls.item(ballId),newEntry,box>0 and box or nil,slot,claimed and "mod" or nil)
      local nickname=not claimed and DSHooks.nickname(b,foe,b:label(foe))
      if type(nickname)=="string" then foe.nickname=nickname end
    end
    say(b,b:msg(15,65,b:label(foe)),{kind="caught"})
    -- BTL_CLIENT_StepThrowBall starts WIN1 even for an existing dex entry.
    if b.kind=="wild" and b.audio then b.audio:play(b.theme.win,true) end
    if b.kind=="wild" and newEntry then
      say(b,b:msg(15,66,b:label(foe)))
    end
    if DSHooks.catchExperience(b) then reward(b) end
  else
    say(b,b:msg(15,61+shakes),
      {kind="release",target=foe})
  end
  return caught
end

function Battle:escape()
  if self.trainer then say(self,self:msg(15,76)) return end
  if Rules.trapped(self,self.hero) and Rules.held(self,self.hero)~=63 and Rules.ability(self,self.hero)~=50 then
    say(self,self:msg(15,73))
    return
  end
  self.attempts=self.attempts+1
  local speed,other=stat(self,self.hero,4),stat(self,self.foe,4)
  local away=Rules.held(self,self.hero)==63 or Rules.ability(self,self.hero)==50
    or DSHooks.run(self,speed,other,self.attempts,function()
      return speed>=other or dice(256)<=math.floor(128*speed/other)+30*self.attempts
    end)
  if away then
    say(self,self:msg(15,72),{kind="run"})
    return true
  end
  say(self,self:msg(15,73))
  return false
end

local function sendFoe(b,index,previous,reason)
  b.foeIndex,b.foe=index,b.foes[index]
  if b.partner then
    local owner=b.opponent
    for _,mon in ipairs(b.partner.party) do
      if mon==b.foe then owner=b.partner break end
    end
    b.trainer,b.class=b:owner(owner)
  end
  b.stages[b.foe]={}
  DSStatus.returned(b.foe)
  Events.switched(b,b.foe,previous,reason)
  if b.kind~="tutorial" and not b.facility and b.p.seen then require("src.core.game5.Party").sight(b.p,b.foe) end
  if b.trainer then
    say(b,b:msg(15,14,b.class,b.trainer,b:label(b.foe)),{kind="enter",target=b.foe,replacement=index>1})
  else
    say(b,b:msg(15,1,b:label(b.foe)),{kind="enter",target=b.foe,wild=true})
  end
  Rules.enter(b,b.foe)
end

-- With the battle style on Shift a trainer's next Pokémon is announced.
local function announceNext(b,index)
  if not b.trainer or b.facility or b.p.setStyle or b.hero.hp==0 or not reserve(b.p.party,b.hero) then return end
  local question=b:msg(15,20,b.class,b.trainer,b:label(b.foes[index])):gsub("{be00:0}","")
  if b:ask(question,{16,6},{16,7}) then switch(b,false,true) end
end

local function replaceFoe(b,index,reason)
  local previous=Events.leaving(b,b.foe)
  -- A previous opponent can return after a pivot. Keep the participants
  -- for each opponent separate until its experience is awarded.
  Rules.leave(b,b.foe)
  b.participants[b.foe]=b.used
  b.used=b.participants[b.foes[index]] or {}
  b.used[b.hero]=true
  sendFoe(b,index,previous,reason)
end

local function resolveSwitch(b)
  local outgoing,forced=Rules.switchRequest(b)
  if not outgoing or outgoing.hp==0 then return end
  if outgoing==b.hero then
    local index=reserve(b.p.party,b.hero,forced)
    if not index or b.foe.hp==0 and not reserve(b.foes,b.foe) then return end
    if forced then sendHero(b,b.p.party[index],"force") else switch(b,true) end
  elseif outgoing==b.foe then
    local nextIndex=reserve(b.foes,b.foe,forced)
    if nextIndex then
      replaceFoe(b,nextIndex,forced and "force" or nil)
    elseif forced and not b.trainer then
      say(b,b:msg(15,72),{kind="run"})
      return true
    end
  end
end

local function fight(b,slot)
  local hero,foe=b.hero,b.foe
  local item,other=decide(b)
  Events.turnStarted(b,{{source=hero,slot=slot,target=foe},item or {source=foe,slot=other,target=hero}})
  local mine,theirs=b:move(slot and slot.id or 165),b:move(other and other.id or 165)
  b.acting=true
  if item then
    b.queue={{source=hero,slot=slot,move=mine}}
    Rules.ready(b,b.queue)
    if item.switch and mine.effect==128 then
      chase(b,hero,foe,slot)
      if foe.hp>0 and hero.hp>0 then TrainerAI.use(b,item) end
      return
    end
    if TrainerAI.use(b,item) then
      b.queue={}
      attack(b,hero,b.foe,slot)
      return
    end
  end
  local first=DSHooks.first(b,hero,mine,foe,theirs,function()
    local p1,p2=Rules.priority(b,hero,mine),Rules.priority(b,foe,theirs)
    local speed=stat(b,hero,4)-stat(b,foe,4)
    if b.trickRoom then speed=-speed end
    return not (p2>p1 or p2==p1 and (speed<0 or speed==0 and dice(2)==1))
  end)
  if not first then
    hero,foe,slot,other=foe,hero,other,slot
    mine,theirs=theirs,mine
  end
  b.queue={{source=hero,slot=slot,move=mine},{source=foe,slot=other,move=theirs}}
  Rules.ready(b,b.queue)
  table.remove(b.queue,1)
  if hero==b.foe and flee(b) then return "run" end
  attack(b,hero,foe,slot)
  local flinch=b.stages[foe].startled
  if resolveSwitch(b) then return "run" end
  if b.hero.hp==0 or b.foe.hp==0 then return end
  -- A forced replacement forfeits its predecessor's action. A pivot by
  -- the first attacker redirects the remaining action to the new member.
  if foe~=b.hero and foe~=b.foe then return end
  if foe==b.foe and not flinch and flee(b) then return "run" end
  b.queue={}
  if flinch then Rules.startle(b,foe)
  else attack(b,foe,foe==b.hero and b.foe or b.hero,other) end
end

-- {be00} and {be01} wait for a button between two parts of a line.
local function remark(b,text)
  for page in (text:gsub("{be0[01]:0}\n?","\f").."\f"):gmatch("([^\f]*)\f") do
    if page~="" then say(b,page,{kind="victory"}) end
  end
end

local function remarks(b,key)
  for _,trainer in ipairs({b.opponent,b.partner}) do
    b.trainer,b.class=b:owner(trainer)
    if trainer[key] then remark(b,trainer[key]) end
  end
end

local function victory(b)
  if b.trainer then
    if b.partner then b.trainer,b.class=b:owner(b.opponent) end
    if b.facility and b.partner then
      local name,class=b:owner(b.partner)
      say(b,b:msg(15,45,b.class,b.trainer,class,name),{kind="victory"})
    else say(b,b:msg(15,44,b.class,b.trainer),{kind="victory"}) end
    local defeat=b.opponent.quotes[1]
    if defeat then say(b,b:msg(189,defeat),{kind="victory"}) end
    if b.facility then return remarks(b,"lost") end
    local prize=b.prize*4*b.opponent.party[#b.opponent.party].level
    if b.partner then
      say(b,b:msg(15,44,b:msg(191,b.partner.class),b:msg(190,b.partner.id)),{kind="victory"})
      prize=prize+b.partner.prize*4*b.partner.party[#b.partner.party].level
    end
    for mon in pairs(b.used) do
      if Rules.held(b,mon)==58 then prize=prize*2 break end
    end
    b.p.money=math.min(9999999,(b.p.money or 3000)+prize)
    say(b,b:msg(15,58,b.p.name,prize),{kind="prize"})
  end
  if b.coins and not b.facility then
    local coins=b.coins
    for mon in pairs(b.used) do if Rules.held(b,mon)==58 then coins=coins*2 break end end
    b.p.money=math.min(9999999,(b.p.money or 3000)+coins)
    Lines.field(b,"pickedUp",b.p.name,coins)
  end
end

function Battle:captureRoom() return captureSlot(self.p)~=nil end

-- Runs the item, or run when no mod handles it. The move is a slot of mon.
function Battle:useItem(item,mon,run,move)
  return (DSMenus.useItem(self.game,self,item,mon,function(id)
    local own=DSMechanics.itemEffect(id)
    if own and own.battle~=false then
      local index
      for i,member in ipairs(self.p.party) do if member==mon then index=i end end
      local result,texts=DSMechanics.useItem(id,{target=own.needsTarget and mon or nil,slot=own.needsTarget and index or nil,
        move=move,battle=self})
      if result=="consumed" then require("src.core.game5.Inventory").remove(self.p,id) end
      if #texts==0 and not result then texts[1]=self:msg(18,91) end
      for _,text in ipairs(texts) do say(self,text) end
      return result and {source=self.hero,used=id,spent=true} or nil
    end
    if not (self.dream and id==Balls.item(Balls.dream)) then
      if not Balls.valid(id) then return run(id) end
      self.ballId=id
    end
    return run(false)
  end))
end

local function turn(b)
  -- BTL_CLIENT_FindTrainerLine checks for the first lost HP before
  -- offering another action. Key 20 only applies to larger parties.
  if b.quote and not b.spoken and b.foe.hp<b.foe.maxHp then
    b.spoken=true
    say(b,b:msg(189,b.quote),{kind="trainer"})
  end
  local forced=Rules.forced(b,b.hero)
  local command=not forced and choose(b,"commands",4)
  if forced then
    if fight(b,forced) then return "run" end
  elseif command==1 then
    if #available(b,b.hero)==0 then
      say(b,phrase(b,836,b.hero))
      if fight(b,nil) then return "run" end
    else
      local i=choose(b,"moves",#b.hero.moves)
      if not i then return end
      local move=b.hero.moves[i]
      if not b:canUse(b.hero,move) then say(b,b:msg(15,82)) return end
      if fight(b,move) then return "run" end
    end
  elseif command==2 then
    local item,mon,move=Items.pick(b,b.hero)
    if not item then return end
    local action=b:useItem(item,mon,function(id)
      if id then
        local action={source=b.hero,used=id,target=mon or b.hero,move=move}
        return Items.act(b,action) or action
      end
      local ballId=b.ballId
      local caught=b:throwBall()
      if caught==nil then return end
      return caught and "caught" or {source=b.hero,ball=true,ballId=ballId}
    end,move)
    if not action then return end
    if action=="caught" or action=="run" then return action end
    respond(b,action)
  elseif command==3 then
    local chosen
    if not switch(b,false,false,function()
      for _,slot in ipairs(b.foe.moves) do
        if b:move(slot.id).effect==128 and b:canUse(b.foe,slot) then chosen=chosen or {} end
      end
      if not chosen then return true end
      chosen.item,chosen.slot=decide(b)
      if chosen.slot and b:move(chosen.slot.id).effect==128 then
        chosen.done=true
        chase(b,b.foe,b.hero,chosen.slot)
      end
      return b.hero.hp>0
    end) then return end
    if b.judge then b.judge.switches=b.judge.switches+1 end
    respond(b,{source=b.hero,switch=b.hero},chosen)
  elseif command==4 then
    local escaped=b:escape()
    if escaped==nil then return end
    if escaped then return "run" end
    respond(b,{source=b.hero,run=true})
  else
    return
  end
  if b.fled or resolveSwitch(b) then return "run" end
  Rules.delayed(b)
  if b.hero.hp>0 and b.foe.hp>0 then
    Rules.residual(b,b.hero)
    Rules.residual(b,b.foe)
    Rules.fieldResidual(b,{b.hero,b.foe})
  end
  b.stages[b.hero].protect,b.stages[b.foe].protect=nil,nil
  Rules.tick(b)
  Events.faints(b)
  Events.turnEnded(b)
  b.turn=b.turn+1
  for _,mon in ipairs({b.hero,b.foe}) do if mon.hp==0 then Rules.side(b,mon).fell=b.turn-1 end end
  Rules.hold(b)
  while b.hero.hp==0 do
    local line=phrase(b,0,b.hero)
    say(b,line,{kind="faint",target=b.hero})
    if not reserve(b.p.party,b.hero) then return "lose" end
    if b.foe.hp==0 and not reserve(b.foes,b.foe) then break end
    if b.kind=="wild" and not b:ask(line,{16,5},{16,1}) and b:escape() then return "run" end
    switch(b,true)
  end
  while b.foe.hp==0 do
    say(b,phrase(b,0,b.foe),{kind="faint",target=b.foe})
    local nextIndex=reserve(b.foes,b.foe)
    if b.audio and not nextIndex then b.audio:play(b.theme.win,true) end
    reward(b)
    if nextIndex then
      announceNext(b,nextIndex)
      replaceFoe(b,nextIndex)
    else
      victory(b)
      return "win"
    end
  end
  Rules.arrive(b)
end

Battle.attack,Battle.reward,Battle.victory=attack,reward,victory
Battle.sendFoe,Battle.enemyMove,Battle.replaceFoe=sendFoe,rivalMove,replaceFoe
local function script(b)
  if b.trainer then
    local line=b:msg(15,7,b.class,b.trainer)
    if b.partner then
      local name,class=b:owner(b.partner)
      line=b:msg(15,9,b.class,b.trainer,class,name)
    end
    say(b,line,{kind="challenge"})
  end
  if b.format==0 then
    Rules.hold(b)
    sendFoe(b,1)
    say(b,b:msg(15,11,b:label(b.hero)),{kind="enter",target=b.hero,firstThrow=true})
    Rules.enter(b,b.hero)
    Rules.arrive(b)
  end
  if b.kind=="tutorial" then
    say(b,b:msg(15,69,b:label(b.hero)),{kind="tutorialFight"})
    attack(b,b.hero,b.foe,b.hero.moves[1])
    -- ov093 BTLV_CORE tutorial steps 6–10 use Pound followed by Leer.
    attack(b,b.foe,b.hero,b.foe.moves[2])
    say(b,b:msg(20,0),{kind="tutorialBag"})
    b:throwBall()
    return "caught"
  end
  local result
  if b.format~=0 then result=Formation.play(b)
  else repeat result=turn(b) until result end
  if result=="lose" and b.facility then remarks(b,"won") end
  return result
end

local function resume(b,answer)
  local camera=b.mode and Motion.camera(b)
  b.trainerOnStage=Motion.speaking(b.effect)
  local message,effect=b.message,b.effect
  local tape=b.tape
  b.cameraWait,b.pageBefore,b.heroBefore=nil,b.mode,b.hero
  if tape and b.mode and b.mode~="message" then tape:answer(b,answer) end
  local ok,result=Random.with(tape and tape.roll,coroutine.resume,b.script,answer)
  assert(ok,result)
  if b.judge and b.judge.watch then b.judge:watch(b) end
  if result then
    if tape then tape:finish(b,result) end
    Rules.finish(b)
    -- Keep the final prompt on both LCDs while the field fades back in.
    b.mode,b.result,b.script="done",result,nil
    b.message,b.effect=message,effect
    return
  end
  b.cameraStart=camera
end

Battle.advance=resume

-- One step of a Battle Video. The recorded answer takes the place of
-- the player's, and a video that no longer fits its battle ends there.
function Battle:follow()
  if self.mode=="message" then return resume(self) end
  local answer=self.tape:peek(self)
  if not answer then return self:halt("corrupted") end
  resume(self,answer>0 and answer or nil)
end

function Battle:halt(result)
  Rules.finish(self)
  self.mode,self.result,self.script="done",result,nil
  self.message=self.message or ""
end

function Battle:begin(p,kind,options)
  options=options or {}
  DSStatus.reset()
  self.tape,self.judge,self.duel=options.tape,options.judge,options.duel
  self.choosing=nil
  self.mode,self.effect,self.cameraStart=nil,nil,nil
  self.shown,self.boxes=nil,nil
  self.age,self.appeared,self.fallen,self.panel=0,{},{},0
  if self.view then self.view.art.atlases={} end
  self.p,self.kind,self.trainer=p,kind,nil
  self.facility=kind=="trainer" and options.facilityTrainer~=nil
  Balls.reset(self,options)
  self.foe,self.foes,self.foeIndex,self.opponent=nil,nil,nil,nil
  self.class,self.prize,self.script,self.message=nil,nil,nil,nil
  self.captureBox,self.captureSlot=nil,nil
  self.season=options.season or p.season
  self.place=options.place or Arena.route
  self.spoken,self.quote,self.lowHp=false,nil,false
  self.showCursor,self.boxed,self.struck=false,nil,nil
  self.learning,self.candidate,self.order,self.roster=nil,nil,nil,nil
  self.result,self.caught,self.waterSport=nil,false,false
  self.turn,self.attempts,self.hero=1,0,nil
  self.allies,self.enemies,self.picks,self.leveled=nil,nil,nil,{}
  self.question,self.whole,self.reach,self.canBack,self.canTurn=nil,nil,nil,nil,nil
  self.trickRoom,self.partner,self.format=nil,nil,0
  for _,mon in ipairs(p.party) do if mon.hp>0 then self.hero=mon break end end
  if not self.hero and kind~="tutorial" then
    self.mode,self.result="done","lose"
    return false
  end
  if kind=="wild" then
    if options.mon then self.foe=options.mon
    else self.foe=Identity.encounter(self,options) end
    if not self.foe then
      self.mode,self.result="done","none"
      return false
    end
  elseif kind=="tutorial" then
    -- EVENT_BATTLE_CreateCatchTutorial uses the professor's own party.
    self.hero,self.foe=self.data:mon(572,7),self.data:mon(504,2)
    self.hero.moves[3]=nil
    self.foe.moves[2]={id=43,pp=self:move(43).pp}
  else
    local trainer
    if self.facility then
      -- The activity owns both temporary teams and awards its own points.
      trainer=options.facilityTrainer
    elseif kind=="trainer" then
      trainer=self.data:trainer(options.trainerId)
      if options.returned then trainer.party[1]=self.data:returned(trainer.party[1],options.returned) end
    else
      assert(kind=="bianca" or kind=="cheren","Unknown encounter kind")
      trainer=select(3,self.data:rival(kind,p.starter))
    end
    if not self.facility then trainer.party=DSHooks.trainerParty(self.game,trainer.class,trainer.id,trainer.party) end
    self.opponent,self.foes,self.foe=trainer,trainer.party,trainer.party[1]
    self.trainer=self.facility and trainer.name or self:msg(190,trainer.id)
    self.quote=trainer.quotes[17]
    self.class=self:msg(191,trainer.class)
    self.prize=trainer.prize
  end
  self.foes=self.foes or {self.foe}
  self.format=options.format or (self.opponent and self.opponent.format or 0)
  if self.facility then self.partner=options.facilityPartner
  elseif options.secondTrainerId and self.opponent then
    self.partner=self.data:trainer(options.secondTrainerId)
    self.partner.party=DSHooks.trainerParty(self.game,self.partner.class,self.partner.id,self.partner.party)
  end
  if self.partner then
    self.format=1
    self.foes=Formation.combine(self.opponent.party,self.partner.party)
  end
  Formation.configure(self,options)
  self.theme=options.theme or self.facility and Theme.facility()
    or Theme.of(kind,self.opponent and self.opponent.class,self.foe.id)
  if self.opponent then self.place=Arena.classTerrain(self.place,self.opponent.class) end
  self.participants={}
  self.used={[self.hero]=true}
  self.stages={[self.hero]={},[self.foe]={}}
  Rules.reset(self)
  self.weather,self.fieldWeather=options.weather,options.weather
  self.flees,self.fled=options.flees,nil
  self.script=coroutine.create(options.script or script)
  resume(self,self)
  return true
end

function Battle:update(dt)
  if not self.mode or self.mode=="done" then return end
  local panel=self.mode=="commands" or self.mode=="moves" or self.mode=="target" or self.mode=="ask"
  self.panel=panel and math.min(8,self.panel+60*dt) or math.max(0,math.min(8,self.panel-60*dt))
  self.age=self.age+dt
  local before=self.elapsed
  self.elapsed=self.elapsed+dt
  if self.hurry and self.mode=="message" and not self.duel and (self.duration>0 or self.printed>0) then
    self.elapsed=self.elapsed+Message.hurry(self,dt)
  end
  if self.duel and self.mode~="message" then return self.duel:tick(self,dt) end
  local playing=self.tape and self.tape.playing
  if self.mode~="message" then
    if playing then
      local answer=self.tape:peek(self)
      if answer and answer>0 then self.cursor,self.showCursor=answer,true end
      if self.elapsed>=playing.choice then self:follow() end
    end
    return
  end
  if playing and self.duration==0 and self.elapsed>=playing.message then return self:follow() end
  if self.duel then
    self.duel:tick(self,dt)
    if self.duration==0 and self.elapsed>=self.duel.message then return self:advance() end
  end
  local scene=self.effect and self.effect.scene
  if scene and self.elapsed<0 then scene:load() end
  Sound.update(self,before,self.elapsed)
  if self.elapsed+1e-8<self.duration then return end
  if self.duration>0 or self.kind=="tutorial" and self.elapsed>=1.8 then resume(self) end
end

-- ov094 positions the three lower commands below Fight. Move directly
-- toward Bag, Run and Pokémon from the top, then across the lower row.
local commands={
  [1]={left=2,down=4,right=3},
  [2]={up=1,right=4},
  [4]={up=1,left=2,right=3},
  [3]={up=1,left=4},
}

function Battle:press(key)
  if not self.script or self.mode=="wait" then return end
  if self.tape and self.tape.playing then
    if key=="b" or key=="start" then return self:halt("stop") end
    if self.mode~="message" or key~="a" then return end
  end
  if self.facility and self.mode=="commands" and self.cursor==2 and key=="a" then
    if self.audio then self.audio:effect(1367) end
    return
  end
  if self.mode=="bag" then
    BattleBag.press(self,key)
    self.showCursor=true
    return
  end
  if BattleParty.owns(self.mode) then
    BattleParty.press(self,key,not DSMenus.partyGrid(self,self.game))
    self.showCursor=true
    return
  end
  if key=="start" and self.mode=="commands" and (not self.allies or self.hero==self.allies[1])
      and DSHooks.auxiliary(self) then return end
  if self.audio and self.mode~="message" then
    self.audio:effect(key=="a" and 0x54d or key=="b" and 0x548 or 0x552)
  end
  if self.mode=="message" then
    if key=="start" then
      resume(self)
    elseif key=="a" or key=="b" then
      local e=self.effect
      local lead=e and e.lead or 0
      if self.elapsed+lead+1e-6<self.printed then return end
      if self.duration==0 or not e then resume(self)
      elseif self.elapsed<0 then
        self.elapsed=math.max(self.elapsed,(self.closing-Message.fade-4)/60)
        if e.target and e.kind=="enter" then
          for _,mon in ipairs(Motion.members(e)) do
            self.appeared[mon]=self.age-self.elapsed+Motion.release(e)+Motion.lag(e,mon)
          end
        end
      elseif e and (e.kind=="challenge" and self.elapsed>=Motion.challenge+50/60
          or e.kind=="trainer" and self.elapsed>=0.5) then
        resume(self)
      end
    end
  elseif key=="a" then
    resume(self,self.cursor)
    self.showCursor=true
  elseif key=="b" then
    resume(self,self.mode=="ask" and 2 or nil)
    self.showCursor=true
  elseif key=="left" or key=="right" or key=="up" or key=="down" then
    self.showCursor=true
    if self.mode=="commands" then
      self.cursor=commands[self.cursor][key] or self.cursor
      return
    end
    if self.mode=="target" then
      self.cursor=Formation.reachFrom(self,key)
      return
    end
    if self.mode=="ask" then
      self.cursor=(key=="up" or key=="left") and 1 or 2
      return
    end
    if self.mode=="moves" and (self.canShift or self.canTurn) then
      local left=self.canShift or self.canTurn[2]
      local right=self.canTurn and self.canTurn[3]
      local at=self.cursor
      if at>4 then
        if key=="up" then self.cursor=math.min(self.count,at==5 and 3 or 4)
        elseif key=="left" and left then self.cursor=5
        elseif key=="right" and right then self.cursor=6 end
        return
      elseif key=="down" and at+2>self.count then
        self.cursor=(at%2==0 and right or not left) and 6 or 5
        return
      end
    end
    if self.mode=="moves" and not DSHooks.moveGrid(self) then
      if key=="down" then self.cursor=self.cursor%self.count+1
      elseif key=="up" then self.cursor=(self.cursor-2)%self.count+1 end
      return
    end
    local stride=self.count<=2 and 1 or (key=="up" or key=="down") and 2 or 1
    self.cursor=(self.cursor-1+((key=="left" or key=="up") and -stride or stride))%self.count+1
  end
end

local function view(b)
  if not b.view then b.view=require("src.core.game5.battle.View").new(b.cart,b) end
  return b.view
end

function Battle:tap(x,y,dual) view(self).controls:tap(self,x,y,dual) end
function Battle:drawParty(...) view(self).controls:party(...) end
function Battle:drawEntry(p,cursor,time,entry) view(self).controls:party(p,cursor,time,nil,entry) end
function Battle:drawPartyTop() view(self).controls:partyTop() end
function Battle:partyTap(x,y) return view(self).controls.partyTap(x,y) end
function Battle:sprite(...) return view(self):sprite(...) end

function Battle:lean(...) return view(self):lean(...) end

function Battle:still(...) return view(self):still(...) end
function Battle:icon(...) view(self).controls:icon(...) end
function Battle:draw(time,screen) view(self):draw(self,time,screen) end

return Battle
