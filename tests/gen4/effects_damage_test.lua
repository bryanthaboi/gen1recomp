-- Every attack with a side effect, a drain, recoil, more critical hits,
-- several hits or a hold, used once with fixed random numbers: what it does
-- and which messages it shows, from both sides.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/effects_damage_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold effects of attacks")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then print("SKIP effects_damage_test (set HEARTGOLD_ROM)") return end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local Ailments=require("src.core.game4.battle.Ailments")
local Battle=require("src.core.game4.battle.Battle")
local Rules=require("src.core.game4.battle.Rules")

-- Every chance comes up, nothing is critical, every other roll is the highest.
local function sure(n) return n==100 and 1 or n end
-- The same, but no chance comes up. Only for moves that can't miss.
local function never(n) return n end
-- These numbers one after the other.
local function rolls(list)
  local i=0
  return function(n)
    i=i+1
    return assert(list[i],"roll "..i.." of "..n.." was not expected")
  end
end
-- No ability, no weakness and enough HP for anything.
local function plain(mon)
  mon.ability,mon.primary,mon.secondary=0,9,9
  mon.maxHp,mon.hp,mon.level=400,400,30
  mon.attack,mon.defense,mon.specialAttack,mon.specialDefense=50,50,50,50
  mon.stages,mon.volatile,mon.status,mon.sleep,mon.item={},{},nil,nil,nil
  return mon
end
local function pair() return plain(Rules.mon(cart,19,30)),plain(Rules.mon(cart,19,30)) end
-- Uses a move and returns the numbers of the messages, what Rules.attack gave
-- as the message, and the value with it.
local function use(user,target,id,random,opts)
  local words,shown,_,value=Rules.attack(user,target,Rules.move(cart,id,user.pp),random or sure,opts)
  T.eq(type(words),"string","move "..id..": has English words")
  if type(shown)~="table" then return {shown},shown,value end
  if not shown.lines then return {shown.id},shown,value end
  local ids={}
  for i,line in ipairs(shown.lines) do ids[i]=type(line[2])=="table" and line[2].lines[1][2] or line[2] end
  return ids,shown,value
end

-- ------- every move

local toxic=Ailments.text.toxic and {79,"toxic"} or {63,"poison"}
local function hurt(user) return user.hp<user.maxHp end
local function has(status) return function(_,target) return target.status==status end end
local function drops(stat,by) return function(_,target) return target.stages[stat]==-(by or 1) end end
local function raised(...)
  local list={...}
  return function(user)
    for _,row in ipairs(list) do if user.stages[row[1]]~=row[2] then return false end end
    return true
  end
