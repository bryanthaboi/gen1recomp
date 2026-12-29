-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/ship_story_test.lua
-- The S.S. Aqua with the real maps, scripts and messages: the ticket, Oak in
-- Olivine's harbour, the first trip, the days it sails and the way back.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold S.S. Aqua")
local check,eq,same=T.check,T.eq,T.same
local Voyage=require("src.core.game4.ShipVoyage")

-- Which film plays, by port and hour, and how it looks at the ship.
for hour,model in pairs({[0]=5,[3]=5,[4]=0,[9]=0,[16]=0,[17]=5,[20]=5,[23]=5}) do
  eq(Voyage.model(0,hour),model,"Olivine at "..hour)
  eq(Voyage.model(1,hour),model+10,"Vermilion at "..hour)
end

local rom=os.getenv("HEARTGOLD_ROM")
if not rom then
-- 12. The four films. Only the windows and the harbour's wall have no normals:
-- the light passes them by.
do
  local Nitro=require("src.core.game4.Nitro")
  for port=0,1 do for _,at in ipairs({12,22}) do
    local bytes,flat=cart:member("a/2/3/8",Voyage.model(port,at)),{}
    Nitro.model(bytes,Nitro.textures(bytes),function(mat,_,_,vertices)
      if not vertices[1][10] then flat[#flat+1]=mat.name end
    end,{normals=true,material=function(mat,name) mat.name=name end})
    table.sort(flat)
    same(flat,port==0 and {"aqua_wd","lambert34"} or {"aqua_wd"},("port %d at %d:00"):format(port,at))
  end end
end
T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
-- The region opens together with Vermilion City. Here it always is.
local Maps=require("src.core.game4.Maps")
local CITY=54
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="aqua" or id==CITY then Maps[id]=row end
end
local Run=require("tests.gen4.support.field_run")
local Scripts=require("tests.gen4.support.scripts")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local Swarm=require("src.core.game4.field.Swarm")
local World=require("src.core.game4.World")
local trace=os.getenv("TRACE")
local HARBOUR,PIER,DECK,CAPTAIN,SE,SW,NE,NW,B1F,PORT,QUAY=240,330,307,308,309,310,311,328,329,386,387
local maps={HARBOUR,PIER,DECK,CAPTAIN,SE,SW,NE,NW,B1F,PORT,QUAY}
local BOAT,QUEST,ABOARD,OAK,PLATES=0x40E1,0x40CB,0x40DC,0x411A,0x4101
local ARRIVED,TICKET,COAT=0xEB,456,233

-- The day of the week (0 is Sunday) and the hour are the test's.
local date,weekday,hour,day=os.date,1,12,1
os.date=function(format,time)
  local now=date(format,time)
  if time then return now end
  if format=="*t" then now.wday,now.hour,now.min=weekday+1,hour,0
  elseif format=="%Y%m%d" then return tostring(20300000+day) end
  return now
end

local order,sounds,tick
local function said() return table.concat(order," ") end
local function hush() order,sounds={},{} end
-- Just after the credits, with all Badges of Johto.
local function start(sprite,map,x,z,dir)
  local p=goldenrod(sprite,155)
  for badge=2,7 do Profile.giveBadge(p,badge) end
  p.flags["2404"]=true
  p.vars[tostring(0x4106)],p.vars[tostring(OAK)]=3,1
  for id,on in pairs({[593]=false,[713]=true}) do p.flags[tostring(id)]=on end
  p.map,p.x,p.z,p.dir=map,x,z,dir
  hush()
  tick=0
  local r=Run.new(cart,p,{onMessage=function(s,bank,id)
    order[#order+1]=bank.."/"..id
    if trace then print("",bank.."/"..id,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id)) end
  end})
  function r.game.effect(_,id) sounds[#sounds+1]=id end
  return r
end
local function heard(id) for _,s in ipairs(sounds) do if s==id then return true end end return false end
local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end

-- 1. No command of the eleven maps is unknown, and the only one without an
-- effect is Cameron's photo.
do
  local Index=require("src.core.game4.field.ops.Index")
  local world,count,idle=World.new(cart),0,{}
  for _,map in ipairs(maps) do
    for _,s in ipairs(Scripts.of(world,cart,map)) do if s.id>0 and s.id<65535 then
      count=count+1
      local ops,unknown=Scripts.read(cart,map,s.id,{})
      check(ops and not next(unknown or {}),("map %d, %s, script %d"):format(map,s.what,s.id))
      for op in pairs(ops or {}) do if Index.waiting[op] then idle[#idle+1]=op end end
    end end
  end
  check(count>60,"scripts read ("..count..")")
  same(idle,{615},"commands without an effect")
end

-- What was said since the last look, and the last word on who is where.
local function told(expected,name) eq(said(),expected,name);hush() end
local function at(r,map,x,z,name) check(r:at(map,x,z),("%s: at %d %d,%d"):format(name,r.p.map,r.p.x,r.p.z)) end
local function quest(r) return r:var(QUEST) end
local function groups(r) return (r:flag(554) and "-" or "A")..(r:flag(555) and "-" or "B")..(r:flag(556) and "-" or "C") end

-- 2. The ticket: Mom sends the player on, Elm gives it once.
do
  local r=start(97,64,3,6,"down")
  local HOME,LAB=63,61
  hush()
  r:go(HOME,8,6,"down")
  check(said():find("545/33",1,true) and r:var(0x4106)==4,"Mom says that Elm called")
  for _,sprite in ipairs({97,0}) do
    r=start(sprite,LAB,6,8,"up")
    r.p.flags["114"]=true -- the Egg is long hatched
    r:walk(LAB,6,6,"up")
    check(said():find(sprite==97 and "543/72" or "543/71",1,true) and r:count(TICKET)==1 and r:flag(242),"Elm gives the ticket")
    hush()
    r:talk("up")
    told(sprite==97 and "543/74" or "543/73","and no second one")
    eq(r:count(TICKET),1,"one ticket")
    saved(r,"with the ticket")
  end
end

-- 3. Olivine's harbour. Oak is there after the credits, not before.
do
  local r=start(0,HARBOUR,7,3,"down")
  told("255/9 255/11 255/12 255/13","Oak comes up to the player")
  check(r.p.nationalDex and Swarm.active(r.p),"the National Dex, and swarms from now on")
  check(r:var(OAK)==0 and r:flag(593) and not r:shown(1),"Oak leaves")
  at(r,HARBOUR,7,6,"three steps into the room")
  saved(r,"after Oak")
  r:walk(HARBOUR,7,8,"down")
  told("255/1 255/2 255/3","no trip without a ticket")
  check(not r:reaches(PIER,16,16),"the sailor stands in the way")
  r=start(97,HARBOUR,7,3,"down")
  told("255/10 255/11 255/12 255/13","Oak and a girl")
  -- The door in the corner leads to two people on the far side of the pier.
  r:walk(PIER,11,16,"left")
  told("256/3","a woman by the water")
  r:walk(PIER,11,15,"left")
  told("256/2","a sailor")
  r:walk(HARBOUR,2,4,"down")
  told("255/15","a woman in the harbour")
  r:walk(HARBOUR,13,4,"left")
  told("255/14","a boy")
  r=start(0,HARBOUR,7,3,"down")
  r.p.flags["2404"],r.p.vars[tostring(OAK)]=nil,0
  r.p.flags["593"]=true
  r:go(HARBOUR,7,3,"down")
  hush()
  r:walk(HARBOUR,7,8,"down")
  told("255/0","before the League the ship does not sail")
  check(not r:shown(1),"nor is Oak there")
end

-- 4. The first trip sails on any day. Everybody on board, step by step.
local function board(day,quests)
  weekday=day
  local r=start(0,HARBOUR,7,3,"down")
  r.p.inventory[tostring(TICKET)]=1
  r.p.vars[tostring(QUEST)]=quests
  if quests==7 then for _,id in ipairs({533,535,538}) do r.p.flags[tostring(id)]=true end end
  hush()
  return r
end
do
  for d=0,6 do
    local r=board(d,0)
    r:walk(HARBOUR,7,8,"down")
    told("255/1 255/4 255/5","the first trip on day "..d)
    check(r:var(BOAT)==1 and groups(r)=="A--","to Vermilion, with the first trainers")
    at(r,HARBOUR,7,10,"past the sailor")
  end
  local r=board(2,0)
  r:walk(HARBOUR,7,8,"down")
  r:talk("right")
  told("255/1 255/4 255/5 255/6","he wishes a good trip")
  check(r:reaches(PIER,16,16),"the pier is ahead")
  r:walk(PIER,16,16)
  saved(r,"on the pier")
  -- Back inside, the sailor lets those from the pier through.
  r:walk(HARBOUR,7,10,"up")
  at(r,HARBOUR,7,6,"and out again")
  told("","without a word")
  r:walk(HARBOUR,7,8,"down")
  hush()
  -- From any side of the sailor by the ship.
  for _,side in ipairs({{26,22,"right"},{28,22,"left"},{27,23,"up"}}) do
    r.p.vars[tostring(ABOARD)]=0
    r:go(PIER,side[1],side[2],side[3])
    at(r,DECK,24,15,"aboard from the "..side[3])
    eq(said(),"256/0","he says good-bye")
    check(r:var(ABOARD)==1 and heard(1538) and heard(2140),"the door and the horn")
    check(r.p.dir=="up" and not r.game.pc and not r.game.shade,"the film is over")
    hush()
  end
  saved(r,"aboard")
  r:walk(DECK,24,16,"down")
  told("259/0","the ship is on its way")
  check(not r:reaches(PIER,27,23) and not r:reaches(QUAY,23,18),"nobody gets off")
  r:walk(DECK,16,11,"up")
  told("259/7 259/10","a sailor beside the grandfather's way")
  for x=22,26 do
    r.p.vars[tostring(QUEST)],r.p.flags["533"]=0,nil
    r:go(DECK,x,15,"up")
    hush()
    r:press("up")
    told("259/7","the grandfather runs into the player at "..x)
    check(quest(r)==2 and r:flag(533) and not r:shown(3),"and away again")
    at(r,DECK,x,14,"where they met")
  end
  r:walk(DECK,36,13,"right")
  told("259/8","a sailor on the first trip")
  r:walk(NW,9,9,"up")
  told("262/1","the grandfather looks for her")
  check(r:shown(0) and not r:shown(4),"the girl is not in the cabin")
  r:walk(SE,8,10,"left")
  told("261/4","Stanly rests, and nobody asked yet")
  for _,z in ipairs({17,19}) do
    r.p.flags["237"]=nil
    r:go(B1F,37,z,"right")
    hush()
    r:press("right")
    told("263/0","nobody passes in row "..z)
    at(r,B1F,37,z,"one step back")
    check(r:flag(237) and r.w:object(B1F,1).z==18,"he asks for Stanly")
  end
  r:walk(B1F,37,18,"right")
  told("263/1","he asks again")
  saved(r,"below deck")
  r.lose[238]=true
  r:walk(SE,8,10,"left")
  check(quest(r)==2 and r.blackouts==1 and r.p.map~=SE,"a loss to Stanly is a loss")
  r.lose[238]=nil
  for _,side in ipairs({{6,10,"right"},{8,10,"left"}}) do
    r.p.vars[tostring(QUEST)],r.p.flags["538"]=2,nil
    r:go(SE,side[1],side[2],side[3])
    check(said():find("261/5 261/6",1,true) and quest(r)==3 and not r:shown(0),"Stanly goes to work, met from the "..side[3])
    hush()
  end
  r:walk(B1F,37,18,"right")
  told("263/2","the sailor is content")
  r:walk(B1F,39,17)
  check(not r:shown(0),"the girl is not here yet")
  r:walk(CAPTAIN,9,3,"down")
  told("260/4","the captain has a visitor")
  for _,side in ipairs({{10,3,"down"},{11,4,"left"}}) do
    r.p.vars[tostring(QUEST)],r.p.flags["535"]=3,nil
    r:go(CAPTAIN,side[1],side[2],side[3])
    told("260/0 260/3","the girl plays with the captain, from the "..side[3])
    check(quest(r)==4 and r:flag(535) and not r:shown(1),"she runs away")
  end
  r:walk(CAPTAIN,9,3,"down")
  told("260/5","the captain is alone")
  saved(r,"in the captain's cabin")
  r:walk(NW,9,9,"up")
  told("262/0","still not back")
  r:walk(B1F,1,12)
  check(r:shown(0),"she hides below deck")
  -- Found from two sides. She takes the player along to the cabin.
  for _,side in ipairs({{1,12,"down"},{2,13,"left"}}) do
    r.p.vars[tostring(QUEST)],r.p.flags["554"]=4,false
    r.p.flags["235"],r.p.inventory[tostring(COAT)]=nil,nil
    r:go(B1F,side[1],side[2],side[3])
    check(said():find("263/6 262/2 262/4",1,true)==1 and said():find("262/6$"),"back to her grandfather")
    check(quest(r)==6 and r:count(COAT)==1 and r:flag(ARRIVED) and r:flag(554) and heard(1521),"a Metal Coat, and the ship arrives")
    at(r,NW,9,10,"in front of them")
    check(r:shown(4) and r:shown(0),"both are there")
    hush()
  end
  r:walk(NW,9,10,"up")
  told("262/7","thanks")
  r:walk(NW,8,9,"up")
  told("262/8","the girl")
  saved(r,"with the Metal Coat")
  r:walk(CAPTAIN,9,3,"down")
  told("260/6","the captain")
  r:walk(DECK,24,16,"down")
  told("259/2","the door opens")
  eq(quest(r),7,"the end of the first trip")
  check(r:reaches(DECK,24,19),"the way out is free")
  r:walk(DECK,24,18,"right")
  told("259/3","good-bye")
  check((r.p.mapUnlock or 0)==0,"the map still ends at Johto")
  r:press("down")
  r:press("down")
  at(r,QUAY,23,21,"in Vermilion City")
  check(r:var(BOAT)==0 and r.p.mapUnlock==2 and r:flag(0x9B5) and r:flag(0x168) and r:flag(0x998),"Kanto is on the map")
  saved(r,"on the quay")
  hush()
  r:walk(QUAY,23,20,"up")
  told("258/1","the sailor on the quay")
  at(r,QUAY,23,20,"no way back aboard")
end

-- 5. A full Bag keeps the Metal Coat from the player, not the trip.
do
  local r=board(2,5)
  r.p.vars[tostring(BOAT)],r.p.vars[tostring(ABOARD)]=1,1
  r.p.map,r.p.x,r.p.z=NW,9,10
  for id=213,327 do if id~=COAT then r.p.inventory[tostring(id)]=1 end end
  for id=17,54 do r.p.inventory[tostring(id)]=1 end
  for id=55,112 do r.p.inventory[tostring(id)]=1 end
  local full=require("src.core.game4.Inventory").space(r.p,COAT)==0
  hush()
  r:go(NW,9,10,"up")
  check(quest(r)==6 and r:flag(ARRIVED),"the ship arrives")
  eq(r:count(COAT),full and 0 or 1,"the Metal Coat with a "..(full and "full" or "free").." Bag")
end

-- 6. Later trips: Monday and Friday from Olivine, Sunday and Wednesday from
-- Vermilion, each way with trainers of its own.
do
  for d=0,6 do
    local r=board(d,7)
    r:walk(HARBOUR,7,8,"down")
    local sails=d==1 or d==5
    told(sails and "255/7" or "255/8","Olivine on day "..d)
    eq(r.p.z,sails and 10 or 8,"and the way to the pier")
    if sails then check(groups(r)=="-B-" and r:var(BOAT)==1 and not r:flag(ARRIVED),"other trainers") end
    r:go(PORT,7,8,"down")
    sails=d==0 or d==3
    told(sails and "257/0" or "257/1","Vermilion on day "..d)
    if sails then
      check(groups(r)=="--C" and r:var(BOAT)==2 and not r:flag(ARRIVED),"and others again")
      r:talk("right")
      told("257/2","he wishes a good trip")
      r:walk(QUAY,12,14)
      r:walk(PORT,7,10,"up")
      at(r,PORT,7,6,"back into the city")
      hush()
    end
  end
  local r=board(3,7)
  r:go(PORT,11,5,"right")
  told("257/3","a man in Vermilion's harbour")
  r:walk(PORT,7,8,"down")
  hush()
  for _,side in ipairs({{22,19,"right"},{24,19,"left"},{23,20,"up"}}) do
    r.p.vars[tostring(ABOARD)]=0
    r:go(QUAY,side[1],side[2],side[3])
    at(r,DECK,24,15,"aboard from the "..side[3])
    eq(said(),"258/0","the sailor of Vermilion")
    hush()
  end
  r:walk(DECK,24,16,"down")
  told("259/1","on the way to Olivine")
  r:walk(DECK,36,13,"right")
  told("259/9","a sailor who has seen the first trip")
  check(not r:shown(3),"the grandfather is gone")
  saved(r,"on the way back")
  r:walk(NW,9,10)
  check(not r:shown(0) and not r:shown(4),"and so is the family")
  -- The bed heals, and the ship arrives while the player sleeps.
  r.p.party[1].hp=1
  r:walk(SE,17,4)
  r:press("left")
  check(r.p.party[1].hp~=1 and r:flag(ARRIVED) and heard(1521),"healed, and there")
  told("261/0 261/1 261/2","a rest, and Olivine City")
  check(r.p.x==17 and r.p.z==4,"out of bed again")
  r.p.party[1].hp=1
  r:walk(SE,17,4)
  r:press("left")
  told("261/0 261/1","another rest")
  saved(r,"after the rest")
  r:walk(DECK,24,16,"down")
  told("259/5","the door opens")
  r:walk(DECK,24,18,"right")
  told("259/6","good-bye")
  check(r:continue(),"Continue at the door")
  r:press("down")
  r:press("down")
  at(r,PIER,27,24,"back in Olivine")
  check(r:var(BOAT)==0,"the trip is over")
  r:walk(PIER,27,23,"up")
  told("256/1","the sailor by the ship")
  r:walk(HARBOUR,7,10,"up")
  r:walk(77,279,276)
  -- To Vermilion the bed says so.
  r=board(5,7)
  r:walk(HARBOUR,7,8,"down")
  r:go(PIER,27,23,"up")
  hush()
  r:walk(SE,17,4)
  r:press("left")
  told("261/0 261/1 261/3","Vermilion City")
end

-- 7. The captain's presents: with the Earth Badge one a trip and a day.
do
  local r=board(1,7)
  r.p.vars[tostring(BOAT)],r.p.vars[tostring(ABOARD)]=1,1
  r:go(CAPTAIN,9,3,"down")
  told("260/6","nothing without the Badge")
  Profile.giveBadge(r.p,15)
  for n=0,17 do
    r:talk("down")
    check(said():find("260/7",1,true)==1,"present "..n)
    local id=n<16 and 298+n or 92
    eq(r:count(id),n<16 and 1 or n-15,"it is item "..id)
    eq(r:var(PLATES),math.min(n+1,16),"the count")
    hush()
    r:talk("down")
    told("260/6","one a trip")
    r.p.flags["146"]=nil
    r:talk("down")
    told("260/6","one a day")
    day=day+1
    r:go(CAPTAIN,9,3)
    hush()
  end
end

-- 8. Every trainer, on the trip with the right flag.
do
  local groupOf={A={235,399,424,425,139,239,242},B={231,236,237,209,367,422,128,240,339},
    C={284,133,41,79,352,423,241,428,429,427}}
  local steps={{0,1,"up"},{0,-1,"down"},{1,0,"left"},{-1,0,"right"}}
  for name,list in pairs(groupOf) do
    local r=board(1,7)
    r.p.vars[tostring(BOAT)],r.p.vars[tostring(ABOARD)]=1,1
    r.p.party[2]={species=16,level=30,moves={33},pp={["33"]=35}} -- for the twins
    for i,group in ipairs({"A","B","C"}) do r.p.flags[tostring(553+i)]=group~=name end
    local met={}
    for _,map in ipairs(maps) do
      r:go(map,1,1)
      for _,o in ipairs(r.w:objects(map)) do if o.trainer and o.trainer~=238 then
        met[o.trainer]=true
        for _,d in ipairs(steps) do
          if not r.battles[o.trainer] and r.w:canStand(map,o.x+d[1],o.z+d[2],nil,{}) then
            r:go(map,o.x+d[1],o.z+d[2],d[3])
          end
        end
        check(r.battles[o.trainer]==1 and r.p.trainers[tostring(o.trainer)],"trainer "..o.trainer.." battles")
        local say,text=r.game.say
        function r.game.say(g,words,...) text=words;return say(g,words,...) end
        r:talk()
        r.game.say=say
        check(text and r.battles[o.trainer]==1,"and has something to say afterwards")
      end end
    end
    local n=0
    for _ in pairs(met) do n=n+1 end
    for _,id in ipairs(list) do check(met[id],"trainer "..id.." of group "..name) end
    eq(n,#list,"nobody else in group "..name)
  end
end

-- 9. Sabrina on the pier: Friday until she gives her number, then Monday.
do
  local contact
  for d=0,6 do
    local r=board(d,7)
    r:go(PIER,17,24)
    check(not r:shown(3),"not without the Marsh Badge")
    Profile.giveBadge(r.p,13)
    r:go(PIER,17,24)
    eq(r:shown(3),d==5,"with it on day "..d)
    if d==5 then
      local before={}
      for id in pairs(r.p.contacts) do before[id]=true end
      hush()
      r.refuse[PIER..":7"]=true
      r:walk(PIER,18,23,"up")
      told("256/4 256/7","no thanks")
      r:talk("up")
      told("256/8 256/7","she asks again")
      r.refuse={}
      r:talk("up")
      check(heard(1538) and not r:shown(3),"she leaves")
      told("256/8 256/5 256/6","her number")
      for id in pairs(r.p.contacts) do if not before[id] then contact=id end end
      check(contact~=nil,"it is in the Pokégear")
      saved(r,"with Sabrina's number")
      for e=0,6 do
        weekday=e
        r:go(PIER,17,24)
        eq(r:shown(3),e==1,"after that on day "..e)
      end
      weekday=1
      r:go(PIER,17,24)
      hush()
      r.refuse[PIER..":7"]=true
      r:walk(PIER,18,23,"up")
      told("256/9 256/12","no photo")
      r.refuse={}
      r:talk("up")
      told("256/9 256/10 256/11","a photo")
      check(not r:flag(0x189),"and everything as before")
    end
  end
end

-- 10. Hidden things of the two piers.
for _,row in ipairs({{PIER,23,25,"down",46},{PIER,12,16,"right",88},{QUAY,25,20,"right",47}}) do
  local r=board(1,7)
  local before={}
  for id,n in pairs(r.p.inventory) do before[id]=n end
  r:go(row[1],row[2],row[3],row[4])
  local got
  for id,n in pairs(r.p.inventory) do if n~=before[id] then got=tonumber(id) end end
  check(got,"something hidden on map "..row[1])
  eq(got,row[5],"and what it is")
  saved(r,"with it")
end

-- 11. The voyage tick by tick: dark after six, 150 pictures with the horn at
-- the 30th, six more to black, and the new map comes up with its music.
do
  local r=board(1,7)
  r:go(PIER,27,24,"left")
  local log,n={},0
  local audio=r.game.audio
  function audio.fadeMusic(_,target,ticks) log[#log+1]={"fade "..target.." in "..ticks,n} end
  function audio.stopMusic() log[#log+1]={"stop",n} end
  function audio.play(_,id) log[#log+1]={"play "..id,n} end
  function r.game.effect(_,id) log[#log+1]={"sound "..id,n} end
  local task=Voyage.start(r.game,0,{map=DECK,x=24,z=19,dir="up"})
  local film,from,to,dark
  repeat
    n=n+1
    if r.game.pc then
      r.game.pc:update(1/30)
      if r.game.pc then r.game.pc:action("z") end
    end
    if r.game.motion then r.game:updateMotion(1/30) end
    if r.game.pc and not film then film,from=r.game.pc,n end
    if film and film.fade.out and not dark then dark=n end
    if film and not r.game.pc and not to then to=n end
    assert(n<400,"the voyage does not end")
  until task:update(0)
  local names={}
  for _,row in ipairs(log) do names[#names+1]=row[1] end
  same(names,{"fade 0 in 6","stop","sound 2140","play "..DECK},"what is heard")
  eq(log[2][2],from,"the film follows the fade at once")
  eq(log[3][2]-from,30,"the horn")
  eq(dark-from,150,"the end begins with the last picture")
  eq(to-from,157,"and the field is back")
  at(r,DECK,24,19,"aboard")
  check(from>=6 and from<=9 and n-to<=8,"the two fades of the field")
end

-- 12. The four films. Only the windows and the harbour's wall have no normals:
-- the light passes them by.
do
  local Nitro=require("src.core.game4.Nitro")
  for port=0,1 do for _,at in ipairs({12,22}) do
    local bytes,flat=cart:member("a/2/3/8",Voyage.model(port,at)),{}
    Nitro.model(bytes,Nitro.textures(bytes),function(mat,_,_,vertices)
      if not vertices[1][10] then flat[#flat+1]=mat.name end
    end,{normals=true,material=function(mat,name) mat.name=name end})
    table.sort(flat)
    same(flat,port==0 and {"aqua_wd","lambert34"} or {"aqua_wd"},("port %d at %d:00"):format(port,at))
  end end
end
T.finish()
