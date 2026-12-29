local Pokerus=require("src.core.game5.Pokerus")
local Gear=require("src.core.game5.battle.Gear")
local DSHooks=require("src.mods.DSHooks")
local Rewards={}
local powerStat={[117]=2,[118]=3,[119]=5,[120]=6,[121]=4,[122]=1}

function Rewards.level(b,mon)
  local value=mon.friendship or b.data:personal(mon.id,mon.form).friendship
  if b.facility or not value then return end
  local gain=value<100 and 5 or value<200 and 3 or 2
  if mon.item==218 then gain=math.floor(gain*1.5) end
  if mon.ball==11 then gain=gain+1 end
  mon.friendship=math.min(255,value+gain)
  DSHooks.befriended(DSHooks.host(b),mon,"level",value,mon.friendship)
end

-- Each eligible member receives the full effort yield, independent of
-- level and of the shares used for experience. Preserve missing HP.
function Rewards.effort(b,mon,foe)
  if b.facility or b.kind=="tutorial" or mon.hp<=0 then return 0 end
  local yields=b.data:personal(foe.id,foe.form).effort
  if not yields then return 0 end
  local item=Gear.item(b,mon)
  local effect=item and item.effect
  local multiplier=effect==50 and 2 or 1
  if Pokerus.of(mon)>0 then multiplier=multiplier*2 end
  local evs=mon.evs or {0,0,0,0,0,0}
  local remaining,gained=510,0
  for i=1,6 do remaining=remaining-evs[i] end
  for i=1,6 do
    local bonus=powerStat[effect]==i and item.amount or 0
    local delta=math.min(remaining,255-evs[i],(yields[i]+bonus)*multiplier)
    evs[i]=evs[i]+delta
    remaining,gained=remaining-delta,gained+delta
  end
  if gained>0 then
    mon.evs=evs
    local hp=b.data:stat(mon,1)
    mon.hp,mon.maxHp=mon.hp+hp-mon.maxHp,hp
  end
  return gained
end

return Rewards
