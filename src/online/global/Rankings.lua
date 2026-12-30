local Videos = require("src.online.global.Videos")

-- The weekly rankings of HeartGold's Trainers, by team.
local Rankings = setmetatable({}, { __index = Videos })
Rankings.__index = Rankings

local TYPES, SHOWN, RECORDS = 16, 20, 81

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

function Rankings.new(terminal, game)
  return setmetatable(Videos.new(terminal, 4, game), Rankings)
end

local function teams(raw, low, high, most, scored)
  if type(raw) ~= "table" or #raw > most then return nil end
  local out, taken = {}, {}
  for i, one in ipairs(raw) do
    local id, score = one, i
    if scored then
      if type(one) ~= "table" or not whole(one.score, 0, 1e15) then return nil end
      id, score = one.id, one.score
      if i > 1 and score > out[i - 1].score then return nil end
    end
    if not whole(id, low, high) or taken[id] then return nil end
    taken[id] = true
    out[i] = { id = id, score = score }
  end
  return out
end

local function week(self, raw, scored)
  if type(raw) ~= "table" or #raw ~= 3 then return {} end
  local out = {}
  for i, one in ipairs(raw) do
    if type(one) ~= "table" or not whole(one.record, 0, RECORDS - 1) then return {} end
    local types = teams(one.types, 0, TYPES - 1, TYPES, scored)
    local species = teams(one.species, 1, self.kind.species, SHOWN, scored)
    if not types or not types[1] or not species then return {} end
    out[i] = { record = one.record, types = types, species = species }
  end
  return out
end

-- Answers {current, last}, each of three rankings or empty, or nil and a reason.
function Rankings:view(team, stats)
  local data, why = self:ask("rankings/view", { type = team.type, species = team.species, stats = stats })
  if not data then return nil, why end
  return { current = week(self, data.current), last = week(self, data.last, true) }
end

return Rankings
