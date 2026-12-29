-- Which types are good against which, and who stands on the ground.
local Abilities = require("src.core.game4.battle.Abilities")
local DSHooks = require("src.mods.DSHooks")
local Types = {}

function Types.is(mon,t)
  return mon.primary==t or mon.secondary==t
end

-- An Iron Ball holds down what flies.
function Types.weighed(mon)
  return mon.holds and mon.holds.effect==106 and not mon.volatile.embargo and Abilities.of(mon)~=Abilities.KLUTZ or false
end

function Types.grounded(mon)
  return Types.weighed(mon) or (not Types.is(mon,2) or mon.volatile.roost) and Abilities.of(mon)~=Abilities.LEVITATE
end

-- Gen IV type numbers: a missing entry is neutral. Apply each distinct
-- defensive type once. Ghost immunity can be lifted by Foresight.
local typeChart = {
  [0]={[5]=0.5,[7]=0,[8]=0.5},
  [1]={[0]=2,[2]=0.5,[3]=0.5,[5]=2,[6]=0.5,[7]=0,[8]=2,[14]=0.5,[15]=2,[17]=2},
  [2]={[1]=2,[5]=0.5,[6]=2,[8]=0.5,[12]=2,[13]=0.5},
  [3]={[3]=0.5,[4]=0.5,[5]=0.5,[7]=0.5,[8]=0,[12]=2},
  [4]={[2]=0,[3]=2,[5]=2,[6]=0.5,[8]=2,[10]=2,[12]=0.5,[13]=2},
  [5]={[1]=0.5,[2]=2,[4]=0.5,[6]=2,[8]=0.5,[10]=2,[15]=2},
  [6]={[1]=0.5,[2]=0.5,[3]=0.5,[7]=0.5,[8]=0.5,[10]=0.5,[12]=2,[14]=2,[17]=2},
  [7]={[0]=0,[7]=2,[8]=0.5,[14]=2,[17]=0.5},
  [8]={[5]=2,[8]=0.5,[10]=0.5,[11]=0.5,[13]=0.5,[15]=2},
  [10]={[5]=0.5,[6]=2,[8]=2,[10]=0.5,[11]=0.5,[12]=2,[15]=2,[16]=0.5},
  [11]={[4]=2,[5]=2,[10]=2,[11]=0.5,[12]=0.5,[16]=0.5},
  [12]={[2]=0.5,[3]=0.5,[4]=2,[5]=2,[6]=0.5,[8]=0.5,[10]=0.5,[11]=2,[12]=0.5,[16]=0.5},
  [13]={[2]=2,[4]=0,[11]=2,[12]=0.5,[13]=0.5,[16]=0.5},
  [14]={[1]=2,[3]=2,[8]=0.5,[14]=0.5,[17]=0},
  [15]={[2]=2,[4]=2,[8]=0.5,[10]=0.5,[11]=0.5,[12]=2,[15]=0.5,[16]=2},
  [16]={[8]=0.5,[16]=2},
  [17]={[1]=0.5,[7]=2,[8]=0.5,[14]=2,[17]=0.5},
}

function Types.matchup(kind,t) return (typeChart[kind] or {})[t] or 1 end

-- The order in which the cartridge's table has the types an attack is strong
-- or weak against. It only matters for how the damage is rounded.
local sequence={[1]={0,15,3,2,14,6,5,17,8},[2]={13,12,1,6,5,8},[3]={12,3,4,5,7},[4]={10,13,12,3,6,5,8},
  [5]={10,15,1,4,2,6,8},[6]={10,12,1,3,2,14,7,17,8},[7]={14,17,8,7},[8]={10,11,13,15,5,8},
  [10]={10,11,12,15,6,5,16,8},[11]={10,11,12,4,5,16},[12]={10,11,12,3,4,2,6,5,16,8},[13]={11,13,12,2,16},
  [14]={1,3,14,8},[15]={11,12,15,4,2,16,8,10},[17]={1,14,7,17,8}}

-- Returns a function that says what an attack is worth against one type, or
-- nothing if it can't touch the target.
local function chart(kind,target,user)
  local ability=Abilities.of(target,user)
  if kind==4 and ability==Abilities.LEVITATE then return nil end
  local volatile,field=target.volatile,target.side and target.side.field
  -- So do roots and Gravity.
  local low=volatile.rooted or field and (field.gravity or 0)>0 or Types.weighed(target)
  if kind==4 and volatile.risen and not low then return nil end
  local row = typeChart[kind] or {}
  local seen = target.volatile.identified or user and Abilities.of(user)==Abilities.SCRAPPY
  return function(t)
    if t==2 and (volatile.roost or low and kind==4) or t==17 and kind==14 and volatile.eyed then return 1 end
    if t==7 and seen and (kind==0 or kind==1) then return 1 end
    return DSHooks.matchup(kind,t) or row[t] or 1
  end
end

function Types.multiplier(kind,target,user)
  local against=chart(kind,target,user)
  return against and against(target.primary)*(target.primary==target.secondary and 1 or against(target.secondary)) or 0
end

-- The damage after both types, one after the other. Each rounds down.
function Types.weigh(damage,kind,target,user)
  local against=chart(kind,target,user)
  if not against then return 0 end
  local done={}
  for _,t in ipairs(sequence[kind] or {0,5,7,8,14,16}) do
    if Types.is(target,t) then done[t],damage=true,math.max(1,math.floor(damage*against(t))) end
  end
  for _,t in ipairs({target.primary,target.secondary}) do
    if not done[t] and DSHooks.matchup(kind,t) then done[t],damage=true,math.max(1,math.floor(damage*against(t))) end
  end
  return damage
end

return Types
