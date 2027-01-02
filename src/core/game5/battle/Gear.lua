-- Held effects and species modifiers. Choice is volatile, scoped to one
-- stay on the field. Only actual item consumption changes the party.
local DSHooks=require("src.mods.DSHooks")
local Gear={}
local floor=math.floor

-- Moves can change, swap or suppress an Ability for one stay on the field.
function Gear.ability(b,mon)
  local stage=b.stages and b.stages[mon]
  if stage and stage.suppressed then return 0 end
  if stage and stage.ability then return stage.ability end
  if mon.ability and mon.ability~=0 then return mon.ability end
  local slots=b.data:personal(mon.id,mon.form).abilities
  if not slots then return 0 end
  local id=slots[mon.abilitySlot or 1]
  return id and id~=0 and id or slots[1] or 0
end

-- Klutz, Embargo and Magic Room leave an item without its effect.
function Gear.item(b,mon)
  if not mon.item or mon.item==0 or b.magicRoom or Gear.ability(b,mon)==103 then return end
  local stage=b.stages and b.stages[mon]
  if stage and stage.embargo then return end
  return DSHooks.held(mon,b.data:item(mon.item))
end

-- Used up by its holder. Recycle and Harvest can bring it back.
function Gear.spend(b,mon)
  b.spent=b.spent or {}
  b.spent[mon],mon.item=mon.item,nil
  if b.stages[mon] then b.stages[mon].unburdened=true end
end

-- Gives an item to one that lost it, or takes it away with nil. Against a
-- trainer everyone gets their own back after the battle.
function Gear.hand(b,mon,id)
  if b.trainer then
    b.kept=b.kept or {}
    if b.kept[mon]==nil then b.kept[mon]=mon.item or 0 end
  end
  if b.stages[mon] then b.stages[mon].unburdened=not id or nil end
  mon.item=id
end

function Gear.restore(b)
  for mon,id in pairs(b.kept or {}) do mon.item=id~=0 and id or nil end
  b.kept=nil
end

-- Arceus's plates, Giratina's orb, Genesect's drives and mail stay put.
function Gear.fixed(mon,id)
  return id and (mon.id==493 and id>=298 and id<=313 or mon.id==487 and id==112
    or mon.id==649 and id>=116 and id<=119 or id>=137 and id<=148) or false
end

local function choice(b,mon)
  local item=Gear.item(b,mon)
  return item and (item.effect==55 or item.effect==115 or item.effect==125)
end

function Gear.canUse(b,mon,slot)
  if not slot or slot.pp<=0 then return false end
  local stage=b.stages[mon]
  return not stage or not stage.choice or stage.choice==slot.id or not choice(b,mon)
end

function Gear.lock(b,mon,slot)
  if slot and choice(b,mon) then b.stages[mon].choice=slot.id end
end

function Gear.stat(b,mon,i,value)
  local item=Gear.item(b,mon)
  local id=item and item.id
  local ability=Gear.ability(b,mon)
  if id==225 and (mon.id==380 or mon.id==381) and (i==5 or i==6) then value=floor(value*1.5) end
  if i==4 then
    if ability==84 and b.stages[mon].unburdened and not mon.item then value=value*2 end
    if item and (item.effect==50 or item.effect>=117 and item.effect<=122) then value=floor(value/2) end
    if id==274 and mon.id==132 and not b.stages[mon].transformed then value=value*2 end
  elseif i==2 or i==5 then
    if id==236 and mon.id==25 or i==2 and id==258 and (mon.id==104 or mon.id==105)
        or i==5 and id==226 and mon.id==366 then value=value*2 end
    if i==2 and ability==55 then value=floor(value*1.5) end
  elseif i==3 or i==6 then
    if id==538 and b.data:canEvolve(mon.id) then value=floor(value*1.5) end
    if i==3 and id==257 and mon.id==132 and not b.stages[mon].transformed
        or i==6 and id==227 and mon.id==366 then value=value*2 end
  end
  return value
end

-- Plates and gems share the same type order. Only gems include Normal.
local itemType={9,10,12,11,14,1,3,4,2,13,6,5,7,15,16,8,0}
local orbs={[487]={112,7},[483]={135,8},[484]={136,10}}
function Gear.power(b,source,target,move,power,factor)
  local ability=Gear.ability(b,source)
  local item=Gear.item(b,source)
  local stage=b.stages[source]
  if stage and stage.gemMove==move then
    power=power*1.5
  elseif item and move.id~=165 and factor>0 then
    local orb=orbs[source.id]
    if itemType[item.id-547]==move.kind then
      power=power*1.5
      -- Rules.prepare clears this at the start of the next action.
      if stage and stage.action==move then stage.gemMove=move end
      Gear.spend(b,source)
    elseif item.effect>=126 and item.effect<=141 and itemType[item.effect-125]==move.kind
        or orb and orb[1]==item.id and (move.kind==15 or orb[2]==move.kind) then
      power=power*(100+item.amount)/100
    end
  end
  if ability==110 and factor<1 then power=power*2 end
  if ability==137 and move.category==1 and (source.status or 0)>=5
      or ability==138 and move.category==2 and source.status==4 then power=power*1.5 end
  if ability==79 and source.gender~=nil and target.gender~=nil then
    power=power*(source.gender==target.gender and 1.25 or 0.75)
  end
  local opponent=Gear.ability(b,target)
  if ability~=104 and ability~=163 and ability~=164 then
    if (opponent==111 or opponent==116) and factor>1 then power=power*0.75 end
    if opponent==136 and target.hp==target.maxHp then power=power/2 end
    if opponent==87 and move.kind==9 then power=power*1.25 end
    if opponent==85 and move.kind==9 then power=power/2 end
  end
  return power
end

return Gear
