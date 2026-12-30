-- What a review of the battles found, and its relatives: who is counted out
-- and when, who is let go, items that look at the hit itself, Pursuit, running.
-- battle_controller_player.c, battle_command.c and their scripts say how.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/battle_review_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold battle review")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then print("SKIP battle_review_test (set HEARTGOLD_ROM)") return end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local Battle=require("src.core.game4.battle.Battle")
local Holding=require("src.core.game4.battle.Holding")
local Order=require("src.core.game4.battle.Order")
local Rules=require("src.core.game4.battle.Rules")
local Trainer=require("src.core.game4.battle.Trainer")
local Bout=require("tests.gen4.support.bout")(cart)
local check,eq,same=T.check,T.eq,T.same
local ORB,BELL,SASH,BAND,CUSTAP,CLAW,ORAN,LEFTOVERS=270,253,275,230,210,217,155,234

local twins,three
for id=1,400 do
  local ok,b=pcall(Battle.trainer,cart,{name="Ethan",party={{species=19,level=5,moves={33},pid=0}},seen={},settings={1,1,1},inventory={}},id)
  if ok and b then
    if Trainer.isDouble(cart,id) then twins=twins or id
    elseif id>20 and #b.trainer.party==3 then three=three or id end
  end
end
check(twins and three,"there are trainers to fight")

local function player(moves,settings)
  local p={name="Ethan",trainerId=1,sprite=0,map=33,money=0,box={},seen={},caught={},flags={},settings=settings or {1,1,2},
    inventory={},badges=8,badgeSet={},party={}}
  for i,species in ipairs({123,19,16}) do
    p.party[i]={species=species,level=40,moves=moves or {150},pid=0,gender=0,ivs={15,15,15,15,15,15},ot="Ethan",otId=1}
  end
  return p
