local Fill = {}

local SEAT = { player = 0, enemy = 1 }

function Fill.who(fill, role)
  local at = fill[role]
  if type(at) == "string" then return SEAT[at] end
  if type(at) == "table" then return at.side, at.index end
end

function Fill.value(v, names)
  if type(v) == "table" then
    if v.move then return names.move(v.move) end
    if v.species then return names.species(v.species) end
    if v.type then return names.type(v.type) end
    return nil
  end
  return v
end

function Fill.delta(fill) return tonumber(fill.delta) or 0 end

function Fill.moveOf(v) return type(v) == "table" and v.move or tonumber(v) end

local MOVE_STRUGGLE = 165

local function num(v) return tonumber(v) or 0 end

-- src/battle_util.c:302
function Fill.refusal(st, seat, slot, rows)
  local State = require("src.core.game3.battle.state")
  local b, foe = State.battler(st, seat), State.battler(st, 1 - seat)
  local id = b and b.mon and num(b.mon.moves[slot]) or 0
  if id == 0 then return nil end
  local why
  if num(b.expDisabledMove) == id then why = "STRINGID_PKMNMOVEISDISABLED" end
  if (b.expTormented or b.torment) and id ~= MOVE_STRUGGLE and num(b.lastMoveId or b.lastMove) == id then
    why = "STRINGID_PKMNCANTUSEMOVETORMENT"
  end
  if num(b.expTauntedTurns) > 0 and rows[id] and rows[id][1] == 0 then why = "STRINGID_PKMNCANTUSEMOVETAUNT" end
  for i = 1, foe and foe.expImprison and 4 or 0 do
    if num(foe.mon.moves[i]) == id then why = "STRINGID_PKMNCANTUSEMOVESEALED" end
  end
  if num(b.mon.pp[slot]) <= 0 then why = "STRINGID_NOPPLEFT" end
  return why, { active = { side = seat }, currentMove = { move = id } }
end

return Fill
