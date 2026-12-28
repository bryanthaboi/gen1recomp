-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/lake_story_test.lua
-- Route 42 to the Lake of Rage with the real maps, scripts and messages: HM04
-- from the hiker, Suicune, Mahogany Town, the toll on Route 43, the red
-- Gyarados, Lance, the lake with little water and the longest Magikarp.
-- Battles return the result a test asks for. The maps are opened for this test
-- even while the region file keeps them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Lake of Rage story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="mahogany" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local StaticBattle=require("src.core.game4.field.StaticBattle")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

local date,weekday,hour=os.date,2,12
os.date=function(format,time)
  if format=="%Y%m%d" then return "20261227" end
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour=weekday,hour end
  return now
end
local SUNDAY,TUESDAY,WEDNESDAY=1,3,4

local R42,TOWN,SHOP,R43,TOLL,LAKE,POWER,GURU=44,87,116,45,245,88,294,295
local HM04,CANDY,SCALE,TM36,TM10,ELIXIR=423,504,478,363,337,38
local HIKER,SUICUNE,SALESMAN,SHOPVAR,TOLLVAR,WATER,TREE,RECORD=0x4091,0x4092,0x407A,0x40A8,0x410F,0x4037,0x4036,0x4035
local CLEARED=0xCA

-- What a script asks for when it starts a wild battle, and how that ends.
local wild
local command=StaticBattle.command
function StaticBattle.command(s,op,a,b,c)
  if op==589 then wild.asked={s:get(a),s:get(b),c};c=0 end
  return command(s,op,a,b,c)
end

local function start(sprite,starter,change)
  local p=goldenrod(sprite,starter)
  for _,badge in ipairs({2,3,4,5}) do Profile.giveBadge(p,badge) end
  p.flags["481"],p.flags["482"],p.flags["670"]=true,true,false
  p.vars[tostring(0x4076)],p.vars[tostring(SUICUNE)],p.vars[tostring(0x4134)]=2,1,2
  p.map,p.x,p.z,p.dir=132,2,7,"right"
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id)) end
    s.question=b.."/"..i
    s.order=s.order or {}
    s.order[#s.order+1]=s.question
    s.text=text
  end})
  r.no={}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  wild={result="won"}
  function r.game.startBattle(_,species,level,after)
    wild.fought={species,level}
    after(wild.result)
  end
  return r
end
-- Continue starts the game afresh, so a surfer stays on the water.
local function saved(r,name) r.game.adopted=nil;check(r:continue(),"Continue keeps everything: "..name) end
local function forget(r) r.messages,r.order={},{} end
local function said(r) return table.concat(r.order or {}," ") end
-- Plays a scene one field update at a time and calls each() after every one.
local function watch(r,each,act)
  local update=r.ev.update
  r.dt=1/30
  function r.ev.update(...)
    local results={update(...)}
    each()
    return unpack(results)
  end
  act()
  r.dt,r.ev.update=nil,nil
end

