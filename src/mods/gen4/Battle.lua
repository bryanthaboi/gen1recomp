local Abilities = require("src.core.game4.battle.Abilities")
local Ailments = require("src.core.game4.battle.Ailments")
local Change = require("src.core.game4.battle.Change")
local Damage = require("src.core.game4.battle.Damage")
local Data = require("src.core.game4.battle.Data")
local DSBattle = require("src.mods.DSBattle")
local Types = require("src.core.game4.battle.Types")
local Wards = require("src.core.game4.battle.Wards")
local Battle = {}

local STATS = { spAtk = "specialAttack", spDef = "specialDefense" }
local MISSED = { butItFailed = function() return "Failed.", 796 end,
  didntAffect = function(a) return "No effect.", 27, a.target end,
  evadedAttack = function(a) return "Missed!", 24, a.target end }

local function port(a, say)
  local cart = a.opts.cart
  return { user = a.user, target = a.target, move = a.move, called = a.opts.called,
    say = function(text) say(text, { text = text }) end,
    anim = function(number)
      a.opts.shown = a.opts.shown or { user = a.user, target = a.target, from = 0 }
      a.opts.shown.move = Data.move(cart, number, {})
    end,
    inflict = function(mon, kind, opts)
      local own = mon == a.user
      if opts.secondary and not own and Abilities.of(mon, a.user) == Abilities.SHIELD_DUST then return false end
      if not Ailments.afflict(mon, kind, a.random, a.user, own and "self" or nil, a.weather) then return false end
      say(mon.name .. " has a condition.", Ailments.text[kind], mon)
      if not own then a.mirror = { mon, a.user } end
      return true
    end,
    cure = Ailments.cure, covered = Wards.covers,
    stage = function(mon, stat, delta)
      local line, moved = Change(a, mon, STATS[stat] or stat, delta)
      say(unpack(line, 1, 4))
      return moved
    end,
    compute = function(power, kind, critical)
      local move = setmetatable({ power = power or a.move.power, type = kind or a.move.type }, { __index = a.move })
      local multiple = Types.multiplier(move.type, a.target, a.user)
      if move.power <= 0 or multiple == 0 then return 0, { effectiveness = multiple, critical = false } end
      local copy = setmetatable({ move = move, multiple = multiple, crits = critical, effect = false }, { __index = a })
      Damage.ready(copy)
      return Damage.roll(copy), { effectiveness = multiple, critical = critical }
    end,
    accuracy = function()
      a.rolls = true
      local missed = a.misses()
      a.rolls = nil
      return not missed
    end,
    call = function(number) a.opts.calls = number end }
end

function Battle.effect(b, move)
  local record, id, game = DSBattle.effect(b, move)
  if not record then return nil end
  if record.kind ~= "primary" then
    return { landed = function(a)
      local _, texts = DSBattle.run(b, record, id, game, port(a, a.say))
      for _, text in ipairs(texts) do a.say(text, { text = text }) end
    end }
  end
  if move.category ~= 2 then return nil end
  return { missed = MISSED[record.missText],
    accuracy = function(a, value) return (record.accuracyChecked or a.rolls) and value or 0 end,
    status = function(a)
      local lines, words = {}, {}
      local function say(...)
        local line = { ... }
        line.at = a.now()
        lines[#lines + 1], words[#words + 1] = line, line[1]
      end
      local failed, texts = DSBattle.run(b, record, id, game, port(a, say))
      for _, text in ipairs(texts) do say(text, { text = text }) end
      a.failed = failed or nil
      if failed or #lines > 0 then
        return table.concat(words, " "), { id = failed and 796 or nil, lines = lines }
      end
    end }
end

local function enemy(b, mon)
  local side, slot = b:position(mon)
  local trainer = side == 2 and b:trainerAt(2, slot)
  return trainer and not trainer.flags and trainer.id or nil
end

function Battle.class(b, mon, o) return DSBattle.classAction(b, enemy(b, mon), mon, o) end

local function moves(mon, usable)
  local out = {}
  for slot, move in ipairs(mon.moves) do
    out[slot] = { slot = slot, move = move, usable = usable[slot] and (mon.pp[move.key] or 0) > 0 or false }
  end
  return out
end
function Battle.brain(b, mon, target, usable)
  return DSBattle.brain(b, enemy(b, mon), mon, target, moves(mon, usable))
end
function Battle.score(b, mon, target, usable, scores)
  return DSBattle.score(b, enemy(b, mon), mon, target, moves(mon, usable), scores)
end

return Battle
