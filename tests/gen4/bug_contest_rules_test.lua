-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/bug_contest_rules_test.lua
-- The rules of the Bug-Catching Contest on their own: who takes part, what
-- lives in the Park, the points, the places and the prizes, the clock, and the
-- screen that compares two Pokémon.
local T=require("tests.harness").suite("HeartGold Bug-Catching Contest rules")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Contest=require("tests.gen4.support.contest_run")
local BugContest=require("src.core.game4.field.BugContest")
local Maps=require("src.core.game4.Maps")
local Phone=require("src.core.game4.field.Phone")
local Profile=require("src.core.game4.Profile")
local Swap=require("src.core.game4.BugContestSwap")
local Wild=require("src.core.game4.battle.Wild")
local World=require("src.core.game4.World")
local check,eq,same=T.check,T.eq,T.same

if not Contest.wired then print("Nothing calls the Contest yet");T.finish();return end

local function rolls(...)
  local list,i={...},0
  return function(n)
    i=i+1
    local v=assert(list[i],"unexpected roll of "..n)
    assert(v>=1 and v<=n,"roll "..v.." of "..n)
    return v
  end
end
local seed=4242
local function random(low,high)
  seed=(seed*16807)%2147483647
  if not high then low,high=1,low end
  return low+seed%(high-low+1)
end

-- ------- what lives there

local function inPark(day,national) return {contest={day=day,national=national or false},flags={["2454"]=true}} end
local today=inPark(2)
do
  local list=BugContest.encounters(cart,today.contest)
  local kinds={}
  for i,bug in ipairs(list) do kinds[i]=bug.species.." "..bug.low.."-"..bug.high.." "..bug.rate end
  same(kinds,{"10 7-18 80","13 7-18 60","11 9-18 50","14 9-18 40","12 12-15 30","15 12-15 20","48 10-16 15",
    "46 10-17 10","123 13-14 5","127 13-14 0"},"the Park without the National Pokédex")
  for _,day in ipairs({2,4,6}) do
    eq(BugContest.encounters(cart,{day=day,national=false})[1].species,10,"which is the same on day "..day)
  end
  local seen={}
  for _,day in ipairs({2,4,6}) do
    local names={}
    for i,bug in ipairs(BugContest.encounters(cart,{day=day,national=true})) do
      names[i]=bug.species
      check(bug.low<=bug.high and bug.high<100 and bug.score<=100,"a possible "..bug.species)
    end
    seen[table.concat(names," ")]=true
  end
  local count=0
  for _ in pairs(seen) do count=count+1 end
  eq(count,3,"with it each day has its own")
end
for _,row in ipairs({{100,10},{81,10},{80,13},{61,13},{60,11},{51,11},{41,14},{40,12},{31,12},{21,15},{20,48},{16,48},
    {15,46},{11,46},{10,123},{6,123},{5,127},{1,127}}) do
  eq((BugContest.wild(cart,today,rolls(row[1],1),{})),row[2],"roll "..(row[1]-1))
end
same({BugContest.wild(cart,today,rolls(100,1),{})},{10,7},"the lowest level")
same({BugContest.wild(cart,today,rolls(100,12),{})},{10,18},"the highest")
eq(BugContest.wild(cart,today,rolls(100,1),{repel=8}),nil,"Repel keeps weaker ones away")
eq((BugContest.wild(cart,today,rolls(100,2),{repel=8})),10,"and no others")

-- The Park's own table still says whether anything comes at all.
do
  local table=Wild.table(cart,Maps.all[487].land)
  local rate=table.u8(0)
  local lead={ability=0,level=5}
  check(rate>0,"there is grass to look in")
  eq((Wild.roll(cart,table,rolls(1,1,100,1),12,{lead=lead,contest=today})),10,"a step finds a Caterpie")
  eq(Wild.roll(cart,table,rolls(1,math.min(100,rate+1)),12,{lead=lead,contest=today}),nil,"but not every one")
  eq((Wild.roll(cart,table,rolls(1,1,100,1),12,{lead={ability=51,level=50},contest=today})),10,"Keen Eye makes no difference")
end

-- One roll in six or so has a perfect IV. Four are made for one.
do
  local best=0
  for _=1,3000 do
    local id=BugContest.identity(cart,10,random)
    for i=1,6 do if id.ivs[i]==31 then best=best+1;break end end
  end
  local chance=1-(31/32)^24
  check(math.abs(best/3000-chance)<0.04,("a perfect IV in %d of 3000"):format(best))
end

-- ------- the others

local function game(day,national,count)
  local p={name="Ethan",party={},box={},flags={["2451"]=true},vars={},map=102,nationalDex=national or nil,seen={},caught={}}
  for i=1,count or 1 do p.party[i]={species=i,level=5,hp=i==1 and 0 or 10,maxHp=10,pp={},moves={33}} end
  if (count or 1)==1 then p.party[1].hp=10 end
  return {player=p,cart=cart,audio={}}
