-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/phone_calls_test.lua
-- What everybody in the phone book says, who calls for a chat, rematches,
-- gifts, Mom's shopping and the outbreaks. The Pokégear and the rest of the
-- field are in phone_field_test.lua. Clock and dice are the test's own.
local T=require("tests.harness").suite("HeartGold phone calls")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Binary=require("src.import.gen5.Binary")
local Calls=require("src.core.game4.Calls")
local Dialogue=require("src.core.game4.Dialogue")
local Maps=require("src.core.game4.Maps")
local Phone=require("src.core.game4.field.Phone")
local Swarm=require("src.core.game4.field.Swarm")
local Run=require("tests.gen4.support.field_run")
local route33=require("tests.gen4.support.route33_save")
local check,eq,same=T.check,T.eq,T.same
local text=Dialogue.new(cart)

-- 2027-01-03 is a Sunday.
local date,clock=os.date,1000000
local function at(wday,hour)
  local now={year=2027,month=1,day=3+wday,wday=wday+1,yday=3+wday,hour=hour,min=30,sec=0,isdst=false}
  os.date=function(format)
    if format=="*t" then
      local copy={}
      for k,v in pairs(now) do copy[k]=v end
      return copy
    end
    return (format:gsub("%%(%a)",{Y="2027",m="01",d=("%02d"):format(now.day),H=("%02d"):format(hour),M="30"}))
  end
end
Phone.now=function() return clock end
local function high(n) return n-1 end
local function low() return 0 end
local function f(id) return tostring(id) end
local tower,clear=0xC6,0x964

local function player(change)
  local p=route33(0,155)
  p.map,p.x,p.z,p.calls=60,692,396,{}
  for id=0,74 do p.contacts[f(id)]=true end
  if change then change(p) end
  return p
