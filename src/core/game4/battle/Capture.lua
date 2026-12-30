-- Integer divisions match battle_command.c's shake calculation.
local ItemList = require("src.core.game4.ItemList")
local Species = require("src.core.game4.Species")
local DSHooks = require("src.mods.DSHooks")
local DSMechanics = require("src.mods.DSMechanics")
local DSStatus = require("src.mods.DSStatus")
local Capture = {}
local floor = math.floor

-- sMoonBallPokemon: the families that evolve with a Moon Stone.
local moon={}
for _,id in ipairs({29,30,31,32,33,34,173,35,36,174,39,40,300,301}) do moon[id]=true end

-- Most Balls count for tenths of a Poké Ball.
local function strength(battle,id)
  local foe=battle.foe
  if id==2 then return 20 end
  if id==3 or id==5 or id==499 then return 15 end -- Great, Safari and Sport Ball
  if id==6 and (foe.primary==6 or foe.secondary==6 or foe.primary==11 or foe.secondary==11) then return 30 end
  if id==7 and battle.terrain==7 then return 35 end -- Dive Ball on water
  if id==8 then return math.max(10,40-foe.level) end
  if id==9 and battle.player.caught[Species.key(foe.species)] then return 30 end
  if id==10 then return math.min(40,battle.turns+10) end
  if id==13 then
    if battle.terrain==5 or battle.tile==8 then return 35 end -- TERRAIN_CAVE / cave floor
    local hour=os.date("*t").hour
    if hour<4 or hour>=20 then return 35 end
  end
  if id==15 and battle.turns==0 then return 40 end
  return 10
end

-- The Balls that Kurt makes change how easily the species is caught, which
-- can't get above 255.
local function rate(battle,id,override)
  local foe,ally=battle.foe,battle.ally
  local rate=override or foe.catchRate
  if id==492 then -- Fast Ball
    if battle.cart:member("a/0/0/2",foe.species):byte(4)>=100 then rate=rate*4 end
  elseif id==493 then -- Level Ball
    if ally.level<=foe.level then return rate end
    rate=rate*(floor(ally.level/2)<=foe.level and 2 or floor(ally.level/4)<=foe.level and 4 or 8)
  elseif id==494 then -- Lure Ball
    if battle.fishing then rate=rate*3 end
  elseif id==495 then -- Heavy Ball. The original makes it worse for all others.
    rate=rate+(foe.weight>=4096 and 40 or foe.weight>=3072 and 30 or foe.weight>=2048 and 20 or -20)
  elseif id==496 then -- Love Ball
    if ally.species==foe.species and ally.gender~=foe.gender then rate=rate*8 end
  elseif id==498 and moon[foe.species] then rate=rate*4 end
  return rate>255 and 255 or rate<0 and 1 or rate
end

local function odds(battle,id,override)
  local own=DSMechanics.ball(battle,id)
  id=ItemList.base(id)
  if id==1 or own and own.autoCatch then return end
  local mon=battle.foe
  local max=mon.maxHp*3
  local chance=floor(floor(rate(battle,own and own.multiplier and 4 or id,override)*(own and own.multiplier or strength(battle,id))/10)*(max-2*mon.hp)/max)
  if mon.status=="sleep" or mon.status=="freeze" then chance=chance*2
  elseif mon.status then chance=floor(chance*15/10) end
  chance=chance+DSStatus.catchBonus(mon)
  if chance>=255 then return end
  -- A console divides by nothing without an error and keeps the number.
  local share=chance>0 and floor(0xff0000/chance) or 0xff0000
  return floor(0xffff0/floor(math.sqrt(floor(math.sqrt(share)))))
end

function Capture.chance(battle,id)
  local threshold=odds(battle,id)
  return threshold and math.min(1,threshold/65536)^4*100 or 100
end

local function shake(battle,id,override)
  local threshold=odds(battle,id,override)
  if not threshold then return 4 end
  for i=0,3 do if battle.random(65536)-1>=threshold then return i end end
  return 4
end

function Capture.roll(battle,id)
  if battle.tutorialMode then return 4 end
  local caught,shakes=DSHooks.catchRate(battle,id,battle.foe,function(ball,override)
    local n=shake(battle,ball,override)
    return n==4,math.min(3,n)
  end)
  DSHooks.ballThrown(battle,id,battle.foe,caught,shakes)
  return caught and 4 or shakes
end

return Capture
