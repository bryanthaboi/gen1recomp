-- What a held item does by itself during a battle. Effects are byte 2 of the
-- item's record. Those new in Black and White all share effect 147, so they
-- go by item number.
local Gear=require("src.core.game5.battle.Gear")
local Lines=require("src.core.game5.battle.Lines")
local dice=require("src.core.game5.battle.Random").dice
local floor,max,min=math.floor,math.max,math.min
local HeldItems={FLOAT_STONE=539,ROCKY_HELMET=540,AIR_BALLOON=541,RED_CARD=542,RING_TARGET=543,BINDING_BAND=544}
local ABSORB_BULB,CELL_BATTERY,EJECT_BUTTON=545,546,547

return function(Rules)
local afflict=Rules.afflict

function HeldItems.is(b,mon,id)
  local item=Gear.item(b,mon)
  return item~=nil and item.id==id
end

local function berry(id) return id~=nil and id>=149 and id<=212 end
HeldItems.berry=berry

-- Unnerve keeps the other side from eating.
local function nervous(b,mon)
  for _,foe in ipairs(Rules.foes(b,mon)) do if Rules.ability(b,foe)==127 then return true end end
  return false
end

-- ------- berries

-- The flavour that a nature dislikes, as the effect of its berry.
local sour={[0]=14,18,16,15,17}
local function dislikes(mon,effect)
  local nature=mon.nature or 0
  return nature%5~=floor(nature/5) and sour[nature%5]==effect
end

-- Attack, Defense, Speed, Sp. Atk and Sp. Def berries as Rules.change counts.
local raises={[36]=1,[37]=2,[38]=5,[39]=3,[40]=4}

local function raise(b,mon,item,which,delta)
  if not Rules.room(b,mon,which,delta) then return false end
  Rules.change(b,mon,mon,which,delta,false,item.id)
  return true
end

local function emptiest(b,mon,dry)
  local best,most
  for _,slot in ipairs(mon.moves) do
    local missing=b.data:pp(slot)-slot.pp
    if (not dry or slot.pp==0) and missing>(most or 0) then best,most=slot,missing end
  end
  return best
end