-- 1. The hiker of Route 42 bumps the player back and gives HM04. The partner
-- is bumped along: it makes the same leap at the same time.
for row=172,176 do
  local r=start(row%2*97,152)
  r:go(R42,433,row)
  if r.w:canStand(R42,432,row) then
    r.p.x,r.p.dir=432,"right"
    r:press("right")
  end
  local apart,highest={},0
  check(r.game.follower and r:at(R42,433,row),"next to the way to the hiker, row "..row)
  watch(r,function()
    local p,f=r.p,r.game.follower
    if (p.jump or 0)>0 then
      highest=math.max(highest,p.jump)
      apart[#apart+1]=(p.x-f.x)..","..(p.z-f.z)..","..p.jump-(f.jump or 0)..","..tostring(p.dir)..","..f.dir
    end
  end,function() r:press("right") end)
  local same=#apart>10
  for _,v in ipairs(apart) do same=same and v=="1,0,0,right,left" end
  check(same and highest>10,"the partner leaps back beside the player, row "..row)
  local f=r.game.follower
  check(r:at(R42,432,row) and f.x==431 and f.z==row and r.game:followerVisible(),"two tiles back, row "..row)
  eq(said(r),"399/5 40/25 40/89 399/6","the messages in order, row "..row)
  check(r:count(HM04)==1 and r:flag(669) and r:var(HIKER)==1 and not r:shown(10),"HM04, row "..row)
  r:press("right")
  check(r.game.follower.x==432,"the partner follows again, row "..row)
  saved(r,"after the hiker, row "..row)
  r:walk(R42,436,row)
  check(r:count(HM04)==1,"once only, row "..row)
end

-- 2. Suicune waits behind a small tree on Route 42 and leaves for Vermilion City.
for _,who in ipairs({{0,155},{97,158}}) do
  local r=start(who[1],who[2],function(p) p.map,p.x,p.z=R42,460,182 end)
  check(r:shown(11) and not r:shown(12),"Suicune alone")
  r.w:object(R42,9).hidden=true -- Cut
  r:press("up")
  check(r:var(SUICUNE)==0 and r:var(0x4070)==1 and r:var(0x4071)==1,"it moves on")
  check(r:flag(670) and r:flag(675) and not r:shown(11) and not r:shown(12),"nobody is left")
  saved(r,"after Suicune")
end

-- 3. Mahogany Town: the man who sells candy stops everyone on the way east,
-- asks more of those he stops, and the Gym is guarded.
do
  local r=start(0,155,function(p) p.map,p.x,p.z,p.money=TOWN,530,178,3000 end)
  check(r:shown(0) and r:shown(2),"the salesman and the guard")
  r:walk(TOWN,539,176)
  forget(r)
  r:press("right")
  check(#r.order>0,"stopped on the way east: "..said(r))
  check(r:count(CANDY)==1 and r.p.money==2700,"300 for candy that is forced on people")
  saved(r,"in Mahogany Town")
  r=start(97,155,function(p) p.map,p.x,p.z,p.money=TOWN,538,175,3000 end)
  r:walk(TOWN,539,175,"right")
  check(r:count(CANDY)==1 and r.p.money==2800,"200 for those who ask")
  r=start(0,155,function(p) p.map,p.x,p.z=TOWN,523,185 end)
  check(not r:reaches(397,8,13),"the Gym waits")
end

-- With Pryce's Badge Elm calls on the next visit to the town.
do
  local r=start(0,155,function(p) p.map,p.x,p.z,p.vars[tostring(0x4134)]=TOWN,530,178,4 end)
  check(r:var(0x4134)==5 and r:var(0x4077)==2 and #r.order>0,"the call about Goldenrod: "..said(r))
end
-- The shop sells next to nothing until Lance comes, and more once it is quiet.
do
  local function shop(who,change)
    local r=start(0,155,function(p) p.map,p.x,p.z=SHOP,5,8;change(p) end)
    r.menu=function(_,menu) r.stock=table.concat(require("src.core.game4.Mart").stock(r.p,menu.clerk)," ");r.game.menu=nil end
    local o=r.w:object(SHOP,who)
    for _,at in ipairs({{-1,0,"right"},{0,1,"up"},{1,0,"left"},{-2,0,"right"},{0,2,"up"},{2,0,"left"}}) do
      if not r.stock and r:reaches(SHOP,o.x+at[1],o.z+at[2]) then r:walk(SHOP,o.x+at[1],o.z+at[2],at[3]) end
    end
    return r
  end
  local r=shop(5,function(p) p.flags["487"],p.flags["504"]=true,true end)
  eq(r.stock,"86 4 17","a TinyMushroom, a Poké Ball or a Potion")
  check(not r.w:canStand(SHOP,6,3),"she stands on the stairs")
  r=shop(6,function(p) p.flags["487"],p.flags["498"],p.flags["504"],p.vars[tostring(0x40AC)]=false,true,true,10 end)
  eq(r.stock,"3 26 25 18 22 76 28 146","what a real shopkeeper has")
end

-- 4. The toll of Route 43, both ways, for those who can pay and those who can't.
for _,case in ipairs({{5,11,"up",3000,2000,"403/0 403/1"},{5,3,"down",1000,0,"403/0 403/1"},
    {5,11,"up",400,0,"403/0 403/2"},{5,3,"down",999,0,"403/0 403/2"}}) do
  local r=start(0,152,function(p)
    p.money=case[4]
    p.map,p.x,p.z,p.dir=TOLL,case[1],case[2],case[3]
  end)
  eq(said(r),case[6],"the guards going "..case[3].." with "..case[4])
  eq(r.p.money,case[5],"what is left of "..case[4])
  check(r:var(TOLLVAR)==1,"paid")
  forget(r)
  saved(r,"in the gate")
  check(r.p.money==case[5] and said(r)=="","Continue costs nothing")
end
do
  local r=start(0,152,function(p) p.map,p.x,p.z,p.money=R43,538,145,5000 end)
  r:walk(R43,537,133)
  check(r.p.money==4000,"through to the north once")
  r:walk(R43,538,145)
  check(r.p.money==3000,"and back again")
  r=start(0,152,function(p)
    p.flags[tostring(CLEARED)],p.flags["506"],p.flags["507"]=true,true,false
    p.map,p.x,p.z,p.money,p.vars[tostring(TOLLVAR)]=TOLL,5,11,5000,1
  end)
  check(r.p.money==5000 and not r:shown(0) and r:shown(2),"free once the hideout is empty")
  r:walk(TOLL,3,8,"left")
  check(r:count(TM36)==1,"TM36 from the real guard")
end

-- 5. The red Gyarados, then Lance.
local function lake(change,sprite) return start(sprite or 0,155,function(p)
  p.map,p.x,p.z,p.dir,p.travel=LAKE,525,72,"up","surf"
  if change then change(p) end
end) end
for _,result in ipairs({"won","caught","lost","fled"}) do
  local r=lake()
  check(r:shown(3) and not r:shown(8) and not r:shown(10),"Gyarados alone in the lake")
  wild.result=result
  r:talk("up")
  T.same(wild.asked,{130,30,1},"a shiny Gyarados of level 30")
  if result=="lost" then
    check(r.blackouts==1 and not r:flag(483) and r:count(SCALE)==0,"a loss is a blackout, and it stays")
    r:go(LAKE,525,72)
    check(r:shown(3) and not r:shown(8),"Gyarados is still there after a loss")
  else
    check(r:flag(483) and not r:shown(3) and r:shown(8) and r:shown(10),"Lance has come, "..result)
    check(not r:flag(0xA4),"nothing is left of the battle, "..result)
    if result~="fled" then check(r:count(SCALE)==1,"the Red Scale, "..result) end
    saved(r,"after Gyarados, "..result)
    r:go(LAKE,525,72)
    check(not r:shown(3) and r:shown(8),"the same on the next visit, "..result)
  end
end

-- With yes at once, and after a no. The flight takes its time and hides
-- Dragonite first, then Lance as he is picked up.
for _,no in ipairs({false,true}) do
  local r=lake(function(p)
    p.flags["483"],p.flags["484"],p.flags["504"]=true,false,true
    p.map,p.x,p.z,p.travel,p.inventory[tostring(SCALE)]=LAKE,528,84,nil,1
    p.flags["201"]=true
  end,no and 97 or 0)
  if no then
    r.no={["626/3"]=true,["626/4"]=true}
    r:talk("up")
    check(r:flag(0xC3) and r:var(SHOPVAR)==0 and r:shown(8),"Lance waits after a no")
    saved(r,"Lance waits")
    r.no={}
  end
  forget(r)
  local ticks,dragonite,lance,noise=0,nil,nil,nil
  watch(r,function()
    local show=r.game.motion
    if not (show and show.pictures) then return end
    ticks=ticks+1
    if r.w:object(LAKE,10).unseen then dragonite=dragonite or ticks end
    if r.w:object(LAKE,8).unseen then lance=lance or ticks;noise=noise or r.sounds[1608] end
    check(not show.hidden,"the player looks on")
  end,function() r:talk("up") end)
  check(dragonite and lance and dragonite<=2 and lance-dragonite>35 and lance-dragonite<60,
    ("Dragonite leaves at %s, Lance at %s"):format(tostring(dragonite),tostring(lance)))
  check(noise and ticks>lance+15 and not r.game.motion,"they fly away")
  check(r:var(SHOPVAR)==1 and r:flag(484) and not r:flag(504),"on to Mahogany Town")
  check(not r:shown(8) and not r:shown(10),"both are gone")
  saved(r,"after Lance")
  -- The shop is open to anyone who comes after him.
  r:go(SHOP,5,8)
  r:walk(SHOP,5,7)
  check(r:var(SHOPVAR)==2 and #r.order>0,"Lance finds the stairs")
  check(r.w:canStand(SHOP,6,4),"which can be reached")
  -- Everyone looks south on every visit, and on Continue.
  r:go(SHOP,5,7)
  saved(r,"in the shop")
end

-- 6. The lake on every day. It changes on a warp, not at the edge of a map or
-- on Continue.
local function low(r) return r:var(WATER)==61993 end
local function bed(r)
  local n=0
  for z=33,95 do for x=481,574 do if r.w:canStand(LAKE,x,z) then n=n+1 end end end
  return n
end
local function visit(day,map,x,z,change)
  weekday=day
  return start(0,155,function(p)
    p.map,p.x,p.z=map,x,z
    p.flags[tostring(CLEARED)],p.flags["201"]=true,true
    p.flags["483"],p.flags["484"]=true,true
    if change then change(p) end
  end)
end
do
  local full,empty=visit(TUESDAY,LAKE,528,88),visit(WEDNESDAY,LAKE,528,88)
  local before,after=bed(full),nil
  full=visit(TUESDAY,LAKE,528,88)
  check(not low(full) and full.w:weather(LAKE)==1 and before==bed(full),"high and rainy on a Tuesday")
  check(full:shown(4) and not full:shown(12),"with fishermen")
  empty=visit(WEDNESDAY,LAKE,528,88)
  after=bed(empty)
  check(low(empty) and empty.w:weather(LAKE)==0,"low and dry on a Wednesday")
  check(after>before+200,("more ground to walk on: %d after %d"):format(after,before))
  check(not empty:shown(4) and empty:shown(12) and empty:shown(9)~=nil,"other people and items")
  local early=visit(WEDNESDAY,LAKE,528,88,function(p) p.flags[tostring(CLEARED)]=nil end)
  check(not low(early) and early.w:weather(LAKE)==1,"not before the hideout is empty")
end
-- Someone who stands on the bed saves there and continues on another day.
do
  local r=visit(TUESDAY,LAKE,528,88)
  local spot
  local other=visit(WEDNESDAY,LAKE,528,88)
  local dry={}
  for z=33,95 do for x=481,574 do if other.w:canStand(LAKE,x,z) then dry[#dry+1]={x,z} end end end
  r=visit(TUESDAY,LAKE,528,88)
  for _,at in ipairs(dry) do if not r.w:canStand(LAKE,at[1],at[2]) then spot=at end end
  r=visit(WEDNESDAY,LAKE,spot[1],spot[2])
  saved(r,"on the bed of the lake")
  local text=r:save()
  weekday=5
  check(r:continue(text) and low(r) and r.w:canStand(LAKE,spot[1],spot[2]),"and the next day it is still dry there")
  r:go(LAKE,528,88)
  check(not low(r) and r.w:weather(LAKE)==1,"until the next warp")
end
-- From the Route on foot nothing changes at the border.
do
  local r=visit(TUESDAY,R43,526,97)
  weekday=WEDNESDAY
  r:walk(LAKE,526,94)
  check(not low(r),"Tuesday's water at the border")
  weekday=TUESDAY
  r=visit(WEDNESDAY,R43,526,97)
  check(low(r),"decided on Route 43 already")
  weekday=5
  r:walk(LAKE,526,94)
  check(low(r) and r.w:weather(LAKE)==0,"Wednesday's water at the border")
  r=visit(WEDNESDAY,142,5,11)
  check(not low(r),"nowhere else")
end
-- The house in the north is reached over the water. With the water low the way
-- down from it is a maze of ledges and small trees, to the pond of Route 43.
do
  local r=visit(TUESDAY,LAKE,496,43)
  check(r.w:canStand(LAKE,495,43,nil,{travel="surf"}),"the water reaches the house")
  r:walk(POWER,4,5,"right")
  check(r:count(TM10)==1,"TM10 in the house")
  r=visit(WEDNESDAY,POWER,4,7)
  r:walk(LAKE,497,43)
  check(low(r) and not r.w:canStand(LAKE,495,43,nil,{travel="surf"}),"out onto dry ground on a Wednesday")
  for id=16,18 do r.w:object(LAKE,id).hidden=true end
  r:walk(LAKE,514,94)
  r:walk(R43,514,103)
  check(low(r) and not r:reaches(LAKE,497,43),"and no way back up")
end

-- 7. The antenna that looks like a tree goes with the event of the hideout.
do
  local r=start(0,155,function(p) p.map,p.x,p.z=TOWN,530,178 end)
  eq(r.w:renderCell(TOWN,16*32,5*32).model,85,"the tree stands")
  local at={x=r.p.x,z=r.p.z}
  local Lake=require("src.core.game4.field.ops.Lake").ops
  local script=require("src.core.game4.field.Script").new(r.game)
  Lake[530].run(script,0,1)
  eq(r:var(TREE),25096,"what the game writes")
  r:go(TOWN,at.x,at.z)
  eq(r.w:renderCell(TOWN,16*32,5*32).model,86,"and is gone")
  Lake[530].run(script,0,0)
  r:go(TOWN,at.x,at.z)
  eq(r.w:renderCell(TOWN,16*32,5*32).model,85,"unless it is put back")
end

-- 8. The Fishing Guru measures Magikarp. The sizes follow from the hash of
-- each: its number and the lower bits of its IVs.
local function karp(pid,ivs) return {species=129,level=10,moves={150},pid=pid,ivs=ivs or {0,0,0,0,0,0}} end
local function measure(record,mon,change)
  local r=visit(TUESDAY,GURU,5,6,function(p)
    p.party[#p.party+1]=mon
    p.vars[tostring(RECORD)]=record
    if change then change(p) end
  end)
  r.menu=function(_,menu)
    local n=#r.p.party
    for _=1,6 do if menu.cursor==n then break end;menu:keypressed(menu.cursor<n and "down" or "up") end
    menu:keypressed("z")
  end
  forget(r)
  r:talk("up")
  return r
end
do
  -- A new game starts with 56150, about 3 feet 6 inches.
  local r=measure(nil,karp(0xFFFF))
  check(r.messages["628/4"] and r.messages["628/5"] and r:count(ELIXIR)==1,"longer than the first record")
  eq(r:var(RECORD),65535,"which it replaces")
  check(r:flag(0x139),"and the sign tells of it")
  local size=r.messages["628/4"]
  r=measure(65535,karp(0xFFFF))
  check(r.messages["628/6"] and r:count(ELIXIR)==0,"the same length is no record")
  r=measure(65535,karp(0))
  check(r.messages["628/7"] and r:count(ELIXIR)==0 and r:var(RECORD)==65535,"a short one")
  check(size and not size:find("{",1,true),"numbers are filled in: "..tostring(size))
  r=measure(nil,{species=130,level=20,moves={150},pid=1,ivs={0,0,0,0,0,0}})
  check(r.messages["628/2"],"no Magikarp at all")
  local Lake=require("src.core.game4.field.ops.Lake").ops
  local script=require("src.core.game4.field.Script").new(r.game)
  local function tell(value)
    r.p.vars[tostring(RECORD)]=value
    Lake[393].run(script,0,1,129)
    return script.buffers[1].."."..script.buffers[2]
  end
  -- By hand: 0.9 m times 290 to 1700 thousandths, in whole millimetres,
  -- then in tenths of an inch.
  eq(tell(0),"10.3","the shortest there is")
  eq(tell(nil),"41.9","a new game's: just under 3 feet 6 inches")
  eq(tell(65535),"61.1","the longest there is")
  -- IVs count by their lower four bits: HP, Attack, Defense, Speed, Special Attack, Special Defense.
  r.p.party[1]=karp(0x1234,{17,2,4,3,5,6})
  Lake[391].run(script,0)
  eq(r:var(RECORD),(bit.bxor(9,0x12)+256*bit.bxor(6,0x34))%65536,"the hash")
end

T.finish()
