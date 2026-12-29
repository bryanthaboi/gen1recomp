local Live = require("src.online.global.Live")

-- Musicals of friends, from the group that a leader opens to every Appeal.
local Shows = setmetatable({}, { __index = Live })
Shows.__index = Shows

Shows.SEATS = 4

local STAGES = { open = true, dress = true, play = true, done = true, closed = true }

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

local function id(value) return type(value) == "string" and #value == 24 and not value:find("[^0-9a-f]") end

local function rows(raw, most, low, high, from, to, turn)
  if type(raw) ~= "table" or #raw > most then return end
  local out = {}
  for i, one in ipairs(raw) do
    if type(one) ~= "table" or not whole(one[1], low, high) or not whole(one[2], from, to)
        or turn and not whole(one[3], -turn, turn) then
      return
    end
    out[i] = { one[1], one[2], turn and one[3] or nil }
  end
  return out
end

local function member(raw)
  local mon = type(raw) == "table" and raw.mon
  if type(mon) ~= "table" or not Live.named(raw.name) or not whole(raw.gender, 0, 1) or not whole(mon.id, 1, 649)
      or not whole(mon.form, 0, 63) or not whole(mon.gender, 0, 2) then
    return
  end
  local outfit, appeals = rows(raw.outfit, 9, 0, 8, 0, 99, 2730), rows(raw.appeals, 2, 0, 36000, 7, 8)
  if not outfit or not appeals then return end
  return { name = raw.name, gender = raw.gender, outfit = outfit, appeals = appeals, ready = raw.ready == true,
    left = raw.left == true, mon = { id = mon.id, form = mon.form, gender = mon.gender, shiny = mon.shiny == true } }
end

-- Answers the group, false when nothing is new, or nil and a reason.
local function read(data, why)
  if not data then return nil, why end
  if data.waiting then return false end
  if not id(data.group) or not STAGES[data.stage] or not whole(data.rev, 0, 1e6) or not whole(data.show, 1, 4)
      or not whole(data.seed, 1, 2147483646) or not whole(data.points, 0, 65535) or type(data.members) ~= "table"
      or #data.members < 1 or #data.members > Shows.SEATS or not whole(data.seat, 0, #data.members - 1) then
    return nil, "offline"
  end
  local out = { group = data.group, stage = data.stage, rev = data.rev, show = data.show, seed = data.seed,
    points = data.points, seat = data.seat, members = {} }
  for i, raw in ipairs(data.members) do
    out.members[i] = member(raw)
    if not out.members[i] then return nil, "offline" end
  end
  return out
end

function Shows.new(terminal, gen, game) return setmetatable(Live.new(terminal, gen, game), Shows) end

local function shown(mon)
  return { id = mon.id, form = mon.form or 0, gender = mon.gender or 2, shiny = mon.shiny == true }
end

function Shows:lead(pairs, mon, show, points)
  return read(self:ask("shows/lead", { pairs = pairs, mon = shown(mon), show = show, points = points }))
end

function Shows:find(pairs)
  local data, why = self:ask("shows/find", { pairs = pairs })
  if not data then return nil, why end
  local out = {}
  for _, raw in ipairs(type(data.groups) == "table" and data.groups or {}) do
    if type(raw) == "table" and id(raw.group) and Live.named(raw.name) and whole(raw.show, 1, 4)
        and whole(raw.size, 1, Shows.SEATS) then
      out[#out + 1] = { group = raw.group, name = raw.name, show = raw.show, size = raw.size }
    end
  end
  return out
end

function Shows:join(group, pairs, mon)
  return read(self:ask("shows/join", { group = group, pairs = pairs, mon = shown(mon) }))
end
function Shows:start(group) return read(self:ask("shows/start", { group = group })) end
function Shows:wait(group, rev) return read(self:ask("shows/wait", { group = group, rev = rev })) end
function Shows:dress(group, outfit) return read(self:ask("shows/dress", { group = group, outfit = outfit })) end
function Shows:play(group, rev, appeals, over)
  return read(self:ask("shows/play", { group = group, rev = rev, appeals = appeals, over = over }))
end
function Shows:leave() return self:ask("shows/leave", {}) end

return Shows
