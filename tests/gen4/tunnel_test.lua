-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/tunnel_test.lua
-- The tunnel under Goldenrod City with the real maps, scripts and messages: the
-- Fashion Case, the shops of B1F, and during the takeover the way from the
-- Basement Key to the Director. Battles return the result the test asks for.
-- The maps are opened for this test even while their region file is shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Goldenrod Tunnel")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="takeover" or Maps.region[id]=="deptstore" then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Evolution=require("src.core.game4.Evolution")
local Index=require("src.core.game4.field.ops.Index")
local Identity=require("src.core.game4.Identity")
local Mart=require("src.core.game4.Mart")
local Movement=require("src.core.game4.field.Movement")
local Roster=require("src.core.game4.battle.Roster")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

-- The costume belongs to the Radio Tower. Here it is only a mark.
Index.ops[620]=Index.ops[620] or {"RocketCostumeFlagAction","b",run=function() end}

local CITY,HALL,SHOPS,GATES,WAREHOUSE,STORE,LIFT=76,118,199,201,202,200,441
local TAKEOVER,CASE,KIMONO,RIVAL=0x4077,0x40F8,0x40E7,0x40A0
local PURPLE,HAIRCUT,SWITCH=0x9B,0xAA0,2288
local BASEMENT_KEY,CARD_KEY,FASHION_CASE

local date,today,hour=os.date,{wday=3,day=20270105},12
os.date=function(format,time)
  if time then return date(format,time) end
  if format=="%Y%m%d" then return tostring(today.day) end
  if format=="*t" then
    local now=date(format)
    now.wday,now.hour=today.wday,hour
    return now
  end
  return date(format)
end
-- What the dice show next, as many of them as are listed, and then the middle.
local random,dice=math.random,{}
local function roll(a,b)
  local low,high=b and a or 1,b or a
  local n=table.remove(dice,1)
  return n and math.max(low,math.min(high,n)) or math.floor((low+high)/2)
end
local function rolling(list,run)
  dice=list
  math.random=roll
  run()
  math.random=random
  local left=#dice
  dice={}
  return left
end

local function start(sprite,starter,change)
  local p=goldenrod(sprite,starter)
  p.map,p.x,p.z,p.dir=CITY,348,324,"up"
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id),(text:gsub("%s"," "))) end
    s.question=b.."/"..i
    s.said[#s.said+1]=s.question
  end})
  r.said={}
  r.no={}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  return r
end
local function forget(r) r.messages,r.said,r.sounds={},{},{} end
local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end
-- What has been moved for good looks north after Continue, as on every visit:
-- the entry script puts it there. After the first time nothing may change.
local function settled(r,name)
  local say=print
  print=function() end
  r:continue()
  print=say
  saved(r,name)
end
local function set(r,var,value) r.p.vars[tostring(var)]=value end
-- Somebody inside, past the friend with the Fashion Case.
local function inside(map,x,z,dir,change,sprite,starter)
  return start(sprite or 0,starter or 155,function(p)
    p.vars[tostring(CASE)]=1
    p.map,p.x,p.z,p.dir=map,x,z,dir
    if change then change(p) end
  end)
end
local function taken(p) p.vars[tostring(TAKEOVER)]=4;p.vars[tostring(0x409F)]=1 end

for id=420,536 do
  local name=require("src.core.game4.Inventory").name(cart,id)
  if name=="Basement Key" then BASEMENT_KEY=id elseif name=="Card Key" then CARD_KEY=id
  elseif name=="Fashion Case" then FASHION_CASE=id end
end

local function sum(list,first,last)
  local n=0
  for id=first,last do n=n+(list[tostring(id)] or 0) end
  return n
end

