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

-- Item 576. The forest hands out the one Ball that works there.
Balls.dream=25
function Balls.item(id) return id==Balls.dream and 576 or id end
function Balls.count(b)
  if b.dream then return 1 end
  return count(b.p,b.ballId or 4)
end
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
  b.dream=options.dream==true or nil
  b.ballId=b.dream and Balls.dream or 4
  b.waterEncounter=(options.method or 1)>=4
  b.darkGrass=options.method==2
  b.cave=options.cave==true
  if b.kind=="wild" and Balls.count(b)==0 then b.ballId=nextBall(b,1) end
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
  elseif id==8 and foe.level<30 then return math.min(4,(41-foe.level)/10)
  elseif id==9 and b:owned(foe.id) then return 3
  elseif id==10 then return math.min(4,1+(b.turn-1)*1229/4096)
  elseif id==13 then
    if b.cave or Clock.period({player=b.p,season=b.season})>=3 then return 3.5 end
  elseif id==15 and b.turn==1 then return 5 end
  return 1
end

-- By Pokémon caught, more than 600, 450, 300, 150 and 30: 0x021cbcf4 for dark
-- grass, 0x021cbea8 for critical captures.
local ranks={600,450,300,150,30}
local dark={1,0xe66/4096,0xccd/4096,0xb33/4096,0.5,[0]=0x4cd/4096}
local critical={2.5,2,1.5,1,0.5,[0]=0}
local function rank(b)
  local n=0
  for _,own in pairs(b.p.caught or {}) do if own then n=n+1 end end
  for i,least in ipairs(ranks) do if n>least then return i end end
  return 0
end

-- 0x021cbb34, up to 255.
local function value(b,ball,override)
  local foe=b.foe
  local rate=(override or b.data:personal(foe.id,foe.form).catch)*Balls.bonus(b,ball)
      *(3*foe.maxHp-2*foe.hp)/(3*foe.maxHp)
  if b.darkGrass then rate=rate*dark[rank(b)] end
  if foe.status then rate=rate*((foe.status==2 or foe.status==3) and 2.5 or 1.5) end
  return math.min(255,rate+DSStatus.catchBonus(foe))
end

local function odds(rate) return math.floor(65536*(rate/255)^0.25)/65536 end
local function criticalOdds(b,rate) return math.floor(rate*critical[rank(b)]/6)/256 end

function Balls.chance(b,ball)
  if certain(b,ball) then return 100 end
  local rate=value(b,ball)
  local once,special=odds(rate),criticalOdds(b,rate)
  return (special*once+(1-special)*once^3)*100
end

-- Returns 3 for a catch or the shakes before it broke out, and whether the
-- capture was critical, which has only one shake.
function Balls.throw(b)
  local id,foe=b.ballId,b.foe
  if b.dream then foe.ball=Balls.dream return 3,false end
  if b.kind~="wild" or b.trainer or b.facility or not Balls.valid(id) or Balls.count(b)==0
      or not Inventory.remove(b.p,id,1) then return 0 end
  if Balls.count(b)==0 then b.ballId=nextBall(b,1) end
  local special=false
  local caught,shakes=DSHooks.catchRate(b,id,foe,function(ball,override)
    special=false
    if certain(b,ball) then return true,3 end
    local rate=value(b,ball,override)
    special=dice(256)<=criticalOdds(b,rate)*256
    if rate>=255 then return true,3 end
    for i=1,special and 1 or 3 do if dice(65536)>odds(rate)*65536 then return false,i-1 end end
    return true,3
  end)
  if not caught then return special and 0 or math.min(2,shakes),special end
  foe.ball=id
  if id==14 then foe.hp,foe.status,foe.sleepTurns=foe.maxHp,nil,nil end
  return 3,special
end

return Balls
