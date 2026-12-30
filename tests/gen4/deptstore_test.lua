-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/deptstore_test.lua
-- Goldenrod's Department Store with the real maps, scripts and messages: every
-- floor and counter, the lift, the machines, the drawing on the sixth floor
-- and, over in the Radio Tower, Buena's password. The maps are opened for this
-- test even while the region files keep them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Department Store")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="deptstore" or Maps.region[id]=="takeover" then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Buena=require("src.core.game4.field.ops.Buena")
local Inventory=require("src.core.game4.Inventory")
local Mart=require("src.core.game4.Mart")
local Records=require("src.core.game4.Records")
local Screens=require("tests.gen4.support.screens")
local trace=os.getenv("TRACE")
local check,eq,same=T.check,T.eq,T.same

local date,weekday,hour=os.date,2,10
os.date=function(format,time)
  if format=="%Y%m%d" then return "20261228" end
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour=weekday+1,hour end
  return now
end
-- What scripts roll next, by the highest number they can get.
local rolls,roll={},math.random
math.random=function(a,b)
  local n=a==0 and rolls[b]
  if n then
    if type(n)=="table" then return table.remove(n,1) or b end
    return n
  end
  if not a then return roll() end
  if not b then return roll(a) end
  return roll(a,b)
end

local FLOOR={191,192,193,194,195,196}
local LIFT,BASEMENT,STUDIO=441,200,186
local function start(change)
  local p=goldenrod(0,155)
  p.map,p.x,p.z,p.dir,p.money=191,12,10,"up",50000
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,text) end
    s.question=b.."/"..i
    s.order[#s.order+1]=s.question
  end})
  r.no,r.order={},{}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  return r
end
local function forget(r) r.messages,r.order,r.sounds={},{},{} end
local function said(r,...)
  for _,id in ipairs({...}) do if not r.messages[id] then return false,id end end
  return true
end
local keys=Screens.keys

-- Buying on each floor, from the escalators of the ground floor up.
do
  local r=start()
  local counters={[2]={3,4},[3]={5},[4]={6},[5]={7}}
  local spots={{23,5},{23,7}}
  local total=0
  for floor=1,6 do
    check(r:reaches(FLOOR[floor],19,3),floor.."F has a way to the lift")
    for i,clerk in ipairs(counters[floor] or {}) do
      local spot=#counters[floor]==1 and spots[2] or spots[i]
      local bought
      r.menu=function(run,m)
        check(m.clerk and m.items,floor.."F has a counter")
        same(Mart.stock(run.p,m.clerk),Mart.stock(run.p,bought and bought.clerk or m.clerk),floor.."F keeps its goods")
        bought={clerk=m.clerk,id=Mart.stock(run.p,m.clerk)[1]}
        bought.had,bought.money=run:count(bought.id),run.p.money
        keys(m,"z up z z z z x")
      end
      r:walk(FLOOR[floor],21,spot[2],"right")
      check(bought,floor.."F sells something")
      if bought then
        eq(r:count(bought.id),bought.had+2,floor.."F two of "..bought.id)
        eq(bought.money-r.p.money,2*Inventory.price(cart,bought.id),floor.."F their price")
        total=total+bought.money-r.p.money
        counters[floor][i]=nil
        counters[floor]["at"..i]=bought.clerk
      end
    end
    if floor<6 then
      -- The escalator on the left goes up, and there is none beyond 6F.
      r:walk(FLOOR[floor],12,7)
      r:press("right")
      eq(r.p.map,FLOOR[floor+1],"escalator to "..(floor+1).."F")
    end
  end
  eq(Records.get(r.p,36),total,"money spent is counted")
  same({counters[2].at1,counters[2].at2,counters[3].at1,counters[4].at1,counters[5].at1},{4,3,5,6,7},"a counter for each clerk")
  for floor=6,2,-1 do
    r:walk(FLOOR[floor],19,7)
    r:press("left")
    eq(r.p.map,FLOOR[floor-1],"escalator down to "..(floor-1).."F")
  end
  check(r:continue(),"Continue in the store")
