-- What the computer decides: the cartridge's script for moves, switches, items
-- and who comes next (battle/AI.lua, AIScript.lua and Estimate.lua).
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/trainer_ai_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold trainer AI")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish() return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local AI=require("src.core.game4.battle.AI")
local Battle=require("src.core.game4.battle.Battle")
local Choice=require("src.core.game4.battle.Choice")
local Holding=require("src.core.game4.battle.Holding")
local Estimate=require("src.core.game4.battle.Estimate")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local Script=require("src.core.game4.battle.AIScript")
local eq,check=T.eq,T.check

local function record(species,level,moves)
  return {species=species,level=level,moves=moves or {33},pid=7,ability=0,
    ivs={20,20,20,20,20,20},ot="Ethan",otId=12345}
end
local function player(party)
  local p={name="Ethan",trainerId=12345,sprite=0,map=402,money=1000,party=party,box={},seen={},caught={},
    flags={},vars={},settings={1,1,0},inventory={["17"]=3},badges=8,badgeSet={}}
  for i=0,7 do p.badgeSet[tostring(i)]=true end
  Roster.prepare(cart,p)
  return p
end

local state=1
local function random(low,high)
  state=(state*16807)%2147483647
  local value=state/2147483647
  if not low then return value end
  if not high then low,high=1,low end
  return low+math.floor(value*(high-low+1))
end

-- ------- the script

-- How many arguments each command has. The last one of those that can jump is
-- how far.
local arguments,jumps={},{}
local function group(count,jump,...)
  for _,n in ipairs({...}) do arguments[n],jumps[n]=count,jump end
end
group(2,true,0,1,2,3,17,18,19,20,21,22,23,24,34,35,36,37,43,47,48,53,54,60,78,84,86,88,89,92,97,106,107)
group(2,false,25,26,82,83,87,101)
group(1,false,4,30,32,33,38,41,64,65,66,67,68,70,74,90,95,96,100,105,108)
group(3,true,5,6,7,8,9,10,11,12,13,14,15,16,44,45,55,56,57,58,59,85,99,102,103,104)
group(4,true,49,50,51,52)
group(1,true,27,28,75,76,79,80,81,98)
group(0,false,29,31,39,40,42,46,61,62,63,69,71,72,73,77,91,93,94)

