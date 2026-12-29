-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_grounds_test.lua
-- The Battle Frontier outside its battles: everyone who talks, the shops for
-- Battle Points, the tutors, the scratch cards, the record boards, the woman
-- in the Battle Hall, the Judge and what the desks of the halls ask.
local T=require("tests.harness").suite("HeartGold Frontier grounds")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local Scripts=require("tests.gen4.support.scripts")
local Board=require("src.core.game4.frontier.Board")
local Card=require("src.core.game4.frontier.ScratchCard")
local Save=require("src.core.game4.frontier.Save")
local Script=require("src.core.game4.frontier.Script")
local Tutors=require("src.core.game4.frontier.Tutors")
local World=require("src.core.game4.World")
local eq,check=T.eq,T.check
local maps={265,266,271,272,273,275,276,277,278,366,411,528,529,530,531}

-- ------- nothing is missing but the desks for two systems, a page of words
-- and a call from the Poké Mart

local waiting={}
for _,op in ipairs({166,226,227,257,283,286,492,494,584,691,811}) do waiting[op]=true end
local world=World.new(cart)
world:setPlayer(F.player(cart))
local read=0
for _,map in ipairs(maps) do
  for _,one in ipairs(Scripts.of(world,cart,map)) do
    local ops,unknown=Scripts.read(cart,map,one.id)
    for op,place in pairs(unknown or {}) do
      check(waiting[op],("command %d at %s, map %d, %s"):format(op,place,map,one.what))
    end
    if ops then read=read+1 end
  end
end
check(read>150,"scripts read ("..read..")")
-- The Frontier's own scripts: everything but the four halls' commands.
local Commands=require("src.core.game4.frontier.Commands")
for _,script in ipairs({6,7,8,9}) do
  for name in pairs((Script.commands(cart,script))) do check(Commands[name],"room script "..script..": "..name) end
end
for _,script in ipairs({0,1,2,3}) do
  for name in pairs((Script.commands(cart,script))) do
    check(Commands[name] or name:find("^Factory") or name:find("^Hall") or name:find("^Castle") or name:find("^Arcade") or name=="LaunchGameBoard",
      "hall script "..script..": "..name)
  end
end

-- ------- a visit