end

-- The pages of a shop, with their rules in the order of touch_mart_app.
do
  local p={map=191,money=2500,badges=2,flags={},vars={},records={},inventory={}}
  local closed=0
  local function open(clerk) return Mart.new(cart,p,function() closed=closed+1 end,clerk) end
  local m=open(4)
  eq(m.items[1],4,"Poké Balls first")
  keys(m,"z right")
  eq(m.quantity,11,"ten more")
  keys(m,"right")
  eq(m.quantity,12,"as many as the money buys")
  keys(m,"right")
  eq(m.quantity,12,"ten at a time stops there")
  keys(m,"up")
  eq(m.quantity,1,"one more comes round")
  keys(m,"left")
  eq(m.quantity,1,"ten fewer stops at one")
  keys(m,"down")
  eq(m.quantity,12,"one fewer comes round")
  Screens.tap(m,130,100)
  eq(m.quantity,1,"by touch ten more comes round, too")
  Screens.tap(m,130,150)
  eq(m.quantity,12,"and ten fewer")
  keys(m,"z x")
  eq(m.page,"list","No goes back to the goods")
  eq(p.money,2500,"for nothing")
  keys(m,"z right z z z")
  eq(p.money,300,"eleven Poké Balls")
  eq(m.notice,15,"thanks first")
  eq(Inventory.count(p,12),0,"no Premier Ball yet")
  keys(m,"z")
  eq(m.notice,20,"then the Premier Ball")
  eq(Inventory.count(p,12),1,"one, however many were bought")
  eq(Records.get(p,51),1,"it is counted")
  keys(m,"z")
  eq(m.page,"list","and back to the goods")
  p.money=100
  keys(m,"z")
  eq(m.notice,11,"too little money")
  keys(m,"z")
  p.money,p.inventory["4"]=5000,998
  keys(m,"z up")
  eq(m.quantity,2,"the Bag does not limit the number")
  keys(m,"z")
  eq(m.notice,16,"no room for two")
  eq(p.money,5000,"nothing paid")
  keys(m,"z z z z z z")
  eq(Inventory.count(p,4),999,"but room for one")
  keys(m,"x")
  eq(closed,1,"back to the clerk")
  p.inventory["4"],p.inventory["12"]=0,999
  m=open(4)
  keys(m,"z right z z z z")
  check(m.page=="list" and not m.notice,"no room, no Premier Ball")
  eq(Records.get(p,51),1,"nor a count")
end

-- The cursor of the list: shop_menu.c's table, and CANCEL below the right side.
do
  local p={map=191,money=2500,badges=16,flags={},vars={},records={},inventory={}}
  local m=Mart.new(cart,p,function() end)
  m.game={dualScreen=true}
  local count=#m.items
  check(count>6 and m:size()==6,"more than a page")
  local function go(text,cursor,first,what)
    keys(m,text)
    eq(m.cursor.."/"..m.first,cursor.."/"..first,what)
  end
  go("right",2,0,"to the right")
  go("up",9,0,"above is CANCEL")
  go("up",6,0,"and above that the last place")
  go("right",6,6,"the next page, at the same place")
  go("left left",5,0,"and the page before")
  go("down",1,0,"below the left side is its top")
  go("left",1,0,"no page before the first")
end

