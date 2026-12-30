-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/den_story_test.lua
-- The Dragon's Den from the cave in Blackthorn City to the Rising Badge and
-- Elm's call, and what waits there later: Dratini, the rival, Clair's number and
-- the battle beside the rival. Real maps, scripts and messages; battles return
-- the result a test asks for. The maps are opened for this test even while the
-- region files keep them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Dragon's Den story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="dragonsden" or Maps.region[id]=="blackthorn" then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

-- Sunday noon, until a test says otherwise.
local date,day,weekday,hour=os.date,20261227,1,12
os.date=function(format,time)
  if format=="%Y%m%d" then return tostring(day) end
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour=weekday,hour end
  return now
end

local CITY,ENTRANCE,DEN,SHRINE,CENTER=89,125,253,288,293
local QUIZ,OUTSIDE,CALL,LAB,EAST,DUO=0x40C3,0x40C4,0x407B,0x4108,0x4081,0x40FC
local TM59,DRATINI,EXTREMESPEED=386,147,245
-- FLAG_GOT_TM59_FROM_CLAIR, a refused answer, and Dratini today and long ago.
local GOTTM,FAILED,TODAY,LONGAGO=0xDA,0xDB,0xDC,0xDD
local SURF,WHIRLPOOL=57,250

-- Clair is beaten and the guard stands beside the cave.
local function start(sprite,starter,change)
  local p=goldenrod(sprite,starter)
  for i=2,6 do Profile.giveBadge(p,i) end
  for id,on in pairs({[209]=true,[512]=true,[513]=false,[514]=true,[515]=false}) do p.flags[tostring(id)]=on end
  p.party[1].moves={SURF,WHIRLPOOL}
  p.map,p.x,p.z,p.dir=CITY,672,133,"up"
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id),(text:gsub("%s"," "))) end
    s.question=b.."/"..i
    s.said=(s.said or "").." "..b.."/"..i
  end})
  r.no={}
  -- An answer that the Master likes.
  function r.choose(_,list) return list.items[1].value==1 and 2 or 1 end
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  return r
end
-- A cave shows its picture on the way in.
local function enter(r,dir)
  r:press(dir)
  for _=1,20 do if r.game.motion then r.game:updateMotion(5) end end
  r:drain()
end
local function forget(r) r.messages,r.said={},"" end
local function saved(r,name)
  local place=r.game.place
  r.game.place=function(game) game.place=nil;return game:place(true) end
  local same=r:continue()
  r.game.place=place
  check(same,"Continue keeps everything: "..name)
end

