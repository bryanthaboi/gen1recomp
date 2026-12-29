local Calendar = {}

Calendar.periods = { [0] = "MORNING", "DAY", "EVENING", "NIGHT", "LATE_NIGHT" }
Calendar.seasons = { "SPRING", "SUMMER", "AUTUMN", "WINTER" }

local function has(list, value)
  if not list then return true end
  for _, entry in ipairs(list) do if entry == value then return true end end
  return false
end

-- Days count from Sunday, 0. Hours that end at or before their start run past
-- midnight and belong to the day they start on.
function Calendar.open(row, weekday, hour)
  if not row.from then return has(row.days, weekday) end
  if row.to > row.from then
    return has(row.days, weekday) and hour >= row.from and hour < row.to
  end
  return hour >= row.from and has(row.days, weekday)
    or hour < row.to and has(row.days, (weekday + 6) % 7)
end

function Calendar.state(row, now)
  if row.locked then return "locked" end
  if row.done then return "done" end
  if row.seasons and not has(row.seasons, now.season) then return "later" end
  return Calendar.open(row, now.weekday, now.hour) and "open" or "later"
end

return Calendar
