-- Only balls usable from the ordinary field Bag. Keep ID 4 first for
-- legacy profiles and the tutorial. Other counts live in p.inventory.
local DSStatus = require("src.mods.DSStatus")
local Inventory=require("src.core.game5.Inventory")
local Clock=require("src.core.game5.Clock")
local DSHooks=require("src.mods.DSHooks")
local DSMechanics=require("src.mods.DSMechanics")
local dice=require("src.core.game5.battle.Random").dice
local Balls={}
local order={4,3,2,6,7,8,9,10,11,12,13,14,15,1}
local function count(p,id)
  if id==4 then return p.balls or 0 end
  return p.inventory and Inventory.count(p,id) or 0
end

function Balls.count(b) return count(b.p,b.ballId or 4) end
function Balls.list(p)
  local out={}
  for _,id in ipairs(order) do
    local n=count(p,id)
    if n>0 then out[#out+1]={id=id,count=n} end
  end
  return out
end
function Balls.valid(id)
  for _,ball in ipairs(order) do if ball==id then return true end end
  return false
end

local function nextBall(b,step)
  local at=1
  for i,id in ipairs(order) do if id==b.ballId then at=i break end end
  for i=1,#order do
    local id=order[(at-1+i*step)%#order+1]
    if count(b.p,id)>0 then return id end
  end
  return 4
end

function Balls.reset(b,options)
  b.ballId=4
  b.waterEncounter=(options.method or 1)>=4
  b.cave=options.cave==true
  if b.kind=="wild" and Balls.count(b)==0 then b.ballId=nextBall(b,1) end
end

function Balls.multiple(b)
  return not b.trainer and nextBall(b,1)~=b.ballId
end

function Balls.cycle(b,key)
  if (key~="left" and key~="right") or not Balls.multiple(b) then return false end
  b.ballId=nextBall(b,key=="left" and -1 or 1)
  return true
end

local function rest(b)
  local out={17}
  for _,id in ipairs(DSMechanics.battleItems(b.cart,function(id) return Inventory.count(b.p,id) end)) do
    if id~=17 and not Balls.valid(id) then out[#out+1]=id end
  end
  return out
end
function Balls.item(b)
  local list=rest(b)
  for i,id in ipairs(list) do if id==b.itemId then return id,i,list end end
  return 17,1,list
end
function Balls.countItem(b,id)
  return id==17 and (b.p.potions or 0) or Inventory.count(b.p,id)
end
function Balls.itemCount(b) return Balls.countItem(b,(Balls.item(b))) end
function Balls.cycleItem(b,key)
  local _,at,list=Balls.item(b)
  if (key~="left" and key~="right") or #list<2 then return false end
  b.itemId=list[(at-1+(key=="left" and -1 or 1))%#list+1]
  return true
end

local function certain(b,id)
  local own=DSMechanics.ball(b,id)
  return id==1 or own and own.autoCatch==true
end

function Balls.bonus(b,id)
  local foe,own=b.foe,DSMechanics.ball(b,id)
  if own and own.multiplier then return own.multiplier/10 end
  if id==2 then return 2 end
  if id==3 then return 1.5 end
  if id==6 then
    local row=b.data:personal(foe.id,foe.form)
    if row.kind==6 or row.secondary==6 or row.kind==10 or row.secondary==10 then return 3 end
  elseif id==7 and b.waterEncounter then return 3.5
  elseif id==8 then return math.max(1,(41-foe.level)/10)
  elseif id==9 and b:owned(foe.id) then return 3
  elseif id==10 then return math.min(4,1+(b.turn-1)*1229/4096)
  elseif id==13 then
    local hour=Clock.date(b.p).hour
    if b.cave or hour<4 or hour>=20 then return 3.5 end
  elseif id==15 and b.turn==1 then return 5 end
  return 1
end

local function threshold(b,ball,override)
  local foe=b.foe
  local rate=(override or b.data:personal(foe.id,foe.form).catch)*Balls.bonus(b,ball)
      *(3*foe.maxHp-2*foe.hp)/(3*foe.maxHp)
  if foe.status then rate=rate*((foe.status==2 or foe.status==3) and 2.5 or 1.5) end
  rate=rate+DSStatus.catchBonus(foe)
  return (rate/255)^0.25
end

function Balls.chance(b,ball)
  return certain(b,ball) and 100 or math.min(1,threshold(b,ball))^3*100
end

function Balls.throw(b)
  local id,foe=b.ballId,b.foe
  if b.kind~="wild" or b.trainer or b.facility or not Balls.valid(id) or Balls.count(b)==0
      or not Inventory.remove(b.p,id,1) then return 0 end
  if Balls.count(b)==0 then b.ballId=nextBall(b,1) end
  local caught,shakes=DSHooks.catchRate(b,id,foe,function(ball,override)
    if certain(b,ball) then return true,3 end
    local limit=threshold(b,ball,override)
    for i=1,3 do if dice()>=limit then return false,i-1 end end
    return true,3
  end)
  if not caught then return math.min(2,shakes) end
  foe.ball=id
  if id==14 then foe.hp,foe.status,foe.sleepTurns=foe.maxHp,nil,nil end
  return 3
end

return Balls
