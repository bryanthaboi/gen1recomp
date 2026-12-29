local E = require("src.core.game3.battle.effect_ids")

local M = {}

-- pokefirered/include/battle.h:59
local SELECTED, DEPENDS, USER, FIELD = 0, 1, 16, 64

local SAME = {}
for _, id in pairs(E) do
  if type(id) == "number" then SAME[id] = true end
end

-- include/constants/move_effects.h:252
local LATER = {
  [254] = E.RECOIL, [255] = E.SEMI_INVULNERABLE, [256] = E.SEMI_INVULNERABLE,
  [257] = E.HIT, [260] = E.FREEZE_HIT, [261] = E.TRAP, [262] = E.DOUBLE_EDGE, [263] = E.SEMI_INVULNERABLE,
  [316] = E.SPECIAL_ATTACK_UP, [321] = E.SPECIAL_ATTACK_UP_2,
}

local TARGET4 = { [0] = SELECTED, [1] = DEPENDS, [2] = SELECTED, [4] = SELECTED, [8] = SELECTED, [16] = USER,
  [32] = USER, [64] = USER, [128] = FIELD, [256] = USER, [512] = USER, [1024] = SELECTED }
local TARGET3 = { [0] = SELECTED, [1] = DEPENDS, [2] = USER, [4] = SELECTED, [8] = SELECTED, [16] = USER,
  [32] = SELECTED, [64] = FIELD }
local TARGET5 = { [0] = SELECTED, [1] = USER, [2] = USER, [3] = SELECTED, [4] = SELECTED, [5] = SELECTED,
  [6] = USER, [7] = USER, [8] = SELECTED, [9] = SELECTED, [10] = USER, [11] = FIELD, [12] = USER, [13] = DEPENDS }

local TARGETS = { [3] = TARGET3, [4] = TARGET4, [5] = TARGET5 }

-- pokefirered/src/data/battle_moves.h:465
local CERTAIN = {}
for _, id in ipairs({ E.TRAP, E.PAY_DAY, E.RAMPAGE, E.THIEF, E.UPROAR, E.KNOCK_OFF, E.TOXIC,
  E.SWAGGER }) do CERTAIN[id] = true end

-- pokefirered/include/constants/pokemon.h:239
local FLAGS5 = { { bit = 0, flag = 1 }, { bit = 3, flag = 2 }, { bit = 4, flag = 4 }, { bit = 5, flag = 8 },
  { bit = 6, flag = 16 } }

function M.effect(gen, raw)
  if gen > 3 and LATER[raw] then return LATER[raw] end
  return SAME[raw] and raw or nil
end

-- pokefirered/src/data/battle_moves.h:3266, 3318
local POWER = { [E.SPIT_UP] = 100, [E.BEAT_UP] = 10 }

function M.power(effect, raw)
  return POWER[effect] or math.floor(tonumber(raw) or 0)
end

function M.flags(gen, raw)
  raw = tonumber(raw) or 0
  if gen < 5 then return raw % 64 end
  local out = 0
  for _, row in ipairs(FLAGS5) do
    if math.floor(raw / 2 ^ row.bit) % 2 == 1 then out = out + row.flag end
  end
  return out
end

function M.target(gen, raw, effect)
  if effect == E.CURSE then return SELECTED end
  if effect == E.PERISH_SONG then return USER end
  return TARGETS[gen][raw]
end

function M.chance(gen, mv, effect)
  local chance = tonumber(mv.effectChance) or 0
  if gen == 5 and chance == 0 then
    chance = (mv.flinch or 0) > 0 and mv.flinch or mv.change or 0
  end
  if chance == 0 and CERTAIN[effect] then chance = 100 end
  return math.max(0, math.min(100, chance))
end

M.SUPPORTED = SAME

return M