local function visit(map,x,z,dir,setup,choices)
  local p=F.player(cart)
  p.map,p.x,p.z=map,x,z
  p.vars["16614"]=1 -- shown around the gate already
  if setup then setup(p) end
  local run=F.run(cart,p)
  run.lists={}
  run.choose=function(_,list)
    local rows={}
    for i,item in ipairs(list.items) do rows[i]=item.text end
    run.lists[#run.lists+1]=rows
    local want=choices and choices[#run.lists]
    for i,text in ipairs(rows) do if want and text:find(want,1,true) then return i end end
  end
  run:go(map,x,z,dir)
  return run
end
local function rich(n) return function(p) p.frontier={points=n} end end

-- Everybody within reach on the grounds has something to say.
local steps={{0,1,"up"},{0,2,"up"},{1,0,"left"},{2,0,"left"},{-1,0,"right"},{-2,0,"right"},{0,-1,"down"}}
for _,map in ipairs({272,273,366,411}) do
  for _,o in ipairs(world:objects(map)) do
    local spoke=false
    for _,d in ipairs(steps) do
      local ok,free=pcall(world.canStand,world,map,o.x+d[1],o.z+d[2])
      if ok and free then
        local run=visit(map,o.x+d[1],o.z+d[2],d[3])
        if next(run.messages) then spoke=true break end
      end
    end
    check(spoke,("person %d of map %d answers"):format(o.id,map))
  end
end
local run=visit(366,1,9,"up")
check(run.messages["745/4"],"the way from Route 40 is open for a Champion")
-- The doors of the other four are walked through.
for _,door in ipairs({{275,74,35},{276,22,35},{277,35,63},{278,61,63}}) do
  run=visit(272,door[2],door[3]+3,"up")
  eq(run.p.map,272,"outside")
end

-- ------- shops

run=visit(272,47,43,"left",rich(50),{"TRAINING ITEMS #1","RARE CANDY","PROTEIN"})
eq(run:count(50),1,"a Rare Candy")
eq(run:count(46),1,"and a Protein")
eq(Save.points(run.p),1,"for 48 and 1 points")
eq(run.p.records["70"],49,"spent on the Trainer Card")
check(run.lists[2][1]:find("1 BP",1,true),"the list names the price")
run=visit(272,47,43,"left",rich(47),{"TRAINING ITEMS #1","RARE CANDY"})
eq(run:count(50),0,"nothing for 47")
eq(Save.points(run.p),47,"which stay")

-- ------- tutors

local fields=Tutors.moves(cart,run.p.party[1],0)
check(#fields>0,"a tutor knows something for Typhlosion")
for tutor=0,3 do for _,row in ipairs(Tutors.moves(cart,run.p.party[2],tutor)) do eq(row.tutor,tutor,"his own moves") end end
local wormadam={species=413,moves={}}
local bare=#Tutors.moves(cart,wormadam,0)+#Tutors.moves(cart,wormadam,1)+#Tutors.moves(cart,wormadam,2)
wormadam.form=2
check(bare>0 and #Tutors.moves(cart,wormadam,0)+#Tutors.moves(cart,wormadam,1)+#Tutors.moves(cart,wormadam,2)~=bare,
  "a form has a list of its own")
local mew={species=151,moves={}}
for tutor=0,2 do
  local all,pages=#Tutors.moves(cart,mew,tutor),Tutors.pages(cart,mew,tutor)
  local shown=0
  for page=0,pages-1 do
    local list=Tutors.page(cart,mew,tutor,page)
    check(#list<=8,"a page has 8 rows at most")
    eq(list[#list].value,0xfffe,"QUIT comes last")
    eq(list[#list-1].value,all>7 and 0xfffd or nil,"after NEXT, if there are more")
    shown=shown+#list-(all>7 and 2 or 1)
  end
  eq(shown,all,"all "..all.." moves are on some page")
end
local people=world:objects(531)
run=visit(531,people[1].x,people[1].z+1,"up",rich(100))
check(next(run.messages),"the first tutor greets")
local taught=0
for _,o in ipairs(people) do
  for _,d in ipairs(steps) do
    local ok,free=pcall(world.canStand,world,531,o.x+d[1],o.z+d[2])
    if ok and free then
      local p=F.player(cart)
      p.map,p.x,p.z,p.frontier=531,o.x+d[1],o.z+d[2],{points=200}
      local lesson=F.run(cart,p)
      local lists,move=0,nil
      -- The second move makes room.
      lesson.menu=function(_,menu)
        if getmetatable(menu)==require("src.core.game4.ForgetMove") then
          require("tests.gen4.support.move_screens")(menu,{"down","z","z"})
        else menu:keypressed("z") end
      end
      lesson.choose=function(_,list)
        lists=lists+1
        if lists==1 then move=list.items[1].value return 1 end
        return lists==2 and 2 or nil
      end
      lesson:go(531,p.x,p.z,d[3])
      if move then
        eq(lesson.p.party[1].moves[2],move,"the move is in the second place")
        eq(Save.points(lesson.p),200-Tutors.price(cart,move),"for its price")
        taught=taught+1
        break
      end
    end
  end
end
eq(taught,3,"three tutors")

-- ------- scratch cards

local K=Card.WILD
eq(Card.match(1,1,1),1,"three alike")
eq(Card.match(K,2,K),2,"two wild ones go with anything")
eq(Card.match(0,K,0),0,"the first kind counts too")
eq(Card.match(1,2,K),nil,"but not two kinds")
local wins=0
for seed=1,12 do
  math.randomseed(seed)
  run=visit(272,47,37,"left",rich(1),{"SCRATCH"})
  eq(Save.points(run.p),0,"three cards for a point")
  if run.messages["433/11"] then
    wins=wins+1
    local got=0
    for _,count in pairs(run.p.inventory) do got=got+count end
    check(got>0 and got%1==0,"the prizes are in the Bag")
  else check(run.messages["433/12"] or run.messages["433/5"],"nothing this time") end
end
check(wins>0 and wins<12,"some win ("..wins.." of 12)")

local p=F.player(cart)
local game={cart=cart,player=p}
local prizes
local card=Card.open(game,function(list) prizes=list end)
local function frames(n) for _=1,n do if game.pc then card:update(1/30) end end end
for i=1,3 do
  frames(110)
  eq(card.state,"choose","card "..i.." can be chosen")
  card:pointer(({40,110,170})[i],100)
end
frames(120)
eq(card.state,"scratch","then the first is there")
local tally={}
for i=1,9 do tally[card.cells[i]]=(tally[card.cells[i]] or 0)+1 end
eq(tally[K],2,"two wild fields")
local counts={}
for i=0,3 do counts[#counts+1]=tally[i] or 0 end
table.sort(counts)
eq(table.concat(counts," "),"0 2 2 3","and three, two and two of the others")
local nuggets=0
for i=0,3 do if card.prizes[i]==Card.NUGGET then nuggets=nuggets+1 end end
eq(nuggets,1,"one prize is a Nugget")
-- By finger: rows across the first field, then a fourth field that stays shut.
local at
function card:stylus() if at then return at[1],at[2] end end
local function rub(cell)
  local col,row=(cell-1)%3+1,math.floor((cell-1)/3)+1
  local x,y=({42,117,189})[col],({27,74,120})[row]
  for v=0,20,4 do
    for u=0,26,6 do at={x+u,y+v} frames(1) if card.state~="scratch" then break end end
  end
  at=nil
  frames(2)
end
rub(1)
check(card.opened[1],"a field that is rubbed all over is open")
at={120,80} frames(1) at=nil frames(1)
check(card.touched[5] and not card.opened[5],"a scratch is not enough")
rub(9)
check(card.opened[9],"the third field opens")
rub(4)
check(not card.touched[4],"a fourth can't be touched")
rub(5)
check(card.state=="won" or card.state=="lost","three open fields end it")
frames(400)
eq(card.card,2,"the next card comes by itself")
eq(card.state,"scratch","ready to scratch")
card:action("x") frames(2)
eq(card.state,"ask","B asks whether to stop")
card:action("x") frames(12)
eq(card.state,"scratch","NO goes on")
card:pointer(120,175) frames(2)
card:pointer(210,70) frames(150)
eq(card.card,3,"YES gives the card up")
card:action("x") frames(2) card:action("z") frames(60)
eq(#prizes,3,"three results")
eq(prizes[2].kind,0,"none for a card that was given up")

-- ------- the record boards

local function board(mode,place,species,setup)
  local player=F.player(cart)
  player.frontier={points=0,species={["0/157"]=12,["0/25"]=3,["0/26"]=4}}
  if setup then setup(player) end
  local g={cart=cart,player=player}
  local closed
  local screen=Board.open(g,mode,place,species,function() closed=true end)
  local function press(...)
    for _,key in ipairs({...}) do
      if type(key)=="table" then screen:pointer(key[1],key[2]) else screen:action(key) end
      for _=1,12 do if g.pc then screen:update(1/30) end end
    end
  end
  for _=1,20 do screen:update(1/30) end
  return screen,press,function() return closed end
end
for place=1,6 do
  if place~=5 then
    local screen,press,closed=board(0,place,0)
    eq(screen.state,"records","the records of place "..place)
    press("z","z")
    check(closed(),"A leaves them")
  end
end
local screen,press,closed=board(0,5,0)
eq(screen.state,"letters","the Hall asks for a letter")
press("z")
eq(screen.state,"letters","A has nobody")
press({24+4*32+4,40+3*32+4}) -- Z
eq(screen.state,"letters","nor has Z")
press({24+1*32+4,40+2*32+4}) -- P
eq(screen.state,"species","P has")
eq(#screen.groups[15],1,"one species")
press("z")
eq(screen.state,"records","whose record is shown")
eq(screen.species,25,"Pikachu's")
press("x")
eq(screen.state,"species","back to the list")
press("x")
eq(screen.state,"letters","back to the letters")
press("up","up","up","left","left","left","left","left","left")
eq(screen.letter,0,"A again")
press("down","down","down","down")
eq(screen.letter,26,"the button is below the letters")
press("up")
eq(screen.letter,21,"and up goes back to the letter before")
press("down","z","z")
check(closed(),"which leaves")
-- Many species of one letter are on several pages.
screen,press=board(1,5,0,function(player)
  local r=require("src.import.gen5.Binary").reader(cart:member("a/0/7/4",18+18))
  for at=0,r.size-2,2 do player.frontier.species["1/"..r.u16(at)]=1 end
end)
screen.letter=18
press("z")
eq(screen.state,"species","S has many")
local last=math.floor((#screen.groups[18]-1)/8)
check(last>2,"on "..last+1 .." pages")
press("left")
eq(screen.page,last,"left of the first is the last")
press({60,175})
eq(screen.page,0,"the arrow to the right turns them too")
for i,sign in ipairs({{265,13,6},{275,22,7},{276,7,9},{277,6,9},{278,16,6}}) do
  run=visit(sign[1],sign[2],sign[3],"up",nil,{"SINGLE"})
  check(run.messages["19/0"] and #run.lists==2,"board "..i.." shows them and asks again")
end
local results
game={cart=cart,player=p}
screen=Board.results(game,function() results=true end)
for _=1,20 do screen:update(1/30) end
screen:action("x")
for _=1,20 do screen:update(1/30) end
check(results,"the results of the Wi-Fi rooms can be left")

-- ------- the woman who counts the Hall's records

local function counted(species) return function(player) player.frontier={points=1,species=species} end end
run=visit(276,8,9,"up",counted({["0/157"]=12,["0/25"]=3,["1/25"]=900}))
check(run.messages["108/68"],"she explains first")
run:talk("up")
eq(Save.points(run.p),2,"15 wins are worth a point")
run:talk("up")
eq(Save.points(run.p),2,"once")
for id=1,3 do Save.raiseSpecies(run.p,0,id,170) end
run:talk("up")
eq(Save.points(run.p),60,"525 wins are worth 58 more")

-- ------- the Judge

run=visit(265,24,8,"up",function(player) player.party[1].ivs={31,31,3,31,3,3} end)
run.menu=function(_,menu) menu:keypressed("z") end
local best={}
for _=1,4 do
  run.messages={}
  run:talk("up")
  for i=122,127 do if run.messages["96/"..i] then best[#best+1]=i end end
end
eq(table.concat(best," "),"122 123 127 122","he names another best one each time")

-- ------- the desks of the halls

run=visit(275,8,8,"up")
check(Save.going(run.p,"factory",5)==false,"no streak goes on")
Save.setGoing(run.p,"factory",5,true)
Save.setStat(run.p,23,9) Save.setStat(run.p,22,9)
Save.stop(run.p,"factory",5)
eq(Save.stat(run.p,23),0,"a streak that stops is gone")
eq(Save.stat(run.p,22),9,"the record isn't")
Save.setStat(run.p,72,90)
Save.stop(run.p,"castle",0)
eq(Save.stat(run.p,72),0,"Castle Points go with it")
eq(Save.stat(run.p,75),1,"and the ranks are the first again")
T.finish()