-- mon eats a berry. Its own Leppa goes to a move without PP. Returns whether
-- it did anything.
function HeldItems.eat(b,mon,item,own)
  local e,amount,s=item.effect,item.amount,b.stages[mon]
  local name=Lines.item(b,item.id)
  local function heal(points) return Rules.heal(b,mon,points,908,name) end
  if e==1 then return heal(amount)
  elseif e==13 or e==43 then return heal(mon.maxHp*(e==13 and amount or 25)/100)
  elseif e>=14 and e<=18 then
    if not heal(mon.maxHp/max(1,amount)) then return false end
    if dislikes(mon,e) then afflict(b,mon,6,{}) end
    return true
  elseif e>=5 and e<=9 or e==12 or e==11 then
    local ill=mon.status and (e==12 or e==4+min(5,mon.status))
    local dizzy=s.confused and (e==11 or e==12)
    if not ill and not dizzy then return false end
    if ill then Rules.cure(b,mon) end
    if dizzy then s.confused=nil end
    b:notify(mon,228)
    return true
  elseif e==10 then
    local slot=emptiest(b,mon,own)
    if not slot then return false end
    slot.pp=min(b.data:pp(slot),slot.pp+amount)
    Lines.tell(b,"leppa",mon,name,Lines.move(b,slot.id))
    return true
  elseif raises[e] then return raise(b,mon,item,raises[e],1)
  elseif e==41 then
    if s.focus then return false end
    s.focus=true
    Lines.tell(b,"focusBerry",mon,name)
    return true
  elseif e==42 then
    local open={}
    for which=1,5 do if Rules.room(b,mon,which,1) then open[#open+1]=which end end
    return #open>0 and raise(b,mon,item,open[dice(#open)],2)
  elseif e==44 then
    s.focused=true
    Lines.tell(b,"aimBerry",mon,name)
    return true
  end
  return false
end

local function low(b,mon,divisor)
  if divisor>2 and Rules.ability(b,mon)==82 then divisor=2 end
  return mon.hp*divisor<=mon.maxHp
end

-- Whether its holder would eat it right now.
local function wants(b,mon,item)
  local e,s=item.effect,b.stages[mon]
  if e==1 or e==13 or e>=14 and e<=18 then return low(b,mon,2) and mon.hp<mon.maxHp and not s.healBlock
  elseif e>=5 and e<=9 then return mon.status and e==4+min(5,mon.status)
  elseif e==11 then return s.confused
  elseif e==12 then return mon.status or s.confused
  elseif e==10 then return emptiest(b,mon,true)
  elseif raises[e] then return low(b,mon,4) and Rules.room(b,mon,raises[e],1)
  elseif e==41 then return low(b,mon,4) and not s.focus
  elseif e==42 or e==44 then return low(b,mon,4) end
end

local mental={{"encore",562},{"taunt",574},{"torment",583},{"disable",598}}

-- Asked whenever something may have set the item off.
function HeldItems.check(b,mon)
  if mon.hp<=0 then return end
  local item,s=Gear.item(b,mon),b.stages[mon]
  if not item then return end
  if item.effect==49 then
    local sunk=false
    for i=2,8 do if (s[i] or 0)<0 then s[i],sunk=nil,true end end
    if not sunk then return end
    Lines.tell(b,"whiteHerb",mon,Lines.item(b,item.id))
    Gear.spend(b,mon)
  elseif item.effect==54 then
    local cured=false
    if s.love then
      s.love,cured=nil,true
      Lines.tell(b,"mentalHerb",mon,Lines.item(b,item.id))
    end
    for _,row in ipairs(mental) do
      if s[row[1]] then
        s[row[1]],cured=nil,true
        b:notify(mon,row[2])
      end
    end
    if cured then Gear.spend(b,mon) end
  elseif (not berry(item.id) or not nervous(b,mon)) and wants(b,mon,item) then
    local id=mon.item
    Gear.spend(b,mon)
    if not HeldItems.eat(b,mon,item,true) then mon.item,b.spent[mon],s.unburdened=id,nil,nil end
  end
end

-- ------- turn order

-- Quick Claw and Custap Berry go first among equals, Lagging Tail last.
function HeldItems.priority(b,mon)
  local item=Gear.item(b,mon)
  local lag=Rules.ability(b,mon)==100 and -0.5 or 0
  if not item then return lag end
  if item.effect==52 and dice(100)<=item.amount then return 0.5 end
  if item.effect==45 and low(b,mon,4) and not nervous(b,mon) then
    Gear.spend(b,mon)
    b.stages[mon].hurried=item.id
    return 0.5
  end
  return item.effect==107 and -0.5 or lag
end

-- ------- an attack

function HeldItems.critical(b,mon)
  local item=Gear.item(b,mon)
  local e=item and item.effect
  return e==67 and 1 or e==89 and mon.id==113 and 2 or e==92 and mon.id==83 and 2 or 0
end

function HeldItems.accuracy(b,source,target,pct)
  local lens,powder,s=Gear.item(b,source),Gear.item(b,target),b.stages[source]
  if lens and (lens.effect==93 or lens.effect==104 and b.stages[target].acted) then pct=pct*(100+lens.amount)/100 end
  if powder and powder.effect==48 then pct=pct*(100-powder.amount)/100 end
  if s.focused then
    s.focused=nil
    pct=pct*1.2
  end
  return pct
end

-- Metronome counts the uses of one move in a row.
function HeldItems.count(b,mon,move)
  local s=b.stages[mon]
  s.repeats=s.repeated==move.id and (s.repeats or 0)+1 or 0
  s.repeated=move.id
end
function HeldItems.power(b,mon,power)
  local item,count=Gear.item(b,mon),b.stages[mon].repeats or 0
  if item and item.effect==105 then power=power*min(200,100+item.amount*count)/100 end
  return power
end

-- Occa to Chilan, by the type they halve.
local soothes={[19]=9,[20]=10,[21]=12,[22]=11,[23]=14,[24]=1,[25]=3,[26]=4,[27]=2,[28]=13,[29]=6,[30]=5,[31]=7,
  [32]=15,[33]=16,[34]=8,[35]=0}
function HeldItems.soften(b,target,move,damage,factor)
  local item=Gear.item(b,target)
  if not item or move.id==165 or soothes[item.effect]~=move.kind or move.kind~=0 and factor<=1
    or b.stages[target].substitute or nervous(b,target) then return damage end
  Gear.spend(b,target)
  Lines.tell(b,"weakened",target,Lines.item(b,item.id))
  return max(1,floor(damage/2))
end

function HeldItems.clings(b,mon)
  local item=Gear.item(b,mon)
  return item and item.effect==65 and dice(100)<=item.amount and item.id or nil
end

-- After one hit that took HP from target.
function HeldItems.struck(b,source,target,move,factor)
  local item=Gear.item(b,target)
  if item and item.id==HeldItems.AIR_BALLOON then Gear.spend(b,target) item=nil end
  if source==target then return end
  local touched=Rules.flag(move,"contact")
  if item then
    local id,e=item.id,item.effect
    local awake=target.hp>0
    local function fits(which) return awake and Rules.room(b,target,which,1) end
    local function hurt(key,divisor,...)
      if source.hp>0 and Rules.ability(b,source)~=98 then Rules.hurt(b,source,source.maxHp/divisor,key,...) return true end
    end
    if id==HeldItems.ROCKY_HELMET and touched then hurt("helmet",6)
    elseif (e==46 and move.category==1 or e==47 and move.category==2) and not nervous(b,target) then
      if source.hp>0 and Rules.ability(b,source)~=98 then
        Gear.spend(b,target)
        local old=source.hp
        source.hp=max(0,old-max(1,floor(source.maxHp/8)))
        Lines.both(b,"berryHurt",source,target,Lines.item(b,id))
      end
    elseif e==43 and awake and factor>1 and target.hp<target.maxHp and not nervous(b,target) then
      if HeldItems.eat(b,target,item) then Gear.spend(b,target) end
    elseif id==ABSORB_BULB and move.kind==10 and fits(3) or id==CELL_BATTERY and move.kind==12 and fits(1) then
      Rules.change(b,target,target,id==ABSORB_BULB and 3 or 1,1,false,id)
      Gear.spend(b,target)
    elseif e==116 and touched and not source.item and source.hp>0 then
      Gear.hand(b,target,nil)
      Gear.hand(b,source,id)
    end
  end
end

-- Once the whole move is over.
function HeldItems.ejects(b,source,target)
  local item=Gear.item(b,target)
  if not item or target.hp<=0 or source==target or b.switching then return end
  if item.id==HeldItems.RED_CARD and source.hp>0 and Rules.reserves(b,source) then
    Gear.spend(b,target)
    Lines.both(b,"redCard",target,source)
    Rules.request(b,source,true)
  elseif item.id==EJECT_BUTTON and Rules.reserves(b,target) then
    Gear.spend(b,target)
    Lines.tell(b,"eject",target)
    Rules.request(b,target,false)
  end
end

function HeldItems.finish(b,source,dealt)
  local item=Gear.item(b,source)
  if item and item.effect==88 and dealt>0 then
    Rules.heal(b,source,max(1,dealt/max(1,item.amount)),914,Lines.item(b,item.id))
  end
end

-- King's Rock and Razor Fang, for attacks that don't make anyone flinch.
function HeldItems.flinch(b,source)
  local item=Gear.item(b,source)
  return item and item.effect==56 and item.amount or 0
end

-- ------- how long and how much

local stones={hail=110,sand=111,sun=112,rain=113}
function HeldItems.weather(b,mon,kind)
  local item=Gear.item(b,mon)
  return item and item.effect==stones[kind] and 8 or 5
end
function HeldItems.screen(b,mon)
  local item=Gear.item(b,mon)
  return item and item.effect==97 and 8 or 5
end
function HeldItems.drain(b,mon,amount)
  local item=Gear.item(b,mon)
  return item and item.effect==124 and amount*(100+item.amount)/100 or amount
end
function HeldItems.bind(b,mon,turns)
  local item=Gear.item(b,mon)
  return item and item.effect==114 and 7 or turns,item~=nil and item.id==HeldItems.BINDING_BAND
end

-- ------- the end of a turn

function HeldItems.residual(b,mon)
  local item=Gear.item(b,mon)
  if not item or mon.hp<=0 then return end
  local name,guarded=Lines.item(b,item.id),Rules.ability(b,mon)==98
  if item.effect==69 or item.effect==109 and Rules.is(b,mon,3) then
    Rules.heal(b,mon,max(1,floor(mon.maxHp/16)),914,name)
  elseif (item.effect==109 or item.effect==116) and not guarded then
    Rules.hurt(b,mon,mon.maxHp/8,"hurtByItem",name)
  end
end

return HeldItems
end
