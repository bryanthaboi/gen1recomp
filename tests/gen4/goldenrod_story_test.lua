-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/goldenrod_story_test.lua
-- Goldenrod City with the real maps, scripts and messages: the Radio Card,
-- Whitney, the shops, the lottery and the gates to the north. Battles return the result a test asks
-- for. TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Goldenrod story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Travel=require("src.core.game4.field.Travel")
local Roster=require("src.core.game4.battle.Roster")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

local date,day,weekday=os.date,20261227,1
os.date=function(format,time)
  if format=="%Y%m%d" then return tostring(day) end
  local now=date(format,time)
  if format=="*t" and not time then now.wday=weekday end
  return now
end

-- no lists the messages answered with No.
local function start(sprite,starter,change)
  local p=goldenrod(sprite,starter)
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function(s,b,i)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id)) end
    s.question=b.."/"..i
  end})
  r.no={}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  return r
end
local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end
local function forget(r) r.messages={} end

local quiz={["65/6"]=true,["65/8"]=true}
local function radio(r,answers)
  r.no=answers
  r:walk(112,13,10,"down")
  r.no={}
end
local function trainers(r)
  for _,id in ipairs({5,22,70,71}) do r.p.trainers[tostring(id)]=true end
end
local function whitney(r) r:walk(137,13,5,"up") end

-- 1. The quiz opens the Gym.
for _,who in ipairs({{0,155},{97,152}}) do
  local r=start(who[1],who[2])
  r:walk(76,366,336)
  check(r:shown(20) and not r:reaches(137,6,24),"someone stands in the Gym door")
  radio(r,{["65/3"]=true})
  check(r.messages["65/13"] and not r.p.radioCard,"the quiz can be declined")
  radio(r,{})
  check(r.messages["65/12"] and not r.p.radioCard and not r:flag(0x318),"a wrong answer ends it")
  saved(r,"after a wrong answer")
  radio(r,quiz)
  check(r.p.radioCard and r.p.mapCard and r:flag(0x8A) and r:flag(0x318),"the Radio Card joins the Map Card")
  check(not r:shown(7),"Whitney leaves for her Gym")
  saved(r,"Radio Card")
  forget(r)
  r:walk(112,13,10,"down")
  check(r.messages["65/11"] and not r.messages["65/3"],"the quiz isn't asked again")
  r:walk(76,366,336)
  check(not r:shown(20) and r:reaches(137,6,24),"the Gym is open")
  saved(r,"Gym open")
end

-- 2. Whitney, her Badge and TM45.
do
  local r=start(0,155,function(p) p.flags[tostring(0x318)]=true end)
  r:walk(137,6,24)
  r.lose[30]=true
  trainers(r)
  whitney(r)
  check(r.p.map==185 and r.blackouts==1 and r.battles[30]==1,"a loss ends at the Pokémon Center")
  check(r:var(0x410A)==0 and not Profile.hasBadge(r.p,2),"nothing is won by losing")
  saved(r,"after losing")
  r.lose={}
  whitney(r)
  eq(r.battles[30],2,"Whitney battles again")
  check(r:var(0x410A)==1 and r:flag(0x84) and not Profile.hasBadge(r.p,2) and r:count(372)==0,"she keeps the Badge")
  saved(r,"Whitney in tears")
  r:talk("up")
  check(r.battles[30]==2 and not Profile.hasBadge(r.p,2),"talking to her again changes nothing")
  r:walk(137,13,10)
  r:press("down")
  check(r:flag(0xB7) and r:at(137,13,10),"the lass sends the player back")
  saved(r,"after the lass")
  whitney(r)
  check(Profile.hasBadge(r.p,2) and r.p.badges==3 and r:count(372)==1 and r:flag(0x85),"Plain Badge and TM45")
  check(r:var(0x410A)==2 and not r:flag(0x84),"the scene is over")
  saved(r,"Plain Badge")
  r:talk("up")
  check(r.battles[30]==2 and r.p.badges==3 and r:count(372)==1,"Whitney gives nothing twice")
  eq(Inventory.move(372),213,"TM45 is Attract")
  r:walk(76,366,336)
  saved(r,"outside the Gym")
end

-- 3. The Flower Shop.
do
  local r=start(97,158)
  r:walk(184,4,5,"left")
  check(r.messages["589/0"] and r:count(477)==0,"no SquirtBottle without the Plain Badge")
  Profile.giveBadge(r.p,2)
  r:talk("left")
  eq(r:count(477),1,"SquirtBottle")
  saved(r,"SquirtBottle")
  r:talk("left")
  check(r.messages["589/2"] and r:count(477)==1,"only one SquirtBottle")
  -- With Sudowoodo gone the shop sells mulch, and its entry script looks for
  -- a Pokémon from an event.
  r.p.flags[tostring(0xB5)]=true
  r:walk(76,371,333)
  r:walk(184,4,5)
  r.choose=function() return 1 end
  local cash=r.p.money
  r:talk("left")
  check(r:count(95)==1 and r.p.money==cash-200,"mulch costs 200")
  r.p.money=199
  r:talk("left")
  check(r:count(95)==1 and r.p.money==199,"mulch needs 200")
  saved(r,"mulch")
end

