-- The calendar (FieldSystem_CheckDayChange). What changes from day to day does
-- so only when the date has moved on. A clock that was set back only counts
-- from its new date: nothing that was used up today comes back.
local Days = {}

-- Called with the player, the number of days that have passed and the cartridge.
Days.passed = {
  function(p) for i=0xAA0,0xB5F do p.flags[tostring(i)] = nil end end,
  function(p) p.trees = {} end,
  function(p) p.lottery = nil end,
  function(p) require("src.core.game4.field.ops.Buena").newDay(p) end,
  function(p) if type(p.swarm)=="table" then p.swarm.seed = nil end end,
  function(p,days) require("src.core.game4.Calls").days(p,days) end,
  function(p,days) require("src.core.game4.field.Pokerus").pass(p.party or {},days) end,
  function(p,days) require("src.core.game4.Aprijuice").days(p,days) end,
  function(p,days,cart) if cart then require("src.core.game4.safari.Zone").days(cart,p,days) end end,
}

-- The number of a date written as in p.day.
local function number(day)
  local y,m,d = tostring(day):match("^(%d%d%d%d)(%d%d)(%d%d)$")
  local noon = y and os.time({year=tonumber(y),month=tonumber(m),day=tonumber(d),hour=12})
  return noon and math.floor(noon/86400+0.5)
end

function Days.update(p,cart)
  local today,before = os.date("%Y%m%d"),p.day
  if before==today then return end
  local days = before and number(today) and number(before) and number(today)-number(before)
  p.day = today
  if before==nil then
    return require("src.core.game4.field.ops.Buena").newDay(p)
  elseif days and days<0 then
    -- Trees picked and the lottery drawn on the later date still count.
    p.lottery = p.lottery or before
    for key,day in pairs(p.trees or {}) do if day==before then p.trees[key] = today end end
    return
  end
  for _,change in ipairs(Days.passed) do change(p,days or 1,cart) end
end

return Days
