-- Effect numbers and packed hit counts come from a/0/2/1. Keep move rows
-- immutable. State shared by a side survives switching, stages do not.
local DSHooks=require("src.mods.DSHooks")
local Gear=require("src.core.game5.battle.Gear")
local dice=require("src.core.game5.battle.Random").dice
local floor,max,min=math.floor,math.max,math.min
local weather={[115]="sand",[136]="rain",[137]="sun",[164]="hail"}
local element={sand=5,rain=10,sun=9,hail=14}
local charge={[39]=true,[75]=true,[145]=true,[151]=true,[155]="air",
  [255]="water",[256]="ground",[263]="air",[272]="shadow",[331]=true,[332]=true}
local reach={ground={[126]=2,[147]=2},water={[257]=2,[261]=2},
  air={[149]=2,[152]=1,[337]=1},shadow={}}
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

return function(Rules,afflict,is)
local M={side=side}

function Rules.reset(b)
  b.sides={{},{}}
  b.weather,b.weatherTurns,b.lastMove,b.switching=nil,nil,nil,nil
  b.trickRoom,b.waterSport=nil,nil
end

function Rules.forced(b,mon)
  local s=b.stages[mon]
  return s.charge and s.charge.slot or s.recharge
end

function Rules.canUse(b,mon,slot)
  local s=b.stages[mon]
  if s and s.mimic and slot==s.mimic.slot then return s.mimic.pp>0 end
  if not Gear.canUse(b,mon,slot) then return false end
  if not s then return true end
  if s.disable and s.disabled==slot.id or s.encore and s.encored~=slot.id
    or s.torment and s.last and s.last.id==slot.id then return false end
  return not s.taunt or b:move(slot.id).category~=0
end

local function announce(b,source,target,move)
  local variant=own(b,source) and 0 or b.trainer and 2 or 1
  b:say(b:msg(13,3*move.id+variant,b:label(source)),{kind="move",source=source,target=target,move=move,charge=true})
end

function Rules.prepare(b,source,target,slot,extra,called)
  local s=b.stages[source]
  if extra then return s.action end
  s.gemMove=nil
  local charging=not called and s.charge
  s.action,s.charge,s.hidden,s.acted=nil,nil,nil,true
  if s.recharge and not called then
    s.recharge=nil
    b:notify(source,848)
    return
  end
  if not called and not Rules.canAct(b,source) then return end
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
        slot.pp=slot.pp-1
      end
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
    elseif charge[move.effect] and not (move.effect==151 and b.weather=="sun")
        and DSHooks.charges(b,source,target,move,slot~=nil and slot.id~=move.id) then
      if move.effect==145 then s[3]=min(6,(s[3] or 0)+1) end
      if Rules.held(b,source)==99 then
        source.item=nil
      else
        s.charge={move=move,slot=slot}
        if charge[move.effect]~=true then s.hidden=charge[move.effect] end
        announce(b,source,target,move)
        return
      end
    end
  end
  b.moveBefore=b.lastMove and b.lastMove.id
  s.last,b.lastMove=move,move
  if move.effect==135 then move=hidden(source,move)
  elseif move.effect==203 and b.weather then
    move=setmetatable({kind=element[b.weather],power=move.power*2},{__index=move})
  elseif move.effect==126 then
    move=setmetatable({power=magnitude()},{__index=move})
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
  elseif e==151 and b.weather and b.weather~="sun" then return p/2
  elseif e==154 then
    local member=s.team and table.remove(s.team,1) or source
    return 5+floor(b.data:personal(member.id,member.form).base[2]/10)
  elseif e==190 then return max(1,floor(p*source.hp/source.maxHp))
  elseif e==196 then
    local w=b.data:personal(target.id,target.form).weight
    return w<100 and 20 or w<250 and 40 or w<500 and 60 or w<1000 and 80 or w<2000 and 100 or 120
  elseif e==219 then return min(150,1+floor(25*Rules.stat(b,target,4)/Rules.stat(b,source,4)))
  elseif e==235 then return ({200,80,60,50,40})[min(4,s.slot and s.slot.pp or 0)+1]
  elseif e==237 then return 1+floor(120*target.hp/target.maxHp)
  elseif e==245 then return min(200,60+20*raised(t))
  elseif e==291 then
    local ratio=b.data:personal(source.id,source.form).weight/max(1,b.data:personal(target.id,target.form).weight)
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
  return p*(M.reach(b,target,move) or 1)
end

function Rules.baseDamage(b,source,target,move,amount)
  local e=move.effect
  local field=side(b,target)
  if e==186 then
    b.stages[source].broke=(field.reflect or field.light) and true or nil
    field.reflect,field.light=nil,nil
  elseif move.category==1 and field.reflect or move.category==2 and field.light then
    amount=max(1,floor(amount*(b.format and b.format~=0 and 2/3 or 0.5)))
  end
  if e==26 or e==89 or e==144 or e==227 then amount=b.stages[source].fixed or 0
  elseif e==40 then amount=max(1,floor(target.hp/2))
  elseif e==41 then amount=40
  elseif e==87 then amount=source.level
  elseif e==88 then amount=max(1,floor(source.level*dice(5,15)/10))
  elseif e==130 then amount=20
  elseif e==189 then amount=max(0,target.hp-source.hp) end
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
  if e==101 or t.endure then amount=min(amount,max(0,target.hp-1)) end
  return Rules.limitDamage(b,target,amount)
