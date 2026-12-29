local spell = require("src.mods.UnifiedIds").spell
local DSDetails = {}

local stats = { "attack", "defense", "speed", "specialAttack", "specialDefense" }
local spread = { "hp", "attack", "defense", "speed", "specialAttack", "specialDefense" }
local genders = { [0] = "male", "female", "genderless" }

local lists = setmetatable({}, { __mode = "k" })

local function named(N, game, kind)
  local known = lists[game.cart] or {}
  lists[game.cart] = known
  if known[kind] then return known[kind] end
  local rows, ids = {}, {}
  local source = N.wording[kind]
  for number = source.first, source.last do
    local name = N.words(game, source.names, number)
    local id = name and spell(name)
    if id and not ids[id] then
      local row = { id = id, name = name }
      if kind == "nature" then
        local up, down = math.floor(number / 5) + 1, number % 5 + 1
        if up ~= down then row.raises, row.lowers = stats[up], stats[down] end
      else
        local text = N.words(game, source.text, number)
        row.description = text and text:gsub("%s+", " ") or nil
      end
      rows[#rows + 1], ids[id], ids[number] = row, row, row
    end
  end
  known[kind] = { rows = rows, ids = ids }
  return known[kind]
end

local function copy(row)
  local out = {}
  for key, value in pairs(row) do out[key] = value end
  return out
end

function DSDetails.describe(N, game, kind, id)
  if not N.wording[kind] then return nil, "unknown kind" end
  local list = named(N, game, kind)
  if id == nil then
    local out = {}
    for i, row in ipairs(list.rows) do out[i] = copy(row) end
    return out
  end
  local row = type(id) == "string" and list.ids[id]
  if not row then return nil, "unknown " .. kind .. ": " .. tostring(id) end
  return copy(row)
end

local function six(values, default)
  local out = {}
  for i, name in ipairs(spread) do
    out[name] = type(values) == "table" and values[i] or type(values) == "number" and values or default
  end
  return out
end

-- An Egg keeps to itself what is in it, as on the summary screen.
function DSDetails.add(N, game, row, native)
  if row.isEgg then return end
  local d = N.detail(game, native)
  local nature, ability = named(N, game, "nature").ids[d.nature], named(N, game, "ability").ids[d.ability]
  row.gender, row.form = genders[d.gender or 2], d.form or 0
  row.nature, row.ability = nature and nature.id, ability and ability.id
  row.friendship = d.friendship
  row.ivs, row.evs = six(d.ivs, 15), six(d.evs, 0)
  local low, high = d.curve(row.level), row.level < 100 and d.curve(row.level + 1) or nil
  row.experience = { now = d.experience, level = low, next = high,
    progress = high and high > low and math.max(0, math.min(1, (d.experience - low) / (high - low))) or 0 }
end

return DSDetails