-- 4. The Bike Shop.
do
  local r=start(0,152)
  r.no={["584/0"]=true}
  r:walk(182,8,7,"up")
  check(r:count(450)==0 and not r:flag(0x89),"the job can be declined")
  r.no={}
  r:talk("up")
  check(r:count(450)==1 and r:flag(0x89),"Bicycle")
  saved(r,"Bicycle")
  r:talk("up")
  eq(r:count(450),1,"only one Bicycle")
  r:go(76,370,353,"up")
  check(r.messages["581/2"] and not r.messages["581/3"],"someone in town talks to a walker")
  Travel.set(r.game,"bike")
  r:talk("up")
  check(r.messages["581/3"],"and notices the Bicycle")
end

-- 5. One lottery ticket a day.
do
  local r=start(0,158)
  local function draw() forget(r);r:walk(112,8,10,"down") end
  draw()
  local text=r.messages["65/32"]
  check(text and text:find("%d%d%d%d%d"),"the number has five digits")
  local number=tonumber(text:match("%d%d%d%d%d"))
  check(r.messages["65/35"] and r:count(1)==0,"no prize without a match")
  saved(r,"after the draw")
  draw()
  check(r.messages["65/45"] and r.messages["65/32"]==text,"the number belongs to the day")
  r=start(0,158,function(p)
    p.party[2]={species=16,level=5,otId=number,nickname="Lucky",ot="A"}
    Roster.prepare(cart,p)
    p.box[1]=table.remove(p.party,2)
  end)
  draw()
  check(r.messages["65/34"] and r.messages["65/34"]:find("Lucky") and r:count(1)==1,"a Boxed Pokémon wins the Master Ball")
  saved(r,"Master Ball")
  draw()
  check(r.messages["65/29"] and r:count(1)==1,"one prize a day")
  day=day+1
  r:walk(76,342,350)
  draw()
  check(r.messages["65/32"] and r.messages["65/32"]~=text and r:count(1)==1,"a new number the next day")
end


-- 6. The gates around National Park, with the Bug-Catching Contest closed or
-- turned down. bug_contest_story_test.lua takes part.
do
  local r=start(0,155)
  r.no={["246/4"]=true,["246/5"]=true,["246/6"]=true}
  local held=require("src.core.game4.Maps")[487] and {[3]="246/4",[5]="246/5",[7]="246/6"} or {}
  for day,line in ipairs({"246/7","246/7","246/18","246/7","246/18","246/7","246/18"}) do
    weekday=day
    line=held[day] or line
    forget(r)
    r:walk(76,366,336)
    -- On contest days the officer stands by the door.
    if day%2==1 then r:walk(102,line=="246/7" and 23 or 24,4,line=="246/7" and "left" or "up")
    else r:walk(104,5,6,"up") end
    check(r.messages[line] and r:var(0x4118)==0 and not r.ev.thread,"the contest officer on day "..day)
  end
  weekday=1
  saved(r,"National Park gate")
end

-- 7. Kenya the Spearow, from the Route 35 gate to Route 31.
do
  local r=start(0,152)
  local count=#r.p.party
  r:walk(101,3,8,"left")
  local kenya=r.p.party[count+1]
  check(kenya and kenya.species==21 and kenya.level==20 and kenya.otId==1001 and kenya.item==137,"Kenya comes along")
  eq(r:var(0x4114),1,"the errand has begun")
  saved(r,"Kenya in the party")
  r:talk("left")
  eq(#r.p.party,count+1,"only one Kenya")
  -- Route 31's sleepy man first gets the starter, then Kenya.
  local pick=1
  r.menu=function(_,menu) menu.cursor=pick;menu:keypressed("z") end
  r:go(35,540,272,"up")
  check(r.messages["378/2"] and #r.p.party==count+1,"he wants the one with the letter")
  pick=count+1
  r:talk("up")
  check(#r.p.party==count and r:count(371)==1 and r:var(0x4114)==3,"the letter is delivered for TM44")
  saved(r,"Kenya delivered")
  r:go(101,3,8,"left")
  check(r:count(45)==1 and r:var(0x4114)==5,"the guard's HP Up")
  r:talk("left")
  eq(r:count(45),1,"only one HP Up")
  saved(r,"errand done")
end

-- 8. A loss on Route 37 after a rest in Ecruteak City.
do
  local r=start(0,152)
  r:go(78,397,185)
  r:walk(81,8,13)
  eq(r.p.spawn,8,"the Ecruteak Center is the place to come back to")
  saved(r,"Ecruteak Center")
  r.lose[386]=true
  r:walk(41,402,211,"up")
  check(r.battles[386]==1 and r.blackouts==1 and r:at(81,8,13),"a loss on Route 37 ends there")
end

-- 9. A trainer on the shore sees someone surfing (TrainerSight_IsPathBlocked).
for _,dir in ipairs({"up","left"}) do
  local r=start()
  r.p.map,r.p.x,r.p.z,r.p.y,r.p.travel=36,465,385,nil,"surf"
  r:load(r.p)
  r.p.travel,r.p.trainers["57"]="surf",nil
  local ranger
  for _,o in ipairs(r.w:objects(36)) do if o.trainer==57 then ranger=o end end
  ranger.dir=dir
  r:press("down");r:press("down")
  if dir=="up" then
    check(r:at(36,465,387) and not r.battles[57],"nobody looks out over Route 32's water by default")
  else
    check(r.battles[57]==1 and ranger.x==466 and ranger.z==387,"a glance over the water starts one battle")
    r:press("up");r:press("down")
    check(r.battles[57]==1 and r.p.travel=="surf","only one, and the player surfs on")
  end
end

T.finish()