end
-- Answers each question with the next of the answers, and otherwise the first.
local function said(p,contact,how,...)
  local answers,list,sounds={...},{},{}
  how=how or {}
  how.contact=contact
  local call=Calls.new(cart,p,how,text)
  local event=call:next()
  while event do
    if event.menu then
      list[#list+1]=event.menu
      event=call:next(table.remove(answers,1) or 1)
    else
      if event.text:find("[{}]") then error("A word is missing: "..event.text) end
      list[#list+1]=event.index
      sounds[#sounds+1]=event.sound
      event=call:next()
    end
  end
  return list,sounds,call
end

-- 1. Everybody answers and calls, whenever and however far the story is.
do
  local stages={
    {"at first",function() end},
    {"during the takeover",function(p) p.badges=7;p.vars[f(0x4077)]=2;p.flags[f(0x9F)]=true end},
    {"after it",function(p) p.flags[f(tower)],p.flags[f(0x998)]=true,true;p.badges=8 end},
    {"with everything done",function(p)
      p.badges,p.nationalDex,p.mapUnlock=16,true,2
      for i=0,15 do p.badgeSet=p.badgeSet or {};p.badgeSet[f(i)]=true end
      for _,id in ipairs({tower,clear,0xEE,0x79,0x9F,0x70,0x983,0x11A,0xF2,0x65,0x9C9,0x998,0xCA}) do p.flags[f(id)]=true end
      for id=1,300 do p.caught[f(id)],p.seen[f(id)]=true,true end
      p.kurt={apricorn=2,quantity=5}
      p.daycare={mons={{species=16,level=10,gender=0,pid=300,boarded=0,moves={33},pp={}}}}
    end},
  }
  math.randomseed(7)
  local silent,wrong=0,{}
  for _,stage in ipairs(stages) do
    for id=0,Calls.count(cart)-1 do
      local entry=Calls.entry(cart,id)
      for n,hour in ipairs({2,6,14,18,21}) do
        for turn=1,3 do
          at((id+n+turn)%7,hour)
          local p=player(stage[2])
          -- Now and then in the place where they live, or with something waiting.
          if turn==2 then p.map=entry.map elseif turn==3 then Calls.seek(p,id,true);Calls.setGift(p,id,149) end
          local ok,list=pcall(said,p,id,nil,math.random(2),math.random(2))
          if not ok then wrong[#wrong+1]=stage[1].." "..id.." "..tostring(list):match("[^\n]*")
          elseif #list==0 then silent=silent+1 end
          if entry.type~=1 and entry.type~=4 and entry.type~=9 then
            ok,list=pcall(said,p,id,{incoming=true})
            if not ok then wrong[#wrong+1]=stage[1].." from "..id.." "..tostring(list):match("[^\n]*")
            elseif #list==0 then silent=silent+1 end
          end
        end
      end
    end
  end
  eq(Calls.count(cart),75,"seventy-five numbers")
  eq(silent,0,"nobody is silent")
  eq(wrong[1],nil,"and no words are missing")
  for trigger=0,12 do
    local caller=Phone.caller(cart,trigger)
    check(said(player(),caller.contact,{incoming=true,scripted=3,script=caller.script})[1],"call "..trigger.." is answered")
  end
end

-- 2. Particular people.
Calls.roll=low
do
  at(1,14)
  -- Mom.
  local p=player(function(p) p.flags[f(0x79)],p.flags[f(0xA7)],p.savings,p.saveMoney=true,true,0,false end)
  same(said(p,0,nil,1),{7,28,"savings",25},"Mom offers to save")
  check(p.saveMoney and p.flags[f(0x986)],"and does")
  p.savings=3000
  same(said(p,0,nil,2),{7,23,"savings",26},"or stops")
  eq(p.saveMoney,false,"when told to")
  -- Oak rates both Pokédexes.
  p=player()
  p.caught,p.seen={},{}
  for _,id in ipairs({152,153,1}) do p.caught[f(id)],p.seen[f(id)]=true,true end
  local list,sounds=said(p,2,nil,1)
  same(list,{13,15,"dex",20,28,21},"Oak looks at the Johto Pokédex")
  same(sounds,{1194},"with a jingle")
  same(said(p,2,nil,2),{13,15,"dex",21},"or not")
  p.nationalDex=true
  same(said(p,2,nil,2),{13,15,"bothDex",20,46,21},"later at the National Pokédex")
  same(said(p,2,nil,3),{13,15,"bothDex",21},"or at neither")
  -- Everything but Mew, Celebi and the like is enough.
  for id=1,493 do if id~=151 and id~=251 and id<385 or id>386 and id<489 then
    p.caught[f(id)],p.seen[f(id)]=true,true
  end end
  list,sounds=said(p,2,nil,1)
  same({list[5],sounds[1]},{22,1199},"a full Johto Pokédex")
  check(p.flags[f(0x987)],"is remembered")
  same(said(p,2,nil,1),{13,15,"nationalDex",20,24},"then the National one")
  check(p.flags[f(0x988)],"as well")
  eq(#said(p,2),1,"and he has nothing more to rate")
  p.sprite=97
  eq(said(player(function(q) q.sprite=97 end),2)[1],14,"a girl hears her own lines")
  -- Bill counts the free places.
  p=player()
  p.box={{},{},{}}
  local _,_,call=said(p,9)
  same({call.vars[11],call.vars[12]},{"BOX 1","537"},"Bill knows the Box and the places left")
  -- Kurt.
  same(said(player(),5),{2,5},"Kurt waits for Apricorns")
  p=player(function(q) q.kurt={apricorn=0,quantity=3} end)
  _,_,call=said(p,5)
  same({call.vars[11],call.vars[12]},{text:message(222,493),"3"},"or has some Poké Balls ready")
  p.flags[f(0xAA2)]=true
  same(said(p,5),{2,4},"or is still at it")
  -- Irwin has every piece of news once.
  p=player(function(q) q.flags[f(0x998)],q.flags[f(clear)]=true,true end)
  local first=said(p,25,{incoming=true})
  check(p.flags[f(0x9A5)] and not p.flags[f(0x998)],"Irwin has heard of the Champion")
  check(said(p,25,{incoming=true})[1]~=first[1],"once")
end

-- 3. The Gym Leaders: only with sixteen Badges, and at their own time.
do
  local p=player(function(q) q.badges=15 end)
  at(6,12)
  same(said(p,17),{2,3},"Whitney wants all the Badges first")
  p.badges=16
  same(said(p,17,nil,2),{2,5,"yesNo",7},"then she asks")
  check(not Calls.seeking(p,17),"no is no")
  same(said(p,17,nil,1),{2,5,"yesNo",6},"yes")
  check(Calls.seeking(p,17),"and she comes")
  same(said(p,17),{2,9},"she is waiting")
  Calls.seek(p,17,false)
  for _,when in ipairs({{5,12},{6,8},{6,21}}) do
    at(unpack(when))
    same(said(p,17),{2,4},"she has no time on day "..when[1].." at "..when[2])
  end
end

-- 4. An ordinary trainer. Joey fights on Mondays by day.
do
  Calls.roll=function(n) return math.random(n)-1 end
  math.randomseed(11)
  local function never(p)
    for _=1,60 do said(p,10);if Calls.seeking(p,10) then return false end end
    return true
  end
  local p=player()
  at(1,12)
  check(never(p),"no rematch before the Radio Tower is free")
  p.flags[f(tower)]=true
  for _,when in ipairs({{1,8},{1,20},{2,12},{0,12}}) do
    at(unpack(when))
    check(never(p),"nor on day "..when[1].." at "..when[2])
  end
  at(1,12)
  check(not never(p),"but at his own time")
  -- The teams, with the story.
  local teams=Binary.reader(cart:table("phone.rematches"))
  local row
  for i=0,62 do if teams.u16(12*i)==8 then row=12*i end end
  local function team(i) return teams.u16(row+2*i) end
  p.trainers["8"]=true
  eq(Phone.rematch(cart,p,10),8,"the same team at first")
  p.flags[f(0x97D)]=true
  eq(Phone.rematch(cart,p,10),team(2),"a stronger one after the Radio Tower")
  p.trainers[f(team(2))]=true
  eq(Phone.rematch(cart,p,10),team(2),"the next isn't open yet")
  p.flags[f(0x97E)]=true
  eq(Phone.rematch(cart,p,10),team(3),"but after the Hall of Fame")
  p.trainers[f(team(3))],p.flags[f(0x97F)]=true,true
  eq(Phone.rematch(cart,p,10),team(4),"the last after Viridian's Gym")
  p.trainers[f(team(4))]=true
  eq(Phone.rematch(cart,p,10),team(4),"which stays")
  Calls.seek(p,10,false)
  eq(Phone.rematch(cart,p,10),0,"none if he isn't waiting")
end

-- 5. Kenji: some days away, then a fight by day.
do
  Calls.roll=low
  local p=player()
  at(3,12)
  same({Calls.kenji(p)},{7,false},"a week at first")
  Calls.days(p,5)
  eq(Calls.kenji(p),2,"five days later")
  Calls.days(p,1)
  local tomorrow=said(p,16)
  Calls.days(p,1)
  eq(Calls.kenji(p),0,"he is back")
  check(said(p,16)[2]~=tomorrow[2] and Calls.seeking(p,16),"and wants to fight")
  Calls.days(p,1)
  check(not Calls.seeking(p,16) and Calls.kenji(p)==1,"the next day he is gone")
end

-- 6. Who calls for a chat.
local function field(change)
  local p=player(change)
  local game={cart=cart,player=p,effect=function() end}
  return game,p,function()
    clock=clock+600
    Phone.update(game);Phone.try(game)
    return Phone.ringing(game)
  end
end
do
  at(1,13)
  Calls.roll=function(n) return n==100 and 0 or math.random(n)-1 end
  math.randomseed(3)
  local game,p,wait=field(function(q) q.contacts,q.eggReturned={},true end)
  for _,id in ipairs({0,1,2,5,6,7,9,15,24}) do p.contacts[f(id)]=true end
  wait()
  for _=1,30 do if wait() then break end end
  check(not Phone.ringing(game),"Mom and the others only call with a reason")
  -- Four numbers of the first group: 11, 12, 14 and 19.
  p.contacts={}
  for _,id in ipairs({11,12,14,19}) do p.contacts[f(id)]=true end
  local last,seen={},{}
  for _=1,400 do
    if wait() then
      local who=Phone.answer(game).contact
      seen[who]=(seen[who] or 0)+1
      last[#last+1]=who
    end
  end
  check(seen[11] and seen[12] and seen[14] and seen[19],"all four call")
  local again=0
  for i=1,#last-3,4 do
    local four={}
    for j=i,i+3 do four[last[j]]=true end
    for _,id in ipairs({11,12,14,19}) do if not four[id] then again=again+1 end end
  end
  eq(again,0,"each once before anyone calls again")
  -- Not from next door, not Buena on air, and only half of the time.
  p.phone,p.contacts=nil,{["11"]=true}
  p.map=36
  local rang
  for _=1,40 do rang=rang or wait() end
  check(not rang,"nobody calls from the same place")
  p.map,p.contacts=60,{["8"]=true}
  at(1,14)
  for _=1,40 do rang=rang or wait() end
  check(not rang,"Buena doesn't call from the studio")
  at(1,13)
  for _=1,40 do rang=rang or wait() end
  check(rang and rang.contact==8,"but between her shows")
  Phone.answer(game)
  Calls.roll=function(n) return n==100 and 51 or 0 end
  p.contacts={["11"]=true}
  rang=nil
  for _=1,20 do rang=rang or wait() end
  check(not rang,"half of the time nobody has anything to say")
  Calls.roll=function(n) return n==100 and 50 or 0 end
  p.phone=nil
  check(wait(),"the other half somebody has")
  -- The list as the original keeps it.
  p.phone=nil
  p.contacts={}
  for _,id in ipairs({11,12,14,19,20,21}) do p.contacts[f(id)]=true end
  Phone.stop(game)
  local order={}
  for _=1,7 do order[#order+1]=wait() and Phone.answer(game).contact end
  same(order,{11,12,14,19,20,11,12},"six take turns, the last four stay out")
end

-- 7. Baoba, after three hours of play each.
do
  Calls.roll=low
  local game,p,wait=field(function(q)
    q.vars[f(0x4057)],q.safari,q.playtime=3,{told=100},(100+179)*60
    q.contacts["24"]=true
  end)
  local begun
  game.events={begin=function(_,id) begun=id end}
  wait()
  for _=1,3 do wait() end
  check(not begun,"not before three hours")
  p.playtime=(100+180)*60
  local function news()
    begun=nil
    for _=1,3 do wait();if begun then break end end
    if not begun then return end
    local ring=Phone.forced(game)
    said(p,ring.contact,Phone.incoming(ring))
    return ring.trigger
  end
  eq(news(),7,"then the next test")
  eq(p.vars[f(0x4057)],4,"which can begin")
  eq(news(),nil,"nothing until it is done")
  p.vars[f(0x4057)]=6
  eq(news(),nil,"nor without the National Pokédex")
  p.nationalDex=true
  for i,trigger in ipairs({8,9,9,10}) do
    eq(news(),trigger,"news "..i)
    eq(p.safari.unlock,i,"opens objects "..i)
    eq(news(),nil,"then he is busy")
    p.playtime=p.playtime+180*60
  end
  eq(news(),nil,"and has nothing left")
end

-- 8. Mom's shopping, Bill and Oak after a battle.
do
  at(1,12)
  Calls.roll=low
  local gifts,berries=Binary.reader(cart:table("mom.gifts")),Binary.reader(cart:table("mom.berries"))
  local game,p=field(function(q) q.savings,q.saveMoney=0,true end)
  Phone.fought(game,0)
  eq(p.calls["12"],nil,"nothing without money")
  local need,cost=gifts.u16(2),gifts.u16(4)
  p.savings=need
  Phone.fought(game,0)
  check(p.calls["12"] and p.savings==need-cost,"the first present")
  same(Calls.parcels(p),{{gifts.u16(0),1}},"waits at the Mart")
  p.savings,p.calls=need,{}
  Phone.fought(game,0)
  eq(p.calls["12"],nil,"only once")
  -- With all her presents given it is Berries, for each 3000.
  local mom=Calls.part(p,"mom")
  for i=0,8 do mom.given[f(i)]=true end
  p.savings,mom.queue=5999,{}
  Phone.fought(game,3000)
  eq(#Calls.parcels(p),0,"no Berries on the way")
  p.savings=6000
  Phone.fought(game,5999)
  same(Calls.parcels(p),{{149+berries.u8(0),berries.u8(1)}},"Berries")
  eq(p.savings,6000-berries.u8(2),"are paid for")
  for i=1,5 do mom.queue[i]={149,1} end
  p.savings,p.calls=9000,{}
  Phone.fought(game,8999)
  check(#mom.queue==5 and p.savings==9000 and not p.calls["12"],"five parcels are enough")
  p.flags[f(0x79)],p.flags[f(0xA7)]=true,true
  same(said(p,0),{7,21},"which she says")
  p.saveMoney,mom.queue=false,{}
  Phone.fought(game,5999)
  eq(#Calls.parcels(p),0,"and none without saving")
  -- Bill.
  p.calls={}
  for i=1,539 do p.box[i]={} end
  Phone.fought(game,0,true)
  eq(p.calls["3"],nil,"Bill counts the Boxes")
  p.box[540]={}
  Phone.fought(game,0)
  eq(p.calls["3"],nil,"after wild Pokémon")
  Phone.fought(game,0,true)
  eq(p.calls["3"],1,"and calls when they are full")
  said(p,9,Phone.incoming({contact=9,trigger=3,script=93}))
  p.calls={}
  Phone.fought(game,0,true)
  eq(p.calls["3"],nil,"once")
  -- Oak.
  p.caught={}
  for id=1,49 do p.caught[f(id)]=true end
  Phone.checkDex(game)
  eq(p.calls["4"],nil,"Oak waits for fifty")
  p.caught["50"]=true
  Phone.checkDex(game)
  eq(p.calls["4"],1,"then he calls")
  said(p,2,Phone.incoming({contact=2,trigger=4,script=0}))
  p.calls={}
  Phone.checkDex(game)
  eq(p.calls["4"],nil,"once for each fifty")
end

-- 9. In the field: Joey's rematch and his gifts.
Calls.roll=low
do
  at(1,12)
  local r=Run.new(cart,player(function(p)
    p.map,p.x,p.z=34,0,0
    p.trainers["8"]=true
    p.contacts["10"]=nil
    p.flags[f(tower)],p.flags[f(0x97D)]=true,true
  end))
  local joey
  for _,o in ipairs(r.w:objects(34)) do if o.trainer==8 then joey=o end end
  check(joey,"Joey is on Route 30")
  local sides={{0,1,"up"},{0,-1,"down"},{1,0,"left"},{-1,0,"right"}}
  for _,side in ipairs(sides) do
    if r.w:step(34,joey.x,joey.z,({up="down",down="up",left="right",right="left"})[side[3]],155) then
      r.p.x,r.p.z,r.p.y=joey.x+side[1],joey.z+side[2],nil
      r:load(r.p)
      joey=nil
      for _,o in ipairs(r.w:objects(34)) do if o.trainer==8 then joey=o end end
      r.face=side[3]
      break
    end
  end
  r:talk(r.face)
  check(r.p.contacts["10"],"he gives his number")
  eq(r.last,nil,"and doesn't fight")
  r:talk(r.face)
  eq(r.last,nil,"nor when he isn't waiting")
  Calls.seek(r.p,10,true)
  r.messages={}
  r:talk(r.face)
  local team=Phone.rematch(cart,setmetatable({phone={seeking={["10"]=true}},trainers={["8"]=true}},{__index=r.p}),10)
  eq(r.last and r.last.id,team,"a rematch when he is")
  check(r.p.trainers[f(team)] and not Calls.seeking(r.p,10),"is over afterwards")
  eq(r:count(45),1,"and he gives something of his own")
  check(r.messages["675/5"] or r.messages["675/4"],"with a word from his calls")
  r.last=nil
  r:talk(r.face)
  eq(r.last,nil,"no other fight")
  -- Something found for the player.
  Calls.setGift(r.p,10,149)
  r:talk(r.face)
  check(r:count(149)==1 and Calls.gift(r.p,10)==0,"a promised gift")
  Calls.seek(r.p,10,true)
  check(r:continue() and Calls.seeking(r.p,10),"Continue keeps who is waiting")
end
-- Two trainers who fight together open a rematch each with a line of their own.
do
  local ops=require("src.core.game4.field.ops.Phone").ops
  local function lines(trainer,partner)
    local s={cart=cart,object={trainer=trainer,partner=partner}}
    function s.set(_,var,value) s[var]=value end
    ops[216].run(s,1,2,3)
    return {s[1],s[2],s[3]}
  end
  same(lines(8),{17,0,0},"Joey")
  same(lines(559),{18,0,6},"Tim")
  same(lines(559,true),{19,0,10},"and Sue")
end

-- 10. Outbreaks.
do
  local Wild=require("src.core.game4.battle.Wild")
  local list=Binary.reader(cart:table("swarm.maps"))
  local p=player()
  eq(Swarm.active(p),false,"none at first")
  local places={}
  for row=0,19 do
    p.swarm={on=true,seed=row,day=p.day}
    local map,kind,species=Swarm.today(cart,p)
    same({map,kind},{list.u16(4*row),list.u16(4*row+2)},"place "..row)
    check(species>0 and species<=493,"has a Pokémon")
    places[kind]=places[kind] or {map,species,row}
    local bank=Maps.all[map].land
    local wild=Wild.table(cart,bank)
    local out=Swarm.table(cart,p,map,wild)
    check(out~=wild and Swarm.table(cart,p,map+1,wild)==wild,"only there")
  end
  local function first(...) local list={...};return function() return table.remove(list,1) or 1 end end
  local function set(kind)
    p.swarm={on=true,seed=places[kind][3],day=p.day}
    return Swarm.table(cart,p,places[kind][1],Wild.table(cart,Maps.all[places[kind][1]].land)),places[kind][2]
  end
  local grass,kind=set(0)
  for _,hour in ipairs({6,12,22}) do
    eq((Wild.roll(cart,grass,first(1,1,1),hour)),kind,"the first slot at "..hour)
    eq((Wild.roll(cart,grass,first(1,1,40),hour)),kind,"and the second")
  end
  local plain=Wild.table(cart,Maps.all[places[0][1]].land)
  eq((Wild.roll(cart,grass,first(1,1,41),12)),(Wild.roll(cart,plain,first(1,1,41),12)),"but not the third")
  local water
  water,kind=set(1)
  eq((Wild.roll(cart,water,first(1,1,1),12,{surf=true})),kind,"on the water")
  water,kind=set(2)
  for rod=1,3 do
    local found=0
    for roll=1,100 do
      if Wild.fish(cart,water,first(1,roll,1),22,rod)==kind then found=found+1 end
    end
    eq(found,({15,65,100})[rod],"with rod "..rod)
  end
  -- A new place every day, the same until then.
  p.swarm=nil
  Swarm.start(p)
  local map=Swarm.today(cart,p)
  local seed=p.swarm.seed
  Swarm.today(cart,p)
  eq(p.swarm.seed,seed,"it stays for the day")
  p.day="20270101"
  require("src.core.game4.field.Days").update(p)
  Swarm.today(cart,p)
  check(p.swarm.seed~=seed and p.swarm.on,"and goes on the next")
end
os.date=date

T.finish()