end
local function flinches(_,target) return target.volatile.flinch==true end
local function held(_,target) return target.volatile.wrap==6 end
local five={{"attack",1},{"defense",1},{"speed",1},{"specialAttack",1},{"specialDefense",1}}
-- By effect: the messages (or a list by move) and what must be true after it.
local expected={
  [2]={{63},has("poison")},[3]={{82},function(user) return user.hp>100 end},[4]={{85},has("burn")},
  [5]={{101},has("freeze")},[6]={{120},has("paralyze")},
  [8]={{139},function(user) return user.hp>100 end},
  [29]={{46}},[31]={{},flinches},[36]={{120},has("paralyze")},
  [42]={{[20]={235},[35]={248},[83]={242},[128]={255},[328]={245},[463]={1247}},held,true},
  [43]={{}},[44]={{46}},[45]={{}},[48]={{279},hurt},
  [68]={{762},drops("attack")},[69]={{762},drops("defense")},[70]={{762},drops("speed")},
  [71]={{762},drops("specialAttack")},[72]={{762},drops("specialDefense")},[73]={{762},drops("accuracy")},
  [76]={{156},function(_,target) return target.volatile.confused==5 end},
  [77]={{63,46},has("poison")},[104]={{46}},[125]={{85},has("burn")},
  [138]={{750},raised({"defense",1})},[139]={{750},raised({"attack",1})},
  [140]={{750,750,750,750,750},raised(unpack(five))},
  [146]={{},flinches},[150]={{},flinches},
  [182]={{762,762},raised({"attack",-1},{"defense",-1})},[197]={{762},drops("accuracy")},
  [198]={{279},hurt},[200]={{85},has("burn")},[202]={{toxic[1]},has(toxic[2])},
  [204]={{765},raised({"specialAttack",-2})},[209]={{63},has("poison")},
  [218]={{762},raised({"speed",-1})},[229]={{762,762},raised({"defense",-1},{"specialDefense",-1})},
  [253]={{279,85},function(user,target) return hurt(user) and target.status=="burn" end},
  [260]={{101},has("freeze")},[261]={{242},held},
  [262]={{279,120},function(user,target) return hurt(user) and target.status=="paralyze" end},
  [267]={{},function(_,target) return not target.volatile.confused end},[269]={{279},hurt},
  [271]={{765},drops("specialDefense",2)},
  [273]={{85},function(_,target) return target.status=="burn" and target.volatile.flinch end},
  [274]={{101},function(_,target) return target.status=="freeze" and target.volatile.flinch end},
  [275]={{120},function(_,target) return target.status=="paralyze" and target.volatile.flinch end},
  [276]={{750},raised({"specialAttack",1})},
}
local count,byEffect=0,{}
for id=1,467 do
  local move=Rules.move(cart,id,{})
  local row=expected[move.effect]
  if row and move.category~=2 then
    count,byEffect[move.effect]=count+1,true
    local user,target=pair()
    user.hp=100
    user.maxHp=move.effect==3 and 400 or move.effect==8 and 400 or 100
    if move.effect==8 then target.status="sleep" end
    local ids=row[3] and row[1][id] or row[1]
    local shown=use(user,target,id)
    if #ids==0 then ids={nil} end
    T.same(shown,ids,"messages of move "..id)
    T.check(target.hp<400,"move "..id.." does damage")
    T.check(not row[2] or row[2](user,target),"what move "..id.." leaves behind")
  end
end
for number in pairs(expected) do T.check(byEffect[number],"a move has effect "..number) end
T.eq(count,157,"moves with these effects")

-- ------- what is shown

local function player()
  return {name="Test",trainerId=1,sprite=0,map=60,x=0,z=0,seen={},caught={},inventory={},settings={1,0,1},box={},
    starter=158,badgeSet={},party={{species=158,level=30,isStarter=true}}}
