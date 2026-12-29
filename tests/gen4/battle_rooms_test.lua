-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/battle_rooms_test.lua
-- The Wi-Fi Battle Rooms of the Battle Tower: from the desk through the
-- number pad and seven battles to the rank, the result that is sent, practice,
-- the leaders, and every way the connection can fail.
local T=require("tests.harness").suite("HeartGold Battle Rooms")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Board=require("src.core.game4.frontier.Board")
local Encoder=require("src.core.SaveData")
local F=require("tests.gen4.support.frontier")
local Link=require("src.core.game4.global.Link")
local Save=require("src.core.game4.frontier.Save")
local SaveCheck=require("src.core.game4.SaveCheck")
local Server=require("tests.gen4.support.rooms")
local Tower=require("src.core.game4.frontier.Tower")
local Wifi=require("src.core.game4.frontier.Wifi")
local WifiClub=require("src.core.game4.field.WifiClub")
local WifiDesk=require("src.core.game4.frontier.WifiDesk")
local eq,check=T.eq,T.check
local server=Server.new()
Link.transport=server.transport

-- picks are words of the desk's menus in order; numbers what the pad is given,
-- digit by digit, or false for Quit; answers those to YES and NO.
local function visit(run,picks,numbers,answers,x)
  run.said,run.boards={},{}
  local at,typed,answered=0,0,0
  run.choose=function(_,list)
    local word=picks[at+1]
    for i,item in ipairs(list.items) do
      if word and item.text:find(word,1,true) then at=at+1 return i end
    end
    return nil
  end
  run.menu=function(_,menu)
    if getmetatable(menu)~=WifiClub then return menu:keypressed("x") end
    if menu.window or run.offline then
      if menu.window and not menu.pause then menu:keypressed("z") end
      menu:keypressed(menu.asking and "z" or run.offline and "x" or "z")
    elseif menu.question then menu:keypressed("z") end
    menu:update(0.2)
  end
  run.screen=function(_,page)
    if getmetatable(page)==Board then
      run.boards[page.state]=page
      if page.state=="leaders" and run.browse then run.browse(page) run.browse=nil end
      page:action("x")
      return page:update(0.1)
    elseif getmetatable(page)~=WifiDesk then return false end
    if page.words and page.words~=run.last then
      run.last=page.words
      run.said[#run.said+1]=page.words:gsub("%s+"," ")
    end
    if page.input and not page.input.done then
      if not page.other then return page:update(0.1) end
      page.input.done,page.other=true,nil
      typed=typed+1
      local number=assert(numbers[typed]~=nil and {numbers[typed]},"no number for the pad")[1]
      if number==false then page.input.cursor=12 page:action("z")
      else
        for digit in tostring(number):gmatch("%d") do
          page.input.cursor=tonumber(digit)
          page:action("z")
          page:update(0.4)
        end
        page.input.cursor=11
        page:action("z")
      end
    elseif page.ask and not page.ask.over then
      if page.ask~=run.asked then run.asked,answered=page.ask,answered+1 end
      page:action(assert(answers and answers[answered],"no answer")=="yes" and "z" or "x")
    elseif not page.input then page:action("z") end
    page:update(0.1)
  end
  run:go(265,x or 19,6,"up")
end
local function said(run,words)
  for _,text in ipairs(run.said) do if text:find(words,1,true) then return true end end
  return false
end
local function fresh(more)
  local p=F.player(cart)
  for key,value in pairs(more or {}) do p[key]=value end
  F.wins=true
  local run=F.run(cart,p)
  run.writes=0
  function run.game.write()
    if run.broken then return false end
    run.writes=run.writes+1
    local ok,why=SaveCheck.check(cart,run.game.player,run.game.world)
    check(ok,"what is written can be read again: "..tostring(why))
    return true
  end
  return run
end
local function reads(p) return Wifi.valid(Encoder.decode(Encoder.encode(p)).frontier.wifi) end

-- ------- 1. what a player from outside may bring
do
  local good=Server.mon(95,{89,157},{item=234})
  check(Wifi.clean(cart,good),"a plain Pokemon is fine")
  local kept=Wifi.clean(cart,Server.mon(95,{89},{mail={},level=100,isStarter=true,pcSlot=4}))
  check(kept and not kept.mail and not kept.level and not kept.isStarter and not kept.pcSlot,"nothing else comes along")
  for why,one in pairs({
    species=Server.mon(494,{89}),move=Server.mon(95,{468}),none=Server.mon(95,{}),twice=Server.mon(95,{89,89}),
    banned=Server.mon(150,{94}),form=Server.mon(95,{89},{form=3}),item=Server.mon(95,{89},{item=9999}),
    evs=Server.mon(95,{89},{evs={255,255,255,0,0,0}}),ivs=Server.mon(95,{89},{ivs={32,0,0,0,0,0}}),
    ability=Server.mon(95,{89},{ability=25}),pid=Server.mon(95,{89},{pid=-1}),
  }) do check(not Wifi.clean(cart,one),"refused: "..why) end
  local mon=Wifi.fighter(cart,Wifi.clean(cart,Server.mon(94,{247},{shiny=true})))
  eq(mon.level,50,"it fights at level 50")
  eq(mon.shiny,true,"with its own colors")
  eq(#Wifi.fill(cart,1,{},function() return math.random(0,65535) end),7,"an empty room is filled")
end

-- ------- 2. ranks and scores
do
  local p=F.player(cart)
  eq(Wifi.rank(p),1,"rank 1 at first")
  eq(Wifi.lost(p),false,"nobody falls from rank 1")
  for rank=2,10 do
    local up,ribbon=Wifi.won(p)
    check(up and Wifi.rank(p)==rank and ribbon==(rank>=5),"up to rank "..rank)
  end
  local up,ribbon=Wifi.won(p)
  check(not up and ribbon and Wifi.rank(p)==10,"and no further")
  eq(Wifi.points(p),10,"ten points at the top")
  eq(Wifi.lost(p),true,"one loss is enough at rank 10")
  p.frontier.wifi.rank=2
  local falls={}
  for i=1,5 do falls[i]=Wifi.lost(p) and 1 or 0 end
  eq(table.concat(falls),"00001","five at rank 2")
  eq(Wifi.score(8,{turns=0,fainted=0,damage=0}),7983,"the best score there is")
  eq(Wifi.score(8,{turns=90,fainted=3,damage=971}),7000,"a slow one")
  eq(Wifi.score(1,{turns=10,fainted=3,damage=400}),810,"and one without a win")
  check(reads(p),"the save reads it")
end

-- ------- 3. seven wins in a room with two visitors
local run=fresh()
local lines={{bank=0,number=1,words={25}},{bank=1,number=0,words={1200}},{bank=2,number=0,words={1200}}}
server.trainers={Server.trainer("KAZ",{lines=lines}),Server.trainer("MAY",{gender=1,look=9}),
  Server.trainer("BAD",{team={Server.mon(150,{94}),Server.mon(130,{57}),Server.mon(94,{247})}}),Server.trainer("NO{1}")}
local before=Encoder.encode(run.p.party)
visit(run,{"CHALLENGE"},{3},{})
eq(#F.fights,7,"seven battles")
eq(F.fights[7].trainer.name,"KAZ","the best comes last")
eq(F.fights[6].trainer.name,"MAY","after the second best")
check(F.fights[5].trainer.name~="BAD" and F.fights[5].trainer.id<300,"the Tower's own fill the room")
eq(F.fights[7].trainer.class,24,"dressed as they chose")
eq(F.fights[7].trainer.flags,7,"and they know how to fight")
check(F.fights[7].trainer.wins:find("I win!",1,true),"with their own words")
eq(#F.fights[7].party,3,"against three")
eq(Encoder.encode(run.p.party),before,"the party is as before")
eq(Wifi.rank(run.p),2,"promoted")
eq(Save.points(run.p),3,"three points at rank 1")
eq(Save.stat(run.p,9),7,"a streak of seven")
check(said(run,"01-05"),"the desk says how many rooms there are")
check(said(run,"Receiving data for Rank 01, Room 003"),"and which it gets")
eq(server.sent and server.sent.wins,7,"the result is sent")
eq(server.sent and server.sent.rank,1,"for the rank it was fought at")
eq(server.sent and server.sent.room,3,"and the room")
eq(server.sent and #server.sent.team,3,"with the team")
check(server.sent and not server.sent.team[1].ot and not server.sent.team[1].level,"but not whose it is")
check(not Save.flag(run.p,5),"nothing waits to be sent")
eq(Save.challenge(run.p,"tower"),nil,"the challenge is over")
check(reads(run.p),"the save reads it")

-- ------- 4. practice against the same seven
server.asked={}
F.fights={}
F.wins=function() return #F.fights<3 end
local score=Encoder.encode(run.p.frontier.wifi)
visit(run,{"EARLIER"},{},{})
eq(#F.fights,3,"practice until a loss")
eq(#server.asked,0,"without a connection")
eq(Encoder.encode(run.p.frontier.wifi),score,"and nothing changes")
eq(Save.points(run.p),3,"not the points either")

-- ------- 5. the same room again on the same day, then another and a loss
run.p.frontier.wifi.rank=1
F.fights={}
F.wins=function() return #F.fights<5 end
server.sent=nil
visit(run,{"CHALLENGE"},{3,2},{})
check(said(run,"until the next update"),"a room is open once a day")
eq(#F.fights,5,"four wins and a loss")
eq(server.sent and server.sent.wins,4,"are sent")
eq(server.sent and server.sent.room,2,"for the other room")
eq(Save.stat(run.p,9),11,"the streak ends at eleven")
eq(Save.flag(run.p,12),false,"and says so")
eq(Wifi.rank(run.p),1,"still rank 1")

-- ------- 6. giving up at the pad
server.asked={}
F.fights={}
visit(run,{"CHALLENGE"},{false,false},{"no","yes"})
eq(#F.fights,0,"no battle")
check(said(run,"Cancel your challenge?"),"it asks first")
eq(Save.challenge(run.p,"tower"),nil,"nothing is left")

-- ------- 7. a room that has closed, a crowd, and no server
F.wins=true
for why,case in pairs({rate_limited={429,"very crowded"},offline={500,"Unable to connect"},broken={400,"cannot be specified"}}) do
  server.fail["rooms/enter"]={why,case[1]}
  if why~="rate_limited" then
    visit(run,{"CHALLENGE"},{4},{})
    check(said(run,case[2]),why..": "..case[2])
    eq(#F.fights,0,"and no battle")
  end
end
server.fail={}
run.broken=true
visit(run,{"CHALLENGE"},{4},{})
check(not Wifi.marked(run.p,1,4),"a room that couldn't be saved stays open")
eq(#F.fights,0,"without a battle")
run.broken=false
server.features={gts=1}
server.asked={}
run.offline=true
visit(run,{"CHALLENGE"},{},{})
eq(#run.said,0,"a server without rooms ends at the first screen")
eq(#F.fights,0,"and the desk lets the player go")
check(run:at(265,19,6) and not run.game.pc,"who can walk on")
server.features,run.offline={rooms=1},nil

-- ------- 8. a result that has to wait
F.wins=true
F.fights={}
server.fail["rooms/send"]={"offline",500}
visit(run,{"CHALLENGE"},{5},{})
eq(#F.fights,7,"seven more")
check(Save.flag(run.p,5) and Wifi.of(run.p).result,"the result waits")
check(reads(run.p),"in the save too")
server.fail,server.sent={},nil
visit(run,{},{},{})
eq(server.sent and server.sent.room,5,"and goes out at the next visit")
check(not Save.flag(run.p,5) and not Wifi.of(run.p).result,"once")

-- ------- 9. a pause after two battles
run=fresh()
run.pick=function(_,_,list) return list[3]=="REST" and #F.fights==2 and 2 or 0 end
visit(run,{"CHALLENGE"},{1},{})
check(run.game.title~=nil,"a pause goes back to the title")
eq(#F.fights,2,"after two")
local held=Encoder.decode(run.disk.text)
check(Tower.waiting(cart,held),"the challenge waits")
eq(held.frontier.challenge.number,3,"at number 3")
eq(#held.frontier.wifi.room.trainers,7,"with the room")
held.frontier.challenge.tally=nil
check(not Tower.waiting(cart,held),"one without its counts can't go on")
run.pick=function() return 0 end
run.resume()
visit(run,{},{},{})
eq(#F.fights,7,"and goes on from there")
eq(Wifi.rank(run.p),2,"to the next rank")

-- ------- 10. the leaders
visit(run,{},{},{},21)
check(not run.boards.leaders and run.messages["96/111"],"there are none before they are looked up")
server.leaders={}
for i=1,14 do server.leaders[i]={name="N"..i,gender=i%2,look=i,version="soulsilver",line={bank=1,number=4,words={1200}}} end
server.leaders[2].line={bank=9,number=0,words={}}
server.leaders[15]={name="",gender=0,look=0}
local seen={}
run.browse=function(page)
  eq(#page.list.list,14,"fourteen names")
  while page.fading do page:update(0.1) end
  local function press(key) page:action(key) for _=1,4 do page:update(0.1) end seen[#seen+1]=page.page.."/"..page.at end
  for _,key in ipairs({"right","right","right","left","down","down","down","down","up"}) do press(key) end
end
server.rooms=150
visit(run,{"LEADERS"},{2,123},{})
eq(run.messages["96/52"]~=nil,true,"the desk says what came")
check(said(run,"001-150"),"with three digits from a hundred rooms on")
visit(run,{},{},{},21)
eq(table.concat(seen," "),"0/1 0/2 1/0 0/2 0/5 0/8 0/11 0/12 0/11","the cursor turns the pages")
eq(server.bodies[#server.bodies].rank,2,"of the rank")
eq(server.bodies[#server.bodies].room,123,"and room that were asked for")
eq(run.p.frontier.wifi.leaders.list[2].line,nil,"without words that can't be shown")
check(reads(run.p),"the save reads it")
for _,bad in ipairs({{rank=11},{rank=0},{room={rank=1,room=1,trainers={}}},{leaders={rank=1,room=1,list={{}}}},{marks={}},
  {result={rank=1,room=1,wins=7,score=6999,team={}}},{streak=-1}}) do check(not Wifi.valid(bad),"a bad record is refused") end

-- ------- 11. battles that are really fought, all of them with visitors
do
  math.randomseed(7)
  server.rooms,server.trainers,server.sent=5,{},nil
  for i=1,7 do server.trainers[i]=Server.trainer("V"..i,{look=i,lines=lines}) end
  run=fresh()
  F.wins="fight"
  local tally
  local record=Wifi.record
  Wifi.record=function(c,p,slots,battle,counts) tally={battle=battle,counts=counts} return record(c,p,slots,battle,counts) end
  visit(run,{"CHALLENGE"},{1},{})
  Wifi.record=record
  F.wins=true
  check(#F.fights>0 and F.fights[1].trainer.name=="V7","the last of the list comes first")
  check(tally and tally.counts.turns>=#F.fights,"turns were counted")
  check(tally and tally.counts.damage>0,"and damage")
  eq(server.sent and server.sent.wins,tally and tally.battle-1,"the wins that are sent")
  eq(server.sent and server.sent.score,tally and Wifi.score(tally.battle,tally.counts),"and the score")
end

T.finish()
