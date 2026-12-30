-- The clock of the console the route driver plays on. It is the real one until
-- a leg lets days or hours go by. The next phase then goes on from the day in
-- its save, or everything that waits for a new day would start over.
local Time={ahead=0}
local date,time=os.date,os.time

function Time.pass(seconds)
  if Time.ahead==0 then
    os.date=function(format,at) return date(format,at or time()+Time.ahead) end
    os.time=function(t) return t and time(t) or time()+Time.ahead end
    -- These two have taken hold of the real one.
    require("src.core.game4.field.Phone").now=os.time
    require("src.core.game4.BerryPots").clock=os.time
  end
  Time.ahead=Time.ahead+seconds
end

function Time.carryOn(bytes)
  local saved=bytes and require("src.core.SaveSerializer").decode(bytes)
  local y,m,d=tostring(saved and saved.day):match("^(%d%d%d%d)(%d%d)(%d%d)$")
  if not y then return end
  local now=os.date("*t")
  local function noon(year,month,day) return time({year=year,month=month,day=day,hour=12}) end
  local days=math.floor((noon(tonumber(y),tonumber(m),tonumber(d))-noon(now.year,now.month,now.day))/86400+0.5)
  if days>0 then Time.pass(days*86400) end
end

-- On to an hour of the next such day (1 is Sunday), today if it isn't over.
function Time.untilDay(wday,hour)
  local now=os.date("*t")
  local seconds=(wday-now.wday)%7*86400+(hour-now.hour)*3600-now.min*60
  Time.pass(seconds<0 and seconds+7*86400 or seconds)
end

return Time
