-- Effect numbers and packed hit counts come from a/0/2/1. Keep move rows
-- immutable. State shared by a side survives switching, stages do not.
local DSHooks=require("src.mods.DSHooks")
local Gear=require("src.core.game5.battle.Gear")
local Ground=require("src.core.game5.battle.Ground")
local Lines=require("src.core.game5.battle.Lines")
local dice=require("src.core.game5.battle.Random").dice
local floor,max,min=math.floor,math.max,math.min
local weather={[115]="sand",[136]="rain",[137]="sun",[164]="hail"}
local element={sand=5,rain=10,sun=9,hail=14}
local charge={[39]=true,[75]=true,[145]=true,[151]=true,[155]="air",
  [255]="water",[256]="ground",[263]="air",[272]="shadow",[311]="air",[331]=true,[332]=true}
local reach={ground={[126]=2,[147]=2},water={[257]=2,[261]=2},
  air={[146]=2,[149]=2,[152]=1,[207]=1,[287]=1,[311]=1,[337]=1},shadow={}}
local function own(b,mon)
  return mon==b.hero or b.used and b.used[mon] or false
end

local function side(b,mon)
  b.sides=b.sides or {{},{}}
  return b.sides[own(b,mon) and 1 or 2]
end

local function countdown(t,key)
  if t[key] then t[key]=t[key]>1 and t[key]-1 or nil end
end

local function raised(s)
  local n=0
  for i=2,8 do n=n+max(0,s[i] or 0) end
  return n
end

local function hidden(mon,move)
  local kind,power=0,0
  for i=1,6 do
    local v=mon.ivs and mon.ivs[i] or mon.iv or 0
    kind=kind+v%2*2^(i-1)
    power=power+floor(v/2)%2*2^(i-1)
  end
  return setmetatable({kind=1+floor(kind*15/63),power=30+floor(power*40/63)},{__index=move})
end

local function magnitude()
  local n=dice(100)
  return n<=5 and 10 or n<=15 and 30 or n<=35 and 50 or n<=65 and 70
    or n<=85 and 90 or n<=95 and 110 or 150
end

local function fail(b)
  b:say(b:msg(15,71))
end

-- Moves that Metronome leaves out.
local unwaggled={}
for _,id in ipairs({68,102,118,119,144,165,166,168,173,182,194,197,203,214,243,264,266,267,270,271,274,289,343,364,
    382,383,415,448,469,476,495,501,511,516,546,547,548,553,554,555,557}) do unwaggled[id]=true end
-- And Sleep Talk, by effect, besides those that take two turns.
local wakeful={[26]=true,[82]=true,[92]=true,[159]=true,[170]=true,[267]=true}

local calls={[9]=true,[82]=true,[83]=true,[95]=true,[97]=true,[173]=true,[180]=true,[242]=true}
local function copyable(move)
  return move and move.id~=165 and not calls[move.effect]
end