end
-- Each message has a page of two rows to itself.
local function page(b,list)
  local out={}
  for i,row in ipairs(list) do
    local text=b:_text(row[1],row[2])
    local short=not text:find("\n",1,true)
    out[i]=text..(short and i<#list and "\n" or "")
  end
  return table.concat(out,"\n")
end
for side,name in ipairs({"ally","foe"}) do
  local b=Battle.new(cart,player(),19,5)
  local user,target=plain(b[name]),plain(b[name=="ally" and "foe" or "ally"])
  b.random=sure
  local mine,theirs=side-1,2-side
  local function shows(label,id,list)
    local _,line=b:_attack(user,target,Rules.move(cart,id,user.pp))
    T.eq(line,#list>0 and page(b,list) or nil,label.." from the "..name)
    plain(user) plain(target)
  end
  shows("Double-Edge",38,{{279+mine,user.name}})
  shows("Giga Drain",202,{{82+theirs,target.name}})
  shows("Superpower",276,{{762+mine,{user.name,Rules.statName(cart,"attack")}},
    {762+mine,{user.name,Rules.statName(cart,"defense")}}})
  target.primary,target.secondary=10,10
  shows("Close Combat after a plain hit",370,{{762+mine,{user.name,Rules.statName(cart,"defense")}},
    {762+mine,{user.name,Rules.statName(cart,"specialDefense")}}})
  target.primary,target.secondary=11,11
  shows("Volt Tackle",344,{{780},{279+mine,user.name},{120+theirs,target.name}})
  T.eq(b.outcome,780,"the picture follows the first message")
  shows("Metal Claw",232,{{750+mine,{user.name,Rules.statName(cart,"attack")}}})
  T.eq(b.outcome,750,"the arrow rises over the user")
  shows("Hammer Arm",359,{{762+mine,{user.name,Rules.statName(cart,"speed")}}})
  T.check(b.outcome==762 and b.look.about==user,"the arrow falls over the user")
  target.primary,target.secondary=12,12
  shows("Aurora Beam",62,{{780},{762+theirs,{target.name,Rules.statName(cart,"attack")}}})
  T.eq(b.outcome,762,"the arrow falls on the target")
  target.primary,target.secondary=7,7
  shows("Jump Kick at a Ghost",26,{{27+theirs,target.name},{268+mine,user.name}})
  T.eq(b.outcome,27,"nothing is played")
  target.primary,target.secondary=4,4
  shows("Bonemerang",155,{{46,"2"}})
end

-- ------- how much, and when not

local function dealt(target) return 400-target.hp end
-- Recoil and draining count what was really taken.
for _,row in ipairs({{36,4},{38,3},{457,2},{394,3},{344,3}}) do
  local user,target=pair()
  use(user,target,row[1])
  T.eq(400-user.hp,math.max(1,math.floor(dealt(target)/row[2])),"recoil of move "..row[1])
  user,target=pair()
  target.hp=9
  use(user,target,row[1])
  T.eq(400-user.hp,math.max(1,math.floor(9/row[2])),"recoil of move "..row[1].." on the last HP")
  for _,ability in ipairs({69,98}) do -- Rock Head, Magic Guard
    user,target=pair()
    user.ability=ability
    use(user,target,row[1])
    T.eq(user.hp,400,"no recoil of move "..row[1].." with ability "..ability)
  end
end
do
  local user,target=pair()
  user.hp=100
  use(user,target,202)
  T.eq(user.hp-100,math.floor(dealt(target)/2),"Giga Drain gives half")
  user,target=pair()
  user.hp,target.hp=100,1
  use(user,target,71)
  T.eq(user.hp,101,"Absorb gives at least one")
  user,target=pair()
  target.ability=64
  T.same(use(user,target,202),{720},"Liquid Ooze")
  T.eq(400-user.hp,math.floor(dealt(target)/2),"hurts instead")
  user,target=pair()
  user.ability,target.ability=98,64
  T.same(use(user,target,202),{nil},"but not through Magic Guard")
  T.eq(user.hp,400,"and no HP is lost")
  local weak=pair()
  local _,first=pair()
  use(weak,first,38)
  local strong,second=pair()
  strong.ability=120
  use(strong,second,38)
  T.check(dealt(second)>dealt(first)*1.15,"Reckless strengthens Double-Edge")
  -- Struggle has a cost of its own, even with Rock Head.
  user,target=pair()
  user.ability=69
  local struggle={name="Struggle",category=0,power=50,type=-1,accuracy=0,priority=0,target=0,contact=true,protectable=true}
  local _,shown=Rules.attack(user,target,struggle,sure)
  T.same({shown,user.hp},{279,300},"Struggle")
end

-- Jump Kick crashes whenever it doesn't land.
do
  local kick=Rules.move(cart,26,{})
  local user,target=pair()
  use(user,target,26)
  local full=dealt(target)
  user,target=pair()
  -- Misses, then no critical hit and the highest damage.
  local ids,shown=use(user,target,26,rolls({100,16,16}))
  T.same({ids[1],ids[2],shown.id},{12,268,12},"a missed Jump Kick")
  T.same({400-user.hp,target.hp},{math.floor(full/2),400},"costs half of what it would have done")
  user,target=pair()
  target.maxHp,target.hp=20,20
  use(user,target,26,rolls({100,16,16}))
  T.eq(user.hp,390,"at most half of the target's HP")
  user,target=pair()
  target.volatile.protected=true
  T.same(use(user,target,26),{15,268},"against Protect")
  user,target=pair()
  target.primary=7
  T.same(use(user,target,26),{27,268},"against a Ghost")
  T.eq(user.hp,200,"half of the target's HP")
  user,target=pair()
  user.ability=98
  T.same(use(user,target,26,rolls({100})),{12},"Magic Guard doesn't crash")
  user,target=pair()
  user.hp=1
  use(user,target,26,rolls({100,16,16}))
  T.eq(user.hp,0,"the crash can make the user faint")
  T.eq(kick.effect,45,"Jump Kick")
end

-- Every hit is rolled for itself.
do
  local user,target=pair()
  -- Double Kick: lands, then critical and highest, then neither.
  local ids,shown=use(user,target,24,rolls({1,1,16,16,1}))
  T.same(ids,{774,46},"one of two hits is critical")
  T.eq(#shown.dealt,2,"both are known")
  T.check(shown.dealt[1]>shown.dealt[2]*2,"with their own damage")
  T.eq(dealt(target),shown.dealt[1]+shown.dealt[2],"and add up")
  user,target=pair()
  target.primary,target.secondary=0,0
  T.same(use(user,target,24),{780,46},"the effectiveness comes once, before the number of hits")
  local seen={}
  for a=1,4 do for b=1,4 do
    user,target=pair()
    local rest={1,a}
    if a>2 then rest[3]=b end
    for _=1,10 do rest[#rest+1]=16 end
    local _,_,n=use(user,target,3,rolls(rest))
    seen[n]=(seen[n] or 0)+1
  end end
  T.same({seen[2],seen[3],seen[4],seen[5]},{6,6,2,2},"two to five hits at 6, 6, 2 and 2 in 16")
  user,target=pair()
  user.ability=92
  T.eq(select(3,use(user,target,3)),5,"Skill Link always hits five times")
  user,target=pair()
  target.hp=1
  T.eq(select(3,use(user,target,3)),1,"the hits end when the target faints")
  -- Twineedle can poison with either hit.
  user,target=pair()
  T.same(use(user,target,41,rolls({1,16,16,100,16,16,20})),{63,46},"Twineedle poisons with the second hit")
  -- Triple Kick aims again for each kick, which gets stronger.
  user,target=pair()
  _,shown,_=use(user,target,167,rolls({1,1,16,16,1,1,16,1,1,16}))
  T.eq(#shown.dealt,3,"three kicks")
  T.check(shown.dealt[1]<shown.dealt[2] and shown.dealt[2]<shown.dealt[3],"each stronger than the last")
  user,target=pair()
  target.primary,target.secondary=0,0
  ids,shown=use(user,target,167,rolls({1,16,16,1,16,16,100}))
  T.same({ids[1],ids[2],shown.lines[2][4]},{780,46,2},"the third one misses")
  user,target=pair()
  T.same(use(user,target,167,rolls({100})),{12},"the first one misses")
  -- What touching the target does can end it.
  user,target=pair()
  target.ability=27
  ids,shown=use(user,target,3,rolls({1,4,4,16,16,1,3,2}))
  T.same({ids[1],ids[2],shown.lines[2][4],user.status},{50,46,1,"sleep"},"Effect Spore puts the user to sleep after one hit")
end

-- The order after one hit: critical, effectiveness, extra effect, ability.
do
  local user,target=pair()
  target.ability,target.primary,target.secondary=9,11,11
  T.same(use(user,target,9,rolls({1,1,16,1,1})),{774,780,120,123},"ThunderPunch against Static")
  T.eq(user.status,"paralyze","both are paralysed")
  user,target=pair()
  target.volatile.rage=true
  T.same(use(user,target,36),{279,363},"rage comes after recoil")
  user,target=pair()
  target.ability=83
  T.same(use(user,target,33,rolls({1,1,16})),{774,1093},"Anger Point follows the critical hit")
  T.eq(target.stages.attack,6,"and gives everything")
  user,target=pair()
  target.status="freeze"
  T.same(use(user,target,394),{279,114},"a fire attack thaws its target last")
  T.eq(target.status,nil,"which is well and not burned")
end

-- Who is spared.
do
  local user,target=pair()
  use(user,target,188,never)
  T.eq(target.status,nil,"the chance has to come up")
  for _,id in ipairs({188,424,249,60,448}) do
    user,target=pair()
    target.ability=19
    T.same(use(user,target,id),{nil},"Shield Dust keeps off move "..id)
    T.check(not target.status and not target.volatile.flinch,"and its owner is well")
  end
  user,target=pair()
  target.ability=19
  T.same(use(user,target,451),{750},"Shield Dust is no matter to the user of Charge Beam")
  user,target=pair()
  target.ability=39
  use(user,target,157)
  T.eq(target.volatile.flinch,nil,"Inner Focus doesn't flinch")
  user,target=pair()
  target.hp=1
  T.same(use(user,target,276),{762,762},"Superpower tires even when the target faints")
  user,target=pair()
  target.hp=1
  T.same(use(user,target,232),{750},"Metal Claw too")
  user,target=pair()
  target.hp=1
  T.same(use(user,target,188),{nil},"but nobody poisons the fainted")
  user,target=pair()
  target.hp=1
  T.same(use(user,target,20),{nil},"or binds them")
  user,target=pair()
  target.volatile.wrap=2
  T.same(use(user,target,250),{nil},"a bound target is not bound again")
  T.eq(target.volatile.wrap,2,"or for longer")
  user,target=pair()
  user.volatile.guard=3
  T.same(use(user,target,315),{765},"Mist doesn't stop what the user does to itself")
  user,target=pair()
  user.stages.attack=-6
  T.same(use(user,target,276),{762},"a stat at the bottom says nothing")
  T.eq(user.stages.attack,-6,"and stays")
  -- Serene Grace: 10 percent becomes 20, for the fangs' two rolls too.
  user,target=pair()
  user.ability=32
  use(user,target,53,rolls({1,16,16,20}))
  T.eq(target.status,"burn","Serene Grace doubles the chance")
  user,target=pair()
  use(user,target,53,rolls({1,16,16,20}))
  T.eq(target.status,nil,"others need 10 or less")
  user,target=pair()
  user.ability=32
  use(user,target,422,rolls({1,16,16,21,20}))
  T.same({target.status,target.volatile.flinch},{nil,true},"a fang can do one without the other")
end

-- Weather and ground.
do
  local user,target=pair()
  use(user,target,58,sure,{weather="sun"})
  T.eq(target.status,nil,"nobody freezes in the sun")
  user,target=pair()
  T.same(use(user,target,59,rolls({16,16,100}),{weather="hail"}),{nil},"Blizzard always hits in hail")
  T.check(target.hp<400,"without a roll")
  user,target=pair()
  T.same(use(user,target,59,rolls({100})),{24},"a miss on several names who got away")
  for terrain,row in pairs({[0]={762,"accuracy"},[2]={47,"sleep"},[5]={},[7]={762,"attack"},[8]={101,"freeze"},
      [9]={120,"paralyze"},[10]={762,"speed"},[11]={762,"evasion"}}) do
    user,target=pair()
    T.same(use(user,target,290,sure,{battle={terrain=terrain}}),{row[1]},"Secret Power on ground "..terrain)
    T.check(row[1]==762 and target.stages[row[2]]==-1 or row[1]~=762 and target.status==row[2],"what it does there")
    T.eq(target.volatile.flinch,terrain==5 or nil,"who flinches on ground "..terrain)
  end
  -- Tri Attack picks one of three.
  for i,status in ipairs({"burn","freeze","paralyze"}) do
    user,target=pair()
    use(user,target,161,rolls({1,16,16,20,i}))
    T.eq(target.status,status,"Tri Attack "..i)
  end
  -- Chatter, without a recording: only the lowest of a hundred, only Chatot.
  user,target=pair()
  user.species=441
  T.same(use(user,target,448,rolls({1,16,16,1,4})),{156},"Chatot confuses")
  user,target=pair()
  user.species=441
  T.same(use(user,target,448,rolls({1,16,16,2})),{nil},"almost never")
end

-- More critical hits: one in eight, and in three with Focus Energy.
do
  for _,id in ipairs({152,238,299,342,400,440,444}) do
    local asked={}
    local user,target=pair()
    use(user,target,id,function(n) asked[#asked+1]=n return n==100 and 1 or n end)
    T.eq(asked[2],8,"move "..id.." is critical one time in eight")
    asked={}
    user,target=pair()
    user.volatile.focus=true
    use(user,target,id,function(n) asked[#asked+1]=n return n==100 and 1 or n end)
    T.eq(asked[2],3,"move "..id.." after Focus Energy")
  end
end
T.finish()
