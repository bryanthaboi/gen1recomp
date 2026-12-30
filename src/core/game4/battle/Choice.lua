-- Which moves can be picked, and which one the computer picks (see AI.lua).
local AI = require("src.core.game4.battle.AI")
local Wards = require("src.core.game4.battle.Wards")
local Choice = {}

-- The message that refuses a move, if it is refused.
function Choice.blocked(mon,m)
  local volatile=mon.volatile
  if m.key and volatile.disabled==m.key then return 609 end
  if volatile.taunt and m.category==2 then return 613 end
  if volatile.encore and m.key and m.key~=volatile.encore and (mon.pp[volatile.encore] or 0)>0 then return 609 end
  return Wards.refuses(mon,m)
end

-- The same when its turn has come. Torment and a Choice item only count for
-- picking a move, and Encore has already changed it by then.
function Choice.prevented(mon,m)
  local volatile=mon.volatile
  if m.key and volatile.disabled==m.key then return 609 end
  if volatile.taunt and m.category==2 then return 613 end
  local why
  if not volatile.tormented then why=Wards.refuses(mon,m)
  else why=Wards.refuses(setmetatable({volatile=setmetatable({tormented=false},{__index=volatile})},{__index=mon}),m) end
  return why~=911 and why or nil
end

function Choice.available(mon)
  local usable = {}
  for _,m in ipairs(mon.moves) do
    if mon.pp[m.key] > 0 and not Choice.blocked(mon,m) then usable[#usable+1] = m end
  end
  if #usable == 0 then
    usable[1] = {name="Struggle",category=0,power=50,type=-1,accuracy=0,priority=0,target=0,contact=true,protectable=true}
  end
  return usable
end

-- What a Pokémon does that the player has no say in, and whom it is aimed at,
-- if that matters. The third result is true for one that flees instead.
function Choice.move(battle,mon)
  if mon.volatile.rolling then return mon.volatile.rolling.move end
  local usable=Choice.available(mon)
  local side,slot=battle:position(mon)
  if battle:trainerAt(side,slot) or battle.roamerId then return AI.move(battle,mon,usable) end
  return usable[battle.random(#usable)]
end

return Choice