end
-- Goes on until the player has to do something. Returns the messages.
local function run(b)
  local lines={}
  for _=1,2000 do
    local words=Bout.squeeze(b.message or "")
    if words~="" and words~=lines[#lines] then lines[#lines+1]=words end
    if b.levelWindow then b.levelWindow=nil end
    if b.panel or b.options or b.phase=="done" or b.phase=="choose" and not b.resume then return lines end
    b.anim,b.printer=nil,nil
    b:_advance()
  end
  error("it does not end: "..b.phase)
end
local function place(b,lines,id,names)
  local want=Bout.squeeze(b:_text(id,names,"?"))
  for i,line in ipairs(lines) do if line==want then return i end end
end
local function trainer(moves,foeMove,settings)
  local p=player(moves,settings)
  local b=Battle.trainer(cart,p,three)
  run(b)
  b.random=Bout.sure
  b._decide=function(_,mon) return {user=mon,move=Rules.move(cart,foeMove or 150,mon.pp)} end
  return b,p
end

-- ------- U-turn that knocks someone out: its user goes first, then the one
-- it hit is counted out with EXP for who was there, and then the next one.
do
  local b,p=trainer({369})
  b.ally.speed,b.foe.hp=900,1
  local foe,mine,exp=b.foe,b.ally,p.party[1].experience
  b:_act(b.ally.moves[1])
  local lines=run(b)
  check(place(b,lines,1067,{mine.name,"Ethan"}),"it goes back")
  check(b.panel and b.panel.forced and not place(b,lines,32,foe.name),"the next one is picked before anyone faints")
  check(b:switch(2,true),"there it is")
  lines=run(b)
  local fell=place(b,lines,32,foe.name)
  check(fell and fell>1,"then the opponent has fainted")
  check((p.party[1].experience or 0)>exp,"the one that did it gets EXP")
  eq(p.party[2].experience,exp,"the newcomer gets none")
  check(b.options and b.foe==foe,"and the trainer's next one is announced")
end

-- An opponent's U-turn that takes the last one down ends the battle.
do
  local b,p=trainer({150},369)
  p.party[2].hp,p.party[3].hp=0,0
  b.ally.hp,b.foe.speed=1,900
  local foe=b.foe
  b:_act(b.ally.moves[1])
  run(b)
  eq(b.result,"lost","nobody is left")
  check(b.foe==foe,"and the winner stays")
end
-- With nobody to come in it is only an attack.
do
  local b,p=trainer({369})
  p.party[2].hp,p.party[3].hp=0,0
  b:_act(b.ally.moves[1])
  local lines=run(b)
  check(not place(b,lines,1067,{b.ally.name,"Ethan"}) and not b.panel,"it can't leave")
end
-- It works through a substitute, too.
do
  local b=trainer({369})
  b.foe.volatile.substitute=1
  b:_act(b.ally.moves[1])
  run(b)
  check(b.panel and b.panel.forced,"off a substitute it goes back as well")
end

-- ------- both faint: no question, and the trainer's choice comes in.
do
  local b=trainer({153})
  b.foe.hp,b.ally.speed=1,900
  b:_act(b.ally.moves[1])
  local lines=run(b)
  check(place(b,lines,32,b.foe.name)<place(b,lines,30,b.ally.name),"the target is counted out before the user")
  check(b.panel and b.panel.forced and not b.options,"the player picks without being asked first")
  local wanted
  local successor=b._successor
  b._successor=function(...) wanted=successor(...) return wanted end
  b.refilling=nil
  b:_refill()
  check(b:switch(2,true),"one is picked")
  local name=b.trainer.party[wanted].name
  run(b)
  eq(b.foe.name,name,"the trainer sends the one it chose")
end

-- ------- Knock Off, then Recycle
do
  local p=player({278})
  p.party[1].item=LEFTOVERS
  local b=Battle.new(cart,p,19,30)
  run(b)
  b.random=Bout.sure
  Bout.plain(b.ally,{item=nil,speed=100}) Bout.plain(b.foe,{})
  b.ally.moves={Rules.move(cart,278,b.ally.pp)}
  b.foe.moves={Rules.move(cart,150,b.foe.pp)}
  p.party[1].item=LEFTOVERS
  Holding.hold(cart,b.ally,LEFTOVERS)
  Holding.knock(b,b.ally)
  Holding.remember(b,b.ally,ORAN)
  b.ally.hp=20
  b:_act(b.ally.moves[1])
  run(b)
  eq(b.ally.hp,30,"the Berry from Recycle works once")
  eq(p.party[1].item,LEFTOVERS,"what was knocked off is still theirs after the battle")
  check(not Holding.of(b,b.ally),"nothing is left in hand")
end

-- ------- who is let go when someone falls or leaves (InitFaintedWork)
local function trapped(move)
  local b,m=Bout.battle({{moves={33}},{moves={move}},{moves={33}},{moves={150}}},twins)
  m[2].hp=1
  Rules.attack(m[2],m[3],Rules.move(cart,move,m[2].pp),Bout.sure,{cart=cart,battle=b})
  return b,m
end
for _,move in ipairs({335,212,35,213}) do
  local b,m=trapped(move)
  local v=m[3].volatile
  check(v.trapped or v.wrap or v.infatuated or move==213,"move "..move.." holds it")
  if move==213 then v.infatuated=m[2] end
  local before=m[3].hp
  Bout.turn(b,m[2])
  check(not (v.trapped or v.wrap or v.infatuated),"move "..move.." is over with its user")
  eq(m[3].hp,before,"and hurts no more")
  check(not Rules.trappedBy(m[3],b),"it can leave")
end
do -- one that leaves lets go, too, but Baton Pass keeps Mean Look
  local b,m=trapped(212)
  b:_leave(m[2])
  check(not m[3].volatile.trapped,"Mean Look ends as its user is called back")
  b,m=trapped(212)
  m[2].volatile.passing=true
  b:_leave(m[2])
  check(m[3].volatile.trapped,"but not after Baton Pass")
end
do -- in a single battle the one that wrapped is gone before the turn ends
  local b,m=Bout.battle({{moves={33}},{moves={35}}})
  Rules.attack(m[2],m[1],m[2].moves[1],Bout.sure,{cart=cart,battle=b})
  m[2].hp=1
  local hp=m[1].hp
  b:_act(m[1].moves[1])
  run(b)
  eq(m[1].hp,hp,"Wrap doesn't hurt once more")
end

-- ------- Life Orb and Shell Bell go by the Pokémon itself being hit
for _,row in ipairs({{ORB,"Life Orb"},{BELL,"Shell Bell"}}) do
  local b,m=Bout.battle({{moves={33},item=row[1],hp=100},{}})
  m[2].volatile.substitute=300
  Bout.turn(b)
  eq(m[1].hp,100,row[2].." does nothing against a substitute")
  b,m=Bout.battle({{moves={33},item=row[1],hp=100},{}})
  Bout.turn(b)
  check(m[1].hp~=100,row[2].." works otherwise")
end
do -- they come after the target has been counted out
  local b,m=Bout.battle({{moves={33},item=BELL,hp=100},{hp=9}})
  b:_act(m[1].moves[1])
  local lines=run(b)
  local fell=place(b,lines,31,"TWO")
  local bell=Bout.says(b,lines,{id=908,of=m[1],names={"ONE",Holding.name(cart,BELL)}})
  check(fell and bell and fell<bell,"Shell Bell after the faint")
end

-- ------- Focus Sash and Focus Band hold for the whole move
for _,move in ipairs({154,24,3,167}) do
  local _,_,_,target=Bout.damage(move,{attack=900},{maxHp=40,hp=40,item=SASH})
  eq(target.hp,1,"Focus Sash against all hits of "..move)
  eq(target.holds,nil,"it is used up")
end
do
  local _,_,_,target=Bout.damage(24,{attack=900},{maxHp=40,hp=40,item=BAND})
  eq(target.hp,1,"Focus Band against both hits")
  -- It rolls with every hit, not only with one that would be the last.
  local rolls=0
  Bout.damage(24,{},{item=BAND},nil,function(n) if n==100 then rolls=rolls+1 return 50 end return Bout.sure(n) end)
  eq(rolls,3,"accuracy once, the Band for each hit")
end

-- ------- Pursuit
local function chase(setup,move)
  local b,p=trainer({move or 150},228)
  local old=b.ally
  Bout.plain(b.ally,{speed=900}) Bout.plain(b.foe,{speed=10})
  Bout.teach(b.ally,{move or 150}) Bout.teach(b.foe,{228})
  if setup then setup(b,old,b.foe) end
  if move then b:_act(b.ally.moves[1]) else b:switch(2,false) end
  local lines=run(b)
  return b,old,lines,p
end
do
  local normal=400-select(2,chase()).hp
  check(normal>0,"it gets the one that is called back")
  local b=chase(function(_,old) old.stages.evasion=6 old.volatile.protected=true end)
  check(b.phase=="choose","and goes on")
  local missed=0
  for _=1,30 do
    local _,old=chase(function(b,old) old.stages.evasion=6 b.random=function(n) return n end end)
    if old.hp==400 then missed=missed+1 end
  end
  eq(missed,0,"it never misses then")
  local _,out,lines=chase(nil,369)
  check(out.hp<400,"it also gets the user of U-turn")
  local hits=0
  for _,line in ipairs(lines) do if line==Bout.squeeze(b:_text(1067,{out.name,"Ethan"})) then hits=hits+1 end end
  eq(hits,1,"which goes back")
  local _,idle=chase(function(b,_,foe) foe.ability=54 foe.volatile.paced={truant=b.turns,slow=0} end)
  local _,busy=chase(function(b,_,foe) foe.ability=54 foe.volatile.paced={truant=b.turns-1,slow=0} end)
  check((idle.hp==400)~=(busy.hp==400),"Truant only pursues every other turn")
  -- The one that was chosen comes in even if the old one falls on its way out.
  local late,gone=chase(function(_,old) old.hp=1 end)
  eq(gone.hp,0,"it falls")
  check(late.phase=="choose" and not late.panel and late.ally~=gone,"and the chosen one is there without another question")
end

-- ------- Focus Punch and Truant
do
  local told,quiet=0,0
  for off=0,1 do
    local b,m=Bout.battle({{moves={264},ability=54},{}})
    m[1].volatile.arrived,m[1].volatile.paced=b.turns,{truant=b.turns-off,slow=0}
    local lines=Bout.turn(b)
    local first=Bout.says(b,lines,{id=497,of=m[1],names={"ONE"}})~=nil
    eq(first,m[2].hp<400,"it tightens its focus only on the turn it hits")
    told,quiet=told+(first and 1 or 0),quiet+(first and 0 or 1)
  end
  same({told,quiet},{1,1},"which is every other turn")
end

-- ------- running away: the bare Speed, and 30 more for each earlier attempt
do
  local b=Bout.battle({{speed=50},{speed=100}})
  local function odds(tries)
    local n=0
    for roll=1,256 do
      b.escapes=tries
      b.random=function() return roll end
      if b:_escape() then n=n+1 end
    end
    return n
  end
  eq(odds(0),64,"half as fast: 64 in 256")
  eq(odds(1),94,"the second time 30 more")
  eq(odds(7),(64+210)%256,"the chance is a byte")
  b.ally.stages.speed,b.ally.status=6,"paralyze"
  eq(odds(0),64,"stat changes and paralysis don't matter")
  b.ally.speed=100
  eq(odds(0),256,"as fast as the other is enough")
  eq(b.escapes,1,"that counts as an attempt")
end

-- ------- Custap Berry and Quick Claw only count as the order is made
do
  local b,m=Bout.battle({{moves={150},item=CUSTAP,speed=10,hp=105},{moves={33},speed=100}})
  Bout.turn(b)
  check(m[1].hp<100 and Holding.of(b,m[1])==CUSTAP,"it isn't eaten the turn its holder drops below a quarter")
  local lines=Bout.turn(b)
  check(not Holding.of(b,m[1]) and Bout.says(b,lines,{id=1254,of=m[1],names={"ONE",Holding.name(cart,CUSTAP)}}),"but on the next one")
  b,m=Bout.battle({{item=CLAW},{}})
  Order.hurry(b,{m[1]})
  check(not m[1].volatile.hurried,"nobody hurries alone")
  b.random=function() return 1 end
  Order.hurry(b,{m[1],m[2]})
  check(m[1].volatile.hurried,"it does with someone to beat")
  b.actions={}
  local _,seen=Order.announce(b,m[1])
  check(not seen,"the last one to act shows nothing")
end

-- ------- a move that carries on by itself spends no PP without a target
do
  local b,m=Bout.battle({{moves={205}},{}})
  local move=m[1].moves[1]
  m[1].volatile.rolling={move=move,turn=2}
  local pp=m[1].pp[move.key]
  b.actions={}
  b:_missing({user=m[1],move=move})
  eq(m[1].pp[move.key],pp,"Rollout goes on for free")
end

-- ------- several targets, the fastest first: each is counted out before the
-- next is hit
do
  local b=Bout.battle({{moves={89}},{hp=1},{hp=1},{hp=1}},twins)
  local lines=Bout.turn(b)
  local places={}
  for i,name in ipairs({"TWO","THREE","FOUR"}) do
    for at,line in ipairs(lines) do
      if line==Bout.squeeze(b:_text(i==2 and 30 or 32,name)) then places[i]=at end
    end
  end
  check(places[1] and places[2] and places[3] and places[1]<places[2] and places[2]<places[3],"one after the other")
end

do -- the damage is shared by those who still stand when each is hit
  local function hurt(low)
    local b,m=Bout.battle({{moves={89}},{hp=low},{hp=low},{}},twins)
    Bout.turn(b)
    return 400-m[4].hp
  end
  check(hurt(1)>hurt(400),"the last one gets all of it when the others have fallen")
end

-- ------- Follow Me also draws what Counter and Mirror Coat give back
for _,row in ipairs({{33,68},{55,243},{33,368}}) do
  local b,m=Bout.battle({{moves={150}},{moves={150}},{moves={row[2]},speed=1},{moves={row[1]},speed=300}},twins)
  b._decide=function(self,mon) return {user=mon,move=mon.moves[1],target=mon==m[4] and m[3] or m[1],meant=true} end
  Bout.turn(b)
  check(m[4].hp<400 and m[2].hp==400,"move "..row[2].." goes back to who hit")
  b,m=Bout.battle({{moves={150}},{moves={266}},{moves={row[2]},speed=1},{moves={row[1]},speed=300}},twins)
  b._decide=function(self,mon) return {user=mon,move=mon.moves[1],target=mon==m[4] and m[3] or m[1],meant=true} end
  Bout.turn(b)
  check(m[4].hp==400 and m[2].hp<400,"unless Follow Me is in the way")
end

-- ------- Transform forgets Disable
do
  local b,m=Bout.battle({{moves={144}},{moves={150}}})
  m[1].volatile.disabled,m[1].volatile.disableTurns="150",5
  Bout.turn(b)
  check(m[1].volatile.original and not m[1].volatile.disabled,"the new moves are free")
  check(not m[1].volatile.used,"and count as unused for Last Resort")
end

-- ------- a slip of the cartridge: to stop raging wipes all that status2 has
do
  local b,m=Bout.battle({{moves={99,150}},{}})
  Bout.turn(b)
  check(m[1].volatile.rage,"it rages")
  m[1].volatile.confused,m[1].volatile.focus=3,true
  Bout.turn(b)
  check(m[1].volatile.confused,"while it does, nothing changes")
  b:_act(m[1].moves[2])
  Bout.shown(b)
  check(not m[1].volatile.rage and not m[1].volatile.confused and not m[1].volatile.focus,"then all of it is gone")
end

T.finish()
