local DSHooks = require("src.mods.DSHooks")
local Runtime = require("src.mods.Runtime")
local Fishing = {}
local whole = DSHooks.whole

local function same(a, b)
  if #a ~= #b then return false end
  for i, row in ipairs(a) do
    for key, value in pairs(b[i]) do if row[key] ~= value then return false end end
    for key in pairs(row) do if b[i][key] == nil then return false end end
  end
  return true
end

local function copyRows(rows)
  local out = {}
  for i, row in ipairs(rows) do
    out[i] = {}
    for key, value in pairs(row) do out[i][key] = value end
  end
  return out
end

function Fishing.rows(game, slots)
  for _, row in ipairs(slots) do row.species = DSHooks.named(game, "species", row.species) end
  return slots
end

function Fishing.cast(game, rod, mapId, slots, random, roll, bites)
  if not (DSHooks.live(game) and Runtime.wantsHook("encounter.fishing")) then return roll() end
  if type(slots) == "function" then slots = Fishing.rows(game, slots()) end
  local rows = copyRows(slots)
  local species, level
  local enc = Runtime.call("encounter.fishing", function(_, _, list)
    if type(list) ~= "table" then return nil end
    if same(list, slots) then species, level = roll()
    elseif #list > 0 and bites() then
      local total = 0
      for _, row in ipairs(list) do total = total + (whole(row.chance, 0, 100) or math.floor(100 / #list)) end
      local pick = total > 0 and random(total) or 1
      for _, row in ipairs(list) do
        pick = pick - (whole(row.chance, 0, 100) or math.floor(100 / #list))
        if pick <= 0 then
          local low = whole(row.minLevel or row.level, 1, 100)
          local high = whole(row.maxLevel or row.level, 1, 100)
          if low and high then
            if high < low then low, high = high, low end
            species, level = DSHooks.numbered(game, "species", row.species), low + random(high - low + 1) - 1
          end
          break
        end
      end
    end
    if species then return { species = species, level = level } end
  end, rod, mapId, rows)
  if not DSHooks.sound(enc) then return nil end
  return DSHooks.numbered(game, "species", enc.species), enc.level
end

return Fishing