-- 1. The friend comes after the player on the first visit, from both stairs of
-- the city and, for someone who came up from B2F, from the stairs there.
for i,way in ipairs({{CITY,347,335,0,155},{CITY,347,375,97,152},{GATES,27,4,0,158}}) do
  local r=start(way[4],way[5],function(p) p.map,p.x,p.z=way[1],way[2],way[3] end)
  local friend=way[4]==0 and 0 or 3
  r:press(way[1]==CITY and "up" or "right")
  eq(r.p.map,HALL,"in the tunnel "..i)
  eq(r:var(CASE),1,"the friend is quicker "..i)
  check(r:flag(0x14C) and r:flag(712) and not r:shown(2) and not r:shown(3),"and leaves again "..i)
  check(r.messages["116/"..(6+friend)] and r.messages["116/"..(7+friend)] and r.messages["116/"..(8+friend)],
    "with their own words "..i)
  eq(r:count(FASHION_CASE),1,"the Fashion Case "..i)
  eq(sum(r.p.accessories,0,5),5,"five pieces of fluff "..i)
  eq(sum(r.p.accessories,18,23),5,"five feathers and beards "..i)
  eq(sum(r.p.accessories,0,99),10,"and nothing else "..i)
  local b=r.p.fashion.backdrops
  check(#b==3 and b[1]==0 and b[2]>=1 and b[2]<=8 and b[3]>=1 and b[3]<=8 and b[2]~=b[3],"three backdrops "..i)
  saved(r,"the Fashion Case "..i)
  forget(r)
  local x,z=r.p.x,r.p.z
  for _,dir in ipairs({"up","down","left","right"}) do if r:press(dir) then break end end
  check(not r.said[1],"only once "..i)
end

-- When the takeover begins first, he has other worries until it is over.
do
  local r=start(0,155,function(p) p.map,p.x,p.z=CITY,347,335;p.vars[tostring(CASE)]=2 end)
  r:press("up")
  check(r.p.map==HALL and not r.said[1] and not r:shown(2) and not r:shown(3) and r:count(FASHION_CASE)==0,
    "nobody follows during the takeover")
end

-- 2. Who is on B1F: a stall or two by the day of the week, and the old man with
-- his bargains on Mondays from 4 to 9.
do
  local r=inside(SHOPS,5,8,"up")
  -- 1 and 2 are the older and the younger Haircut Brother, 3 sells herbs.
  local days={{2,3},{},{1},{2},{1},{2},{1,3}}
  for wday=1,7 do
    today.wday=wday
    r:go(SHOPS,5,8)
    local open={}
    for id=1,3 do if r:shown(id) then open[#open+1]=id end end
    T.same(open,days[wday],"stalls on day "..wday)
    check(r:shown(4) and r:shown(9) and r:shown(10) and r:shown(11) and r:shown(13) and not r:shown(8) and not r:shown(12),
      "the shops and the trainers are there on day "..wday)
  end
  today.wday=2
  for h,open in pairs({[0]=false,[3]=false,[4]=true,[9]=true,[10]=false,[23]=false}) do
    hour=h
    r:go(SHOPS,5,8)
    eq(r:shown(0),open,"bargains at "..h)
  end
  hour,today.wday=12,3
end

-- 3. The Haircut Brothers. Both make a Pokémon friendlier and more beautiful.
local function pick(r,i) r.menu=function(_,menu) menu.cursor=i;menu:keypressed("z") end end
local function brother(older,change)
  today.wday=older and 3 or 4
  return inside(SHOPS,8,older and 21 or 22,"right",change)
end
local FEEBAS,SOOTHE_BELL,LUXURY_BALL=349,218,11
for _,case in ipairs({
  -- who, roll, friendship, beauty, sheen, words
  {true,1,1,16,11,24},{true,10,1,16,11,24},{true,11,5,16,11,25},{true,40,5,16,11,25},{true,41,10,16,11,26},{true,100,10,16,11,26},
  {false,1,10,24,18,26},{false,10,10,24,18,26},{false,11,5,16,11,25},{false,40,5,16,11,25},{false,41,1,16,11,24},{false,100,1,16,11,24},
}) do
  local older,number,points,beauty,sheen,words=unpack(case)
  local r=brother(older)
  local mon=r.p.party[1]
  mon.friendship,r.p.money=100,1000
  pick(r,1)
  -- Random gives 0 to 99, one less than the roll here.
  rolling({number-1},function() r:talk("right") end)
  local name=(older and "the older" or "the younger").." brother, "..number
  eq(mon.friendship-100,points,name..": friendship")
  eq(mon.beauty,beauty,name..": beauty")
  eq(mon.sheen,sheen,name..": sheen")
  eq(r.p.money,older and 500 or 700,name..": money")
  check(r.messages["117/"..words] and r:flag(HAIRCUT),name)
end
do
  -- The order of what is said, and once a day for the two of them.
  local r=brother(true)
  pick(r,1)
  rolling({99},function() r:talk("right") end)
  eq(table.concat(r.said," "),"117/10 117/11 117/12 117/13 117/26","the haircut")
  saved(r,"a haircut")
  forget(r)
  r:talk("right")
  eq(table.concat(r.said," "),"117/16","one haircut a day")
  today.wday,today.day=4,today.day+1
  r:go(SHOPS,8,22)
  forget(r)
  pick(r,1)
  r:talk("right")
  eq(r.said[1],"117/17","but another one tomorrow")
  -- Saying no, turning back, an Egg and no money.
  for _,older in ipairs({true,false}) do
    local first=older and 10 or 17
    r=brother(older)
    r.no={["117/"..first]=true}
    r:talk("right")
    eq(table.concat(r.said," "),("117/%d 117/%d"):format(first,first+4),"no haircut")
    r.no={};forget(r)
    r.menu=function(_,menu) menu:keypressed("x") end
    r:talk("right")
    eq(table.concat(r.said," "),("117/%d 117/%d 117/%d"):format(first,first+1,first+4),"no Pokémon")
    r.p.party[2]={species=175,level=1,egg=true,moves={45},eggCycles=5}
    Identity.prepare(cart,r.p.party[2])
    forget(r);pick(r,2)
    r:talk("right")
    eq(r.said[#r.said],"117/"..first+4,"nor an Egg")
    r.p.money=older and 499 or 299
    forget(r)
    r:talk("right")
    eq(table.concat(r.said," "),("117/%d 117/%d"):format(first,first+5),"nor without money")
    check(r.p.money>=299 and not r:flag(HAIRCUT) and not r.p.party[1].beauty,"nothing has happened")
  end
end
do
  -- What a Pokémon carries and where it comes from count as well.
  local r=brother(true)
  local mon=r.p.party[1]
  local ops=Index.ops
  local function friendly(points,change)
    mon.friendship,mon.item,mon.ball,mon.eggLocation=100,nil,4,nil
    if change then change() end
    ops[383].run({p=r.p,cart=cart,get=function(_,v) return v end},points,0)
    return mon.friendship-100
  end
  eq(friendly(5),5,"friendship")
  eq(friendly(5,function() mon.ball=LUXURY_BALL end),6,"a Luxury Ball")
  eq(friendly(5,function() mon.eggLocation=Maps[SHOPS].section end),6,"an Egg from this place")
  eq(friendly(5,function() mon.item=SOOTHE_BELL end),7,"a Soothe Bell")
  eq(friendly(10,function() mon.item,mon.ball,mon.eggLocation=SOOTHE_BELL,LUXURY_BALL,Maps[SHOPS].section end),18,"all of them")
  mon.friendship=250
  ops[383].run({p=r.p,cart=cart,get=function(_,v) return v end},10,0)
  eq(mon.friendship,255,"255 is the most")
  -- Beauty stops with the coat's shine: 24 haircuts of the older brother.
  mon.beauty,mon.sheen=nil,nil
  local s={p=r.p,cart=cart,get=function(_,v) return v end}
  for _=1,40 do ops[828].run(s,0,1,16);ops[828].run(s,0,5,11) end
  check(mon.beauty==255 and mon.sheen==255,"a coat can't shine more")
  mon.beauty,mon.cool=100,nil
  ops[828].run(s,0,1,16);ops[828].run(s,0,0,16);ops[828].run(s,0,6,16)
  check(mon.beauty==100 and not mon.cool,"and nothing works on it any more")
  -- Feebas.
  local feebas={species=FEEBAS,level=20,moves={33}}
  Identity.prepare(cart,feebas)
  r.p.party[2]=feebas
  Roster.prepare(cart,r.p)
  local function cut() ops[828].run(s,1,1,16);ops[828].run(s,1,5,11) end
  for _=1,10 do cut() end
  check(not Evolution.target(cart,r.p,feebas),"Feebas isn't beautiful enough")
  cut()
  eq(Evolution.target(cart,r.p,feebas),350,"Feebas turns into Milotic")
end

-- 4. The other shops of B1F.
do
  -- Herbs.
  today.wday=1
  local r=inside(SHOPS,8,28,"right")
  local stock
  r.menu=function(_,menu) stock=Mart.stock(r.p,menu.clerk);menu.onClose() end
  r:talk("right")
  eq(table.concat(stock," "),"36 34 35 37","herbal medicine")
  check(r.messages["117/0"] and not r:flag(0x170),"from the old woman")
  -- Bargains: one of each, all in one visit, and then the shop is closed.
  today.wday,hour=2,6
  r=inside(SHOPS,8,17,"right",function(p) p.money=20000 end)
  local order={0,0,1,2,3,4,7}
  r.choose=function(_,list)
    local value=table.remove(order,1)
    for i,item in ipairs(list.items) do if item.value==value then return i end end
  end
  r:talk("right")
  eq(20000-r.p.money,4500+650+3500+900+4600,"the bargains")
  for id=88,92 do eq(r:count(id),1,"item "..id) end
  check(r.messages["117/5"] and r.messages["117/9"],"one of each")
  forget(r)
  r:talk("right")
  eq(table.concat(r.said," "),"117/8","closed for today")
  r=inside(SHOPS,8,17,"right",function(p) p.money=100 end)
  order={3,7}
  r.choose=function(_,list)
    local value=table.remove(order,1)
    for i,item in ipairs(list.items) do if item.value==value then return i end end
  end
  r:talk("right")
  check(r.messages["117/6"] and r.p.money==100 and r:count(90)==0,"not without money")
  today.wday,hour=3,12
end
do
  -- The Dress-Up Shop. The screen itself has dress_up_test.lua.
  local DressUp=require("src.core.game4.DressUp")
  local EasyChat=require("src.core.game4.mail.EasyChat")
  local real,pick1,shown,kept=DressUp.open,EasyChat.pick,{},false
  EasyChat.pick=function(_,_,_,done) done({25}) end
  DressUp.open=function(game,record,explains,done)
    shown[#shown+1]={record.species,explains}
    if kept then require("src.core.game4.Profile").get(game.player,"fashion").pictures["1"]={species=record.species} end
    done(kept)
  end
  local r=inside(SHOPS,20,7,"right")
  local nothing="117/39 117/41 117/44 117/42 117/43 117/48"
  for i,want in ipairs({nothing,nothing,"117/39 117/41 117/44 117/42 117/43 117/45 117/46 117/52"}) do
    pick(r,1)
    forget(r)
    kept=i==3
    r:talk("right")
    eq(table.concat(r.said," "),want,"visit "..i)
    check(r:flag(0x8C),"she has explained it")
    eq(tostring(shown[i][2]),tostring(i==1),"the screen explains itself once")
  end
  DressUp.open,EasyChat.pick=real,pick1
  eq(r.p.fashion.pictures["1"].word,25,"the word is its title")
  r.no={["117/49"]=true}
  forget(r)
  r:talk("right")
  eq(table.concat(r.said," "),"117/49 117/40","it would take the place of the picture")
  saved(r,"a picture on the wall")
  r=inside(SHOPS,20,7,"right")
  r.no={["117/39"]=true}
  forget(r)
  r:talk("right")
  eq(table.concat(r.said," "),"117/39 117/40","no dressing up")
  saved(r,"the Dress-Up Shop")
  -- Every frame is empty.
  r:walk(SHOPS,20,5)
  r:press("up")
  check(r:at(SHOPS,2,57) or r.p.map==SHOPS and r.p.z>=50,"into the gallery")
  for _,at in ipairs({{2,50},{5,50},{7,50},{9,50},{11,50},{13,50},{5,56},{7,56},{9,56},{11,56},{13,56}}) do
    forget(r)
    r:walk(SHOPS,at[1],at[2],"up")
    eq(table.concat(r.said," "),"117/53","an empty frame at "..at[1]..","..at[2])
  end
end
do
  -- The drawing: 100 for an accessory, now and then a backdrop as well.
  local r=inside(SHOPS,2,51,"left",function(p) p.money=1000 end)
  local gifts={cart:table("seal.gifts"):byte(1,39)}
  -- RandomChance 5 loses on 0 to 5, RandomChance 95 ends it on 0 to 95.
  rolling({6,1,95},function() r:talk("left") end)
  eq(table.concat(r.said," "),"117/57 117/61 40/25 40/32 117/59","an accessory")
  check(r.p.money==900 and r.p.accessories[tostring(gifts[1])]==1,"for 100")
  forget(r)
  rolling({6,2,96,3},function() r:talk("left") end)
  eq(table.concat(r.said," "),"117/57 117/61 40/25 40/32 117/62 40/25 40/32 117/59","and a backdrop")
  T.same(r.p.fashion.backdrops,{2},"one that was missing")
  forget(r)
  rolling({6,2,96,3},function() r:talk("left") end)
  T.same(r.p.fashion.backdrops,{2,3},"never one twice")
  forget(r)
  local held=r.p.accessories[tostring(gifts[1])]
  rolling({5},function() r:talk("left") end)
  eq(table.concat(r.said," "),"117/57 117/64 117/59","nothing")
  check(r.p.money==600 and r.p.accessories[tostring(gifts[1])]==held,"still 100")
  -- One that there is no room for is a loss, but the backdrop can still come.
  local most=gifts[39]<61 and 9 or 1
  r.p.accessories[tostring(gifts[39])]=most
  forget(r)
  rolling({6,39,95},function() r:talk("left") end)
  eq(table.concat(r.said," "),"117/57 117/64 117/59","no room")
  eq(r.p.accessories[tostring(gifts[39])],most,"it stays")
  r.no={["117/57"]=true}
  forget(r)
  r:talk("left")
  check(r.said[2]=="117/59" and r.p.money==500,"no, thanks")
  r.no={}
  r.p.money=99
  forget(r)
  r:talk("left")
  eq(table.concat(r.said," "),"117/57 117/60","99 are not enough")
  -- With everything there is, he has nothing left to give.
  for _,id in ipairs(gifts) do r.p.accessories[tostring(id)]=id<61 and 9 or 1 end
  for id=0,13 do Index.ops[406].run({p=r.p,get=function(_,v) return v end},id) end
  eq(#r.p.fashion.backdrops,14,"fourteen backdrops")
  forget(r)
  r:talk("left")
  eq(table.concat(r.said," "),"117/58","nothing left")
  saved(r,"a full Fashion Case")
end
do
  -- The photo studio puts the costume on and off again.
  local r=inside(SHOPS,20,8,"right")
  r:talk("right")
  check(r.messages["117/31"] and r.messages["117/32"] and r:at(SHOPS,20,8),"a photo")
  eq(r.p.sprite,0,"back in the own clothes")
  saved(r,"a photo")
end

-- 5. The takeover. A Rocket on B1F hands out uniforms, wherever the player
-- comes past him.
for z=7,13 do
  local r=inside(SHOPS,14,z,"right",function(p) p.vars[tostring(TAKEOVER)]=2 end)
  if not r.w:canStand(SHOPS,14,z) or not r.w:canStand(SHOPS,15,z) then
    -- Tiles behind the wall have the scene too, but nobody gets there.
    check(z>11,"the way past him is open")
  else
    check(r:shown(8) and not r:shown(4) and not r:shown(9),"only the Rocket is there")
    r:press("right")
    check(r:var(TAKEOVER)==3 and r:at(SHOPS,15,6) and r.p.dir=="right","a uniform, met at "..z)
    local o=r.w:object(SHOPS,8)
    check(o.x==16 and o.z==6 and o.dir=="left","he stands beside the player")
    eq(table.concat(r.said," "),"117/36 117/37","what he says")
    saved(r,"in uniform")
  end
end

-- 6. The locked door. After Petrel the Basement Key opens it for good.
do
  local r=inside(SHOPS,23,31,"up",taken)
  r:talk("up")
  eq(table.concat(r.said," "),"117/27","no entry")
  r:walk(SHOPS,25,31)
  forget(r)
  r:talk("up")
  eq(table.concat(r.said," "),"117/27","the door is locked")
  check(not r:press("up") and not r:reaches(HALL,25,9),"and stays shut")
  r.p.inventory[tostring(BASEMENT_KEY)]=1
  forget(r)
  r:talk("up")
  eq(table.concat(r.said," "),"117/28","the Basement Key")
  check(r:flag(448) and r.w:object(SHOPS,11).x==27,"the door slides away")
  r:press("up")
  check(r:at(HALL,25,9),"the way down is open")
  saved(r,"behind the door")
  r:walk(SHOPS,24,31)
  check(not r:shown(11) and r:reaches(HALL,25,9),"it stays open")
end

-- 7. The Kimono Girl who ran into the Rockets.
for _,z in ipairs({31,32}) do
  local r=inside(SHOPS,15,z,"right",function(p)
    taken(p)
    p.vars[tostring(KIMONO)]=2
    p.flags["567"]=false
  end)
  check(r:shown(12),"she waits by the wall")
  r:press("right")
  eq(table.concat(r.said," "),"117/55 117/56","the Kimono Girl")
  check(r:var(KIMONO)==3 and r:flag(567) and not r:shown(12) and r:at(SHOPS,16,z),"goes on her way, met at "..z)
  saved(r,"the Kimono Girl")
end

-- 8. The rival on B2F.
local rivals={[152]=289,[155]=271,[158]=288}
for starter,trainer in pairs(rivals) do
  for _,x in ipairs({20,19}) do
    local r=inside(GATES,x==20 and 20 or 19,x==20 and 5 or 4,x==20 and "left" or "down",taken,starter==152 and 97 or 0,starter)
    r:press(x==20 and "left" or "down")
    eq(r.battles[trainer],1,"the rival against "..starter)
    eq(table.concat(r.said," "),"119/0 119/1","what he says")
    check(r:var(RIVAL)==1 and r:at(GATES,20,5) and not r:shown(28),"and leaves by the stairs")
    saved(r,"after the rival")
    r:walk(GATES,18,5);r:walk(GATES,21,5)
    eq(r.battles[trainer],1,"once")
  end
  local r=inside(GATES,20,5,"left",taken,0,starter)
  r.lose[trainer]=true
  r:press("left")
  check(r.blackouts==1 and r:var(RIVAL)==0 and r.p.map~=GATES,"a loss is a blackout")
  r.lose={}
  r:go(GATES,20,5)
  r:press("left")
  check(r:var(RIVAL)==1,"and he can be fought again")
end

-- 9. The ten gates. Each switch turns those round the rooms of its colour.
local gates={[0]={{2,8},{3,8},{4,8}},{{14,8},{15,8},{16,8}},{{6,10}},{{12,10}},{{2,14},{3,14},{4,14}},
  {{8,14},{9,14},{10,14}},{{14,14},{15,14},{16,14}},{{6,16}},{{12,16}},{{18,16}}}
local purple={{20,14},{21,14},{22,14}}
local switches={red={10,{1,3,5,6,7,8}},green={9,{0,2,4,6,8,9}},blue={8,{2,3,4,5,7}}}
local function through(r,tiles)
  local free=0
  for _,at in ipairs(tiles) do if r.w:canStand(GATES,at[1],at[2]) then free=free+1 end end
  assert(free==0 or free==#tiles,"a gate that is half open")
  return free>0
end
local function press(r,colour)
  r.sounds={}
  r:walk(GATES,switches[colour][1],9,"up")
end
local function atRival(p) taken(p);p.vars[tostring(RIVAL)]=1 end
local function beaten(p)
  atRival(p)
  for _,id in ipairs({193,228,195,199,283,14,196,197,227}) do p.trainers[tostring(id)]=true end
end
-- Every tile the player can come to from here without touching a switch.
local steps={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local function floor(r,x,z)
  local seen,queue={[x..","..z]=true},{{x,z}}
  local n=1
  while queue[n] do
    for _,d in pairs(steps) do
      local a,b=queue[n][1]+d[1],queue[n][2]+d[2]
      if not seen[a..","..b] and r.w:canStand(r.p.map,a,b) then
        seen[a..","..b]=true
        queue[#queue+1]={a,b}
      end
    end
    n=n+1
  end
  return seen
end
do
  local r=inside(GATES,19,5,"left",beaten)
  local open={[0]=true,true,false,true,true,true,true,true,true,false}
  local function compare(what)
    for i=0,9 do
      eq(through(r,gates[i]),open[i],"gate "..i.." "..what)
      eq(r:var(0x4000+i)==0,open[i],"its variable "..what)
    end
    check(not through(r,purple),"the purple gate is shut "..what)
    for id=29,34 do check(not r:shown(id),"nobody sees what blocks the way") end
  end
  compare("at first")
  check(r:reaches(GATES,9,9),"the switches can be reached from the stairs")
  -- Every order of the three, with the way out and the way back after each.
  local pressed,out,back={red=0,green=0,blue=0},{},{}
  for n,colour in ipairs({"red","green","red","blue","red","green","red","blue","blue","green","red"}) do
    press(r,colour)
    pressed[colour]=1-pressed[colour]
    for _,i in ipairs(switches[colour][2]) do open[i]=not open[i] end
    compare("after press "..n..", "..colour)
    check(r:at(GATES,switches[colour][1],9) and r.sounds[SWITCH],"the player stays, and hears it")
    local now=pressed.red..pressed.green..pressed.blue
    local ways=floor(r,9,9)
    if ways["21,16"] then out[now]=true end
    if ways["20,5"] then back[now]=true end
    if n==5 then saved(r,"in the middle of it");compare("after Continue") end
    if n==6 then r.ev:resume();compare("after a battle") end
  end
  T.same(out,{["111"]=true},"only all three together lead on")
  T.same(back,{["000"]=true,["010"]=true},"and without the red switch the stairs can be reached")

  -- The purple switch opens a short way, for good.
  r:walk(GATES,21,16)
  saved(r,"behind the last gate")
  r:walk(GATES,23,15,"up")
  check(r:flag(PURPLE) and through(r,purple) and r.w:object(GATES,26).x==18 and r.w:object(GATES,27).x==24,"the purple switch")
  check(floor(r,23,15)["20,5"],"leads straight to the stairs")
  settled(r,"the purple gate")
  forget(r)
  r:talk("up")
  check(through(r,purple) and not r.sounds[SWITCH],"it does nothing the second time")
  r:walk(GATES,20,5)
  r:walk(HALL,26,3)
  r:walk(GATES,26,4) -- where the gates are is only known on this floor
  r:walk(GATES,23,15)
  check(through(r,purple) and r:flag(PURPLE),"it is still open on the next visit")
  for i=0,9 do eq(through(r,gates[i]),i~=2 and i~=9,"the others are as they were at first") end
  saved(r,"the second visit")
end
do
  -- Someone who went into the warehouse without the purple switch comes back
  -- to gates that are shut again, and still finds a way out.
  local r=inside(WAREHOUSE,3,17,"down",beaten)
  r:walk(GATES,26,15)
  local ways=floor(r,26,15)
  check(not ways["9,9"] and not ways["20,5"] and ways["23,15"],"only the purple switch is left")
  r:walk(GATES,23,15,"up")
  check(r:walk(HALL,26,3),"and it is enough")
end

-- 10. The warehouse: the Director behind the Rockets, with the Card Key.
do
  local r=inside(WAREHOUSE,4,17,"down",atRival)
  r:walk(WAREHOUSE,20,14,"up")
  eq(r:count(CARD_KEY),1,"the Card Key")
  check(r.messages["120/0"] and r.messages["120/2"] and r.messages["120/3"] and r:flag(449),"from the Director")
  saved(r,"the Card Key")
  forget(r)
  r:talk("up")
  check(not r.messages["120/0"] and r.messages["120/3"] and r:count(CARD_KEY)==1,"only one")
  for id=0,2 do check(r:shown(id),"a Rocket on guard "..id) end
  for _,item in ipairs({{21,14,"down",409},{28,22,"down",39},{6,6,"down",2}}) do
    local before=r:count(item[4])
    r:walk(WAREHOUSE,item[1],item[2],item[3])
    eq(r:count(item[4]),before+1,"the ball at "..item[1]..","..item[2])
  end
  -- After the takeover everybody has gone.
  set(r,TAKEOVER,5)
  r:walk(STORE,25,4)
  r:walk(WAREHOUSE,28,5)
  for id=0,3 do check(not r:shown(id),"nobody is left "..id) end
end

-- 11. The basement of the Department Store: three containers that Machoke push.
local crates={
  {flag=0x96,people={1,7,9,10,11},by={0,2}},
  {flag=0x97,people={2,6,12,13,14},by={-2,0}},
  {flag=0x98,people={3,5,15,16,17},by={2,0}},
}
local function places(r,ids)
  local out={}
  for i,id in ipairs(ids) do local o=r.w:object(STORE,id);out[i]={o.x,o.z} end
  return out
end
local function ask(r,n)
  if n==1 then return r:walk(STORE,17,15,"up") end
  -- He walks up and down between two of them, and the one he looks at moves.
  local o=r.w:object(STORE,4)
  o.z,o.dir=n==2 and 15 or 16,n==2 and "up" or "down"
  return r:walk(STORE,6,o.z,"left")
end
for _,order in ipairs({{1,2,3},{3,2,1},{2,1,3}}) do
  local r=inside(STORE,25,4,"down",beaten)
  check(not r:reaches(STORE,25,9) and r.w:canStand(WAREHOUSE,27,4),"a shutter, until the Director is safe")
  r.p.flags["449"]=true
  r:go(STORE,25,4)
  local first={}
  for n,crate in ipairs(crates) do
    first[n]=places(r,crate.people)
    for i=3,5 do check(not r:shown(crate.people[i]),"nobody sees the rest of a container") end
  end
  for done,n in ipairs(order) do
    local crate=crates[n]
    forget(r)
    ask(r,n)
    check(r.messages["118/0"] and r:flag(crate.flag),"container "..n)
    local want={}
    for i,at in ipairs(first[n]) do want[i]={at[1]+crate.by[1],at[2]+crate.by[2]} end
    T.same(places(r,crate.people),want,"is moved")
    settled(r,"container "..n)
    T.same(places(r,crate.people),want,"and stays there")
    forget(r)
    ask(r,n)
    check(r.messages["118/1"] and not r.messages["118/0"],"nothing more to move here")
    if done==2 then
      r:walk(WAREHOUSE,27,4)
      r:walk(STORE,25,4)
      T.same(places(r,crate.people),want,"also on the next visit")
    end
    for _,at in ipairs({{18,7},{25,4}}) do check(r:reaches(STORE,at[1],at[2]),"nobody is shut in") end
  end
  for _,item in ipairs({{26,3,"right"},{12,3,"down"},{16,23,"right"},{23,22,"right"}}) do
    check(r:walk(STORE,item[1],item[2],item[3]),"a ball")
  end
  for _,id in ipairs({1091,1090,1092,1093}) do check(r:flag(id),"is picked up "..id) end
  -- The lift is the other way out.
  r:walk(LIFT,3,5)
  check(r.p.dynamicWarp.map==STORE,"the lift knows where it is")
end

T.finish()
