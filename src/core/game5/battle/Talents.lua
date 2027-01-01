-- Abilities that act by themselves: on entering, around a hit and at the end
-- of a turn. Those that only change a number are where the number is made.
local Gear=require("src.core.game5.battle.Gear")
local Lines=require("src.core.game5.battle.Lines")
local dice=require("src.core.game5.battle.Random").dice
local floor,max,min=math.floor,math.max,math.min
local Talents={}

return function(Rules)
local afflict,change=Rules.afflict,Rules.change
local function of(b,mon) return Rules.ability(b,mon) end

local function show(b,mon) Lines.field(b,"ability",b:label(mon),Lines.abilityName(b,of(b,mon))) end
Talents.show=show

-- Multitype, Zen Mode, Illusion and the like belong to their species.
local own={[59]=true,[121]=true,[122]=true,[149]=true,[150]=true,[161]=true}
function Talents.copyable(id) return id~=0 and id~=25 and id~=36 and not own[id] end
function Talents.fixed(id) return id==121 end

-- ------- coming in and leaving

local sky={[2]="rain",[45]="sand",[70]="sun",[117]="hail"}
local broken={[104]="moldBreaker",[163]="turboblaze",[164]="teravolt"}
local ohko={[38]=150,[26]=80}
local function strength(move)
  if move.category==0 then return 0 end
  return ohko[move.effect] or move.effect==89 and 120 or move.effect==144 and 120 or move.effect==227 and 120
    or move.power>1 and move.power or 80
end