local function assist(b,source)
  local pool={}
  for _,mon in ipairs(own(b,source) and b.p.party or b.foes) do
    if mon~=source then
      for _,slot in ipairs(mon.moves) do
        local move=b:move(slot.id)
        if copyable(move) and move.effect~=111 and move.effect~=116 and move.effect~=89
          and move.effect~=144 and move.effect~=227 then pool[#pool+1]=move end
      end
    end
  end
  if #pool>0 then return pool[dice(#pool)] end
end

local function active(b,mon)
  if not mon or mon.hp<=0 then return false end
  if mon==b.hero or mon==b.foe then return true end
  for _,list in ipairs({b.allies or {},b.enemies or {}}) do
    for _,member in ipairs(list) do if member==mon then return true end end
  end
  return false
end

return function(Rules,afflict,is,HeldItems)
local M={side=side}
local Status,Attacks

function Rules.reset(b)
  b.sides={{},{}}
  b.weather,b.weatherTurns,b.lastMove,b.switching=nil,nil,nil,nil
  b.trickRoom,b.waterSport=nil,nil
  b.gravity,b.magicRoom,b.wonderRoom,b.mudSport=nil,nil,nil,nil
  b.spent,b.kept,b.borrowed,b.queue,b.arrivals,b.acting=nil,nil,nil,nil,nil,nil
  b.echo,b.chorus,b.fused,b.fusedOn,b.fleeing,b.coins=nil,nil,nil,nil,nil,nil
end

function Rules.forced(b,mon)
  local s=b.stages[mon]
  return s.charge and s.charge.slot or s.recharge or s.lock and s.lock.slot or nil
end

function Rules.canUse(b,mon,slot)
  local s=b.stages[mon]
  if s and s.mimic and slot==s.mimic.slot then return s.mimic.pp>0 end
  if not Gear.canUse(b,mon,slot) then return false end
  if not s then return true end
  if s.disable and s.disabled==slot.id or s.encore and s.encored~=slot.id
    or s.torment and s.last and s.last.id==slot.id or M.sealed(b,mon,slot) then return false end
  if b.gravity and Rules.flag(b:move(slot.id),"gravity") then return false end
  return not s.taunt or b:move(slot.id).category~=0
end

-- Whether an opponent's Imprison covers the move.
function M.sealed(b,mon,slot)
  for _,foe in ipairs(Rules.foes(b,mon)) do
    if b.stages[foe].imprison then
      for _,known in ipairs(foe.moves) do if known.id==slot.id then return true end end
    end
  end
  return false
end

-- With plain the line comes without an animation and is not said again.
function M.used(b,source,move)
  return b:msg(13,3*move.id+(own(b,source) and 0 or b.trainer and 2 or 1),b:label(source))
end
local function announce(b,source,target,move,plain)
  b.stages[source].told=plain
  b:say(M.used(b,source,move),
    not plain and {kind="move",source=source,target=target,move=move,charge=true} or nil)
end
Rules.announce=announce

-- Back on the ground, along with whoever was carried.
function Rules.land(b,mon)
  local s=b.stages[mon]
  if s.carrying and b.stages[s.carrying] then
    local other=b.stages[s.carrying]
    if other.carried==mon then other.carried,other.hidden=nil,nil end
  end
  if s.carried and b.stages[s.carried] then
    local carrier=b.stages[s.carried]
    carrier.charge,carrier.hidden,carrier.carrying=nil,nil,nil
  end
  s.charge,s.hidden,s.carrying,s.carried=nil,nil,nil,nil
end

-- Flinching, which makes some faster.
function Rules.startle(b,mon)
  b:notify(mon,363)
  Rules.interrupt(b,mon)
  if Rules.ability(b,mon)==80 and Rules.room(b,mon,5,1) then
    Rules.talents.show(b,mon)
    Rules.change(b,mon,mon,5,1)
  end
end

-- What some say before anyone moves.
function Rules.ready(b,actions)
  for _,action in ipairs(actions) do
    local mon=action.source
    local s=mon and b.stages[mon]
    if s and action.move and mon.hp>0 then
      if s.hurried then
        Lines.tell(b,"custap",mon,Lines.item(b,s.hurried))
        s.hurried=nil
      end
      if action.move.effect==170 and not s.recharge and mon.status~=2 then Lines.tell(b,"focusing",mon) end
    end
  end
end

-- Follow Me, Rage Powder and two Abilities draw what is aimed at one foe.
function Rules.redirect(b,source,target,move)
  if not target or (b.format or 0)==0 or b.format==3 or not Rules.aimed(move) or own(b,source)==own(b,target) then return target end
  for _,foe in ipairs(Rules.foes(b,source)) do if b.stages[foe].centre then return foe end end
  return Rules.talents.draws(b,source,target,move)
end

-- Whether the target is safe from the move this turn, and the line for it.
function Rules.shielded(b,source,target,move)
  if source==target or not Rules.aimed(move) or move.flags and not Rules.flag(move,"protect") then return end
  if b.stages[target].protect then return 216 end
  if own(b,source)==own(b,target) then return end
  local f=side(b,target)
  if f.quickGuard and (move.priority or 0)>0 then return "quickGuarded" end
  if f.wideGuard and move.category~=0 and (move.target==4 or move.target==5) then return "wideGuarded" end
end

-- Something kept mon from moving.
function Rules.interrupt(b,mon)
  local s=b.stages[mon]
  if s.carrying then Rules.land(b,mon) end
  s.deeds=(s.deeds or 0)+1
  s.lock,s.rolled,s.cuts,s.acted,s.charge,s.hidden=nil,nil,nil,true,nil,nil
  s.bond,s.grudge,s.rage=nil,nil,nil
end

-- A move that uses another one. Returns the other's number, if there is one.
local callers={}
callers[83]=function(b,source) -- Metronome
  local id
  repeat id=dice(559) until not unwaggled[id]
  return id
end
callers[173]=function(b) -- Nature Power
  local id=Ground.of(b).move
  Lines.field(b,"naturePower",Lines.move(b,id))
  return id
end
callers[97]=function(b,source) -- Sleep Talk
  local list={}
  if source.status~=2 then return end
  for _,slot in ipairs(source.moves) do
    local move=b:move(slot.id)
    if copyable(move) and not charge[move.effect] and not wakeful[move.effect] then list[#list+1]=slot.id end
  end
  return #list>0 and list[dice(#list)] or nil
end
callers[241]=function(b,source,target) -- Me First
  local action=Rules.pending(b,target)
  local move=action and action.move
  if not move or move.category==0 or not copyable(move) or move.effect==89 or move.effect==144
    or move.effect==105 or move.effect==170 or move.effect==267 then return end
  b.stages[source].hasty=true
  return move.id
end

function Rules.prepare(b,source,target,slot,extra,called)
  local s=b.stages[source]
  if extra then return s.action end
  if not called and s.carried then -- held up in the air by Sky Drop
    if active(b,s.carried) and b.stages[s.carried].carrying==source then
      s.action,s.acted=nil,true
      return
    end
    s.carried,s.hidden=nil,nil
  end
  s.gemMove,s.dealt,s.told,s.spat,s.startled,s.marks=nil,nil,nil,nil,nil,nil
  local charging,locked=not called and s.charge,not called and s.lock
  if not called then
    s.deeds=(s.deeds or 0)+1
    s.bond,s.grudge,s.rage,s.hasty=nil,nil,nil,nil
  end
  s.action,s.charge,s.hidden,s.acted=nil,nil,nil,true
  if s.recharge and not called then
    s.recharge=nil
    b:notify(source,848)
    return
  end
  if not called then
    local plan=charging and charging.move or locked and locked.move or slot and b:move(slot.id)
    if not Rules.canAct(b,source,plan) then
      s.charge=charging or nil
      Rules.interrupt(b,source)
      return
    end
  end
  local move
  if charging then
    move=charging.move
    if charging.stored then
      if charging.wait then
        charging.wait=false
        s.charge=charging
        announce(b,source,target,move)
        return
      end
      if charging.stored==0 then return fail(b) end
      s.fixed=2*charging.stored
    end
    if s.carrying then
      local other=s.carrying
      Rules.land(b,source)
      if other==target then Lines.tell(b,"freed",target) end
    end
  elseif locked then
    move=locked.move
    s.slot=slot
  else
    if slot and not called and not Rules.canUse(b,source,slot) then return fail(b) end
    move=called or b:move(slot and slot.id or 165)
    if slot and not called then
      Gear.lock(b,source,slot)
      if s.mimic and slot==s.mimic.slot then
        if s.mimic.pp==0 then return fail(b) end
        move=s.mimic.move
        s.mimic.pp=s.mimic.pp-1
      else
        local cost=1
        if Rules.aimed(move) then
          for _,foe in ipairs(Rules.foes(b,source)) do
            if (foe==target or move.target==4 or move.target==5) and Rules.ability(b,foe)==46 then cost=cost+1 end
          end
        end
        slot.pp=max(0,slot.pp-cost)
        s.used=s.used or {}
        s.used[slot.id]=true
      end
    end
    if move.effect~=119 then s.cuts=nil end
    if s.repeated or Rules.held(b,source)==105 then HeldItems.count(b,source,move) end
    if b.gravity and Rules.flag(move,"gravity") then return Lines.tell(b,"tooHeavy",source,move.name) end
    if callers[move.effect] then
      s.slot,s.last=slot,move
      local from=target
      if target==source or own(b,target)==own(b,source) then from=Rules.foes(b,source)[1] or target end
      b:say(M.used(b,source,move),{kind="move",source=source,target=from,move=move})
      local id=callers[move.effect](b,source,from,move)
      if not id then return fail(b) end
      b:call(source,from,id,slot)
      s.action=nil
      return
    end
    if move.effect==180 then
      move=assist(b,source)
      if not move then return fail(b) end
    elseif move.effect==9 or move.effect==242 then
      if move.effect==9 then move=b.stages[target].last else move=b.lastMove end
      if not copyable(move) then return fail(b) end
    end
    s.slot=slot
    if move.effect==26 then
      s.charge={move=move,slot=slot,stored=0,wait=true}
      announce(b,source,target,move)
      return
    elseif move.effect==89 or move.effect==144 or move.effect==227 then
      if s.hurt~=target or not s.taken or move.effect==89 and s.taken.category~=1
        or move.effect==144 and s.taken.category~=2 then return fail(b) end
      s.fixed=floor(s.taken.damage*(move.effect==227 and 1.5 or 2))
    elseif move.effect==189 and target.hp<=source.hp then return fail(b)
    elseif charge[move.effect] and not (move.effect==151 and Rules.weather(b)=="sun")
        and DSHooks.charges(b,source,target,move,slot~=nil and slot.id~=move.id) then
      local t,lifts=b.stages[target],move.effect==311
      if lifts and (t.substitute or t.hidden or own(b,target)==own(b,source)) then return fail(b) end
      if move.effect==145 then s[3]=min(6,(s[3] or 0)+1) end
      if Rules.held(b,source)==99 then
        Gear.spend(b,source)
      else
        s.charge={move=move,slot=slot}
        if charge[move.effect]~=true then s.hidden=charge[move.effect] end
        announce(b,source,target,move)
        if lifts then
          s.carrying,t.carried,t.hidden=target,source,"air"
          t.charge,t.lock=nil,nil
          Lines.both(b,"skyDrop",source,target)
        end
        return
      end
    end
  end
  local before=Attacks.before[move.effect]
  local no=before and before(b,source,target,move)
  if no then
    s.last,b.lastMove=move,move
    if no~="said" then
      announce(b,source,target,move,true)
      fail(b)
    end
    s.told=nil
    return
  end
  b.moveBefore=b.lastMove and b.lastMove.id
  s.last,b.lastMove=move,move
  local shape,weather=Attacks.shape[move.effect],Rules.weather(b)
  if shape then
    move=shape(b,source,target,move)
    if not move then s.told=nil return end
  elseif move.effect==135 then move=hidden(source,move)
  elseif move.effect==203 and weather then
    move=setmetatable({kind=element[weather],power=move.power*2},{__index=move})
  elseif move.effect==126 then
    move=setmetatable({power=magnitude()},{__index=move})
  end
  if Rules.ability(b,source)==96 and move.id~=165 and move.kind~=0 then -- Normalize
    move=setmetatable({kind=0},{__index=move})
  end
  s.action=move
  return move
end

function Rules.hits(b,source,move)
  local packed=move.hits or 0
  if packed==0 then return 1 end
  if move.effect==104 then b.stages[source].kick=0 end
  local lo,hi=packed%16,floor(packed/16)
  if move.effect==154 then
    local party=own(b,source) and b.p.party or b.foes
    local eligible={}
    for _,mon in ipairs(party or {}) do
      if mon.hp>0 and not mon.status then eligible[#eligible+1]=mon end
    end
    b.stages[source].team=eligible
    return max(1,#eligible)
  end
  if hi<=lo then return max(1,lo) end
  if Rules.ability(b,source)==92 then return hi end
  if packed==82 then
    local n=dice(8)
    return n<=3 and 2 or n<=6 and 3 or n-3
  end
  return dice(lo,hi)
end

function M.reach(b,target,move)
  local state=b.stages[target].hidden
  if state then return reach[state][move.effect] end
  return 1
end

function M.power(b,source,target,move)
  local e,p=move.effect,move.power
  local s,t=b.stages[source],b.stages[target]
  if e==99 then
    local n=floor(64*source.hp/source.maxHp)
    return n<=1 and 200 or n<=5 and 150 or n<=12 and 100 or n<=21 and 80 or n<=42 and 40 or 20
  elseif e==104 then
    s.kick=(s.kick or 0)+1
    return p*s.kick
  elseif e==121 or e==123 then
    local f=source.friendship or b.data:personal(source.id,source.form).friendship or 70
    return max(1,floor((e==121 and f or 255-f)*2/5))
  elseif e==151 and Rules.weather(b) and Rules.weather(b)~="sun" then return p/2
  elseif e==154 then
    local member=s.team and table.remove(s.team,1) or source
    return 5+floor(b.data:personal(member.id,member.form).base[2]/10)
  elseif e==190 then return max(1,floor(p*source.hp/source.maxHp))
  elseif e==196 then
    local w=Rules.weight(b,target)
    return w<100 and 20 or w<250 and 40 or w<500 and 60 or w<1000 and 80 or w<2000 and 100 or 120
  elseif e==219 then return min(150,1+floor(25*Rules.stat(b,target,4)/Rules.stat(b,source,4)))
  elseif e==235 then return ({200,80,60,50,40})[min(4,s.slot and s.slot.pp or 0)+1]
  elseif e==237 then return 1+floor(120*target.hp/target.maxHp)
  elseif e==245 then return min(200,60+20*raised(t))
  elseif e==291 then
    local ratio=Rules.weight(b,source)/Rules.weight(b,target)
    return ratio>=5 and 120 or ratio>=4 and 100 or ratio>=3 and 80 or ratio>=2 and 60 or 40
  elseif e==293 then
    local ratio=Rules.stat(b,source,4)/Rules.stat(b,target,4)
    return ratio>=4 and 150 or ratio>=3 and 120 or ratio>=2 and 80 or ratio>=1 and 60 or 40
  elseif e==305 then return 20+20*raised(s)
  elseif e==169 and (source.status==1 or (source.status or 0)>=4)
    or e==171 and target.status==1 or e==185 and s.hurt==target
    or e==217 and target.status==2 or e==221 and target.hp*2<=target.maxHp
    or e==230 and t.acted or e==231 and t.hurt or e==283 and (target.status or 0)>=5
    or e==310 and target.status or e==317 and (not source.item or source.item==0) then return p*2 end
  p=p*(M.reach(b,target,move) or 1)
  local special=Attacks.power[e]
  return special and special(b,source,target,move,p) or p
end

-- Attacks with a set amount of damage.
local set={[26]=true,[40]=true,[41]=true,[87]=true,[88]=true,[89]=true,[130]=true,[144]=true,[189]=true,[227]=true}
function Rules.isSet(move) return set[move.effect] or Attacks.fixed[move.effect]~=nil end

function Rules.baseDamage(b,source,target,move,amount,critical)
  local e=move.effect
  local field=side(b,target)
  if e==186 then
    b.stages[source].broke=(field.reflect or field.light) and true or nil
    field.reflect,field.light=nil,nil
  elseif not critical and Rules.ability(b,source)~=151
    and (move.category==1 and field.reflect or move.category==2 and field.light) then
    amount=max(1,floor(amount*(b.format and b.format~=0 and 2/3 or 0.5)))
  end
  if e==26 or e==89 or e==144 or e==227 then amount=b.stages[source].fixed or 0
  elseif e==40 then amount=max(1,floor(target.hp/2))
  elseif e==41 then amount=40
  elseif e==87 then amount=source.level
  elseif e==88 then amount=max(1,floor(source.level*dice(5,15)/10))
  elseif e==130 then amount=20
  elseif e==189 then amount=max(0,target.hp-source.hp)
  elseif Attacks.fixed[e] then amount=Attacks.fixed[e](b,source,target) end
  return amount
end

function Rules.absorb(b,source,target,move,amount)
  local e,t=move.effect,b.stages[target]
  t.subHit=nil
  if t.substitute and source~=target then
    t.subHit=min(t.substitute,amount)
    t.substitute=t.substitute-t.subHit
    if t.substitute==0 then t.substitute=nil end
    return 0
  end
  if e==101 or t.endure then
    if t.endure and amount>=target.hp then t.hung={"sturdy"} end
    amount=min(amount,max(0,target.hp-1))
  end
  return Rules.limitDamage(b,target,amount,source)
end

function Rules.damage(b,source,target,move,amount)
  return Rules.absorb(b,source,target,move,Rules.baseDamage(b,source,target,move,amount))
end

function Rules.trapped(b,mon)
  local s=b.stages[mon]
  if Rules.held(b,mon)==123 then return false end -- Shed Shell
  return s.rooted or active(b,s.trapper) or active(b,s.boundBy) or Rules.talents.holds(b,mon)
end

local function request(b,mon,forced,pass)
  local s=b.stages[mon]
  if mon.hp<=0 or forced and (s.rooted or Rules.ability(b,mon)==21) then return false end
  b.switching={mon=mon,forced=forced,pass=pass}
  if b.blown and b.blown:gone(mon) then b.fallen[mon]=true end
  return true
end

Rules.request=request

function Rules.switchRequest(b)
  local r=b.switching
  b.switching=nil
  if not r then return end
  if r.pass then side(b,r.mon).pass=b.stages[r.mon] end
  return r.mon,r.forced
end

-- Until mon leaves it has the target's shape, stats, stages and moves.
function Rules.transform(b,mon,target)
  local s,t=b.stages[mon],b.stages[target]
  b.borrowed=b.borrowed or {}
  if s.copy or t.copy or t.substitute or b.borrowed[mon] then return false end
  s.copy,s.transformed,s.look={id=target.id,form=target.form},true,target
  for i=2,6 do Rules.setRaw(b,mon,i,Rules.raw(b,target,i)) end
  for i=2,8 do s[i]=t[i] end
  s.kinds,s.ability,s.suppressed={Rules.types(b,target)},Rules.ability(b,target),nil
  s.mimic,s.disable,s.disabled,s.encore,s.encored,s.choice=nil,nil,nil,nil,nil,nil
  b.borrowed[mon]=mon.moves
  mon.moves={}
  for i,slot in ipairs(target.moves) do mon.moves[i]={id=slot.id,pp=min(5,b:move(slot.id).pp)} end
  Lines.both(b,"transform",mon,target)
  return true
end

local function giveBack(b,mon)
  if b.borrowed and b.borrowed[mon] then mon.moves,b.borrowed[mon]=b.borrowed[mon],nil end
end

-- mon goes back into its ball, or has fainted.
function Rules.leave(b,mon)
  if not mon or not b.stages[mon] then return end
  Rules.land(b,mon)
  Rules.talents.leave(b,mon)
  giveBack(b,mon)
  b.stages[mon]={}
end

-- Nothing borrowed outlasts the battle.
function Rules.finish(b)
  local mons={}
  for mon in pairs(b.borrowed or {}) do mons[#mons+1]=mon end
  for _,mon in ipairs(mons) do giveBack(b,mon) end
  for _,party in ipairs({b.p and b.p.party or {},b.duel and b.foes or {}}) do
    for _,mon in ipairs(party) do
      if b.stages and b.stages[mon] and Rules.ability(b,mon)==30 and mon.hp>0 then Rules.cure(b,mon) end
    end
  end
  Gear.restore(b)
end

local function arrive(b,mon)
  if mon.hp>0 and b.stages[mon] then Rules.talents.arrive(b,mon) end
  Rules.berry(b,mon)
end

-- While several come in at once their Abilities wait for the last of them.
function Rules.hold(b) b.arrivals=b.arrivals or {} end
function Rules.arrive(b)
  local list,speed,place=b.arrivals or {},{},{}
  b.arrivals=nil
  for i,mon in ipairs(Rules.field(b)) do place[mon]=i end
  for _,mon in ipairs(list) do speed[mon],place[mon]=Rules.stat(b,mon,4),place[mon] or 9 end
  table.sort(list,function(a,c)
    if speed[a]~=speed[c] then return speed[a]>speed[c] end
    return place[a]<place[c]
  end)
  for _,mon in ipairs(list) do if Rules.active(b,mon) then arrive(b,mon) end end
end

local blessings={healingWish=true,lunarDance=true}
local function bless(b,mon,f)
  local lane=Rules.lane(b,mon)
  local kind=f.blessing and f.blessing[lane]
  if not blessings[kind] then return end
  f.blessing[lane]=nil
  Lines.tell(b,kind,mon)
  Rules.cure(b,mon)
  Rules.heal(b,mon,mon.maxHp)
  if kind=="lunarDance" then for _,slot in ipairs(mon.moves) do slot.pp=b.data:pp(slot) end end
end

function Rules.enter(b,mon)
  local f,s=side(b,mon),b.stages[mon]
  s.came=b.acting and b.turn or 0
  if b.kind=="tutorial" then return end
  bless(b,mon,f)
  if f.pass then
    for i=2,8 do s[i]=f.pass[i] end
    for _,key in ipairs({"substitute","ring","rooted","seed","confused","magnet","perish",
        "cursed","focus","embargo","healBlock","telekinesis","suppressed","raw","aim"}) do
      s[key]=f.pass[key]
    end
    f.pass=nil
  end
  local ability=Rules.ability(b,mon)
  if f.rocks and ability~=98 then
    local factor=Rules.multiplier(b,{kind=5},mon)
    if factor>0 then
      mon.hp=max(0,mon.hp-max(1,floor(mon.maxHp*factor/8)))
      b:notify(mon,854)
    end
  end
  if mon.hp==0 then return end
  if Rules.grounded(b,mon) then
    if f.spikes and ability~=98 then
      mon.hp=max(0,mon.hp-max(1,floor(mon.maxHp/({8,6,4})[f.spikes])))
    end
    if f.toxic and mon.hp>0 then
      if is(b,mon,3) then f.toxic=nil
      elseif not f.safeguard then afflict(b,mon,5,{minTurns=f.toxic==2 and 15 or 0}) end
    end
  end
  if b.arrivals then b.arrivals[#b.arrivals+1]=mon
  else arrive(b,mon) end
end

local screens={[35]="light",[46]="mist",[65]="reflect",[124]="safeguard",[225]="tailwind"}
local hazard={[112]="spikes",[249]="toxic",[266]="rocks"}
local layers={spikes=3,toxic=2,rocks=1}
local aimless={[28]=true}
local function clearStages(s)
  for i=2,8 do s[i]=nil end
end

function M.status(b,source,target,move)
  local e=move.effect
  local s,t=b.stages[source],b.stages[target]
  local f=side(b,source)
  local special=Status[e]
  if special then
    if source~=target and t.substitute and Rules.aimed(move) and not Rules.flag(move,"through") then return false end
    return special(b,source,target,move) and true or false
  end
  if weather[e] then
    if b.weather==weather[e] then return false end
    b.weather,b.weatherTurns,b.fieldWeather=weather[e],HeldItems.weather(b,source,weather[e]),nil
    Lines.field(b,b.weather)
  elseif screens[e] then
    if f[screens[e]] then return false end
    f[screens[e]]=e==225 and 4 or (e==35 or e==65) and HeldItems.screen(b,source) or 5
  elseif hazard[e] then
    local other=b.sides[own(b,source) and 2 or 1]
    local key=hazard[e]
    if other[key]==layers[key] then return false end
    other[key]=(other[key] or 0)+1
  elseif e==25 then
    for mon,stage in pairs(b.stages) do if active(b,mon) then clearStages(stage) end end
  elseif e==37 then
    if source.status==2 or source.hp>=source.maxHp or s.healBlock
      or Rules.ability(b,source)==15 or Rules.ability(b,source)==72 then return false end
    Rules.cure(b,source)
    source.status,source.sleepTurns=2,2
    Rules.heal(b,source,source.maxHp)
    Rules.berry(b,source)
  elseif e==79 then
    local cost=max(1,floor(source.maxHp/4))
    if s.substitute or source.hp<=cost then return false end
    source.hp,s.substitute=source.hp-cost,cost
    b:notify(source,785)
  elseif e==114 then
    for mon,stage in pairs(b.stages) do
      if active(b,mon) and not stage.perish and Rules.ability(b,mon)~=43 then stage.perish=4 end
    end
  elseif e==116 then s.endure=true
  elseif e==127 then return request(b,source,false,true)
  elseif e==132 then
    return Rules.heal(b,source,source.maxHp*(Rules.weather(b)=="sun" and 2/3 or Rules.weather(b) and 1/4 or 1/2))
  elseif e==143 then
    for i=2,8 do s[i]=t[i] end
  elseif e==181 then s.rooted=true
  elseif e==251 then s.ring=true
  elseif e==252 then s.magnet=5
  elseif move.category==0 and source~=target and t.substitute and Rules.aimed(move) and not aimless[e] then return false
  elseif e==28 then return request(b,target,true)
  elseif e==82 then
    if not s.slot or not copyable(t.last) then return false end
    s.mimic={slot=s.slot,move=t.last,pp=5}
  elseif e==84 then
    if t.seed or is(b,target,11) then return false end
    t.seed=source
  elseif e==86 or e==90 then
    if not t.last or t.last.id==165 then return false end
    if e==86 then t.disable,t.disabled=4,t.last.id
    else t.encore,t.encored=3,t.last.id end
  elseif e==91 then
    local hp=floor((source.hp+target.hp)/2)
    source.hp,target.hp=min(source.maxHp,hp),min(target.maxHp,hp)
  elseif e==106 then t.trapper=source
  elseif e==113 then
    t.identified=true
    b:notify(target,369)
  elseif e==165 then t.torment=true
  elseif e==175 then t.taunt=3
  elseif e==187 then
    if target.status or t.yawn or side(b,target).safeguard then return false end
    t.yawn=2
  elseif e==236 then t.healBlock=5
  else return nil end
  return true
end

function M.afterHit(b,source,target,move,blocked,damage)
  local s,t=b.stages[source],b.stages[target]
  local e=move.effect
  if not blocked and damage>0 then
    t.hurt,t.taken=source,{damage=damage,category=move.category}
    if t.charge and t.charge.stored then t.charge.stored=t.charge.stored+damage end
    if t.rage and target.hp>0 and Rules.room(b,target,1,1) then
      t[2]=(t[2] or 0)+1
      Lines.tell(b,"rage",target)
    end
    if target.hp==0 and own(b,source)~=own(b,target) then
      if t.grudge and s.slot then
        s.slot.pp=0
        Lines.tell(b,"grudged",source,Lines.move(b,s.slot.id))
      end
      if t.bond and source.hp>0 then
        source.hp=0
        Lines.tell(b,"bondTook",target)
      end
    end
  end
  if e==80 then s.recharge=s.slot
  elseif e==228 then request(b,source,false)
  elseif e==129 then
    local f=side(b,source)
    f.spikes,f.toxic,f.rocks=nil,nil,nil
    s.seed,s.boundBy,s.bind=nil,nil,nil
  elseif not blocked and target.hp>0 then
    if e==313 then request(b,target,true)
    elseif e==314 and target.item and target.item>=149 and target.item<=212
        and Rules.ability(b,target)~=60 then
      local id=target.item
      Gear.hand(b,target,nil)
      Lines.tell(b,"burnt",target,Lines.item(b,id))
    elseif e==304 then clearStages(t)
    elseif e==171 and target.status==1 or e==217 and target.status==2 then
      target.status,target.sleepTurns=nil,nil
    elseif (e==42 or e==261) and not t.bind then
      local turns,tight=HeldItems.bind(b,source,dice(move.minTurns,move.maxTurns)-1)
      t.boundBy,t.bind,t.tight=source,turns,tight
    end
  end
end

-- What an attack does to a target that it really hit.
function M.landed(b,source,target,move,damage)
  local hit=Attacks.hit[move.effect]
  if hit and damage>0 then hit(b,source,target,move,damage) end
end
function M.finish(b,source,target,move)
  local after=Attacks.after[move.effect]
  if after then after(b,source,target,move) end
end
-- Whether an attack that needs something would only fail, for trainers.
local needs={8,38,92,222,233,246,292}
for i,e in ipairs(needs) do needs[i]=nil needs[-e]=true end
function Rules.useless(b,source,target,move)
  if move.effect==158 then return (b.stages[source].deeds or 0)>0 end
  return needs[-move.effect] and Attacks.before[move.effect](b,source,target,move) and true or false
end

-- It missed, was blocked or can't do anything to its target.
function Rules.missed(b,source,target,move,immune)
  local s,miss=b.stages[source],Attacks.miss[move.effect]
  if miss then miss(b,source,target,move) end
  if s.lock and s.lock.kind=="rampage" then
    if immune then s.lock=nil else Attacks.after[27](b,source) end
  end
end

function M.residual(b,mon)
  local s=b.stages[mon]
  local ability=Rules.ability(b,mon)
  if s.ring then Rules.heal(b,mon,HeldItems.drain(b,mon,mon.maxHp/16),604) end
  if s.rooted then Rules.heal(b,mon,HeldItems.drain(b,mon,mon.maxHp/16),739) end
  if s.perish==1 then mon.hp=0 end
  if s.yawn==1 and not side(b,mon).safeguard and mon.hp>0 then afflict(b,mon,2,{}) end
  if ability~=98 and mon.hp>0 then
    if s.seed then
      local loss=min(mon.hp,max(1,floor(mon.maxHp/8)))
      local eater=active(b,s.seed) and s.seed or own(b,mon) and b.foe or b.hero
      mon.hp=mon.hp-loss
      if ability==64 then Rules.hurt(b,eater,loss,"hurt")
      else Rules.heal(b,eater,HeldItems.drain(b,eater,loss)) end
    end
    if s.nightmare then
      if mon.status~=2 then s.nightmare=nil else Rules.hurt(b,mon,mon.maxHp/4,"nightmareHurt") end
    end
    if s.cursed then Rules.hurt(b,mon,mon.maxHp/4,"cursed") end
    local function chip() mon.hp=max(0,mon.hp-max(1,floor(mon.maxHp/16))) end
    local weather=Rules.weather(b)
    if active(b,s.boundBy) then chip() if s.tight then chip() end end
    if ability~=142 and (weather=="sand" and ability~=8 and ability~=146 and ability~=159
        and not is(b,mon,4) and not is(b,mon,5) and not is(b,mon,8)
        or weather=="hail" and ability~=81 and ability~=115 and not is(b,mon,14)) then chip() end
  end
  if s.lock and s.lock.kind=="uproar" and mon.hp>0 then
    s.lock.left=s.lock.left-1
    Lines.tell(b,s.lock.left>0 and "uproaring" or "calmed",mon)
    if s.lock.left<=0 then s.lock=nil end
  end
  for _,key in ipairs({"embargo","telekinesis"}) do
    if s[key]==1 and mon.hp>0 then Lines.tell(b,key.."End",mon) end
    countdown(s,key)
  end
  countdown(s,"charged")
  if s.aim then s.aim.turns=s.aim.turns-1 if s.aim.turns<=0 then s.aim=nil end end
  for _,key in ipairs({"taunt","disable","encore","healBlock","magnet","yawn","perish","bind"}) do
    countdown(s,key)
  end
  if not s.bind or not active(b,s.boundBy) then s.bind,s.boundBy=nil,nil end
  if not active(b,s.trapper) then s.trapper=nil end
end

-- Wishes come true and attacks that were foreseen strike, whoever is there.
function Rules.delayed(b)
  for _,mon in ipairs(Rules.field(b)) do
    local f,lane=side(b,mon),Rules.lane(b,mon)
    local wish=f.wishes and f.wishes[lane]
    if wish then
      wish.turns=wish.turns-1
      if wish.turns<=0 then
        f.wishes[lane]=nil
        if mon.hp>0 and mon.hp<mon.maxHp then
          Lines.tell(b,"wish",wish.mon)
          Rules.heal(b,mon,wish.hp)
        end
      end
    end
    local seen=f.foretold and f.foretold[lane]
    if seen then
      seen.turns=seen.turns-1
      if seen.turns<=0 then
        f.foretold[lane]=nil
        if mon.hp>0 then M.strikeLater(b,mon,seen) end
      end
    end
  end
end

function M.strikeLater(b,target,seen)
  local source,move=seen.source,seen.move
  b.stages[source]=b.stages[source] or {}
  Lines.tell(b,"foretold",target,move.name)
  if not Rules.accurate(b,source,target,move) then return b:notify(target,213) end
  if Rules.multiplier(b,move,target,source)==0 then return b:notify(target,210) end
  b.foretelling=true
  local old=target.hp
  local damage=b:blow(source,target,move,Rules.critical(b,source,target,move))
  target.hp=max(0,old-Rules.absorb(b,source,target,move,damage))
  b.foretelling=nil
  b:say("",{kind="drain",target=target,old=old})
  local t=b.stages[target]
  if t.subHit then b:notify(target,t.substitute and 791 or 794) end
  if t.hung then
    Lines.tell(b,t.hung[1],target,t.hung[2] and Lines.item(b,t.hung[2]))
    t.hung=nil
  end
  Rules.berry(b,target)
end

function M.tick(b)
  for _,s in pairs(b.stages) do
    s.endure,s.hurt,s.taken,s.acted=nil,nil,nil,nil
    s.centre,s.coat,s.snatching,s.helped,s.roost,s.startled,s.hurried=nil,nil,nil,nil,nil,nil,nil
  end
  countdown(b,"weatherTurns")
  if not b.weatherTurns and b.weather~=b.fieldWeather then
    Lines.field(b,b.weather.."End")
    b.weather=nil
  end
  for i,f in ipairs(b.sides or {}) do
    for _,key in pairs(screens) do countdown(f,key) end
    if f.luckyChant==1 then Lines.team(b,"luckyChantEnd",i==1 and b.hero or b.foe) end
    countdown(f,"luckyChant")
    f.pass,f.quickGuard,f.wideGuard=nil,nil,nil
  end
  b.queue,b.fleeing,b.acting=nil,nil,nil
end

-- The tables of single effects need the rest of Rules.
function M.extend()
  Status=require("src.core.game5.battle.StatusMoves")(Rules,M)
  Attacks=require("src.core.game5.battle.AttackMoves")(Rules,M,HeldItems)
end

return M
end