end
do
  local times={}
  for i=1,400 do
    local day=({2,4,6})[i%3+1]
    local g=game(day,i%2==0)
    BugContest.start(g,day,random)
    local seen={}
    for _,o in ipairs(g.player.contest.opponents) do
      check(not seen[o.id] and o.id>=0 and o.id<=9 and o.species>=1 and o.species<=493 and o.score>0 and o.score<400,
        "contestant "..o.id.." with "..o.species..", "..o.score)
      check(g.player.contest.national or o.species<=251,"no new species without the National Pokédex")
      seen[o.id]=true
      times[o.id]=(times[o.id] or 0)+1
    end
    eq(#g.player.contest.opponents,5,"five others")
  end
  for id=0,9 do check(times[id]>140 and times[id]<260,"contestant "..id.." came "..times[id].." times in 400") end
end

-- ------- points, places, prizes

local p=today
p.contest.caught={species=123,level=14,hp=20,maxHp=40,ivs={31,31,31,31,31,31}}
eq(BugContest.points(cart,p.contest),100+100+100+50,"a perfect Scyther with half of its HP")
p.contest.caught={species=11,level=9,hp=13,maxHp=30,ivs={0,1,2,3,4,5}}
eq(BugContest.points(cart,p.contest),BugContest.encounters(cart,p.contest)[3].score+50+8+43,"every part is rounded down")
p.contest.caught=nil
eq(BugContest.points(cart,p.contest),0,"nothing for nothing")

local function judged(scores,own,national,random)
  local contest={day=2,national=national or false,opponents={}}
  for i=1,5 do contest.opponents[i]={id=i-1,species=10,score=scores[i]} end
  -- Its points are the species', 100 for the level and 100 for the HP.
  if own then contest.caught={species=123,level=14,hp=40,maxHp=40,ivs={0,0,0,0,0,0}} end
  BugContest.judge(cart,{contest=contest},random)
  return contest
end
eq(judged({100,100,100,100,100},true).placement,0,"the best is first")
eq(judged({300,300,300,300,300},true).placement,0,"and wins a draw")
eq(judged({301,300,300,300,300},true).placement,1,"second")
eq(judged({301,300,302,300,300},true).placement,2,"third")
eq(judged({301,304,302,300,300},true).placement,3,"or nothing")
same(judged({301,304,302,290,304},true).ranking,{4,1,2,0,5,3},"of two alike the later one comes first")
eq(judged({1,1,1,1,1}).placement,3,"last without a Pokémon")
eq(judged({301,300,300,300,300},true).prize,229,"an Everstone for the second")
eq(judged({301,300,302,300,300},true).prize,158,"a Sitrus Berry for the third")
eq(judged({301,304,302,300,300},true).prize,295,"a Shed Shell for the rest")
eq(judged({1,1,1,1,1},true).prize,80,"the Sun Stone")
for i=1,10 do
  eq(judged({1,1,1,1,1},true,true,rolls(i)).prize,({80,81,82,83,84,85,107,108,109,110})[i],"stone "..i.." with the National Pokédex")
end

-- ------- the clock and the music

do
  local g=game(2)
  g.player.contest={elapsed=0,opponents={},held={},balls=20}
  local q=g.player
  q.calls,q.contacts=q.calls or {},q.contacts or {}
  Phone.now=function() return Contest.now end
  q.clock=Contest.now-30
  Contest.now=Contest.now+60
  Phone.update(g)
  eq(q.contest.elapsed,0,"the clock waits until Pokémon can be caught")
  q.flags["2454"]=true
  Contest.now=Contest.now+59
  Phone.update(g)
  eq(q.contest.elapsed,0,"no minute yet")
  Contest.now=Contest.now+1
  Phone.update(g)
  eq(q.contest.elapsed,1,"one minute")
  Contest.now=Contest.now+18*60+30
  Phone.update(g)
  eq(q.contest.elapsed,19,"nineteen")
  eq(BugContest.left(q),1,"one is left")
  check(not BugContest.expired(q),"and can be used")
  Contest.now=Contest.now-4000
  Phone.update(g)
  eq(q.contest.elapsed,19,"a clock that goes back changes nothing")
  Contest.now=Contest.now+90000
  Phone.update(g)
  check(BugContest.expired(q) and q.contest.elapsed==20 and BugContest.left(q)==1,"a day later time is up")
  for map,song in pairs({[96]=1091,[102]=1090,[104]=1090}) do
    q.map=map
    eq(BugContest.song(q),song,"music of map "..map)
  end
  q.map=487
  eq(BugContest.song(q),nil,"the Park has its own")
  q.map,q.flags["2451"]=96,nil
  eq(BugContest.song(q),nil,"and afterwards it is quiet")
end

-- ------- the save

do
  local field=Profile.fields.contest
  local function good()
    return {balls=3,elapsed=4,day=2,national=false,slot=2,held={{species=16,level=5,hp=0,pp={},moves={33}}},
      opponents={{id=0,species=10,score=5}}}
  end
  check(field.strict and field.valid(good()),"a Contest can be saved")
  for key,bad in pairs({balls=21,elapsed=-1,day=7,slot=0,held={{species=0}},opponents={{id=10,species=1,score=1}},
      caught={species=999},national=1}) do
    local v=good()
    v[key]=bad
    check(not field.valid(v),"not with a bad "..key)
  end
  local v=good()
  v.held=nil
  check(not field.valid(v),"nor without the Pokémon the officer has")
end

-- ------- the screen

local function screen(kept,speed)
  local sounds,result={},nil
  local g={cart=cart,player={settings={speed or 2,1,0,0}},effect=function(_,id) sounds[#sounds+1]=id end}
  local swap=Contest.blind(cart,Swap.new(g,{species=123,level=14,hp=30,maxHp=40},kept,function(new) result={new} end))
  return swap,sounds,function() return result end
end
local function run(swap,phase)
  for i=1,2000 do
    if swap.phase==phase then return i-1 end
    swap:update(1/30)
  end
  error("never got to "..phase..", still "..swap.phase)
end
local text=require("src.core.game4.Dialogue").new(cart)
local scyther,caterpie=text:message(237,123),text:message(237,10)
do
  local swap,sounds,result=screen(nil)
  eq(run(swap,"print"),6,"six updates out of black")
  eq(#swap.panels,1,"one panel")
  same({swap.panels[1].drawn,swap.text},{72,text:message(29,0,{scyther},true)},"the first one is only shown")
  swap:keypressed("z")
  eq(swap.phase,"print","nothing can be pressed before the end of the text")
  run(swap,"wait")
  swap:keypressed("x")
  eq(swap.phase,"wait","B doesn't close it")
  swap:keypressed("z")
  eq(run(swap,"closed"),6,"six updates into black")
  same({result()[1],sounds[1]},{true,1500},"it stays")
end
local kept={species=10,level=7,hp=1,maxHp=22}
local function asked()
  local swap,sounds,result=screen(kept)
  run(swap,"ask")
  return swap,sounds,result
end
do
  local swap,sounds,result=asked()
  same({swap.panels[1].drawn,swap.panels[2].drawn,swap.text},{32,112,text:message(29,1,{scyther,caterpie},true)},"new above, old below")
  eq(swap.no,false,"Yes comes first")
  swap:keypressed("z")
  eq(run(swap,"slide"),9,"the button blinks for eight updates")
  eq(swap.pointing,nil,"the arrow is gone")
  local places={}
  while swap.phase=="slide" do
    swap:update(1/30)
    places[#places+1]=swap.panels[1].y
  end
  same({places[1],places[2],places[3]},{42,49,54},"a quarter of the way each time")
  same({swap.panels[1].y,swap.panels[2].y},{69,239},"stopping within three pixels")
  check(swap.panels[2].drawn>=192+24,"the old one is below the screen")
  eq(swap.text,text:message(29,2,{scyther,caterpie},true),"it was released")
  run(swap,"wait")
  swap:keypressed("z")
  run(swap,"closed")
  eq(result()[1],true,"the new one stays")
  same(sounds,{1508,1500},"sounds")
end
do
  local swap,sounds,result=asked()
  swap:keypressed("down")
  eq(swap.no,true,"down to No")
  swap:keypressed("up")
  eq(swap.no,false,"up to Yes")
  swap:keypressed("up")
  eq(swap.no,true,"and round")
  swap:keypressed("z")
  run(swap,"wait")
  same({swap.panels[2].y,swap.panels[1].y,swap.text},{75,-47,text:message(29,3,{scyther,caterpie},true)},"the old one comes up")
  swap:mousepressed(10,10,1)
  run(swap,"closed")
  eq(result()[1],false,"the old one stays")
  same(sounds,{1500,1500,1500,1508,1500},"sounds of it")
end
for _,row in ipairs({{400,160,true},{494,222,true},{400,224,false},{494,286,false}}) do
  local swap,_,result=asked()
  swap:mousepressed(398,200,1)
  swap:mousepressed(496,200,1)
  swap:mousepressed(440,158,1)
  swap:mousepressed(440,288,1)
  eq(swap.phase,"ask","beside the buttons")
  swap:mousepressed(row[1],row[2],2)
  eq(swap.phase,"ask","only the first button")
  swap:mousepressed(row[1],row[2],1)
  run(swap,"wait")
  swap:mousepressed(256,300,1)
  run(swap,"closed")
  eq(result()[1],row[3],"a touch at "..row[1]..","..row[2])
end
do
  local swap,_,result=asked()
  swap:keypressed("x")
  run(swap,"wait")
  swap:keypressed("return")
  run(swap,"closed")
  eq(result()[1],false,"B is No")
  local slow,fast=screen(nil,0),screen(nil,0)
  run(slow,"print");run(fast,"print")
  fast:mousepressed(5,5,1)
  check(run(fast,"wait")<run(slow,"wait"),"a touch makes the text faster")
end

T.finish()
