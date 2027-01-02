-- Moves, critical hits, held items and Abilities of Black and White in whole
-- battles on made-up data. No cartridge is needed.
package.path="./?.lua;./?/init.lua;"..package.path
love=require("tests.love_stub")
local T=require("tests.harness")
local Stage=require("tests.gen5._battle_stage")
local Rules=require("src.core.game5.battle.Rules")
local Random=require("src.core.game5.battle.Random")
local data=Stage.data()

-- Two plain species, the first one faster.
local FAST,SLOW=17,34
data.species[FAST].base={100,80,80,120,80,80}
data.species[SLOW].base={100,80,80,40,80,80}
local REST,HIT,SPECIAL,TOUCH,LULL=1,2,3,4,5
Stage.move(data,REST,85,{category=0,target=7,accuracy=0})
Stage.move(data,HIT,0,{power=40})
Stage.move(data,SPECIAL,0,{power=40,category=2})
Stage.move(data,TOUCH,0,{power=40,flags=1+8})
Stage.move(data,LULL,1,{category=0,ailment=2,chance=100})

local next_=10
local function move(effect,fields)
  next_=next_+1
  Stage.move(data,next_,effect,fields)
  return next_
end
local function own(effect) return move(effect,{category=0,target=7,accuracy=0,flags=0}) end
local function at(effect,fields)
  fields=fields or {}
  fields.category=0
  return move(effect,fields)
end