do
  local ai=cart:trainerAI()
  local seen,todo,used={},{},{}
  local missing
  for bit=0,31 do todo[#todo+1]=ai.entries[bit] end
  while #todo>0 do
    local at=table.remove(todo)
    while at and not seen[at] and ai.words[at] do
      seen[at]=true
      local command=ai.words[at]
      if not arguments[command] or not Script.ops[command] then missing=missing or command break end
      used[command]=true
      local next_=at+1+arguments[command]
      if jumps[command] then todo[#todo+1]=next_+ai.words[next_-1] end
      at=command~=76 and command~=77 and command~=61 and next_ or nil
    end
  end
  eq(missing,nil,"every command of the script is known")
  local count,known=0,0
  for _ in pairs(used) do count=count+1 end
  for command=0,108 do if Script.ops[command] and arguments[command] then known=known+1 end end
  eq(known,109,"and so are the ones it doesn't use")
  check(count>80,"most of them are used: "..count)
end

-- ------- every trainer, in all kinds of positions

local conditions={"sleep","poison","toxic","burn","freeze","paralyze"}
local stats={"attack","defense","speed","specialAttack","specialDefense","accuracy","evasion"}
local weathers={"rain","sun","sand","hail","fog"}
local pool={}
for id=1,467 do if id~=165 then pool[#pool+1]=id end end

-- Anything that can be so at the start of a turn.
local function shake(b)
  b.turns=random(6)-1
  b.weather=random(3)==1 and weathers[random(5)] or nil
  b.field.gravity,b.field.trickRoom=random(8)==1 and 3 or nil,random(8)==1 and 3 or nil
  for side=1,2 do
    local s=b.sides[side].state
    s.spikes,s.toxicSpikes,s.stealthRock=random(4)-1,random(3)-1,random(2)-1
    for _,key in ipairs({"reflect","lightScreen","mist","safeguard","tailwind","luckyChant"}) do s[key]=random(5)==1 and 2 or 0 end
  end
  for _,place in ipairs(b:places()) do
    local mon=place.mon
    mon.hp=random(3)==1 and random(mon.maxHp) or mon.maxHp
    mon.status=random(3)==1 and conditions[random(6)] or nil
    mon.sleep=mon.status=="sleep" and random(4) or nil
    mon.stages={}
    for _,stat in ipairs(stats) do mon.stages[stat]=random(4)==1 and random(-6,6) or 0 end
    local v={arrived=random(0,b.turns)}
    mon.volatile=v
    for _,key in ipairs({"substitute","focus","charged","rooted","cursed","identified","kindled","curled","minimized",
      "suppressed","tormented","nightmare","risen","trapped","taunt","embargo","healBlock","yawn"}) do
      if random(12)==1 then v[key]=key=="substitute" and 10 or key=="yawn" and 1 or (key=="taunt" or key=="embargo" or key=="healBlock") and 2 or true end
    end
    v.confused,v.perish,v.stock=random(6)==1 and 3 or nil,random(12)==1 and random(0,2) or nil,random(8)==1 and {count=random(3),defense=1,specialDefense=1} or nil
    local last=mon.moves[random(#mon.moves)]
    if random(2)==1 then
      v.lastMove,v.used=last.key,{[last.key]=true}
      AI.seen(mon).previous=last.id
    end
    if random(12)==1 then v.disabled=mon.moves[random(#mon.moves)].key end
    if random(12)==1 then v.encore=mon.moves[random(#mon.moves)].key end
    for _,move in ipairs(mon.moves) do mon.pp[move.key]=random(8)==1 and 0 or move.maxPP end
    if random(3)>1 then
      local others=b:places(3-place.side)
      local by=others[random(#others)].mon
      AI.seen(mon).hit,AI.seen(mon).by=by.moves[random(#by.moves)].id,by
    end
  end
end

-- What is wrong with a decision, or nil.
local function illegal(b,mon,action,items)
  if action.kind=="call" then
    local side,slot=b:position(mon)
    for _,index in ipairs(side==2 and b:_foeReserves(slot) or b:_partnerReserves()) do
      if index==action.to then return mon.volatile.trapped and "left though it can't" or nil end
    end
    return "called nobody"
  end
  if action.kind=="trainerItem" then
    for _,id in ipairs(items) do if id==action.item then return mon.volatile.embargo and "used an item under Embargo" or nil end end
    return "used an item it doesn't have"
  end
  if action.kind then return "did "..action.kind end
  local fine=false
  for _,move in ipairs(Choice.available(mon)) do fine=fine or move==action.move or move.name=="Struggle" and action.move.name=="Struggle" end
  if not fine then return "used "..tostring(action.move and action.move.name) end
  if action.target and not b:position(action.target) then return "aimed at nobody" end
end

do
  local count,wrong,decided=0,nil,{call=0,trainerItem=0,move=0}
  local doubles=0
  for id=1,737 do
    local ok,info=pcall(cart.member,cart,"a/0/5/5",id)
    if ok and #info>=20 and info:byte(4)>0 then
      count=count+1
      for i=0,1 do
        local party={}
        for j=1,3 do
          party[j]=record(random(1,386),random(5,70),{pool[random(466)],pool[random(466)],pool[random(466)],pool[random(466)]})
        end
        local b=Battle.trainer(cart,player(party),id,function() end)
        b.random=random
        if b.double and i==0 then doubles=doubles+1 end
        local items={unpack(b.trainer.items)}
        for _=1,10 do
          shake(b)
          b.trainer.items,b.trainer.second={unpack(items)},nil
          local taken={}
          for _,place in ipairs(b:living(2)) do
            local fair,action=pcall(b._decide,b,place.mon,taken)
            local why=not fair and action or illegal(b,place.mon,action,items)
            if why and not wrong then wrong=id..": "..why end
            if fair then
              if action.kind=="call" then taken[action.to]=true end
              decided[action.kind or "move"]=(decided[action.kind or "move"] or 0)+1
            end
          end
        end
      end
    end
  end
  eq(wrong,nil,"every choice is a legal one")
  check(count>=545,"of all "..count.." trainers")
  check(doubles>10,"some with two Pokémon out: "..doubles)
  check(decided.call>100 and decided.trainerItem>50 and decided.move>9000,
    "they switch ("..decided.call.."), use items ("..decided.trainerItem..") and fight ("..decided.move..")")
end

-- ------- positions with one clear answer

-- One against one. mine and theirs are {species, level, moves}, and rest who
-- the trainer has left. flags picks the parts of the script.
local function duel(mine,theirs,flags,rest,double)
  local party={record(mine[1],mine[2],mine[3])}
  if double then party[2]=record(double[1],double[2],double[3]) end
  local b=Battle.trainer(cart,player(party),double and 733 or 5,function() end,double and {trainer=734,partner=735,beside=true} or nil)
  b.random=random
  b.trainer.flags,b.trainer.items=flags or 7,{}
  local list={}
  local function add(row)
    local mon=Rules.mon(cart,row[1],row[2],nil,row[3],20)
    mon.gender,mon.friendship=0,255
    list[#list+1]=mon
    return mon
  end
  if not double then
    local foe=add(theirs)
    b.trainer.party=list
    for _,row in ipairs(rest or {}) do add(row) end
    foe.volatile.arrived,b.ally.volatile.arrived=0,0
    b:put(2,1,foe,1)
  end
  b.turns=4
  return b,b.foe
end
-- The name of what it decides, or how often each in a hundred times.
local function decide(b,mon)
  local action=b:_decide(mon)
  return action.move and action.move.id or action.kind,action
end
local function often(b,mon,what)
  local count=0
  for _=1,100 do if decide(b,mon)==what then count=count+1 end end
  return count
end

local TACKLE,SURF,THUNDERBOLT,THUNDER,EARTHQUAKE,SLEEP_POWDER,THUNDER_WAVE,QUICK_ATTACK,SPLASH=33,57,85,87,89,79,86,98,150
local GYARADOS,GOLEM,RAICHU,VAPOREON,PIDGEOT,RATTATA,VENUSAUR,STARMIE,GENGAR,SHEDINJA=130,76,26,134,18,19,3,121,94,292

do
  local b,foe=duel({GYARADOS,50,{TACKLE}},{RAICHU,50,{TACKLE,SURF,THUNDERBOLT,SLEEP_POWDER}})
  eq(often(b,foe,THUNDERBOLT),100,"a move that settles it is always taken")
  b,foe=duel({GOLEM,50,{TACKLE}},{RAICHU,50,{THUNDERBOLT,SURF}})
  eq(often(b,foe,SURF),100,"never one that does nothing")
  b,foe=duel({PIDGEOT,50,{TACKLE}},{VENUSAUR,50,{SLEEP_POWDER,TACKLE}})
  b.ally.status,b.ally.sleep="sleep",3
  eq(often(b,foe,SLEEP_POWDER),0,"nobody is put to sleep twice")
  b,foe=duel({GOLEM,50,{TACKLE}},{RAICHU,50,{THUNDER_WAVE,TACKLE}})
  eq(often(b,foe,THUNDER_WAVE),0,"no Thunder Wave on the ground")
  b,foe=duel({PIDGEOT,50,{TACKLE}},{RATTATA,50,{TACKLE,SPLASH,QUICK_ATTACK,SURF}},0)
  local spread={}
  for _=1,200 do local what=decide(b,foe) spread[what]=(spread[what] or 0)+1 end
  check(spread[TACKLE]>25 and spread[SPLASH]>25 and spread[QUICK_ATTACK]>25 and spread[SURF]>25,
    "without any part of the script it is a toss")
  -- What a move does is worked out with the real ability, known or not.
  b,foe=duel({STARMIE,50,{TACKLE}},{GOLEM,50,{EARTHQUAKE,TACKLE}})
  b.ally.ability=26
  eq(often(b,foe,EARTHQUAKE),0,"no Earthquake against Levitate")
end

-- With the flags of gym leaders.
do
  local ROOST,GUST,MILK_DRINK,DREAM_EATER,LICK=355,16,208,138,122
  local b,foe=duel({VENUSAUR,20,{TACKLE}},{17,20,{TACKLE,ROOST,GUST}})
  b.trainer.flags,b.trainer.id=nil,20
  check(AI.flags(cart,b.trainer)~=0,"Falkner's flags are read")
  check(often(b,foe,GUST)>60,"he likes a Gust at a plant")
  eq(often(b,foe,ROOST),0,"and no Roost at full health")
  b.ally.hp=b.ally.maxHp
  b,foe=duel({RAICHU,24,{TACKLE}},{241,19,{MILK_DRINK,TACKLE}})
  b.trainer.flags,b.trainer.id=nil,30
  eq(often(b,foe,MILK_DRINK),0,"no Milk Drink at full health")
  foe.hp=math.floor(foe.maxHp*.35)
  check(often(b,foe,MILK_DRINK)>50,"but with little left, if it is slower")
  b,foe=duel({RAICHU,40,{TACKLE}},{93,21,{DREAM_EATER,LICK}})
  b.trainer.flags,b.trainer.id=nil,31
  eq(often(b,foe,DREAM_EATER),0,"no Dream Eater while it is awake")
end

-- The estimate is what an attack without luck does. An attack that is weak
-- against one type and strong against the other is rounded differently.
-- Then once more with items and abilities that make a difference.
for round=1,2 do
  local far,checked,worst=0,0,""
  local items={220,297,268,270,249,239,233,266,267,276,246,254} -- Choice Band and Specs, Expert Belt, Life Orb, Charcoal ...
  local mine={37,74,62,101,91,66,67,65,68,55,89,120,94,110,104,96}
  local theirs={47,85,87,111,116,63,75,108,26,25}
  for i=1,round==1 and 1000 or 1500 do
    local b,foe=duel({random(1,386),random(20,80),{TACKLE}},{random(1,386),random(20,80),{TACKLE}},0)
    local id=pool[random(466)]
    local move=Rules.move(cart,id,foe.pp)
    b.ally.ability,foe.ability=0,0
    if round==2 then
      foe.ability,b.ally.ability=mine[random(#mine)],theirs[random(#theirs)]
      Holding.give(cart,b,foe,items[random(#items)])
    end
    if move.effect==0 and move.power>1 then
      local expected=Estimate.damage(b,foe,b.ally,Estimate.move(cart,id),nil,100)
      b.ally.maxHp,b.ally.hp=9999,9999
      Rules.attack(foe,b.ally,move,function(n) return n==100 and 1 or n end,{cart=cart,battle=b,trainer=true})
      local dealt=9999-b.ally.hp
      if expected>0 then
        checked=checked+1
        local apart=math.abs(dealt-expected)
        if apart>far then
          far,worst=apart,(" %s of %d/%d with %d and %d on %d with %d: %d, not %d"):format(move.name,foe.primary,foe.secondary,
            foe.ability,foe.holds and foe.holds.id or 0,b.ally.species,b.ally.ability,expected,dealt)
        end
      end
    end
  end
  check(checked>40 and far<=1,"the estimate is the damage at its most: "..checked.." attacks, "..far.." apart"..worst)
end

-- ------- switching

do
  local rest={{RATTATA,50,{TACKLE}},{VAPOREON,50,{SURF}}}
  local b,foe=duel({GOLEM,50,{TACKLE}},{RAICHU,50,{THUNDERBOLT,THUNDER}},7,rest)
  local calls,to=0,{}
  for _=1,100 do
    local what,action=decide(b,foe)
    if what=="call" then calls=calls+1 to[action.to]=true end
  end
  check(calls>75 and to[3] and not to[2],"with two useless attacks it calls the one with an answer: "..calls)
  foe.volatile.trapped=true
  eq(often(b,foe,"call"),0,"but not if it can't leave")
  foe.volatile.trapped=nil
  foe.volatile.rolling={move=foe.moves[1]}
  eq(often(b,foe,"call"),0,"nor in the middle of a move")

  b,foe=duel({PIDGEOT,50,{TACKLE}},{RATTATA,50,{TACKLE}},7,rest)
  eq(often(b,foe,"call"),0,"it stays when nothing is wrong")
  foe.volatile.perish=0
  eq(often(b,foe,"call"),100,"Perish Song's last turn is for leaving")
  b.trainer.party[2].hp,b.trainer.party[3].hp=0,0
  eq(often(b,foe,"call"),0,"unless it is the last one")

  b,foe=duel({SHEDINJA,50,{TACKLE}},{RATTATA,50,{TACKLE,SURF}},7,{{VAPOREON,50,{SURF}},{PIDGEOT,50,{17}}})
  calls,to=0,{}
  for _=1,100 do
    local what,action=decide(b,foe)
    if what=="call" then calls=calls+1 to[action.to]=true end
  end
  check(calls>50 and to[3] and not to[2],"Wonder Guard brings out the one that gets through")

  -- Awake again on the way out.
  b,foe=duel({PIDGEOT,50,{TACKLE}},{STARMIE,50,{TACKLE}},7,rest)
  foe.ability,foe.status,foe.sleep=30,"sleep",3
  local sleeping=often(b,foe,"call")
  check(sleeping>78 and sleeping<97,"Natural Cure is mostly put to use: "..sleeping)
end

-- ------- who comes next

do
  local rest={{RATTATA,50,{TACKLE}},{VAPOREON,50,{SURF}},{RAICHU,50,{THUNDERBOLT}}}
  local b=duel({GOLEM,50,{TACKLE}},{PIDGEOT,50,{TACKLE}},7,rest)
  b.foe.hp=0
  eq(b:_successor(2,1),3,"the one with the right type and move")
  b=duel({GYARADOS,50,{TACKLE}},{PIDGEOT,50,{TACKLE}},7,rest)
  b.foe.hp=0
  eq(b:_successor(2,1),4,"and against another, another")
  b.trainer.party[4].hp=0
  check(b:_successor(2,1)==2 or b:_successor(2,1)==3,"or whoever is left")
  b.trainer.party[2].hp,b.trainer.party[3].hp=0,0
  eq(b:_successor(2,1),nil,"until there is nobody")

  -- The chosen one really comes, and the ones passed over can still follow.
  b=duel({GOLEM,50,{TACKLE}},{PIDGEOT,50,{TACKLE}},7,rest)
  b.player.settings[3]=1
  b.foe.hp=0
  local vaporeon=b.trainer.party[3]
  b:_nextOpponent()
  eq(b.foe,vaporeon,"it takes the place")
  eq(b.enemyIndex,2,"as the second of the four")
  eq(#b:_foeReserves(),2,"with two still to come")
end

-- ------- items

do
  local POTION,HYPER_POTION,FULL_RESTORE,FULL_HEAL,X_ATTACK,GUARD_SPEC=17,25,23,27,57,55
  local function bag(items,hp,change)
    local b,foe=duel({PIDGEOT,50,{TACKLE}},{RATTATA,50,{TACKLE}},7,{{RATTATA,5,{TACKLE}}})
    b.trainer.items=items
    foe.hp=math.floor(foe.maxHp*hp)
    if change then change(b,foe) end
    return AI.item(b,foe),b,foe
  end
  eq(bag({FULL_RESTORE},.2),FULL_RESTORE,"below a quarter a Full Restore")
  eq(bag({FULL_RESTORE},.3),nil,"not before")
  eq(bag({POTION},.5),POTION,"a Potion as soon as none of it is wasted")
  eq(bag({HYPER_POTION},.5),nil,"a stronger one later")
  eq(bag({X_ATTACK},1),nil,"nothing to get stronger later on")
  eq(bag({X_ATTACK},1,function(b,foe) foe.volatile.arrived=b.turns end),X_ATTACK,"only at first")
  eq(bag({GUARD_SPEC},1,function(b,foe) foe.volatile.arrived=b.turns end),GUARD_SPEC,"Guard Spec. too")
  eq(bag({FULL_HEAL},1,function(_,foe) foe.status="sleep" end),FULL_HEAL,"a Full Heal wakes it up")
  eq(bag({FULL_HEAL},1,function(_,foe) foe.status="burn" end),nil,"but, by a slip, cures nothing else")
  eq(bag({FULL_RESTORE},.2,function(_,foe) foe.volatile.embargo=5 end),nil,"Embargo keeps them from it")
  -- The second item is for when there are fewer left than items.
  local items={FULL_RESTORE,FULL_RESTORE}
  local id,b,foe=bag(items,.2)
  T.same(items,{0,FULL_RESTORE},"the first one leaves the bag")
  eq(AI.item(b,foe),nil,"the second waits")
  b.trainer.party[2].hp=0
  eq(AI.item(b,foe),FULL_RESTORE,"for the last Pokémon")
  eq(AI.item(b,foe),nil,"and that was all")

  -- What is said and what it does.
  local function use(what,hp,change)
    local _,battle,mon=bag({},hp,change)
    local said={}
    battle.resume=nil
    battle._display=function(_,text,after) said[#said+1]=text if after then after() end end
    battle.actions={{kind="trainerItem",user=mon,item=what},{kind="residual"}}
    battle:_advance()
    return said,mon
  end
  local said,mon=use(HYPER_POTION,.1)
  check(said[1]:find("used") and said[1]:find("Hyper Potion") and #said==1,"the trainer uses one: "..said[1])
  eq(mon.hp,mon.maxHp,"it heals")
  said,mon=use(FULL_HEAL,1,function(_,foe_) foe_.status,foe_.sleep="sleep",2 end)
  check(said[2]:find("woke it up") and not mon.status,"and says what is cured: "..said[2])
  said,mon=use(X_ATTACK,1)
  check(said[2]:find("X Attack") and said[2]:find("raised") and mon.stages.attack==1,"or raised: "..said[2])
end

-- ------- a partner and roaming Pokémon

do
  local b=duel({PIDGEOT,50,{TACKLE}},nil,nil,nil,{PIDGEOT,50,{TACKLE}})
  local mate=b.allies[2]
  mate.hp=1
  mate.moves={Rules.move(cart,THUNDERBOLT,mate.pp),Rules.move(cart,TACKLE,mate.pp)}
  for i,species in ipairs({GOLEM,GYARADOS}) do
    local mon=Rules.mon(cart,species,50,nil,{SPLASH},20)
    mon.gender=0
    b:put(2,i,mon,b.enemySlots[i])
  end
  for i,mon in ipairs(b.partner.party) do if i>1 then mon.hp=0 end end
  b.turns=3
  local right=0
  for _=1,50 do
    local action=b:_decide(mate)
    if action.move and action.move.id==THUNDERBOLT and action.target==b.foes[2] then right=right+1 end
  end
  check(right>45,"the partner aims at the one it can beat: "..right)
  check(AI.item(b,mate)==nil,"and never uses items")
end

do
  local b=Battle.roamer(cart,player({record(PIDGEOT,50)}),{species=243,level=40,pid=7},0,function() end)
  b.random=random
  b.turns=1
  b.foe.volatile.arrived=0
  eq(b:_decide(b.foe).kind,"roamerFlee","a roaming Pokémon runs")
  b.foe.volatile.trapped=true
  check(b:_decide(b.foe).move,"but fights if it can't")
end

-- What Stockpile keeps is a record. Swallow and Spit Up ask how many times it
-- was used (a Battle Tower Pokémon with both once stopped the game).
do
  local PELIPPER,STOCKPILE,SPIT_UP,SWALLOW=279,254,255,256
  local b=Battle.trainer(cart,player({record(PIDGEOT,50)}),20,function() end)
  b.random=random
  local foe=Rules.mon(cart,PELIPPER,50,nil,{STOCKPILE,SPIT_UP,SWALLOW},20)
  b:put(2,1,foe,1)
  local wrong
  for count=1,3 do
    foe.volatile.stock={count=count,defense=count,specialDefense=count}
    for _,hp in ipairs({foe.maxHp,math.floor(foe.maxHp/2),1}) do
      foe.hp=hp
      for _,flags in ipairs({1,7,0xFFFFFFF}) do
        b.trainer.flags=flags
        local fair,action=pcall(b._decide,b,foe)
        wrong=wrong or not fair and action or not action.move and "no move"
      end
    end
  end
  check(not wrong,"what is stored is counted: "..tostring(wrong))
end

T.finish()
