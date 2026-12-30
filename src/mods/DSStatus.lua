local DSHooks = require("src.mods.DSHooks")
local DSHost = require("src.mods.DSHost")
local DSMechanics = require("src.mods.DSMechanics")
local DSRecords = require("src.mods.DSRecords")
local Logger = require("src.core.Logger")
local DSStatus = {}
local floor, max, min = math.floor, math.max, math.min

local weak = { __mode = "k" }
local slots, views, natives = setmetatable({}, weak), setmetatable({}, weak), setmetatable({}, weak)

function DSStatus.name(b, mon) return b.label and b:label(mon) or mon.name end
function DSStatus.side(game, mon)
  return (select(2, DSRecords.place(mon, game.mods.generation, game.data)))
end
function DSStatus.native(who) return who and (natives[who] or who) end

function DSStatus.view(b, game, mon)
  if not mon then return nil end
  local list = views[b] or setmetatable({}, weak)
  views[b] = list
  if not list[mon] then
    local extra = { mon = function() return mon end, name = function() return DSStatus.name(b, mon) end,
      side = function() return DSStatus.side(game, mon) end,
      modStatus = function() return slots[mon] and slots[mon].id end }
    list[mon] = setmetatable({}, { __newindex = mon, __index = function(_, key)
      if extra[key] then return extra[key]() end
      return mon[key]
    end })
    natives[list[mon]] = mon
  end
  return list[mon]
end

function DSStatus.texts(rows)
  local out = {}
  for i, text in ipairs(type(rows) == "table" and rows or {}) do out[i] = tostring(text) end
  return out
end

function DSStatus.reset() slots = setmetatable({}, weak) end
function DSStatus.of(mon) return slots[mon] end
function DSStatus.cure(mon) slots[mon] = nil end

local function call(slot, name, ...)
  local fn = slot.record[name]
  if type(fn) ~= "function" then return false end
  local ok, first, second = pcall(fn, ...)
  if ok then return true, first, second end
  Logger.error("status %s %s failed: %s", tostring(slot.id), name, tostring(first))
  return false
end

function DSStatus.inflict(b, game, mon, id, opts, source)
  local records = DSMechanics.registry(game, "statuses")
  local record = records and records[id]
  if type(record) ~= "table" or mon.status or slots[mon] then return nil end
  local slot, who = { id = id, record = record, game = game }, DSStatus.view(b, game, mon)
  if record.canInflict then
    local ok, allowed = call(slot, "canInflict", who, opts)
    if not ok or not allowed then return nil end
  end
  slots[mon] = slot
  local display, lines = DSStatus.name(b, mon), nil
  if record.onInflict then lines = select(2, call(slot, "onInflict", b, who, opts, display))
  else lines = { display .. " was afflicted by " .. tostring(record.label or id) .. "!" } end
  DSHooks.statusInflicted(b, mon, nil, source, id)
  return DSStatus.texts(lines)
end

local function bound(mon, old)
  mon.hp = max(0, min(mon.maxHp, floor(tonumber(mon.hp) or old)))
end

function DSStatus.beforeMove(b, mon, early)
  local slot = slots[mon]
  if not b or not slot or ((slot.record.beforeMovePriority or 0) > 20) ~= early then return true end
  local old = mon.hp
  local ok, can, lines = call(slot, "beforeMove", DSStatus.view(b, slot.game, mon), DSHooks.rng(b), b)
  bound(mon, old)
  return not (ok and can == false) and mon.hp > 0, DSStatus.texts(lines)
end

function DSStatus.residual(b, mon)
  local slot = slots[mon]
  if not b or not slot or mon.hp <= 0 then return {} end
  local old = mon.hp
  local _, lines = call(slot, "residual", DSStatus.view(b, slot.game, mon), DSHooks.rng(b), b)
  bound(mon, old)
  return DSStatus.texts(lines)
end

function DSStatus.label(slot)
  return tostring(slot.record.hudLabel or slot.record.label or slot.id):sub(1, 4)
end

function DSStatus.catchBonus(mon)
  return slots[mon] and tonumber(slots[mon].record.catchBonus) or 0
end

local SPECIAL = { spAtk = true, spDef = true }
local NAMES = { specialAttack = "spAtk", specialDefense = "spDef" }
function DSStatus.penalty(mon, stat, value)
  local penalty = slots[mon] and slots[mon].record.statPenalty
  if not penalty then return value end
  stat = NAMES[stat] or stat
  local named = NAMES[penalty.stat] or penalty.stat
  if named ~= stat and not (named == "special" and SPECIAL[stat]) then return value end
  return max(1, floor(value / max(1, penalty.div or 1)))
end

function DSStatus.leave(mon, record)
  local slot = slots[mon]
  slots[mon] = nil
  if slot and mon.hp > 0 and not slot.record.cureOnSwitch then slots[record or mon] = slot end
end
function DSStatus.arrive(mon, record)
  local slot = record and slots[record]
  if not slot then return end
  slots[record] = nil
  slots[mon] = slot
end
function DSStatus.returned(mon)
  if slots[mon] and slots[mon].record.cureOnSwitch then slots[mon] = nil end
end

return DSStatus