-- The shortest way over land and water, with Surf and Whirlpool where they are
-- needed, all by key presses.
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local order={"up","down","left","right"}
local function swim(r,x,z,face)
  local p,w=r.p,r.w
  local map=p.map
  local function key(s) return s.x..","..s.z..(s.travel or "") end
  for _=1,30 do
    if r:at(map,x,z) then
      if face then r:talk(face) end
      return true
    end
    local first={x=p.x,z=p.z,y=p.y,travel=p.travel}
    local queue,from,at={first},{[key(first)]={}},1
    local goal
    while queue[at] and not goal do
      local s=queue[at];at=at+1
      if s.x==x and s.z==z then goal=s;break end
      for _,dir in ipairs(order) do
        local d=w:step(map,s.x,s.z,dir,true,nil,{y=s.y,travel=s.travel})
        local n=d and d.map==map and not d.warp and {x=d.x,z=d.z,y=d.y,travel=not d.land and s.travel or nil}
        local asks=false
        if not n and not d then
          local on=not s.travel and w:canSurf(map,s.x,s.z,dir,s.y)
          local tx,tz=s.x+delta[dir][1],s.z+delta[dir][2]
          if on then n,asks={x=on.x,z=on.z,y=on.y,travel="surf"},true
          elseif s.travel and p.party[1].moves[2]==WHIRLPOOL and (w:tile(map,tx,tz) or 0)%256==17 then
            repeat tx,tz=tx+delta[dir][1],tz+delta[dir][2] until (w:tile(map,tx,tz) or 0)%256~=17
            if w:canStand(map,tx,tz,nil,{travel="surf"}) then n,asks={x=tx,z=tz,y=s.y,travel="surf"},true end
          end
        end
        if n and not from[key(n)] then
          from[key(n)]={prev=s,dir=dir,asks=asks}
          queue[#queue+1]=n
        end
      end
    end
    if not goal then return false end
    local way,s={},goal
    while from[key(s)].dir do
      table.insert(way,1,{dir=from[key(s)].dir,asks=from[key(s)].asks,to=s})
      s=from[key(s)].prev
    end
    for _,step in ipairs(way) do
      if step.asks then r:talk(step.dir) else r:press(step.dir) end
      if not r:at(map,step.to.x,step.to.z) then break end
    end
    if r.p.map~=map then return false end
  end
  error("Never got to "..x..","..z)
end
-- Every trainer in the Den, so that they don't stop the way.
local function peace(r) for _,id in ipairs({500,501,502}) do r.p.trainers[tostring(id)]=true end end


-- Straight to the exit of the Den, where Clair waits, or to the Shrine.
local function shrine(r,change)
  peace(r)
  if change then change(r.p) end
  return r:go(SHRINE,6,18)
end

-- 1. In through the cave. The trainers fight, and the pool is in the way.
do
  -- The Twins want two Pokémon.
  local r=start(97,155,function(p) p.party[2]={species=161,level=20,hp=40,maxHp=40,friendship=70,moves={33}} end)
  enter(r,"up")
  check(r:at(ENTRANCE,6,9),"into the cave")
  saved(r,"in the entrance")
  r:walk(ENTRANCE,6,6)
  enter(r,"up")
  check(r:at(DEN,28,7) and not r:shown(0) and not r:shown(6) and not r:shown(9),"down into the Dragon's Den, where nobody else is yet")
  r.p.party[1].moves={SURF,33}
  check(not swim(r,28,51),"Surf alone doesn't lead to the Shrine")
  r.p.party[1].moves={SURF,WHIRLPOOL}
  forget(r)
  check(swim(r,28,51),"with Whirlpool the island can be reached")
  check(r.messages["211/29"] and r.messages["211/30"] and not r.p.travel,"through the pool and ashore")
  saved(r,"on the island")
  swim(r,31,42,"up")
  check(r.messages["129/6"],"a sign in front of the Shrine")
  for id=1,3 do
    local o=r.w:object(DEN,id)
    for _,dir in ipairs(order) do
      if not r.p.trainers[tostring(o.trainer)] then swim(r,o.x-delta[dir][1],o.z-delta[dir][2],dir) end
    end
  end
  for _,id in ipairs({500,501,502}) do eq(r.battles[id],1,"trainer "..id.." fights once") end
  -- Dragon Fang, Calcium and Max Elixir.
  for id,flag in pairs({[5]=1112,[7]=1210,[8]=1211}) do
    local o=r.w:object(DEN,id)
    for _,dir in ipairs(order) do
      if not r:flag(flag) then swim(r,o.x-delta[dir][1],o.z-delta[dir][2],dir) end
    end
    check(r:flag(flag),"ball "..id.." can be taken")
  end
  eq(r:count(250)+r:count(49)+r:count(41),3,"three items")
  check(swim(r,28,51),"back at the island")
  enter(r,"up")
  eq(r.p.map,SHRINE,"into the Shrine")
end

-- 2. The questions. One answer of each is refused, and asked again.
local refused={2,3,1,2,1}
for _,wrong in ipairs({0,1,2,3,4,5}) do
  local r=start(wrong%2*97,({152,155,158})[wrong%3+1])
  peace(r)
  local asked,cancelled,tried=0,0,0
  function r.choose(run,list)
    local n=tonumber(run.question:match("^130/(%d+)$"))
    check(#list.items==3 and list.must and list.question and list.items[refused[n]].value==1,"question "..n.." has three answers")
    asked=asked+1
    -- B is no answer.
    run.game:action("x")
    if run.game.list==list then cancelled=cancelled+1 end
    if wrong==n and tried==0 then tried=1;return refused[n] end
    return refused[n]%3+1
  end
  r:go(SHRINE,6,18)
  eq(asked,wrong>0 and 6 or 5,"five questions, and one more after a refusal")
  eq(cancelled,asked,"which can't be avoided")
  eq(r:flag(FAILED),wrong>0,"the Master heard a wrong answer: "..wrong)
  local said=" 130/0"
  for n=1,5 do said=said.." 130/"..n..(n==wrong and " 130/7 130/8 130/"..n or "")..(n<5 and " 130/9" or " 130/6") end
  for n=10,20 do said=said.." 130/"..n end
  eq(r.said,said,"the whole scene, with wrong answer "..wrong)
  check(Profile.hasBadge(r.p,7) and r.p.badges==8,"the Rising Badge")
  check(r:var(QUIZ)==1 and r:var(OUTSIDE)==1 and r:var(CALL)==1 and r:var(LAB)==8 and r:var(EAST)==1
    and r:flag(0x998) and r:flag(0xEA) and not r:flag(521),"what the story keeps")
  check(r:at(SHRINE,6,10) and r.p.dir=="up" and r.w:object(SHRINE,3).hidden,"Clair has left")
  saved(r,"with the Badge")
  if wrong<2 then
    forget(r);r:talk("up")
    eq(r.said," 130/20","the Master talks about Lugia again")
  end
  forget(r)
  r:walk(SHRINE,4,13,"left");r:walk(SHRINE,8,13,"right")
  check(r.messages["130/24"] and r.messages["130/25"],"and so do the old men")
end

-- 3. Clair at the way out, from each of the three tiles, with room and without.
for i,x in ipairs({27,28,29}) do
  for _,full in ipairs(i==1 and {false,true} or {false}) do
    local r=start(97,155)
    peace(r)
    r.p.vars[tostring(OUTSIDE)],r.p.vars[tostring(QUIZ)],r.p.vars[tostring(CALL)]=1,1,1
    r.p.flags["521"],r.p.flags[tostring(0xEA)]=false,true
    r:go(DEN,x,15)
    check(r:shown(0),"she waits")
    if full then r.p.inventory[tostring(TM59)]=99 end
    forget(r);r:press("up")
    check(r:var(OUTSIDE)==2 and not r:shown(0) and r:at(DEN,x-1,14),"she stops the player at "..x)
    check(r:flag(GOTTM)==not full and r:count(TM59)==(full and 99 or 1),"with TM59 if there is room")
    check(r.messages["129/"..(full and 4 or 3)] and r.messages["129/5"],"and the right words")
    saved(r,"after TM59")
    forget(r)
    -- 4. Elm calls as soon as the player is back in the city.
    r:walk(DEN,28,8);r:walk(DEN,28,7)
    enter(r,"up")
    r:walk(ENTRANCE,6,8)
    enter(r,"down")
    if r.p.map==ENTRANCE then enter(r,"down") end
    check(r.p.map==CITY and r:var(CALL)==2,"Elm's call: "..r.p.map)
    check(r.said:find("%d+/%d+")~=nil,"he has something to say:"..r.said)
    saved(r,"after the call")
  end
end

-- 5. Dratini, after TM59. It knows Extreme Speed if no answer was refused.
for _,case in ipairs({{false,false},{true,false},{false,true}}) do
  local failed,full=case[1],case[2]
  local r=start(0,158,function(p)
    for i=2,6 do p.party[i]=full and {species=161,level=5,hp=19,maxHp=19,friendship=70,moves={33}} or nil end
  end)
  local p=r.p
  local size=#p.party
  p.vars[tostring(QUIZ)]=1
  p.flags[tostring(0xEA)],p.flags[tostring(FAILED)]=true,failed
  r:go(SHRINE,6,10,"up")
  check(r.said:find("130/20",1,true) and #p.party==size,"nothing before TM59")
  p.flags[tostring(GOTTM)]=true
  forget(r);r:talk("up")
  if full then
    check(r.said==" 130/26 130/28" and #p.party==6 and not r:flag(TODAY),"no room for it")
    p.party[6]=nil
    forget(r);r:talk("up")
  end
  local mon=p.party[full and 6 or 2]
  check(mon and mon.species==DRATINI and mon.level==15,"Dratini at level 15")
  eq(mon.moves[1]==EXTREMESPEED,not failed,"with Extreme Speed: "..table.concat(mon.moves," "))
  eq(r.said," 130/26 130/27 130/32 130/29","what the Master says")
  check(mon.nickname=="Silver" and r:flag(TODAY) and not r:flag(LONGAGO),"and it can be named")
  saved(r,"with Dratini")
  forget(r);r:talk("up")
  eq(r.said," 130/29","only one")
  r:go(SHRINE,6,10,"up")
  check(r:flag(LONGAGO) and r.said:find("130/30",1,true),"on the next visit he thanks the player")
end

-- 6. After the Pokémon League. The rival trains here on Tuesdays and Thursdays,
-- and Clair takes a walk in the morning until her number is in the Pokégear.
do
  local r=start(97,152)
  local p=r.p
  peace(r)
  p.vars[tostring(QUIZ)],p.vars[tostring(OUTSIDE)],p.vars[tostring(DUO)]=1,2,2
  for wday=1,7 do
    weekday=wday
    r:go(DEN,26,14)
    eq(r:shown(6),wday==3 or wday==5,"the rival on weekday "..wday)
  end
  forget(r)
  weekday=3
  r:go(DEN,25,42,"up")
  check(r.messages["129/7"] and r:flag(0xE2),"he explains himself")
  forget(r);r:talk("up")
  eq(r.said," 129/8","once")
  for h=0,23 do
    hour=h
    r:go(DEN,26,14)
    eq(r:shown(0),h>=6 and h<10,"Clair at "..h)
  end
  hour=8
  r.no["129/9"]=true
  r:go(DEN,25,14);forget(r);r:talk("left")
  eq(r.said," 129/9 129/12","she takes it badly")
  forget(r);r:talk("left")
  check(r.said==" 129/13 129/10 129/11" and p.contacts["27"] and not r:shown(0),"but asks again")
  saved(r,"with Clair's number")
  for h=0,23 do
    hour=h
    r:go(DEN,26,14)
    eq(r:shown(0),h>=16 and h<19,"and then at "..h)
  end
  hour=12
end

-- 7. The battle beside the rival, for every first partner, lost and then won.
for i,partner in ipairs({{152,736},{155,737},{158,735}}) do
  local r=start(i%2*97,partner[1])
  local p=r.p
  peace(r)
  p.vars[tostring(QUIZ)],p.vars[tostring(OUTSIDE)],p.vars[tostring(DUO)]=1,2,1
  p.flags["736"]=false
  r:go(DEN,24,42)
  check(r:shown(9) and r:shown(10),"he waits with his own")
  r.lose[733]=true
  forget(r);r:press("down")
  check(r.battles[733]==1 and r.blackouts==1 and r:var(DUO)==1 and r.p.map~=DEN,"a loss can be tried again")
  local second=r.last.second
  eq(r.last.id.." "..second.trainer.." "..second.partner,"733 734 "..partner[2],"Lance and Clair, and the rival's own team")
  check(second.beside,"whose Pokémon walks with him")
  r.lose={}
  r:go(DEN,25,42)
  forget(r)
  local grounds
  local tell=r.game.onMessage
  function r.game.onMessage(...)
    tell(...)
    if r.question=="129/19" then
      grounds=""
      for id=11,12 do local o=r.w:object(DEN,id);grounds=grounds.." "..r.w:height(DEN,o.x,o.z,o.floor) end
    end
  end
  r:press("down")
  local words=" 129/14 129/"..(p.sprite==97 and 16 or 15).." 129/17 129/18 129/19 129/"..(p.sprite==97 and 21 or 20)
    .." 129/22 129/23 129/24 129/"..(p.sprite==97 and 26 or 25).." 129/27 129/28"
  eq(r.said,words,"the whole scene")
  eq(grounds," 32 32","Lance and Clair come up the steps and stand on the same floor")
  check(r:var(DUO)==2 and r:var(0x4119)==1 and r.battles[733]==2,"and it is over")
  check(not r:shown(9) and not r:shown(10) and r.w:object(DEN,11).hidden and r.w:object(DEN,12).hidden,"everybody has left")
  saved(r,"after the battle")
end

os.date=date
T.finish()
