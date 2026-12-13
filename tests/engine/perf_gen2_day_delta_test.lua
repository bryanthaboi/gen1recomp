local B=require("src.core.gen2.BugContest")
local A=require("src.core.gen2.Apricorns")
local P=require("src.core.gen2.Pokerus")
A.dailyReset=function(s) s.reset=true end
local old, calls, reads=B.elapsedSince,0,0
B.elapsedSince=function(stamp,now,depth)
  if depth=="day" then calls=calls+1 end
  return old(stamp,now,depth)
end
local function save(day)
  return {dailyReset={day=day,remaining=3},pokerusStartDay=day,party={{pokerus=0x14}}}
end
B.now=function()
  reads=reads+1
  return {day=reads+5}
end
local s=save(6)
assert(not A.checkDailyResetTimer(s) and P.checkTick(s))
assert(reads==2 and s.dailyReset.day==6 and s.pokerusStartDay==7)
local count=calls
s.dailyReset.remaining=1
assert(A.checkDailyResetTimer(s) and s.reset and reads==4 and s.dailyReset.day==9)
for _,case in ipairs({{7,7},{139,1},{8,7},{1},{nil,1}}) do
  local now, stamp={day=case[2]}, {day=case[1]}
  local days=old(stamp,now,"day").days
  s=save(case[1])
  local left,expired=A.updateTimeRemaining(3,days)
  assert(A.checkDailyResetTimer(s,now)==expired)
  assert(s.dailyReset.remaining==(expired and 1 or left))
  if expired then assert(s.dailyReset.day==now.day) else assert(s.dailyReset.day==stamp.day) end
  local tick=case[1]~=nil and days~=0
  assert(P.checkTick(s,now)==tick)
  assert(s.pokerusStartDay==stamp.day)
  assert(s.party[1].pokerus==0x14-(tick and math.min(4,days) or 0))
end
assert(reads==4)
assert(count==0,"table day calls "..count)
assert(calls==0)
