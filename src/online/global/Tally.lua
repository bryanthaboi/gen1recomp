local Tally = {}

-- The records of battles, wins, losses and draws, then of trades. "near" is the
-- Union Room, "far" is everything over Wi-Fi and "talk" the GTS Negotiations.
-- src/battle/battle_022378C0.c:61 and battle_main.c:1549. In Black, overlay 213
-- 0x021ba4bc counts battles, and 119 0x021e07ac, 135 0x02201b58 and
-- 137 0x021df5c6 count trades.
local BATTLES = {
  [4] = { near = { 21, 22, 23, 24 }, far = { 26, 27, 28, 29 } },
  [5] = { near = { 13, 14, 15 }, far = { 17, 18, 19, 20 } },
}
local TRADES = {
  [4] = { near = 20, far = 25, talk = 25 },
  [5] = { near = 12, far = 16, talk = 90 },
}
local ENDS = { win = 2, won = 2, gone = 2, lose = 3, lost = 3, draw = 4 }

local function add(gen, p, id)
  if not id then return end
  if gen == 4 then require("src.core.game4.Records").add(p, id)
  else require("src.core.game5.script.Postgame").record(p, id, 1) end
end

function Tally.battle(gen, p, how, result)
  local ids, ending = BATTLES[gen][how], ENDS[result]
  if not ending then return end
  add(gen, p, ids[1])
  add(gen, p, ids[ending])
end

function Tally.trade(gen, p, how) add(gen, p, TRADES[gen][how]) end

return Tally
