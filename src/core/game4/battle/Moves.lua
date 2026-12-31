-- Moves the original singles out by number rather than by effect.
local MoveList = require("src.core.game4.MoveList")
local Moves = {}

-- sMetronomeUnuseableMoves / sEncoreFailMoves (battle_util.c:5999-6065).
Moves.noMimic={[102]=true,[118]=true,[165]=true,[166]=true,[448]=true}
Moves.noEncore={[102]=true,[119]=true,[144]=true,[165]=true,[166]=true,[227]=true}
Moves.noMetronome={[68]=true,[102]=true,[118]=true,[119]=true,[165]=true,[166]=true,[168]=true,
  [182]=true,[194]=true,[197]=true,[203]=true,[214]=true,[243]=true,[264]=true,[266]=true,
  [270]=true,[271]=true,[274]=true,[289]=true,[343]=true,[364]=true,[382]=true,[383]=true,
  [415]=true,[448]=true}

function Moves.known(mon,id)
  for _,mv in ipairs(mon.moves or {}) do
    if mv.id==id then return true end
  end
  return false
end

-- barred(id) says what the field doesn't allow.
function Moves.metronome(user,random,barred)
  for _=1,2000 do
    local list=MoveList.list()
    local id=random(467+#list)
    id=list[id-467] or id
    if not Moves.noMetronome[id] and not Moves.known(user,id) and not (barred and barred(id)) then return id end
  end
  return 33
end

return Moves
