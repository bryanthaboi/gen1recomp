-- Moves that go on from one turn to the next, answer another one, use another
-- one or move items about, played through the menus' own functions.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/effects_carry_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold moves that last")
local Battle=require("src.core.game4.battle.Battle")
local Carry=require("src.core.game4.battle.Carry")
local Holding=require("src.core.game4.battle.Holding")
local Rules=require("src.core.game4.battle.Rules")

local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then T.finish() return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()

-- ------- playing turns

local SPLASH,TACKLE,PROTECT=150,33,283
local function squeeze(text) return (tostring(text):gsub("%s+"," "):gsub("^ ",""):gsub(" $","")) end
local function party(...)
  local list={}
  for i,row in ipairs({...}) do
    list[i]={species=row[1],level=row[2] or 30,moves=row[3] or {SPLASH},pid=0,gender=row.gender or 0,ability=row.ability,
      ivs={15,15,15,15,15,15},ot="Ethan",otId=1,status=row.status,hp=row.hp}
  end
  return {name="Ethan",trainerId=1,sprite=0,map=33,money=0,party=list,box={},seen={},caught={},flags={},
    settings={1,1,1},inventory={},badges=8,badgeSet={}}
end
local function teach(mon,...)
  mon.moves,mon.pp={},{}
  for i,id in ipairs({...}) do mon.moves[i]=Rules.move(cart,id,mon.pp) end
end
-- Rattata, slow, against a wild Snorlax, slower, unless told otherwise.
local function wild(moves,foeMove,foe,mine)
  local lead={mine and mine[1] or 19,mine and mine[2] or 50,moves}
  for k,v in pairs(mine or {}) do if type(k)=="string" then lead[k]=v end end
  local b=Battle.new(cart,party(lead,{16,50}),foe or 143,50)
  b.random=function(n) return n>1 and 2 or 1 end
  b.foe.ability,b.foe.gender,b.foe.nature=0,1,nil
  Holding.give(cart,nil,b.foe,nil)
  if not (mine and mine.ability) then b.ally.ability=0 end
  teach(b.foe,foeMove or SPLASH)
  return b