end

function Rules.damage(b,source,target,move,amount)
  return Rules.absorb(b,source,target,move,Rules.baseDamage(b,source,target,move,amount))
end

function Rules.trapped(b,mon)
  local s=b.stages[mon]
  return s.rooted or active(b,s.trapper) or active(b,s.boundBy)
end

local function request(b,mon,forced,pass)
  local s=b.stages[mon]
  if mon.hp<=0 or forced and (s.rooted or Rules.ability(b,mon)==21) then return false end
  b.switching={mon=mon,forced=forced,pass=pass}
  if b.blown and b.blown:gone(mon) then b.fallen[mon]=true end
  return true
end

function Rules.switchRequest(b)
  local r=b.switching
  b.switching=nil
  if not r then return end
  if r.pass then side(b,r.mon).pass=b.stages[r.mon] end
  return r.mon,r.forced
end

function Rules.enter(b,mon)
  local f,s=side(b,mon),b.stages[mon]
  if f.pass then
    for i=2,8 do s[i]=f.pass[i] end
    for _,key in ipairs({"substitute","ring","rooted","seed","confused","magnet","perish"}) do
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
  if s.rooted or (not is(b,mon,2) and ability~=26 and mon.item~=541 and not s.magnet) then
    if f.spikes and ability~=98 then
      mon.hp=max(0,mon.hp-max(1,floor(mon.maxHp/({8,6,4})[f.spikes])))
    end
    if f.toxic and mon.hp>0 then
      if is(b,mon,3) then f.toxic=nil
      elseif not f.safeguard then afflict(b,mon,5,{minTurns=f.toxic==2 and 15 or 0}) end
    end
  end
  Rules.berry(b,mon)
end

local screens={[35]="light",[46]="mist",[65]="reflect",[124]="safeguard",[225]="tailwind"}
local hazard={[112]="spikes",[249]="toxic",[266]="rocks"}
local layers={spikes=3,toxic=2,rocks=1}
local function clearStages(s)
  for i=2,8 do s[i]=nil end
end

function M.status(b,source,target,move)
  local e=move.effect
  local s,t=b.stages[source],b.stages[target]
  local f=side(b,source)
  if weather[e] then
    if b.weather==weather[e] then return false end
    b.weather,b.weatherTurns,b.fieldWeather=weather[e],5,nil
  elseif screens[e] then
    if f[screens[e]] then return false end
    f[screens[e]]=e==225 and 4 or 5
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
    return Rules.heal(b,source,source.maxHp*(b.weather=="sun" and 2/3 or b.weather and 1/4 or 1/2))
  elseif e==143 then
    for i=2,8 do s[i]=t[i] end
  elseif e==181 then s.rooted=true
  elseif e==251 then s.ring=true
  elseif e==252 then s.magnet=5
  elseif move.category==0 and source~=target and t.substitute and move.target~=7 and e~=28 then return false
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
  elseif e==113 then t.identified=true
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
        and Rules.ability(b,target)~=60 then target.item=nil
    elseif e==304 then clearStages(t)
    elseif e==171 and target.status==1 or e==217 and target.status==2 then
      target.status,target.sleepTurns=nil,nil
    elseif (e==42 or e==261) and not t.bind then
      t.boundBy,t.bind=source,dice(move.minTurns,move.maxTurns)-1
    end
  end
end

function M.residual(b,mon)
  local s=b.stages[mon]
  local ability=Rules.ability(b,mon)
  if s.ring or s.rooted then Rules.heal(b,mon,mon.maxHp/16) end
  if s.perish==1 then mon.hp=0 end
  if s.yawn==1 and not side(b,mon).safeguard and mon.hp>0 then afflict(b,mon,2,{}) end
  if ability~=98 and mon.hp>0 then
    if s.seed then
      local loss=min(mon.hp,max(1,floor(mon.maxHp/8)))
      mon.hp=mon.hp-loss
      Rules.heal(b,active(b,s.seed) and s.seed or own(b,mon) and b.foe or b.hero,loss)
    end
    local function chip() mon.hp=max(0,mon.hp-max(1,floor(mon.maxHp/16))) end
    if active(b,s.boundBy) then chip() end
    if ability~=142 and (b.weather=="sand" and ability~=8 and ability~=146 and ability~=159
        and not is(b,mon,4) and not is(b,mon,5) and not is(b,mon,8)
        or b.weather=="hail" and ability~=81 and ability~=115 and not is(b,mon,14)) then chip() end
  end
  for _,key in ipairs({"taunt","disable","encore","healBlock","magnet","yawn","perish","bind"}) do
    countdown(s,key)
  end
  if not s.bind or not active(b,s.boundBy) then s.bind,s.boundBy=nil,nil end
  if not active(b,s.trapper) then s.trapper=nil end
end

function M.tick(b)
  for _,s in pairs(b.stages) do
    s.endure,s.hurt,s.taken,s.acted=nil,nil,nil,nil
  end
  countdown(b,"weatherTurns")
  if not b.weatherTurns and b.weather~=b.fieldWeather then b.weather=nil end
  for _,f in ipairs(b.sides or {}) do
    for _,key in pairs(screens) do countdown(f,key) end
    f.pass=nil
  end
end

return M
end
