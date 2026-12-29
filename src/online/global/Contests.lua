local Live = require("src.online.global.Live")

-- The weekly competition: what is on, taking part and giving up.
local Contests = setmetatable({}, { __index = Live })
Contests.__index = Contests

Contests.RULES = 4

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

local function record(raw)
  local card = type(raw) == "table" and Live.record(raw.card)
  if not card then return end
  local placed = whole(raw.rank, 1, 1e6) and whole(raw.of, raw.rank, 1e6)
  return { card = card, rank = placed and raw.rank or nil, of = placed and raw.of or nil }
end

local function read(data, why)
  if not data then return nil, why end
  local on = data.contest
  if type(on) ~= "table" or not whole(on.id, 0, 1e6) or not whole(on.rule, 0, Contests.RULES - 1)
      or not whole(on.opens, 0, 1e6) or not whole(on.closes, 0, 1e6) then
    return nil, "offline"
  end
  local out = { id = on.id, rule = on.rule, opens = on.opens, closes = on.closes }
  if data.own ~= nil then
    out.own = record(data.own)
    if not out.own then return nil, "offline" end
    out.own.out = data.own.out == true
    if not out.own.out then
      local team = data.own.team
      if type(team) ~= "table" or #team < 1 or #team > 6 then return nil, "offline" end
      out.own.team = team
    end
  end
  if data.last ~= nil then
    out.last = record(data.last)
    if not out.last or not whole(data.last.rule, 0, Contests.RULES - 1) then return nil, "offline" end
    out.last.rule = data.last.rule
  end
  return out
end

function Contests.new(terminal, gen, game) return setmetatable(Live.new(terminal, gen, game), Contests) end

function Contests:now() return read(self:ask("contests/now", {})) end
function Contests:enter(id, team) return read(self:ask("contests/join", { id = id, team = team })) end
function Contests:withdraw(id) return read(self:ask("contests/leave", { id = id })) end

return Contests
