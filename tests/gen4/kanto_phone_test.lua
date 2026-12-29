-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/kanto_phone_test.lua
-- The phone after the League: the sixteen Gym Leaders at the Fighting Dojo,
-- and the trainers of Kanto with their numbers and rematches. The clock is the test's own.
local T=require("tests.harness").suite("HeartGold phone in Kanto")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Calls=require("src.core.game4.Calls")
-- Every map, whichever regions are open by now.
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do Maps[id]=row end
local Phone=require("src.core.game4.field.Phone")
local Run=require("tests.gen4.support.field_run")
local route33=require("tests.gen4.support.route33_save")
local check,eq,same=T.check,T.eq,T.same
local text=require("src.core.game4.Dialogue").new(cart)
local function f(id) return tostring(id) end
Calls.roll=function() return 0 end

-- 2027-01-03 is a Sunday.
local date,now=os.date
local function at(wday,hour)
  now={year=2027,month=1,day=3+wday,wday=wday+1,yday=3+wday,hour=hour,min=30,sec=0,isdst=false}
end
os.date=function(format,...)
  if select("#",...)>0 then return date(format,...) end
  if format=="*t" then
    local copy={}
    for k,v in pairs(now) do copy[k]=v end
    return copy
  end
  return (format:gsub("%%(%a)",{Y="2027",m="01",d=("%02d"):format(now.day),H=("%02d"):format(now.hour),M="30"}))
end
local hours={[0]=8,12,22}
at(0,12)

local function player(change)
  local p=route33(0,155)
  p.badges,p.calls,p.badgeSet=16,{},{}
  p.party[3]={species=16,level=18} -- some fight in pairs
  for i=0,15 do p.badgeSet[f(i)]=true end
  for _,id in ipairs({0xC6,0x964,0x97D,0x97E,0x97F}) do p.flags[f(id)]=true end
  if change then change(p) end
  return p
end
local function said(p,contact,answer)
  local list,call={},Calls.new(cart,p,{contact=contact},text)
  local event=call:next()
  while event do
    list[#list+1]=event.menu or event.index
    event=call:next(event.menu and answer or nil)
  end
  return list
end
local function taken(r,map,x,z)
  for _,o in ipairs(r.w:objects(map)) do if o.x==x and o.z==z then return true end end
end
-- Stands next to somebody and talks.
local function meet(r,map,o)
  for _,side in ipairs({{0,1,"up","down"},{0,-1,"down","up"},{1,0,"left","right"},{-1,0,"right","left"}}) do
    local d=r.w:step(map,o.x,o.z,side[4],155)
    if d and d.map==map and not taken(r,map,o.x+side[1],o.z+side[2]) then
      r.p.map,r.p.x,r.p.z,r.p.y,r.p.dir=map,o.x+side[1],o.z+side[2],nil,side[3]
      r:load(r.p)
      r.last=nil
      return r:talk(side[3])
    end
  end
  error("Nobody can stand beside person "..o.id.." of map "..map)
end

-- 1. The Dojo. The day and hour of everybody, as the game has them.
local dojo=398
local times={[17]={6,1},[18]={6,0},[26]={1,1},[27]={5,2},[28]={0,0},[29]={3,0},[30]={2,1},[31]={0,2},
  [32]={3,2},[33]={6,2},[34]={4,1},[35]={0,1},[36]={5,0},[37]={2,2},[38]={3,1},[39]={1,0}}
do
  local p=player(function(q)
    for id in pairs(times) do q.contacts[f(id)],q.trainers[f(Calls.entry(cart,id).trainer)]=true,true end
  end)
  local r=Run.new(cart,p)
  r:go(dojo,8,10)
  local before={}
  for _,o in ipairs(r.w:objects(dojo)) do before[o.id]=true end
  for contact,time in pairs(times) do
    local name=text:message(Calls.entry(cart,contact).bank,0)
    r.p.map=60
    at(time[1],hours[time[2]])
    r.p.badges=15
    same(said(r.p,contact,1),{2,3},name.." wants sixteen Badges")
    r.p.badges=16
    for day=0,6 do for part=0,2 do
      if day~=time[1] or part~=time[2] then
        at(day,hours[part])
        same(said(r.p,contact,1),{2,4},name.." has no time on day "..day.."/"..part)
      end
    end end
    at(time[1],hours[time[2]])
    same(said(r.p,contact,2),{2,5,"yesNo",7},name.." takes no for an answer")
    same(said(r.p,contact,1),{2,5,"yesNo",6},name.." comes")
    r:go(dojo,8,10)
    local leader
    for _,o in ipairs(r.w:objects(dojo)) do if not before[o.id] then
      check(not leader,"only one of them")
      leader=o
    end end
    check(leader,name.." is there")
    if leader then
      local team=Phone.rematch(cart,r.p,contact)
      check(team>=712 and team<=727,name.." brings the second team")
      r.lose[team]=true
      meet(r,dojo,leader)
      eq(r.last and r.last.id,team,name.." fights")
      check(Calls.seeking(r.p,contact),"a loss leaves "..name.." waiting")
      r.lose[team]=nil
      meet(r,dojo,leader)
      check(not r:shown(leader.id) and not Calls.seeking(r.p,contact),name.." leaves after losing")
    end
  end
end

-- 2. Kanto's ordinary trainers: their number after a first battle, a rematch
-- on their day and hour, and the teams with the story.
do
  local count=0
  for contact=0,74 do
    local e=Calls.entry(cart,contact)
    if e.type==0 and Maps.all[e.map].kanto then
      count=count+1
      local name=text:message(e.bank,0)
      local r=Run.new(cart,player(function(p) p.trainers[f(e.trainer)]=true end))
      local who
      local ok,err=pcall(r.go,r,e.map,r.p.x,r.p.z)
      if not ok then
        -- The map's own scene still waits for a command of another piece.
        assert(tostring(err):find("Unknown field opcode"),err)
        print(name.." can't be met yet: "..tostring(err):match("Unknown field opcode %d+"))
      end
      for _,o in ipairs(r.w:objects(e.map)) do if o.trainer==e.trainer and not who then who=o end end
      check(who or not ok,name.." is on map "..e.map)
      if ok and who then
        at((e.day+1)%7,12)
        meet(r,e.map,who)
        check(r.p.contacts[f(contact)] and not r.last,name.." gives the number")
        meet(r,e.map,who)
        eq(r.last,nil,name.." doesn't fight unasked")
        local map=r.p.map
        r.p.map=60
        for _=1,3 do said(r.p,contact) end
        check(not Calls.seeking(r.p,contact),name.." only fights on the right day")
        at(e.day,hours[e.time])
        for _=1,3 do said(r.p,contact) end
        check(Calls.seeking(r.p,contact),name.." wants a rematch then")
        r.p.map=map
        r.p.flags[f(0x97D)],r.p.flags[f(0x97E)],r.p.flags[f(0x97F)]=nil,nil,nil
        eq(Phone.rematch(cart,r.p,contact),e.trainer,name.." has the first team at first")
        r.p.flags[f(0x97D)],r.p.flags[f(0x97E)],r.p.flags[f(0x97F)]=true,true,true
        local team=Phone.rematch(cart,r.p,contact)
        meet(r,e.map,who)
        eq(r.last and r.last.id,team,name.." fights again")
        check(not Calls.seeking(r.p,contact),"and is done")
      end
    end
  end
  eq(count,19,"nineteen of them")
end

os.date=date
T.finish()