-- The lift, to every floor and back.
do
  local r=start()
  local names={6,5,4,3,2,1}
  local pick
  r.choose=function(_,list) local at=pick;pick=nil;check(at~=nil or #list.items==8,"eight lines");return at end
  r:walk(191,19,3)
  r:press("up")
  eq(r.p.map,LIFT,"into the lift")
  eq(r.p.dynamicWarp.map,191,"which starts on 1F")
  check(r:continue(),"Continue inside the lift")
  r:walk(LIFT,2,6,"left")
  eq(r.p.dynamicWarp.map,191,"EXIT stays on this floor")
  for i,floor in ipairs(names) do
    pick=i
    forget(r)
    r:walk(LIFT,2,6,"left")
    eq(r.p.dynamicWarp.map,FLOOR[floor],"the lift goes to "..floor.."F")
    check(r:continue(),"Continue at "..floor.."F")
    r:walk(LIFT,3,5)
    r:press("down");if r.p.map==LIFT then r:press("down") end
    check(r:at(FLOOR[floor],19,3),"lets out on "..floor.."F")
    r:press("up");if r.p.map~=LIFT then r:press("up") end
    eq(r.p.map,LIFT,"and in again")
  end
  pick=7
  r:walk(LIFT,2,6,"left")
  r:walk(LIFT,3,5)
  r:press("down");if r.p.map==LIFT then r:press("down") end
  eq(r.p.map,BASEMENT,"the basement")
  eq(r.p.x..","..r.p.z,"18,7","before its door")
  check(r:reaches(BASEMENT,18,12),"with room to walk")
  r:press("up");if r.p.map~=LIFT then r:press("up") end
  eq(r.p.map,LIFT,"and the lift back")
  eq(r.p.dynamicWarp.map,BASEMENT,"which knows where it is")
end

-- Vending machines: FRESH WATER, SODA POP, LEMONADE, NO THANKS.
do
  local r=start(function(p) p.money=850 end)
  local picks
  r.choose=function() return table.remove(picks,1) or 4 end
  rolls[63]=5
  picks={1,2,3}
  r:go(196,12,4,"up")
  eq(r:count(30)*100+r:count(31)*10+r:count(32),111,"one of each")
  eq(r.p.money,0,"200, 300 and 350")
  check(said(r,"597/5","597/6","597/9"),"clang, and enough")
  check(not r.messages["597/7"],"no luck")
  forget(r)
  picks={1}
  r:talk("up")
  check(said(r,"597/8"),"not enough money")
  eq(r:count(30),1,"no drink")
  r.p.money=199;picks={1};r:talk("up")
  eq(r.p.money,199,"one short")
  r.p.money,rolls[63]=1000,0
  picks={3};forget(r)
  r:talk("up")
  eq(r:count(32),3,"a second can, one time in 64")
  eq(r.p.money,650,"for free")
  check(said(r,"597/7"),"another one")
  r.p.inventory["31"],rolls[63]=999,5
  picks={2};forget(r)
  r:talk("up")
  eq(r.p.money,650,"a full Bag buys nothing")
  check(not r.messages["597/6"],"and hears no clang")
  r.p.inventory["31"],rolls[63]=998,0
  picks={2}
  r:talk("up")
  eq(r:count(31),999,"the bonus can needs room too")
  eq(r.p.money,350,"the first is paid for")
end

-- The daily drawing: $300, three prizes by chance and by the day of the week.
do
  local r=start()
  local third={{69,155},{60,155},{59,150},{50,150},{40,151},{30,152},{20,153},{10,156},{9,149},{0,149}}
  local second={[0]=11,8,9,6,15,13,10}
  local first={[0]=329,392,418,384,387,369,389}
  local function draw(name,item)
    local money,had=r.p.money,r:count(item)
    r:go(196,21,7,"right")
    eq(r:count(item),had+1,name)
    eq(money-r.p.money,300,name.." for 300")
  end
  rolls[99]=99
  for _,row in ipairs(third) do rolls[69]=row[1];draw("third prize at "..row[1],row[2]) end
  rolls[99]=40;draw("third from 40 up",149)
  for day=0,6 do
    weekday=day
    rolls[99]=39;draw("second prize on day "..day,second[day])
    rolls[99]=4;draw("second down to 4 on day "..day,second[day])
    rolls[99]=3;draw("first prize on day "..day,first[day])
    rolls[99]=0;draw("first down to 0 on day "..day,first[day])
  end
  weekday=2
  rolls[99],rolls[69]=99,0
  r.p.inventory["149"]=999;forget(r)
  local money=r.p.money
  r:go(196,21,7,"right")
  eq(r.p.money,money,"a full Bag gets the money back")
  check(said(r,"597/15","597/17"),"and an excuse")
  r.p.money=299;forget(r)
  r:go(196,21,7,"right")
  check(said(r,"597/16"),"too little money")
  eq(r.p.money,299,"nothing paid")
  r.no["597/10"]=true;forget(r)
  r:go(196,21,7,"right")
  check(said(r,"597/14"),"not today")
  -- The other clerk names the prize of the day.
  for day=0,6 do
    weekday=day;forget(r)
    r:go(196,21,6,"right")
    check(said(r,"597/"..18+day),"prize of day "..day)
  end
  weekday=2
end

-- 5F: a trade, and on Sundays a TM that depends on how the first Pokémon feels.
do
  local r=start()
  r.p.party[1].friendship=200
  r:go(195,12,4)
  check(not r:shown(4),"only on Sundays")
  weekday=0
  for _,row in ipairs({{149,354,1},{50,348,4}}) do
    r=start(function(p) p.party[1].friendship=row[1] end)
    r:go(195,22,5,"right")
    check(r:shown(4),"she is there")
    eq(r:count(row[2]),1,"TM "..row[2])
    check(said(r,"596/0","596/"..row[3],"596/6"),"her words")
    check(r:flag(0x8E),"once")
    r:talk("right")
    eq(r:count(row[2]),1,"only once")
  end
  r=start(function(p) p.party[1].friendship=100 end)
  r:go(195,22,5,"right")
  check(said(r,"596/3") and not r:flag(0x8E),"in between there is none, and she asks again")
  weekday=2
end

-- 5F: a Drowzee for a Machop, once.
do
  local r=start(function(p)
    p.party[2]={species=96,level=12,moves={1},pp={["1"]=35}}
    require("src.core.game4.battle.Roster").prepare(cart,p)
  end)
  local pick
  r.menu=function(_,menu) if pick then menu.cursor=pick;menu:keypressed("z") else menu:keypressed("x") end end
  r.no["596/9"]=true
  r:go(195,3,6,"left")
  check(said(r,"596/12"),"no trade")
  r.no={};forget(r)
  r:talk("left")
  check(said(r,"596/12"),"nor without choosing")
  pick=1;forget(r)
  r:talk("left")
  check(said(r,"596/11") and r.p.party[1].species==155,"only a Drowzee")
  pick=2;forget(r)
  r:talk("left")
  check(said(r,"596/10") and r:flag(0x8D),"traded")
  eq(#r.p.party,2,"one for one")
  eq(r.p.party[2].species,66,"a Machop")
  eq(r.p.party[2].level,12,"as high as the Drowzee was")
  check(r.p.party[2].ot~=r.p.name,"from another Trainer")
  forget(r)
  r:talk("left")
  check(said(r,"596/13"),"how is it doing?")
  check(r:continue(),"Continue with the Machop")
end

-- Whitney visits the sixth floor from 12 to 16 once the game is finished.
do
  local r=start()
  hour=12
  r:go(196,5,8)
  check(not r:shown(3),"not before the Hall of Fame")
  hour=10
end

-- Buena in the Radio Tower: a card, one try a day, and prizes for points.
do
  local WORD,POINTS,CARDS,CARD=0x4033,0x413A,0x4115,472
  local r=start(function(p) p.flags["439"],p.flags["440"]=true,true;p.vars[tostring(0x4077)]=6 end)
  local pick
  r.choose=function(_,list)
    check(#list.items==3,"three words")
    r.words={}
    for i,v in ipairs(list.items) do r.words[i]=v.text end
    return pick
  end
  local function visit() forget(r);r:go(STUDIO,23,11,"right") end
  visit()
  eq(r:count(CARD),1,"a Blue Card")
  eq(r:var(CARDS),1,"the first")
  visit()
  check(said(r,"66/11","66/28"),"listen to the show first")
  for set=0,29 do
    r.p.vars[tostring(WORD)]=set
    r.p.flags[tostring(0xAB6)],r.p.flags[tostring(0xAA3)]=true,nil
    r.p.vars[tostring(POINTS)]=1
    pick=set%3+1
    visit()
    eq(r:var(POINTS),2,"the right word of "..set)
    eq(r.words[pick],r.game.dialogue:message(66,40+set),"as on the radio")
  end
  visit()
  check(said(r,"66/29"),"one try a day")
  local function try(points,at)
    r.p.vars[tostring(POINTS)],r.p.vars[tostring(WORD)]=points,7
    r.p.flags[tostring(0xAA3)]=nil
    pick=at
    visit()
  end
  try(4,1)
  eq(r:var(POINTS),4,"the wrong word")
  check(said(r,"66/23") and r:flag(0xAA3),"used up the day")
  r.no["66/14"]=true
  try(4,2)
  check(said(r,"66/19") and not r:flag(0xAA3),"she can wait")
  r.no={}
  for points,item in pairs({[1]=4,[3]=23,[5]=46,[10]=47,[15]=48,[20]=92,[25]=50}) do
    local had=r:count(item)
    try(points-1,2)
    eq(r:count(item),had+1,"prize for "..points)
    eq(r:var(POINTS),points,"the points stay")
  end
  local had=r:count(45)
  try(29,2)
  eq(r:count(45),had+1,"a PP Max for 30")
  eq(r:var(POINTS),0,"the new card is empty")
  eq(r:var(CARDS),2,"the second")
  check(r.p.contacts["8"],"and her number")
  check(said(r,"66/24","66/27","66/37"),"her words")
  check(r:continue(),"Continue beside Buena")
  -- Save_VarsFlags_UpdateBuenasPasswordSet
  rolls[29]=7
  Buena.newDay(r.p)
  eq(r:var(WORD),8,"never the same word twice")
  Buena.newDay(r.p)
  eq(r:var(WORD),7,"or the one that was rolled")
  rolls[29]=29;Buena.newDay(r.p);Buena.newDay(r.p)
  eq(r:var(WORD),0,"round to the first")
end

-- What the rest of the game does for the store.
do
  local r=start()
  local drawn
  r.menu=function(run,m) drawn=m.game==run.game;m.onClose() end
  forget(r)
  r:walk(191,12,9)
  r:go(195,21,7,"right")
  check(drawn,"the shop knows the screens it has")
  check(said(r,"435/1"),"Please come again!")
  r.p.flags[tostring(0x170)]=true;forget(r)
  r:talk("right")
  check(said(r,"435/3") and not r.messages["435/1"],"some shops have other words")
  local columns={}
  r.choose=function(_,list) for _,v in ipairs(list.items) do columns[#columns+1]=v.column or false end end
  r:go(196,12,4,"up")
  eq(#columns,4,"the machine's menu")
  for i,price in ipairs({"200","300","350"}) do
    eq(columns[i] and columns[i].x,80,"prices stand in line")
    check(columns[i].text:match("%d+")==price and not columns[i].head:find("%d"),"price "..price)
  end
  check(not columns[4],"NO THANKS has none")
  -- The word changes with the date, as the daily flags do.
  rolls[29]=12
  r.p.vars[tostring(0x4033)],r.p.day,r.p.flags[tostring(0xAA3)]=3,"20261227",true
  r:go(191,12,10)
  eq(r:var(0x4033),12,"a new word")
  check(not r:flag(0xAA3),"and another try")
  rolls[29]=20
  r:go(192,12,9)
  eq(r:var(0x4033),12,"for the whole day")
end
T.finish()