-- A battle of one against one where both have the moves given. extra adds to
-- either side's record, more is a list of further members.
local function duel(mine,theirs,a,c,options)
  options=options or {}
  local one,two={Stage.mon(data,FAST,mine,a)},{Stage.mon(data,SLOW,theirs,c)}
  for _,mon in ipairs(options.bench or {}) do one[#one+1]=mon end
  for _,mon in ipairs(options.reserve or {}) do two[#two+1]=mon end
  local b=Stage.start(data,one,two,options)
  return b,one[1],two[1],b.stages[one[1]],b.stages[two[1]]
end
local function turn(b,i) return Stage.turn(b,i or 1,1) end
-- HP that the foe has lost to one use of the move.
local function loss(id,a,c,prepare)
  math.randomseed(5)
  local b,_,foe=duel({id,REST},{REST},a,c)
  if prepare then prepare(b) end
  local old=foe.hp
  turn(b)
  return old-foe.hp,b
end
local function near(x,y,why) T.check(y>0 and math.abs(x/y-1)<0.16,why.." ("..x.." for "..y..")") end
local plain=loss(HIT)

-- ------- status moves
do
  local b,_,_,s=duel({own(142),own(308),own(316),own(284)},{REST})
  turn(b,1)
  T.eq(s[2],6,"Belly Drum")
  T.eq(b.hero.hp,b.hero.maxHp-math.floor(b.hero.maxHp/2),"costs half the HP")
  b,_,_,s=duel({own(308),own(316),own(284),own(160)},{REST})
  turn(b,1)
  T.eq(table.concat({s[2],s[3],s[4],s[5],s[6]}," "),"2 -1 2 2 -1","Shell Smash")
  turn(b,2)
  T.eq(s[2],3,"Growth")
  b.weather="sun"
  turn(b,2)
  T.eq(s[2],5,"Growth in the sun")
  turn(b,4)
  T.eq(s.stock.count,1,"Stockpile")
end
do
  local b,hero,foe,_,t=duel({at(109,{target=13})},{REST})
  turn(b)
  T.eq(b.stages[hero][2],1,"Curse of anyone but a Ghost")
  T.check(not t.cursed,"lays no curse")
  local b2=duel({at(109,{target=13})},{REST})
  b2.stages[b2.hero].kinds={7,7}
  turn(b2)
  T.check(b2.stages[b2.foe].cursed,"a Ghost lays one")
  T.eq(b2.foe.hp,b2.foe.maxHp-math.floor(b2.foe.maxHp/4),"and it costs a quarter each turn")
  T.check(foe.hp==foe.maxHp,"only there")
end
do
  local b,hero,foe,s,t=duel({at(177),at(191),at(234),own(183)},{REST},{item=3,ability=33,status=5},{item=4,ability=34})
  turn(b,1)
  T.eq(hero.item..","..foe.item,"4,3","Trick")
  turn(b,2)
  T.eq(s.ability..","..t.ability,"34,33","Skill Swap")
  turn(b,3)
  T.eq(foe.status,5,"Psycho Shift gives the condition")
  T.eq(hero.status,nil,"and is rid of it")
end
do
  local b,hero=duel({own(179),REST},{REST},{hp=40})
  turn(b,1)
  T.eq(hero.hp,40,"Wish takes its time")
  turn(b,2)
  T.eq(hero.hp,40+math.floor(hero.maxHp/2),"and comes true")
end
do
  local trap=at(67,{ailment=1,chance=100,flags=8+16})
  local b,hero,foe=duel({own(183)},{trap})
  b.stages[foe][4]=-1
  turn(b)
  T.eq(hero.status,nil,"Magic Coat keeps the user safe")
  T.eq(foe.status,1,"and sends the move back")
  b,hero,foe=duel({REST},{trap},{ability=156})
  turn(b)
  T.eq(foe.status,1,"so does Magic Bounce")
  T.eq(hero.status,nil,"with no harm done")
  local drum=move(308,{category=0,target=7,accuracy=0,flags=32})
  b,hero,foe=duel({own(195)},{drum})
  turn(b)
  T.eq(b.stages[hero][2],2,"Snatch")
  T.eq(b.stages[foe][2],nil,"leaves the other with nothing")
end
do
  local b,hero,foe,s=duel({at(57,{target=0}),REST},{HIT,REST},{ability=1},{ability=22})
  local moves=hero.moves
  turn(b)
  T.eq(#hero.moves,2,"Transform copies the moves")
  T.eq(hero.moves[1].id,HIT,"in their order")
  T.eq(hero.moves[1].pp,5,"with five PP")
  T.eq(s.ability,22,"and the Ability")
  T.eq(Rules.stat(b,hero,4),Rules.stat(b,foe,4),"and the stats")
  foe.hp=1
  turn(b)
  T.eq(b.result,"win","and fights with them")
  T.check(hero.moves==moves,"until the battle is over")
end
do
  local b,hero,foe,_,t=duel({at(120),at(239),at(232),at(247)},{HIT},{gender=0},{gender=1,item=234,ability=22})
  turn(b,1)
  T.eq(t.love,hero,"Attract")
  turn(b,2)
  T.eq(Rules.ability(b,foe),0,"Gastro Acid")
  turn(b,3)
  T.check(t.embargo,"Embargo")
  turn(b,4)
  T.eq(Rules.ability(b,foe),15,"Worry Seed")
end
do
  local b,_,foe=duel({own(215),own(286),own(281),own(240)},{HIT})
  turn(b,1) T.check(b.gravity,"Gravity")
  turn(b,2) T.check(b.magicRoom,"Magic Room")
  turn(b,3) T.check(b.wonderRoom,"Wonder Room")
  turn(b,4) T.check(Rules.side(b,b.hero).luckyChant,"Lucky Chant")
  turn(b,4)
  T.check(not b.gravity,"Gravity ends after five turns")
  T.check(foe.hp==foe.maxHp,"none of them hurts")
end

-- ------- attacks
do
  local b,hero,foe,s=duel({move(27,{power=60,target=9}),REST},{REST})
  turn(b)
  T.check(b.turn==3 or b.turn==4,"Outrage goes on for two or three turns")
  T.check(s.confused,"and ends in confusion")
  T.check(Stage.told(b,14,360,362),"from fatigue")
  T.eq(hero.moves[1].pp,9,"for one PP")
  T.check(foe.hp<foe.maxHp,"with damage")
end
do
  local sucker=move(248,{power=40,priority=1})
  T.eq(loss(sucker),0,"Sucker Punch fails on a status move")
  math.randomseed(5)
  local b,_,foe=duel({sucker},{HIT})
  turn(b)
  T.check(foe.hp<foe.maxHp,"and hits an attacker")
  b,_,foe=duel({move(170,{power=150,priority=-3})},{HIT})
  turn(b)
  T.eq(foe.hp,foe.maxHp,"Focus Punch is lost to a hit")
  T.check(Stage.told(b,14,616,618),"after its warning")
  T.check(Stage.told(b,14,366,368),"and says so")
  T.check(loss(move(170,{power=150,priority=-3}))>2*plain,"and lands otherwise")
  T.eq(loss(move(8,{power=100})),0,"Dream Eater needs sleep")
  T.check(loss(move(8,{power=100,drain=50}),nil,{status=2,sleepTurns=3})>plain,"and works on a sleeper")
  local fake=move(158,{power=40,flinch=100,priority=3})
  b,_,foe=duel({fake},{HIT})
  turn(b)
  T.eq(b.hero.hp,b.hero.maxHp,"Fake Out makes the foe flinch")
  local hp=foe.hp
  turn(b)
  T.eq(foe.hp,hp,"but only on the first turn")
end
do
  local b,_,foe=duel({move(148,{power=100}),REST},{REST})
  turn(b,1)
  turn(b,2)
  T.eq(foe.hp,foe.maxHp,"Future Sight waits")
  turn(b,2)
  T.check(foe.hp<foe.maxHp,"and strikes two turns later")
end
do
  local roll=move(117,{power=30})
  local b,_,foe=duel({roll},{REST})
  foe.hp,foe.maxHp=3000,3000
  turn(b)
  T.eq(b.turn,6,"Rollout keeps rolling for five turns")
  T.check(3000-foe.hp>20*loss(move(0,{power=30})),"and gets stronger")
end
do
  local id=move(317,{power=55})
  near(loss(id),2*loss(move(0,{power=55})),"Acrobatics without an item")
  near(loss(move(310,{power=50}),nil,{status=1}),2*loss(move(0,{power=50})),"Hex on a condition")
  near(loss(move(302,{power=40})),plain,"Echoed Voice starts low")
  local b,hero,foe=duel({move(105,{power=40}),move(188,{power=20})},{REST},{},{item=77})
  turn(b,1)
  T.eq(hero.item,77,"Thief")
  T.eq(foe.item,nil,"takes the item")
  foe.hp=1
  turn(b,1)
  T.eq(b.result..tostring(hero.item),"winnil","until a trainer battle ends")
  b,hero,foe=duel({move(224,{power=40})},{REST},{hp=50},{item=155})
  data.items[155].effect,data.items[155].amount=1,10
  turn(b)
  T.eq(hero.hp,60,"Bug Bite eats the berry")
  T.eq(foe.item,nil,"of the foe")
end
do
  local b,hero,foe,_,t=duel({move(311,{power=60,flags=9+512}),REST},{HIT})
  turn(b)
  T.check(Stage.told(b,14,1118,1124),"Sky Drop takes the foe along")
  T.eq(b.turn,3,"for a turn")
  T.check(foe.hp<foe.maxHp and not t.carried,"and drops it")
  local hits=0
  for _,line in ipairs(b.lines) do if line.bank==13 and math.floor(line.id/3)==HIT then hits=hits+1 end end
  T.eq(hits,1,"which can only act afterwards")
  T.check(hero.hp<hero.maxHp,"back on the ground")
end
do
  local b,hero,foe=duel({move(45,{power=100})},{REST},{},{})
  b.stages[foe].kinds={7,7}
  data.moves[b.hero.moves[1].id].kind=1
  turn(b)
  T.eq(hero.hp,hero.maxHp-math.floor(hero.maxHp/2),"Jump Kick crashes")
end

-- ------- critical hits
do
  local function count(crit,a,item)
    local b=duel({HIT},{REST},{ability=a,item=item})
    local n=0
    for i=1,4000 do
      math.randomseed(i)
      if Rules.critical(b,b.hero,b.foe,{crit=crit,category=1}) then n=n+1 end
    end
    return n/4000
  end
  local function rate(got,want,why) T.check(math.abs(got-want)<0.03,why.." ("..got..")") end
  Stage.item(data,232,67)
  rate(count(0),1/16,"one in sixteen")
  rate(count(1),1/8,"one in eight for Slash and its kind")
  rate(count(1,105),1/4,"Super Luck adds a stage")
  rate(count(1,105,232),1/3,"so does Scope Lens")
  T.eq(count(6),1,"Storm Throw and Frost Breath never fail to")
  local storm=move(288,{power=40,crit=6})
  near(loss(storm),2*plain,"a critical hit doubles the damage")
  near(loss(storm,{ability=97}),3*plain,"Sniper makes it three times")
  near(loss(storm,nil,{ability=4}),plain,"Battle Armor prevents it")
  near(loss(storm,nil,nil,function(b) b.stages[b.hero][2],b.stages[b.foe][3]=-3,3 end),2*plain,
    "what is against the attacker doesn't count")
end

-- ------- weather
do
  local base=loss(SPECIAL)
  local rock=loss(SPECIAL,nil,nil,function(b) b.stages[b.foe].kinds={5,5} end)
  local sand=loss(SPECIAL,nil,nil,function(b)
    b.stages[b.foe].kinds,b.weather,b.weatherTurns={5,5},"sand",5
  end)
  T.check(rock<base,"Rock resists Normal")
  near(rock*2/3,sand,"and has half more Sp. Def in a sandstorm")
  local physical=loss(HIT,nil,nil,function(b) b.stages[b.foe].kinds,b.weather,b.weatherTurns={5,5},"sand",5 end)
  near(physical,rock,"but not more Defense")
end

-- ------- held items
Stage.item(data,234,69,10)
Stage.item(data,269,97,3)
Stage.item(data,270,98,30)
Stage.item(data,275,103)
Stage.item(data,230,65,100)
Stage.item(data,253,88,8)
Stage.item(data,158,13,25)
Stage.item(data,201,36,4)
Stage.item(data,200,35,50)
Stage.item(data,214,49)
Stage.item(data,217,52,100)
Stage.item(data,221,56,100)
Stage.item(data,211,46,8)
Stage.item(data,265,93,10)
Stage.item(data,286,113)
for id=538,564 do Stage.item(data,id,147) end
do
  local b,hero,foe=duel({HIT},{HIT},{item=253,hp=50})
  turn(b)
  T.check(Stage.told(b,14,914,916),"Shell Bell")
  b,hero,foe=duel({REST},{TOUCH},{item=540})
  turn(b)
  T.eq(foe.hp,foe.maxHp-math.floor(foe.maxHp/6),"Rocky Helmet")
  b,hero,foe=duel({REST},{HIT},{item=211})
  turn(b)
  T.eq(foe.hp,foe.maxHp-math.floor(foe.maxHp/8),"Jaboca Berry")
  T.eq(hero.item,nil,"is eaten")
  b,hero=duel({REST},{HIT},{item=158,hp=80})
  turn(b)
  T.eq(hero.item,nil,"Sitrus Berry")
  b,hero=duel({REST},{HIT},{item=201,hp=60})
  turn(b)
  T.eq(b.stages[hero][2],1,"Liechi Berry")
  near(2*loss(HIT,nil,{item=200}),plain,"Chilan Berry halves the damage")
  near(1.5*loss(SPECIAL,nil,{item=538}),loss(SPECIAL),"Eviolite")
  b,hero,foe=duel({HIT},{REST},{},{hp=5,item=230})
  turn(b)
  T.eq(foe.hp,1,"Focus Band")
  T.eq(foe.item,230,"is kept")
  b,hero,foe=duel({HIT},{HIT},{item=221})
  turn(b)
  T.eq(hero.hp,hero.maxHp,"King's Rock makes the foe flinch")
  b,hero=duel({own(308)},{REST},{item=214})
  turn(b)
  T.eq(b.stages[hero][3],nil,"White Herb")
  T.eq(b.stages[hero][2],2,"leaves what went up")
  b=duel({own(136)},{REST},{item=286})
  turn(b)
  T.eq(b.weatherTurns,7,"Damp Rock")
  T.check(Stage.told(b,15,85),"rain is announced")
  b=duel({own(65)},{REST},{item=269})
  turn(b)
  T.eq(Rules.side(b,b.hero).reflect,7,"Light Clay")
  local spare=Stage.mon(data,FAST,{REST})
  b,hero=duel({REST},{HIT},{item=547},{},{bench={spare}})
  b:advance(1) Stage.run(b) b:advance(1) Stage.run(b)
  T.eq(b.mode,"party","Eject Button asks for another")
  b:advance(2) Stage.run(b)
  T.eq(b.hero,spare,"who comes in")
  local other=Stage.mon(data,SLOW,{REST})
  b,hero,foe=duel({REST},{HIT},{item=542},{},{reserve={other}})
  turn(b)
  T.eq(b.foe,other,"Red Card sends the attacker away")
  T.eq(hero.item,nil,"once")
  T.eq(loss(move(0,{power=60,kind=4}),nil,{item=541}),0,"Air Balloon floats over Ground moves")
  b,hero,foe=duel({HIT},{REST},{},{item=541})
  turn(b)
  T.eq(foe.item,nil,"and bursts")
end

-- ------- Abilities
do
  local b,_,foe=duel({REST},{REST},{ability=22})
  T.eq(b.stages[foe][2],-1,"Intimidate")
  b=duel({REST},{REST},{ability=2})
  T.eq(b.weather,"rain","Drizzle")
  T.eq(b.weatherTurns,nil,"lasts")
  local hero
  b,hero=duel({REST},{REST},{ability=3})
  turn(b) turn(b)
  T.eq(b.stages[hero][4],2,"Speed Boost")
  local hits=0
  for i=1,60 do
    local c,_,other=duel({REST},{TOUCH},{ability=9})
    math.randomseed(i)
    turn(c)
    if other.status==1 then hits=hits+1 end
  end
  T.check(hits>6 and hits<32,"Static about three times in ten ("..hits.." of 60)")
  b,_,foe=duel({HIT},{REST},{},{ability=5,hp=nil})
  foe.maxHp,foe.hp=20,20
  turn(b)
  T.eq(foe.hp,1,"Sturdy")
  b=duel({REST},{REST},{ability=36},{ability=22})
  T.eq(Rules.ability(b,b.hero),22,"Trace")
  T.eq(b.stages[b.foe][2],-1,"uses what it found")
  b,_,foe=duel({at(18,{changes={{stat=1,delta=-1,chance=100}}})},{REST},{},{ability=128})
  data.moves[b.hero.moves[1].id].changes={{stat=1,delta=-1,chance=100}}
  data.moves[b.hero.moves[1].id].class=6
  turn(b)
  T.eq(b.stages[foe][2],1,"Defiant")
  local spark=move(0,{power=60,kind=12})
  b,_,foe=duel({spark},{REST},{},{ability=10,hp=60})
  turn(b)
  T.eq(foe.hp,60+math.floor(foe.maxHp/4),"Volt Absorb heals")
  b,_,foe=duel({spark},{REST},{},{ability=78})
  turn(b)
  T.eq(b.stages[foe][4],1,"Motor Drive speeds up")
  local spare=Stage.mon(data,FAST,{REST})
  b,hero=duel({REST},{REST},{ability=144,hp=40},{},{bench={spare}})
  b:advance(3) Stage.run(b) b:advance(2) Stage.run(b)
  T.eq(hero.hp,40+math.floor(hero.maxHp/3),"Regenerator")
  b,hero=duel({HIT},{REST},{ability=153},{hp=1},{reserve={Stage.mon(data,SLOW,{REST})}})
  turn(b)
  T.eq(b.stages[hero][2],1,"Moxie")
  b,hero,foe=duel({HIT},{HIT},{},{ability=71},{bench={Stage.mon(data,FAST,{REST})}})
  T.check(Rules.trapped(b,hero),"Arena Trap")
end

-- ------- Pursuit, and two against two
do
  local spare=Stage.mon(data,FAST,{REST})
  local b,hero=duel({REST},{move(128,{power=40})},{},{},{bench={spare}})
  math.randomseed(5)
  b:advance(3) Stage.run(b) b:advance(2) Stage.run(b)
  T.check(hero.hp<hero.maxHp,"Pursuit hits the one that leaves")
  T.eq(b.hero,spare,"before the other arrives")
  T.eq(spare.hp,spare.maxHp,"and leaves that one alone")
end
do
  local help,follow=at(176,{target=2,priority=5}),move(172,{category=0,target=7,accuracy=0,priority=3,flags=0})
  local quick=move(0,{power=40,priority=1})
  local function pair(a,c,d,e)
    local mine={Stage.mon(data,FAST,a),Stage.mon(data,FAST,c)}
    local theirs={Stage.mon(data,SLOW,d),Stage.mon(data,SLOW,e)}
    return Stage.start(data,mine,theirs,{format=1}),mine,theirs
  end
  local function go(b,picks)
    b.lines={}
    for _,pick in ipairs(picks) do
      b:advance(1) Stage.run(b)
      b:advance(pick[1]) Stage.run(b)
      if b.mode=="target" then b:advance(pick[2] or 1) Stage.run(b) end
    end
    return b
  end
  local b,mine,theirs=pair({follow},{REST},{HIT},{HIT})
  go(b,{{1},{1}})
  T.check(mine[1].hp<mine[1].maxHp,"Follow Me draws the attacks")
  T.eq(mine[2].hp,mine[2].maxHp,"away from the partner")
  b,mine,theirs=pair({own(306)},{REST},{quick},{quick})
  data.moves[mine[1].moves[1].id].priority=3
  go(b,{{1},{1}})
  T.eq(mine[1].hp+mine[2].hp,2*mine[1].maxHp,"Quick Guard")
  T.check(Stage.told(b,14,800,802),"says whom it kept safe")
  b,mine,theirs=pair({at(112,{target=11}),REST},{REST},{REST},{REST})
  go(b,{{1},{1}})
  T.eq(Rules.side(b,theirs[1]).spikes,1,"one layer of Spikes")
  b,mine,theirs=pair({help},{HIT},{REST},{REST})
  go(b,{{1},{1,1}})
  T.check(Stage.told(b,14,1044,1046),"Helping Hand")
end

T.finish()
