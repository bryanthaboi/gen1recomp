-- The calendar: what changes with the day, a clock set back, and midnight
-- without leaving the map.
local T=require("tests.harness").suite("HeartGold calendar")
local Days=require("src.core.game4.field.Days")
local Calls=require("src.core.game4.Calls")
local date,today=os.date,"20270104"
os.date=function(format,time) return format=="%Y%m%d" and not time and today or date(format,time) end
local function player()
  local p={flags={},vars={},trees={},trainerId=5,day="20270104",swarm={on=true,seed=7}}
  p.flags["2720"],p.trees["155:3"],p.flags["2719"]=true,"20270104",true
  Calls.part(p,"kenji").wait=5
  return p
end
local p=player()
Days.update(p)
T.eq(p.flags["2720"],true,"nothing on the same day")
today="20270103"
Days.update(p)
T.eq(p.day,"20270103","the clock was set back")
T.eq(p.flags["2720"],true,"what was used up stays so")
T.eq(p.swarm.seed,7,"so does the outbreak")
T.eq(p.trees["155:3"],"20270103","and the tree is still bare")
T.eq(p.lottery,"20270104","and the drawing the same")
T.eq((Calls.kenji(p)),5,"Kenji waits as before")
today="20270106"
Days.update(p)
T.eq(p.flags["2720"],nil,"three days later the daily flags are gone")
T.eq(p.flags["2719"],true,"but no others")
T.eq(p.swarm.seed,nil,"a new outbreak")
T.check(p.trees["155:3"]==nil and p.lottery==nil,"trees and the drawing too")
T.eq((Calls.kenji(p)),2,"Kenji's three days")
p={flags={["2720"]=true},vars={}}
Days.update(p)
T.eq(p.day,today,"a save from before the calendar")
T.eq(p.flags["2720"],true,"starts with today")
-- Summer time starts and ends in these nights. In Britain and Ireland one of
-- them used to count as no day, the other as two.
for _,row in ipairs({{"20270327","20270328",1},{"20271030","20271031",1},{"20271231","20280101",1},
    {"20280228","20280301",2},{"20270228","20270301",1},{"20270101","20280101",365}}) do
  today=row[2]
  p={flags={},vars={},trees={},day=row[1]}
  local passed
  Days.passed[#Days.passed+1]=function(_,days) passed=days end
  Days.update(p)
  Days.passed[#Days.passed]=nil
  T.eq(passed,row[3],row[1].." to "..row[2])
end
os.date=date
local Font=require("src.core.game4.Font")
T.eq(Font.character(0xEE)..Font.character(0xEF),"㊚㊛","the signs in the trade questions")
T.finish()
