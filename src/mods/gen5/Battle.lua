local DSBattle = require("src.mods.DSBattle")
local DSHooks = require("src.mods.DSHooks")
local Rules = require("src.core.game5.battle.Rules")
local Battle = {}

local STATS = { attack = 1, defense = 2, spAtk = 3, spDef = 4, speed = 5, accuracy = 6, evasion = 7 }
local KINDS = { paralyze = 1, sleep = 2, freeze = 3, burn = 4, poison = 5, toxic = 5 }

local function port(b, source, target, slot, move, o)
  return { user = source, target = target, move = move, called = slot ~= nil and slot.id ~= move.id,
    say = function(text) b:say(text) end, anim = o.anim, cure = function(mon) Rules.cure(b, mon) end,
    covered = function(mon) return b.stages[mon].substitute ~= nil end,
    inflict = function(mon, kind, opts)
      if mon ~= source and (b.stages[mon].substitute or Rules.guarded(b, mon)
          or opts.secondary and Rules.ability(b, mon) == 19) then return false end
      return Rules.afflict(b, mon, KINDS[kind], { minTurns = kind == "toxic" and 15 or 0 }, source)
    end,
    stage = function(mon, stat, delta)
      if delta < 0 and mon ~= source and b.stages[mon].substitute then return false end
      return Rules.change(b, source, mon, STATS[stat], delta)
    end,
    compute = function(power, kind, critical)
      local own = setmetatable({ power = power or move.power, kind = kind or move.kind }, { __index = move })
      local factor = Rules.multiplier(b, own, target, source)
      if own.power <= 0 or factor == 0 then return 0, { effectiveness = factor, critical = false } end
      return b:blow(source, target, own, critical), { effectiveness = factor, critical = critical }
    end,
    accuracy = function()
      return DSHooks.accuracy(b, source, target, move, function(m) return Rules.accurate(b, source, target, m) end)
    end,
    call = function(number)
      o.flush()
      b:call(source, target, number, slot)
    end }
end

local function primary(b, move)
  local record, id, game = DSBattle.effect(b, move)
  if record and record.kind == "primary" and move.category == 0 then return record, id, game end
end

function Battle.sure(b, move)
  local record = primary(b, move)
  return record ~= nil and not record.accuracyChecked
end

function Battle.missed(b, target, move)
  local record = primary(b, move)
  local text = record and record.missText
  if text == "butItFailed" then b:say(b:msg(15, 71))
  elseif text == "didntAffect" then b:notify(target, 210)
  else return false end
  return true
end

function Battle.status(b, source, target, slot, move, action)
  local record, id, game = primary(b, move)
  if not record then return false end
  local queue, shown, own = {}, move, rawget(b, "say")
  b.say = function(_, text, effect) queue[#queue + 1] = { text, effect } end
  local function flush(failed)
    if not queue then return end
    local rows = queue
    queue, b.say = nil, own
    b:say(action, not failed and { kind = "move", source = source, target = target, move = shown } or nil)
    for _, row in ipairs(rows) do b:say(row[1], row[2]) end
  end
  local failed, texts = DSBattle.run(b, record, id, game, port(b, source, target, slot, move,
    { flush = flush, anim = function(number) shown = b:move(number) end }))
  flush(failed)
  for _, text in ipairs(texts) do b:say(text) end
  return true
end

function Battle.landed(b, source, target, slot, move, action)
  local record, id, game = DSBattle.effect(b, move)
  if not record or record.kind == "primary" then return end
  local function anim(number)
    b:say(action, { kind = "move", source = source, target = target, move = b:move(number) })
  end
  local _, texts = DSBattle.run(b, record, id, game, port(b, source, target, slot, move,
    { flush = function() end, anim = anim }))
  for _, text in ipairs(texts) do b:say(text) end
  Rules.berry(b, target)
end

local function enemy(b, owner) return owner and not b.facility and owner.id or nil end

function Battle.class(b, owner, mon, o) return DSBattle.classAction(b, enemy(b, owner), mon, o) end

function Battle.pick(b, owner, mon, target, slot, values)
  local id = enemy(b, owner)
  local moves, scores, top = {}, {}, 0
  if not id then return slot end
  for i, own in ipairs(mon.moves) do
    moves[i] = { slot = i, move = b:move(own.id), usable = b:canUse(mon, own) and true or false }
    top = math.max(top, values and values[own] or 0)
  end
  local brain = DSBattle.brain(b, id, mon, target, moves)
  if brain then return mon.moves[brain] end
  for i, own in ipairs(mon.moves) do
    local value = values and (values[own] or 0)
    scores[i] = value and (value < 0 and 80 or 90 + math.floor(10 * value / math.max(1, top))) or 100
  end
  if not DSBattle.score(b, id, mon, target, moves, scores) then return slot end
  local best, most = {}, nil
  for i, row in ipairs(moves) do
    if row.usable and (not most or scores[i] >= most) then
      if scores[i] ~= most then best, most = {}, scores[i] end
      best[#best + 1] = mon.moves[i]
    end
  end
  return best[1] and best[DSHooks.rng(b)(1, #best)] or slot
end

return Battle
