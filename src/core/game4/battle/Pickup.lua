-- What Pickup and Honey Gather bring home from a battle that was won
-- (BtlCmd_GenerateEndOfBattleItem). Nothing is said about it. It counts for
-- the whole party, also for those who didn't fight or have fainted.
local Abilities = require("src.core.game4.battle.Abilities")
local Roster = require("src.core.game4.battle.Roster")
local floor, min = math.floor, math.min

-- Every ten levels move the window by one item. The two rare ones have a
-- window of their own.
local common={17,18,26,3,79,78,27,25,2,28,50,80,81,93,23,29,53,41}
local rare={25,92,221,23,38,278,383,40,413,234,353}
local below={30,40,50,60,70,80,90,94,98}
local HONEY = 94

local function find(level,random)
  if random(10)~=1 then return nil end
  local row,roll=min(9,floor((level-1)/10)),random(100)-1
  for i,limit in ipairs(below) do if roll<limit then return common[row+i] end end
  return rare[row+100-roll]
end

return function(cart,player,random)
  for _,record in ipairs(player.party) do
    if not record.egg and (record.item or 0)==0 then
      local ability=Roster.mon(cart,record).ability
      if ability==Abilities.PICKUP then record.item=find(record.level,random)
      elseif ability==Abilities.HONEY_GATHER and random(100)<=5*floor((record.level+9)/10) then record.item=HONEY end
    end
  end
end