function Talents.arrive(b,mon)
  if mon.hp<=0 then return end
  local ability,s=of(b,mon),b.stages[mon]
  local foes=Rules.foes(b,mon)
  if ability==36 then
    local seen={}
    for _,foe in ipairs(foes) do if Talents.copyable(of(b,foe)) then seen[#seen+1]=foe end end
    local foe=#seen>0 and seen[dice(#seen)]
    if not foe then return end
    s.ability=of(b,foe)
    Lines.tell(b,"trace",foe,Lines.abilityName(b,s.ability))
    return Talents.arrive(b,mon)
  elseif ability==150 then
    local foe=foes[1]
    if foe and not b.stages[foe].substitute then Rules.transform(b,mon,foe) end
  elseif ability==22 then
    if #foes==0 then return end
    show(b,mon)
    for _,foe in ipairs(foes) do
      if not b.stages[foe].substitute then
        change(b,mon,foe,1,-1)
        Rules.berry(b,foe)
      end
    end
  elseif sky[ability] then
    if b.weather==sky[ability] and not b.weatherTurns then return end
    show(b,mon)
    b.weather,b.weatherTurns,b.fieldWeather=sky[ability],nil,sky[ability]
    Lines.field(b,sky[ability])
  elseif ability==88 then
    local defense,special=0,0
    for _,foe in ipairs(foes) do defense,special=defense+Rules.stat(b,foe,3),special+Rules.stat(b,foe,6) end
    if #foes==0 then return end
    show(b,mon)
    change(b,mon,mon,defense<special and 1 or 3,1)
  elseif ability==107 then
    for _,foe in ipairs(foes) do
      for _,slot in ipairs(foe.moves) do
        local move=b:move(slot.id)
        if move.category~=0 and (Rules.multiplier(b,move,mon,foe)>1 or move.effect==38) then
          return Lines.tell(b,"anticipation",mon)
        end
      end
    end
  elseif ability==108 then
    local best,whose,most
    for _,foe in ipairs(foes) do
      for _,slot in ipairs(foe.moves) do
        local move=b:move(slot.id)
        if not most or strength(move)>most then best,whose,most=move,foe,strength(move) end
      end
    end
    if best then Lines.tell(b,"forewarn",whose,best.name) end
  elseif ability==119 then
    for _,foe in ipairs(foes) do
      if foe.item and foe.item~=0 then return Lines.tell(b,"frisk",mon,Lines.item(b,foe.item)) end
    end
  elseif ability==46 then Lines.tell(b,"pressure",mon)
  elseif broken[ability] then Lines.tell(b,broken[ability],mon)
  elseif ability==127 then Lines.team(b,"unnerve",foes[1] or mon)
  elseif ability==112 then
    s.slow=5
    Lines.tell(b,"slowStart",mon)
  end
end

function Talents.leave(b,mon)
  local ability=of(b,mon)
  if mon.hp<=0 then return end
  if ability==30 then Rules.cure(b,mon)
  elseif ability==144 then mon.hp=min(mon.maxHp,mon.hp+max(1,floor(mon.maxHp/3))) end
end

-- ------- taking in an attack

local drinks={[10]=12,[11]=10,[87]=10}
local lifts={[31]={12,3},[114]={10,3},[78]={12,5},[157]={11,1}}
-- Returns true when the target's Ability feeds on the move. tell comes first
-- and says which move it was.
function Talents.takes(b,source,target,move,tell)
  if source==target or not Rules.aimed(move) then return false end
  local ability=Rules.against(b,source,target)
  if ability==43 and Rules.flag(move,"sound") then
    tell()
    show(b,target)
    b:notify(target,210)
    return true
  end
  if ability==140 and move.category~=0 and Rules.ally(b,source)==target then
    tell()
    Lines.tell(b,469,target)
    return true
  end
  if ability==5 and move.effect==38 then
    tell()
    show(b,target)
    b:notify(target,210)
    return true
  end
  local kind=move.kind
  if ability==18 and kind==9 and (move.category~=0 or move.effect==167) then
    tell()
    b.stages[target].kindled=true
    show(b,target)
    Lines.tell(b,"kindled",target)
    return true
  elseif drinks[ability]==kind then
    tell()
    show(b,target)
    if not Rules.heal(b,target,target.maxHp/4) then b:notify(target,210) end
    return true
  elseif lifts[ability] and lifts[ability][1]==kind then
    tell()
    show(b,target)
    if Rules.room(b,target,lifts[ability][2],1) then change(b,target,target,lifts[ability][2],1)
    else b:notify(target,210) end
    return true
  end
  return false
end

-- Lightningrod and Storm Drain draw single-target moves to their owner.
function Talents.draws(b,source,target,move)
  if not b.format or b.format~=1 and b.format~=2 then return target end
  local user=of(b,source)
  if user==104 or user==163 or user==164 or not target or target==source then return target end
  local rod=move.kind==12 and 31 or move.kind==10 and 114
  if not rod or of(b,target)==rod then return target end
  for _,foe in ipairs(Rules.foes(b,source)) do
    if of(b,foe)==rod and Rules.near(b,source,foe) then return foe end
  end
  return target
end

-- ------- after a hit

local touch={[9]={1},[38]={5},[49]={4},[27]={5,1,2}}
function Talents.struck(b,source,target,move,critical)
  if source==target then return end
  local ability,contact=of(b,target),Rules.flag(move,"contact")
  local s=b.stages[target]
  if contact and source.hp>0 then
    local row=touch[ability]
    if row and not source.status and dice(100)<=30 then
      local kind=row[row[2] and dice(3) or 1]
      if Rules.canAfflict(b,source,kind) then
        show(b,target)
        afflict(b,source,kind,{},target)
      end
    elseif ability==56 and target.hp>0 and Rules.canLove(b,target,source) and dice(100)<=30 then
      show(b,target)
      Rules.love(b,target,source)
    elseif (ability==24 or ability==160) and of(b,source)~=98 then
      show(b,target)
      Rules.hurt(b,source,source.maxHp/8,"hurt")
    elseif ability==106 and target.hp<=0 and of(b,source)~=98 and not Talents.damp(b) then
      show(b,target)
      Rules.hurt(b,source,source.maxHp/4,"hurt")
    elseif ability==152 and of(b,source)~=152 and not Talents.fixed(of(b,source)) then
      show(b,target)
      b.stages[source].ability=152
      Lines.tell(b,"mummy",source)
    elseif ability==124 and target.hp>0 and source.item and source.item~=0 and not target.item
        and of(b,source)~=60 and not Gear.fixed(source,source.item) and Rules.mayTake(b,target) then
      local id=source.item
      show(b,target)
      Gear.hand(b,source,nil)
      Gear.hand(b,target,id)
      Lines.tell(b,"pickpocket",source,Lines.item(b,id))
    end
    if of(b,source)==143 and target.hp>0 and dice(100)<=30 and Rules.canAfflict(b,target,5) then
      show(b,source)
      afflict(b,target,5,{},source)
    end
  end
  if ability==130 and source.hp>0 and not b.stages[source].disable and b.stages[source].slot
      and b.stages[source].last and dice(100)<=30 then
    local last=b.stages[source].last
    show(b,target)
    b.stages[source].disable,b.stages[source].disabled=4,last.id
    Lines.tell(b,"disabled",source,last.name)
  end
  if target.hp>0 then
    if ability==16 and move.id~=165 and not Rules.is(b,target,move.kind) then
      show(b,target)
      s.kinds={move.kind,move.kind}
      Lines.tell(b,"newType",target,Lines.kind(b,move.kind))
    elseif ability==133 and move.category==1 then
      show(b,target)
      change(b,target,target,2,-1)
      change(b,target,target,5,1)
    elseif ability==154 and move.kind==16 and Rules.room(b,target,1,1) then
      show(b,target)
      change(b,target,target,1,1)
    elseif ability==155 and (move.kind==16 or move.kind==7 or move.kind==6) and Rules.room(b,target,5,1) then
      show(b,target)
      change(b,target,target,5,1)
    elseif ability==83 and critical and (s[2] or 0)<6 then
      show(b,target)
      s[2]=6
      b:notify(target,69,{kind="status",target=target,up=true,changed=true})
    end
  elseif of(b,source)==153 and source.hp>0 and Rules.room(b,source,1,1) then
    show(b,source)
    change(b,source,source,1,1)
  end
end

function Talents.damp(b)
  for _,mon in ipairs(Rules.field(b)) do if mon.hp>0 and of(b,mon)==6 then return mon end end
end

-- ------- the end of a turn

function Talents.residual(b,mon)
  local ability,s=of(b,mon),b.stages[mon]
  local weather=Rules.weather(b)
  if mon.hp<=0 then return end
  local function heal(divisor)
    if mon.hp<mon.maxHp and not s.healBlock then
      show(b,mon)
      Rules.heal(b,mon,mon.maxHp/divisor)
    end
  end
  if ability==44 and weather=="rain" or ability==115 and weather=="hail" then heal(16)
  elseif ability==87 and weather=="rain" then heal(8)
  elseif (ability==87 or ability==94) and weather=="sun" then
    show(b,mon)
    Rules.hurt(b,mon,mon.maxHp/8,"hurt")
  elseif mon.status and (ability==93 and weather=="rain" or ability==61 and dice(100)<=30) then
    show(b,mon)
    Rules.cure(b,mon)
    Lines.tell(b,"cured",mon)
  elseif ability==131 then
    local mate=Rules.ally(b,mon)
    if mate and mate.status and dice(100)<=30 then
      show(b,mon)
      Rules.cure(b,mate)
      Lines.tell(b,"cured",mate)
    end
  elseif ability==3 then
    if s.came~=b.turn and Rules.room(b,mon,5,1) then
      show(b,mon)
      change(b,mon,mon,5,1)
    end
  elseif ability==141 then
    local up,down={},{}
    for which=1,7 do if Rules.room(b,mon,which,1) then up[#up+1]=which end end
    local rise=#up>0 and up[dice(#up)]
    for which=1,7 do if which~=rise and Rules.room(b,mon,which,-1) then down[#down+1]=which end end
    local fall=#down>0 and down[dice(#down)]
    if rise or fall then show(b,mon) end
    if rise then change(b,mon,mon,rise,2) end
    if fall then change(b,mon,mon,fall,-1) end
  elseif ability==139 then
    local id=b.spent and b.spent[mon]
    if id and not mon.item and id>=149 and id<=212 and (weather=="sun" or dice(100)<=50) then
      show(b,mon)
      mon.item,b.spent[mon],s.unburdened=id,nil,nil
      Lines.tell(b,"harvest",mon,Lines.item(b,id))
      Rules.berry(b,mon)
    end
  elseif ability==123 then
    for _,foe in ipairs(Rules.foes(b,mon)) do
      if foe.status==2 and of(b,foe)~=98 then Rules.hurt(b,foe,foe.maxHp/8,"badDreams") end
    end
  end
  if s.slow then
    s.slow=s.slow-1
    if s.slow<=0 then
      s.slow=nil
      if ability==112 then Lines.tell(b,"slowStartEnd",mon) end
    end
  end
end

-- ------- numbers

local punches=function(move) return Rules.flag(move,"punch") end
local risky={[45]=true,[48]=true,[253]=true,[262]=true}
-- Attacks whose added effect Sheer Force trades for power.
function Talents.forceful(b,source,move)
  if Rules.ability(b,source)~=125 or move.category==0 then return false end
  if move.flinch>0 or (move.ailment or 0)>0 and (move.chance or 0)>0 and move.ailment~=8 then return true end
  for _,row in ipairs(move.changes or {}) do if row.chance>0 and (row.delta<0)==(move.class~=7) then return true end end
  return false
end

function Talents.power(b,source,target,move,power)
  local ability,s=of(b,source),b.stages[source]
  local weather=Rules.weather(b)
  if ability==89 and punches(move) then power=power*1.2 end
  if ability==120 and ((move.drain or 0)<0 or risky[move.effect]) then power=power*1.2 end
  if Talents.forceful(b,source,move) then power=power*1.3 end
  if ability==148 and not Rules.pending(b,target) and not b.foretelling then power=power*1.3 end
  if ability==159 and weather=="sand" and (move.kind==4 or move.kind==5 or move.kind==8) then power=power*1.3 end
  if s.kindled and ability==18 and move.kind==9 then power=power*1.5 end
  if Rules.ally(b,target) and of(b,Rules.ally(b,target))==132 then power=power*0.75 end
  return power
end

function Talents.stat(b,mon,i,value)
  local ability,weather=of(b,mon),Rules.weather(b)
  if (i==2 or i==5) and ability==129 and mon.hp*2<=mon.maxHp then value=floor(value/2) end
  if (i==2 or i==4) and ability==112 and b.stages[mon].slow then value=floor(value/2) end
  if i==5 and ability==94 and weather=="sun" then value=floor(value*1.5) end
  if i==5 and (ability==57 or ability==58) then
    local mate=Rules.ally(b,mon)
    local other=mate and of(b,mate)
    if other==57 or other==58 then value=floor(value*1.5) end
  end
  if (i==2 or i==6) and weather=="sun" then
    local mate=Rules.ally(b,mon)
    if ability==122 or mate and of(b,mate)==122 then value=floor(value*1.5) end
  end
  return value
end

function Talents.accuracy(b,source,target,move,pct)
  local ability,other=of(b,source),Rules.against(b,source,target)
  local weather,mate=Rules.weather(b),Rules.ally(b,source)
  if other==8 and weather=="sand" or other==81 and weather=="hail" then pct=pct*0.8 end
  if other==77 and b.stages[target].confused then pct=pct*0.5 end
  if other==147 and move.category==0 then pct=min(pct,50) end
  if ability==162 then pct=pct*1.1 end
  if mate and of(b,mate)==162 then pct=pct*1.1 end
  return pct
end

-- Shadow Tag, Arena Trap and Magnet Pull.
function Talents.holds(b,mon)
  for _,foe in ipairs(Rules.foes(b,mon)) do
    local ability=of(b,foe)
    if ability==23 and of(b,mon)~=23 or ability==71 and Rules.grounded(b,mon)
      or ability==42 and Rules.is(b,mon,8) then return true end
  end
  return false
end

return Talents
end
