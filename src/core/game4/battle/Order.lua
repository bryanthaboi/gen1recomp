-- Who goes first: the speed that counts, and what comes before speed
-- (CheckSortSpeed and SortMonsBySpeed).
local DSStatus = require("src.mods.DSStatus")
local DSHooks=require("src.mods.DSHooks")
local Abilities = require("src.core.game4.battle.Abilities")
local Field = require("src.core.game4.battle.Field")
local HeldItems = require("src.core.game4.battle.HeldItems")
local Holding = require("src.core.game4.battle.Holding")
local Order = {}
local floor, max, min = math.floor, math.max, math.min

local DITTO = 132
-- Macho Brace, Iron Ball and the six Power items weigh even on those who
-- can't use an item.
local heavy={[50]=true,[106]=true}
for effect=117,122 do heavy[effect]=true end

-- The speed that counts. Every step rounds down.
function Order.speed(battle,mon)
  local ability,weather=Abilities.of(mon),Field.weather(battle)
  local stage=mon.stages.speed or 0
  if ability==Abilities.SIMPLE then stage=max(-6,min(6,2*stage)) end
  local speed=floor(mon.speed*(2+max(0,stage))/(2-min(0,stage)))
  if weather=="rain" and ability==Abilities.SWIFT_SWIM or weather=="sun" and ability==Abilities.CHLOROPHYLL then
    speed=speed*2
  end
  local held=DSHooks.held(mon,mon.holds)
  if held and heavy[held.effect] then speed=floor(speed/2) end
  if Holding.has(mon,115) then speed=floor(speed*15/10) end -- Choice Scarf
  if Holding.has(mon,102) and mon.species==DITTO then speed=speed*2 end -- Quick Powder
  if ability==Abilities.QUICK_FEET and mon.status then speed=floor(speed*15/10)
  elseif mon.status=="paralyze" then speed=floor(speed/4) end
  speed=DSStatus.penalty(mon,"speed",speed)
  if Abilities.sluggish(mon,battle) then speed=floor(speed/2) end
  -- Lighter by the item it had when it came out, or got since.
  if ability==Abilities.UNBURDEN and mon.volatile.laden and not mon.holds then speed=speed*2 end
  if (Field.state(mon).tailwind or 0)>0 then speed=speed*2 end
  return speed
end

-- Quick Claw comes up by chance, once for each turn. A Custap Berry always
-- does when there is little HP left.
local function hurries(battle,mon)
  local claw,berry=Holding.has(mon,52),Holding.has(mon,45)
  if claw then
    local rolled=mon.volatile.clawed
    if not rolled or rolled.turn~=battle.turns then
      rolled={turn=battle.turns,up=battle.random(max(1,floor(100/max(1,claw))))==1}
      mon.volatile.clawed=rolled
    end
    return rolled.up
  end
  return berry~=nil and HeldItems.pinched(mon,berry)
end

-- One number for all of it, the higher the sooner. Those who hurry are the
-- fastest first and heed no Trick Room. Lagging Tail and Full Incense, then
-- Stall, are the last, the slowest first.
function Order.key(battle,mon)
  local speed=Order.speed(battle,mon)
  if hurries(battle,mon) then return 1e6+speed end
  if Holding.has(mon,107) then return -3e6-speed end
  if Abilities.of(mon)==Abilities.STALL then return -2e6-speed end
  return (battle.field.trickRoom or 0)>0 and -speed or speed
end

-- Everyone who chose to fight is compared with everyone else who did, as the
-- order is made. Only then does an item come up that is seen later.
function Order.hurry(battle,mons)
  if #mons<2 then return end
  for _,mon in ipairs(mons) do
    if hurries(battle,mon) then mon.volatile.hurried=Holding.has(mon,45) and "berry" or "claw" end
  end
end

-- As the one who hurried gets to move: the message, if there is one, and
-- whether anything is seen. The Berry is gone after that. The last one to act
-- was not any sooner for it (subscript 278).
function Order.announce(battle,mon)
  local by=mon.volatile.hurried
  if not by then return nil,false end
  mon.volatile.hurried=nil
  local last=true
  for _,action in ipairs(battle.actions) do
    local other=action.user or action.slot and battle:monAt(1,action.slot)
    if other and other~=mon and other.hp>0 then last=false end
  end
  if by=="claw" then return nil,not last end
  local id=Holding.has(mon,45) and mon.holds.id
  if id then Holding.spend(battle.cart,battle,mon) end
  if not id or last then return nil,id~=nil end
  return {id=1254,of=mon,names={mon.name,Holding.name(battle.cart,id)}},true
end

return Order