end
-- Everything that is shown until the next command or the end.
local function shown(b)
  local lines={}
  for _=1,200 do
    if b.phase=="choose" and not b.resume then break end
    if b.message and b.message~="" then lines[#lines+1]=squeeze(b.message) end
    if b.phase=="result" then break end
    b.anim,b.printer=nil,nil
    b:_advance()
  end
  return lines
end
local function turn(b,index)
  b:_act(b.ally.moves[index or 1])
  return shown(b)
end
local function text(b,id,...) return squeeze(b:_text(id,{...})) end

-- What a turn is expected to say: "A19" and "F19" are "used" for either side,
-- with 1 or 2 behind a colon in a double battle, and {id,names...} is a
-- message with the wording's offset in it. "A" and "F" alone are names, and
-- "m19", "i149" and "t4" are a move, an item and a type.
local function who(b,key)
  local side,slot=key:match("^([AF]).-:?(%d?)$")
  slot=key:match(":(%d)$") or slot~="" and not key:match("^[AF]%d+$") and slot or "1"
  return b:monAt(side=="A" and 1 or 2,tonumber(slot))
end
local function expected(b,names,item)
  if type(item)=="string" then
    local id=tonumber(item:match("^[AF](%d+)"))
    local mon=names[item:sub(1,1)..(item:match(":(%d)$") or "1")]
    return squeeze(Rules.message(cart,3,3*id+mon.side,mon.name,true))
  end
  local list={}
  for i=2,#item do
    local value=tostring(item[i])
    local kind,number=value:match("^([mit])(%d+)$")
    if names[value] then value=names[value].name
    elseif names[value.."1"] then value=names[value.."1"].name
    elseif kind=="m" then value=Rules.message(cart,750,tonumber(number))
    elseif kind=="i" then value=Holding.name(cart,tonumber(number))
    elseif kind=="t" then value=Rules.message(cart,735,tonumber(number)) end
    list[#list+1]=value
  end
  return text(b,item[1],unpack(list))
end
local function names(b)
  local list={}
  for _,place in ipairs(b:places()) do
    list[(place.side==1 and "A" or "F")..place.slot]={name=place.mon.name,side=b:side(place.mon)}
  end
  return list
end
-- Splash is what the others do.
local function heard(b,lines)
  local out,skip={},{[text(b,795)]=true}
  for _,mon in ipairs(b:mons()) do
    skip[squeeze(Rules.message(cart,3,3*SPLASH+b:side(mon),mon.name,true))]=true
  end
  for _,line in ipairs(lines) do if not skip[line] then out[#out+1]=line end end
  return out
end
-- A long message takes two pages, which is all the same here.
local function joined(list) return (table.concat(list," "):gsub(" / "," ")) end
local function plays(title,b,turns,prepare)
  for i,want in ipairs(turns) do
    if prepare then prepare(b,i) end
    local known,out=names(b),{}
    for j,item in ipairs(want) do out[j]=expected(b,known,item) end
    local rolling=b.ally.volatile.rolling
    local lines
    if rolling then
      b:_select()
      lines=shown(b)
    else lines=turn(b) end
    T.eq(joined(heard(b,lines)),joined(out),title..", turn "..i)
  end
  return b
end
local function hp(b) return b.foe.maxHp-b.foe.hp end
-- The player's Pokémon in the middle of something: its record too.
local function mine(b,fields)
  for key,value in pairs(fields) do b.player.party[1][key],b.ally[key]=value,value end
  if fields.item then Holding.hold(cart,b.ally,fields.item) end
  return b
end

-- ------- two turns

for id,ready in pairs({[13]=211,[19]=223,[76]=214,[91]=226,[143]=220,[291]=229,[340]=232}) do
  local b=wild({id})
  b.foe.ability=39 -- Inner Focus
  plays("move "..id,b,{{{ready,"A"}},id==340 and {"A340",{121,"F"}} or {"A"..id}},function(_,i)
    if i==2 then
      T.eq(b.foe.hp,b.foe.maxHp,"it only gets ready first")
      T.eq(b.ally.pp[tostring(id)],b.ally.moves[1].maxPP-1,"and has paid for it")
    end
  end)
  T.check(b.foe.hp<b.foe.maxHp,"and strikes then")
  T.eq(b.ally.pp[tostring(id)],b.ally.moves[1].maxPP-1,"for the same PP")
  T.eq(b.ally.volatile.rolling,nil,"and is free again")
end
plays("Skull Bash",wild({130}),{{{217,"A"},{750,"A",Rules.statName(cart,"defense")}},{"A130"}})
do
  local b=wild({76})
  b.weather="sun"
  plays("Solar Beam in the sun",b,{{"A76",{808}}})
  b=mine(wild({130}),{item=271})
  plays("a Power Herb",b,{{{217,"A"},{750,"A",Rules.statName(cart,"defense")},{1251,"A","i271"},"A130"},
    {{217,"A"},{750,"A",Rules.statName(cart,"defense")}}})
  T.eq(b.player.party[1].item,nil,"is gone")
  -- Whoever is kept from moving starts over.
  b=wild({19})
  plays("Fly",b,{{{223,"A"}}})
  b.ally.volatile.flinch=true
  plays("Fly, interrupted",b,{{{181,"A"}},{{223,"A"}}})
end
-- Out of reach, except for a few.
for _,row in ipairs({{19,TACKLE,false},{19,89,false},{19,16,true},{19,239,true},{19,129,false},{91,89,true},{91,16,false},
    {291,57,true},{291,250,true},{291,89,false},{91,TACKLE,false}}) do
  local b=mine(wild({row[1]},row[2]),{hp=300,maxHp=300})
  turn(b)
  T.eq(b.ally.hp<300,row[3],("move %d %s someone using move %d"):format(row[2],row[3] and "reaches" or "misses",row[1]))
end
do
  local b=wild({19},TACKLE)
  b.foe.ability=99
  turn(b)
  T.check(b.ally.hp<b.ally.maxHp,"No Guard finds everyone")
  b=wild({19})
  teach(b.foe,356) -- Gravity
  plays("Gravity",b,{{{223,"A"},"F356",{997},{998,"A"}}})
  T.eq(b.ally.volatile.rolling,nil,"brings it down")
  b=wild({467},182,16)
  plays("Shadow Force",b,{{"F182",{PROTECT,"F"},{1082,"A"}}},function() b.foe.speed=1 end)
  b.foe.volatile.protectChain=0
  b.foe.primary,b.foe.secondary=8,8
  plays("Shadow Force",b,{{"F182",{PROTECT,"F"},"A467",{779},{1244,"F"}}})
  T.check(b.foe.hp<b.foe.maxHp,"goes through Protect")
end

plays("Hyper Beam",wild({63}),{{"A63"},{{360,"A"}},{"A63"}})
do
  local b=wild({63},182)
  plays("Hyper Beam against Protect",b,{{"F182",{PROTECT,"F"},"A63",{16,"F"}}})
  T.eq(b.ally.volatile.rolling,nil,"needs no rest")
end

-- ------- on and on

do
  local b=wild({200})
  plays("Outrage",b,{{"A200"},{"A200"},{"A200",{338,"A"}}})
  T.check(b.ally.volatile.confused>0,"and it is confused")
  T.eq(b.ally.pp["200"],b.ally.moves[1].maxPP-1,"for one PP")
  b=wild({253})
  b.foe.speed,b.foe.status,b.foe.sleep=1000,"sleep",4
  plays("Uproar",b,{{{300,"F"},"A253",{308,"A"},{306,"F"},{311,"A"}},{"A253",{311,"A"}},{"A253",{311,"A"}},
    {"A253",{314,"A"}}})
  b=wild({253},147)
  plays("Uproar",b,{{"A253",{308,"A"},"F147",{323,"A"},{311,"A"}}},function() b.foe.speed=1 end)
end
do
  local b=wild({117})
  plays("Bide",b,{{"A117"},{{332,"A"}},{{335,"A"},{796}}})
  b=mine(wild({117},TACKLE),{hp=300,maxHp=300})
  b.ally.speed=1000
  plays("Bide",b,{{"A117","F33"},{{332,"A"},"F33"},{{335,"A"},"F33"}},function(_,i)
    if i==3 then b.lost=300-b.ally.hp end
  end)
  T.eq(hp(b),2*b.lost,"it gives back twice what it took")
  b=wild({205})
  b.foe.hp,b.foe.maxHp=2000,2000
  local dealt={}
  for i=1,6 do
    local old=b.foe.hp
    if b.ally.volatile.rolling then b:_select() shown(b) else turn(b) end
    dealt[i]=old-b.foe.hp
  end
  T.check(dealt[5]>13*dealt[1] and dealt[6]==dealt[1],"Rollout doubles four times and starts over: "..table.concat(dealt," "))
  b=wild({210,33})
  b.foe.hp,b.foe.maxHp=2000,2000
  for i=1,7 do turn(b) if i==2 then T.eq(b.ally.volatile.cuts,2,"Fury Cutter counts") end end
  T.eq(b.ally.volatile.cuts,5,"up to five")
  turn(b,2)
  T.eq(b.ally.volatile.cuts,nil,"until something else is used")
end

-- ------- answering

do
  local b=wild({68},TACKLE)
  plays("Counter",b,{{"F33","A68"}})
  T.eq(hp(b),2*(b.ally.maxHp-b.ally.hp),"twice what was taken")
  plays("Counter for nothing",wild({68}),{{"A68",{796}}})
  plays("Counter against a special attack",wild({68},55),{{"F55","A68",{796}}})
  b=wild({243},55)
  plays("Mirror Coat",b,{{"F55","A243"}})
  T.eq(hp(b),2*(b.ally.maxHp-b.ally.hp),"twice what was taken")
  b=wild({368},TACKLE)
  b.foe.speed=1000
  plays("Metal Burst",b,{{"F33","A368"}})
  T.eq(hp(b),math.floor(1.5*(b.ally.maxHp-b.ally.hp)),"half as much again")
  plays("Metal Burst, too early",wild({368},TACKLE),{{"A368",{796},"F33"}})
  b=wild({252})
  plays("Fake Out",b,{{"A252",{182,"F"}},{"A252",{796}}},function(_,i) if i==1 then b.ally.volatile.arrived=0 end end)
end
for _,row in ipairs({{277,TACKLE,"coat"},{289,TACKLE,"snatch"}}) do
  local b=wild({row[1]},row[2])
  b.foe.speed=1000 b.foe.moves[1].priority=5
  plays("move "..row[1].." with nobody left",b,{{"F33","A"..row[1],{796}}})
end
do
  local b=wild({277},86)
  plays("Magic Coat",b,{{"A277",{571,"A"},"F86",{575,"F","m86"},{121,"F"}}})
  T.check(b.foe.status=="paralyze" and not b.ally.status,"it comes back")
  plays("Magic Coat lets this through",wild({277},TACKLE),{{"A277",{571,"A"},"F33"}})
  b=wild({289},14)
  plays("Snatch",b,{{"A289",{577,"A"},"F14",{581,"A","F"},{753,"A",Rules.statName(cart,"attack")}}})
  T.same({b.ally.stages.attack,b.foe.stages.attack},{2,nil},"it is the snatcher's now")
  b=wild({289},105)
  mine(b,{hp=20})
  b.foe.hp=20
  turn(b)
  T.check(b.ally.hp>20 and b.foe.hp==20,"healing too")
end
do
  local b=wild({12})
  local lines=turn(b)
  T.eq(lines[2],text(b,775),"a one-hit KO")
  T.eq(b.foe.hp,0,"is one")
  b=wild({12})
  b.foe.volatile.enduring=true
  b.ally.speed=1000
  lines=turn(b)
  T.eq(lines[2],text(b,446,b.foe.name),"which can be endured")
end

-- ------- later

for _,row in ipairs({{248,472},{353,478}}) do
  local b=wild({row[1]})
  local move="m"..row[1]
  plays("move "..row[1],b,{{"A"..row[1],row[2]==478 and {478,"A",move} or {472,"A"}},{"A"..row[1],{796}},
    {"A"..row[1],{796},{476,"F",move}},{"A"..row[1],row[2]==478 and {478,"A",move} or {472,"A"}}},function(_,i)
      if i==3 then T.eq(b.foe.hp,b.foe.maxHp,"nothing yet") end
      if i==4 then T.check(b.foe.hp<b.foe.maxHp,"now it lands") end
    end)
end

-- ------- another move

do
  plays("Mirror Move",mine(wild({119},TACKLE),{hp=300,maxHp=300}),{{"A119",{798},"F33"},{"A119","A33","F33"}})
  plays("Copycat",mine(wild({383},TACKLE),{hp=300,maxHp=300}),{{"A383",{796},"F33"},{"A383","A33","F33"}})
  local Rng=require("src.core.game4.Rng")
  Rng.seed(1)
  local b=mine(wild({382},TACKLE),{hp=300,maxHp=300})
  plays("Me First",b,{{"A382","A33","F33"}})
  local first=hp(b)
  Rng.seed(1)
  b=mine(wild({TACKLE},TACKLE),{hp=300,maxHp=300})
  turn(b)
  T.check(math.abs(first-1.5*hp(b))<=2,"it hits half as hard again")
  plays("Me First without an attack",wild({382}),{{"A382",{796}}})
  plays("Nature Power",wild({267}),{{"A267",{490,"m267","m89"},"A89"}})
  b=wild({274})
  b.player.party[2].moves={TACKLE,118,214}
  plays("Assist",b,{{"A274","A33"}})
  b=wild({274})
  b.player.party[2].moves={118,214}
  plays("Assist, with nothing to use",b,{{"A274",{796}}})
  plays("Sleep Talk awake",wild({214,TACKLE}),{{"A214",{796}}})
  b=mine(wild({214,19,TACKLE}),{status="sleep",sleep=4})
  plays("Sleep Talk",b,{{{299,"A"},"A214","A33"}})
  b=mine(wild({214,19}),{status="sleep",sleep=4})
  plays("Sleep Talk with only Fly",b,{{{299,"A"},"A214",{796}}})
  b=mine(wild({173}),{status="sleep",sleep=4})
  b.foe.ability=39
  plays("Snore",b,{{{299,"A"},"A173"}})
  plays("Snore awake",wild({173}),{{"A173",{796}}})
  -- Metronome can come up with a move that takes two turns.
  b=wild({118})
  local real=Rules.metronomeMove
  local Moves=require("src.core.game4.battle.Moves")
  local metronome=Moves.metronome
  Moves.metronome=function() return 19 end
  plays("Metronome",b,{{"A118",{223,"A"}},{"A19"}})
  Moves.metronome=metronome
  T.eq(b.ally.pp["118"],b.ally.moves[1].maxPP-1,"for one PP")
  T.eq(real,metronome,"which is left as it was")
  b=mine(wild({166},TACKLE),{hp=300,maxHp=300})
  plays("Sketch",b,{{"A166",{796},"F33"}})
  b=mine(wild({166},TACKLE),{hp=300,maxHp=300})
  b.foe.speed=1000
  plays("Sketch",b,{{"F33","A166",{385,"A","m33"}}})
  T.eq(b.player.party[1].moves[1],TACKLE,"it stays in the party")
  T.eq(b.player.party[1].pp["33"],35,"with all its PP")
  b=wild({387,TACKLE})
  plays("Last Resort too early",b,{{"A387",{796}}})
  turn(b,2)
  plays("Last Resort",b,{{"A387"}})
end

-- ------- another type

do
  local b=wild({160,85})
  plays("Conversion",b,{{"A160",{178,"A","t13"}},{"A160",{796}}})
  T.same({b.ally.primary,b.ally.secondary},{13,13},"it is of that type")
  b=wild({176},TACKLE)
  b.foe.speed=1000
  plays("Conversion 2",b,{{"F33","A176",{178,"A","t7"}}})
  plays("Conversion 2 before anything",wild({176}),{{"A176",{796}}})
  b=wild({293})
  b.terrain=2
  plays("Camouflage",b,{{"A293",{178,"A","t12"}},{"A293",{796}}})
end

-- ------- items

local function holding(moves,mineItem,theirs,ability)
  local b=wild(moves)
  mine(b,{item=mineItem})
  b.foe.ability=ability or 0
  Holding.give(cart,nil,b.foe,theirs)
  return b
end
do
  local b=holding({168},nil,149)
  plays("Thief",b,{{"A168",{402,"A","F","i149"}},{"A168"}})
  T.eq(b.player.party[1].item,149,"keeps what it took")
  plays("Thief with full hands",holding({168},155,149),{{"A168"}})
  plays("Thief against Sticky Hold",holding({168},nil,149,60),
    {{"A168",{715,"F",Rules.message(cart,720,60),"m168"}}})
  b=wild({SPLASH},168)
  mine(b,{item=149})
  turn(b)
  T.eq(b.player.party[1].item,149,"nobody steals from the player")
  b=holding({282},nil,149)
  plays("Knock Off",b,{{"A282",{553,"A","F","i149"}},{"A282"}})
  T.check(Holding.of(b,b.foe)==nil and b.foe.item==149,"it is only lost for the battle")
  b=wild({SPLASH},282)
  mine(b,{item=149})
  b.foe.speed=1000
  turn(b)
  b.ally.status,b.player.party[1].status="paralyze","paralyze"
  turn(b)
  T.eq(b.ally.status,"paralyze","a Berry that was knocked off isn't eaten")
  T.eq(b.player.party[1].item,149,"and is there again after the battle")
  b=holding({271},155,149)
  plays("Trick",b,{{"A271",{510,"A"},{513,"A","i149"},{514,"F","i155"}}})
  T.same({b.player.party[1].item,b.foe.item},{149,155},"they trade")
  plays("Trick with nothing",holding({271}),{{"A271",{796}}})
  plays("Trick with a letter",holding({271},137,149),{{"A271",{796}}})
  b=holding({365},nil,155)
  mine(b,{hp=60})
  plays("Pluck",b,{{"A365",{1141,"A","i155"},{899,"A","i155"}}})
  T.same({b.ally.hp,b.foe.item},{70,nil},"ten HP from its Berry")
  b=holding({374},273)
  plays("Fling",b,{{"A374",{1144,"A","i273"},{86,"F"},{96,"F"}},{"A374",{796},{96,"F"}}})
  b=holding({278,374},273)
  turn(b,2)
  b.foe.status=nil
  plays("Recycle",b,{{"A278",{589,"A","i273"},{1171,"A","i273"}},{"A278",{796},{95,"A"}}})
  T.eq(b.player.party[1].item,273,"it is back")
  b=holding({278,SPLASH},149)
  mine(b,{status="paralyze"})
  b.random=function(n) return n end
  turn(b,2)
  T.eq(b.player.party[1].item,nil,"the Berry is eaten")
  plays("Recycle",b,{{"A278",{589,"A","i149"}}})
  b=holding({363},149)
  plays("Natural Gift",b,{{"A363"},{"A363",{796}}})
end

-- ------- Present and False Swipe

do
  local b=wild({217})
  b.random=function(n) return n==256 and 256 or n>1 and 2 or 1 end
  b.foe.hp=50
  plays("Present",b,{{"A217",{185,"F"}}})
  T.eq(b.foe.hp,50+math.floor(b.foe.maxHp/4),"heals a quarter")
  b=wild({206})
  b.foe.hp=2
  turn(b)
  T.eq(b.foe.hp,1,"False Swipe leaves one HP")
end

-- ------- two against two

local function duo(prepare)
  local p=party({19,50},{16,50},{17,50},{143,50})
  local b=Battle.trainer(cart,p,10) -- the twins
  shown(b)
  b.random=function(n) return n==2 and (b.pick or 1) or n>1 and 2 or 1 end
  local list={b.allies[1],b.foes[1],b.allies[2],b.foes[2]}
  for i,mon in ipairs(list) do
    mon.speed,mon.ability,mon.item,mon.name=250-50*i,0,nil,"MON"..i
    mon.hp,mon.maxHp=200,200
    teach(mon,SPLASH)
  end
  prepare(b,list)
  b:_save()
  return b,list
end
-- The menus: someone who is locked into a move isn't asked.
local function round(b,target)
  for slot=1,2 do
    if b.phase~="choose" or b.commandSlot~=slot then break end
    if b.ally.volatile.rolling then b:_select()
    else b:_act(b.ally.moves[1],b.ally==b.allies[1] and target or nil) end
  end
  return shown(b)
end
local function duel(title,turns,prepare,target,check)
  local b,list=duo(prepare)
  for i,want in ipairs(turns) do
    local known,out=names(b),{}
    for j,item in ipairs(want) do out[j]=expected(b,known,item) end
    T.eq(joined(heard(b,round(b,target and list[target]))),joined(out),title..", turn "..i)
  end
  if check then check(b,list) end
end
duel("Razor Wind",{{{211,"A1"}},{"A13:1"}},function(_,l) teach(l[1],13) end,nil,function(_,l)
  T.check(l[2].hp<200 and l[4].hp<200,"both are hit")
end)
duel("Fly",{{{223,"A1"}},{"A19:1"}},function(_,l) teach(l[1],19) l[4].primary,l[4].secondary=0,0 l[4].hp,l[4].maxHp=900,900 end,4,function(_,l)
  T.check(l[2].hp==200 and l[4].hp<900,"it lands on the one it was meant for")
end)
duel("Bide",{{"A117:1","F33:2"},{{332,"A1"},"F33:2"},{{335,"A1"},"F33:2"}},function(_,l) teach(l[1],117) teach(l[4],TACKLE) end,
  nil,function(_,l) T.check(l[2].hp==200 and l[4].hp<200,"it goes to the one who hit") end)
duel("Counter",{{"F33:2","A68:2"}},function(b,l) b.pick=2 teach(l[3],68) teach(l[4],TACKLE) l[4].speed,l[3].speed=190,20 end,nil,
  function(b,l)
    T.check(l[2].hp==200 and l[4].hp<200,"so does Counter")
  end)
duel("Snatch",{{"A289:1",{577,"A1"},"A289:2",{577,"A2"},"F14:1",{582,"A1","F1"},{753,"A1",Rules.statName(cart,"attack")}}},
  function(_,l) teach(l[1],289) teach(l[3],289) teach(l[2],14) end)
duel("Growl and one Magic Coat",{{"A277:1",{571,"A1"},"F45:1",{576,"F1","m45"},{764,"F1",Rules.statName(cart,"attack")},
  {762,"A2",Rules.statName(cart,"attack")}}},function(_,l) teach(l[1],277) teach(l[2],45) end)
duel("Beat Up",{{"A251:1",{481,"A1"},{481,"PIDGEY"},{481,"PIDGEOTTO"},{481,"SNORLAX"}}},function(_,l) teach(l[1],251) end,2)

-- ------- Baton Pass

do
  local b=wild({226})
  b.ally.stages.attack,b.ally.volatile.focus,b.ally.volatile.trapped,b.foe.volatile.trapped=2,true,true,true
  plays("Baton Pass",b,{{"A226"}})
  T.check(b.panel~=nil,"asks who comes next")
  b:switch(2)
  shown(b)
  T.eq(b.ally.name,"PIDGEY","and that one comes")
  T.same({b.ally.stages.attack,b.ally.volatile.focus,b.ally.volatile.trapped,b.foe.volatile.trapped},{2,true,true,true},
    "with everything that is passed on")
  T.eq(b.ally.volatile.pivoting or b.ally.volatile.passing,nil,"but not the pass itself")
  b=wild({226})
  b.player.party[2]=nil
  plays("Baton Pass alone",b,{{"A226",{796}}})
end
do
  local b=Battle.trainer(cart,party({19,50,{SPLASH}},{16,50}),1)
  shown(b)
  b.random=function(n) return n>1 and 2 or 1 end
  teach(b.foe,226)
  b.foe.stages={speed=2}
  local old=b.foe
  local lines=joined(heard(b,turn(b)))
  T.check(b.foe~=old and b.foe.stages.speed==2,"an opponent's too: "..lines)
  T.check(not lines:find("went back",1,true),"without a word about going back")
end
-- Out of sight from the end of the first turn's pictures until those of the
-- strike bring it back, also while others move.
do
  local Animation=require("src.core.game4.battle.Animation")
  local b=wild({19})
  local mine,foe,fly,tackle=b.ally,b.foe,Rules.move(cart,19,{}),Rules.move(cart,33,{})
  b.animated,b.player.settings=true,{1,0,1}
  local function clip(...) Animation.action(b,...) local a=b.anim b.anim=nil return a end
  mine.volatile.rolling={kind="charge",move=fly,turn=1,away="air"}
  local a=clip(mine,foe,fly,223,mine.hp,foe.hp)
  T.check(a.shows and not a.shows[1].battlers[0].vanished and a.shows[1].battlers[0].away,"there as it takes off")
  T.check(not a.unseen[mine] and a.turned<=a.length and Animation.away(mine),"and hidden once that is over")
  a=clip(foe,mine,tackle,nil,foe.hp,mine.hp+1)
  T.check(a.unseen[mine] and a.shows[1].battlers[0].vanished and a.shows[1].battlers[0].away,"hidden while the other moves")
  mine.volatile.rolling=nil
  a=clip(mine,foe,fly,nil,mine.hp,foe.hp+20)
  T.check(a.unseen[mine] and a.shows[1].battlers[0].vanished and not a.shows[1].battlers[0].away,"until its own strike")
  a=clip(mine,foe,tackle,nil,mine.hp,foe.hp+1)
  T.check(not a.unseen[mine] and not a.shows[1].battlers[0].vanished,"which ends it")
  mine.volatile.rolling={kind="charge",move=fly,turn=1,away="air"}
  clip(mine,foe,fly,223,mine.hp,foe.hp)
  mine.volatile.rolling=nil
  a=clip(mine,nil,nil,false,mine.hp,nil)
  T.check(a.unseen[mine] and a.turned==a.length and mine.volatile.unseen==nil,"or it is held up and comes down after the words")
end
-- What is said before a move used asleep has the pictures of sleep.
do
  local b=wild({173},nil,nil,{status="sleep"})
  b.ally.sleep=4
  local seen={}
  local Animation=require("src.core.game4.battle.Animation")
  local action=Animation.action
  Animation.action=function(_,user,_,move,outcome) if user==b.ally then seen[#seen+1]={move and move.id or 0,outcome or 0} end end
  shown(b) turn(b) shown(b)
  Animation.action=action
  T.same(seen[1],{0,299},"asleep first")
  T.eq(seen[2] and seen[2][1],173,"then Snore")
end
T.check(Carry.aims(Rules.move(cart,33,{})) and not Carry.aims(Rules.move(cart,14,{})),"what is aimed at someone")

T.finish()
