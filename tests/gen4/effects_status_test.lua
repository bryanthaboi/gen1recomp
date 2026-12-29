-- Weather, conditions and the moves that only change something: what each
-- says and does, and the order of everything at the end of a turn.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/effects_status_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold weather, conditions and status moves")
local Abilities=require("src.core.game4.battle.Abilities")
local Ailments=require("src.core.game4.battle.Ailments")
local Battle=require("src.core.game4.battle.Battle")
local Field=require("src.core.game4.battle.Field")
local Residual=require("src.core.game4.battle.Residual")
local Rules=require("src.core.game4.battle.Rules")

-- ------- without the cartridge

for number,weather in pairs({[0]="none",[1]="rain",[2]="rain",[3]="rain",[4]="hail",[5]="hail",[6]="hail",
    [7]="sand",[8]="none",[9]="fog",[10]="fog",[1001]="sun",[1002]="none"}) do
  T.eq(Field.ofHeader(number) or "none",weather,"header weather "..number.." in battle")
end

local function bare(fields)
  local mon={name="A",hp=160,maxHp=160,level=20,ability=0,primary=0,secondary=0,stages={},volatile={},moves={},pp={},
    attack=50,defense=50,speed=50,specialAttack=50,specialDefense=50}
  for k,v in pairs(fields or {}) do mon[k]=v end
  return mon
end
local function one() return 1 end
do
  local mon=bare()
  T.check(Ailments.afflict(mon,"toxic",one),"a healthy one can be badly poisoned")
  local lost={}
  for i=1,3 do
    local old=mon.hp
    Residual.run(mon,one,bare(),nil)
    lost[i]=old-mon.hp
  end
  T.same(lost,{10,20,30},"bad poison takes one, two and then three sixteenths")
  mon.hp,mon.volatile.toxic=160,15
  Residual.run(mon,one,bare(),nil)
  T.eq(mon.hp,10,"and never more than fifteen")
  T.eq(Ailments.refusal(bare({status="toxic"}),"poison"),76,"it counts as already poisoned")
  T.eq(Ailments.refusal(bare({primary=8}),"toxic"),27,"Steel can't be badly poisoned")
  T.eq(Ailments.refusal(bare({ability=17}),"toxic"),650,"Immunity keeps it off")
  T.eq(Ailments.refusal(bare({volatile={substitute=20}}),"toxic"),796,"a substitute keeps it off")
  T.eq(Ailments.refusal(bare({side={state={safeguard=2},field={}}}),"toxic"),200,"Safeguard keeps it off")
  T.eq(Ailments.refusal(bare({side={state={safeguard=2},field={}}}),"poison",nil,"touch"),nil,"but not what an ability does")
  T.eq(Ailments.refusal(bare({ability=102}),"burn",nil,nil,"sun"),686,"Leaf Guard keeps it off in the sun")
  T.eq(Ailments.refusal(bare({ability=102}),"burn"),nil,"and only there")
end
do
  local none={sand=0,hail=0,rain=0,sun=0}
  for _,row in ipairs({
    {"a Normal type",{},{sand=-10,hail=-10}},{"a Rock type",{primary=5},{hail=-10}},
    {"a Steel type",{secondary=8},{hail=-10}},{"a Ground type",{primary=4},{hail=-10}},{"an Ice type",{primary=15},{sand=-10}},
    {"Sand Veil",{ability=8},{hail=-10}},{"Snow Cloak",{ability=81},{sand=-10}},{"Ice Body",{ability=115},{sand=-10,hail=10}},
    {"Rain Dish",{ability=44},{sand=-10,hail=-10,rain=10}},{"Solar Power",{ability=94},{sand=-10,hail=-10,sun=-20}},
    {"Dry Skin",{ability=87},{sand=-10,hail=-10,rain=20,sun=-20}},
  }) do
    for weather,zero in pairs(none) do
      T.eq((Field.exposure(bare(row[2]),weather)),row[3][weather] or zero,row[1].." in "..weather)
    end
  end
end

local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then T.finish() return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()

-- ------- playing turns

local SPLASH,TACKLE,POUND=150,33,1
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
  Rules.hold(cart,b.foe,nil)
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
-- What came right after "X used Y!", up to anyone else's move.
local function after(lines,b,mon,move)
  local head=squeeze(Rules.message(cart,3,3*move+b:side(mon),mon.name,true))
  for i,line in ipairs(lines) do
    if line==head then
      local rest={}
      for j=i+1,#lines do
        if lines[j]:find("used",1,true) then break end
        rest[#rest+1]=lines[j]
      end
      return rest
    end
  end
  return {"never used"}
end

local ALLY,FOE="ally","foe"
-- move, the messages as {id, names...} with the wording's offset already in,
-- what must hold afterwards, and what to set up first.
local rows={
  {96,{{750,ALLY,"attack"}},function(b) return b.ally.stages.attack==1 end},
  {110,{{750,ALLY,"defense"}},function(b) return b.ally.stages.defense==1 end},
  {104,{{750,ALLY,"evasion"}},function(b) return b.ally.stages.evasion==1 end},
  {107,{{750,ALLY,"evasion"}},function(b) return b.ally.volatile.minimized end},
  {112,{{753,ALLY,"defense"}},function(b) return b.ally.stages.defense==2 end},
  {417,{{753,ALLY,"specialAttack"}},function(b) return b.ally.stages.specialAttack==2 end},
  {319,{{766,FOE,"specialDefense"}},function(b) return b.foe.stages.specialDefense==-2 end},
  {339,{{750,ALLY,"attack"},{750,ALLY,"defense"}}},
  {347,{{750,ALLY,"specialAttack"},{750,ALLY,"specialDefense"}}},
  {349,{{750,ALLY,"attack"},{750,ALLY,"speed"}}},
  {322,{{750,ALLY,"defense"},{750,ALLY,"specialDefense"}}},
  {322,{{750,ALLY,"specialDefense"}},nil,function(b) b.ally.stages.defense=6 end},
  {322,{{768,ALLY}},nil,function(b) b.ally.stages={defense=6,specialDefense=6} end},
  {321,{{763,FOE,"attack"},{763,FOE,"defense"}}},
  {321,{{772,FOE}},nil,function(b) b.foe.stages={attack=-6,defense=-6} end},
  {207,{{754,FOE,"attack"},{157,FOE}},function(b) return b.foe.stages.attack==2 end},
  {207,{{754,FOE,"attack"}},nil,function(b) b.foe.volatile.confused=4 end},
  {260,{{751,FOE,"specialAttack"},{157,FOE}}},
  {298,{{157,FOE}},function(b) return b.foe.volatile.confused end},
  {174,{{762,ALLY,"speed"},{750,ALLY,"attack"},{750,ALLY,"defense"}}},
  {268,{{487,ALLY},{750,ALLY,"specialDefense"}}},
  {114,{{817}},function(b) return not b.ally.stages.attack and not b.foe.stages.attack end,
    function(b) b.ally.stages.attack,b.foe.stages.attack=2,-1 end},
  {187,{{449,ALLY}},function(b) return b.ally.stages.attack==6 and b.ally.hp==b.ally.maxHp-math.floor(b.ally.maxHp/2) end},
  {187,{{796}},nil,function(b) b.ally.hp=math.floor(b.ally.maxHp/2) end},
  {244,{{453,ALLY,FOE}},function(b) return b.ally.stages.defense==3 end,function(b) b.foe.stages.defense=3 end},
  {384,{{1015,ALLY}},function(b) return b.ally.stages.attack==2 and b.foe.stages.attack==-1 end,
    function(b) b.ally.stages.attack,b.foe.stages.attack=-1,2 end},
  {391,{{1024,ALLY}}},
  {367,{{753,ALLY,"defense"}},function(b) return b.ally.stages.defense==2 end},
  {445,{{766,FOE,"specialAttack"}}},
  {445,{{1236,FOE}},nil,function(b) b.foe.gender=0 end},
  {45,{{274,FOE}},nil,function(b) b.sides[2].state.mist=5 end},
  {45,{{670,FOE,"ability:29"}},nil,function(b) b.foe.ability=29 end},
  {45,{{705,FOE,"ability:52","attack"}},nil,function(b) b.foe.ability=52 end},
  {45,{{146,FOE,"attack"}},nil,function(b) b.foe.stages.attack=-6 end},
  {45,{{796}},nil,function(b) b.foe.volatile.substitute=20 end},
  {92,{{80,FOE},{74,FOE}},function(b) return b.foe.status=="toxic" and b.foe.maxHp-b.foe.hp==math.floor(b.foe.maxHp/16) end},
  {77,{{77,FOE},{74,FOE}},nil,function(b) b.foe.status="toxic" b.foe.volatile.toxic=0 end},
  {92,{{651,FOE,"ability:17"}},nil,function(b) b.foe.ability=17 end},
  {147,{{48,FOE}},function(b) return b.foe.status=="sleep" end},
  {147,{{330,FOE,"ability:15"}},nil,function(b) b.foe.ability=15 end},
  {147,{{201,FOE}},nil,function(b) b.sides[2].state.safeguard=5 end},
  {261,{{796}},nil,function(b) b.foe.status="paralyze" end},
  {156,{{205,ALLY},{184,ALLY}},function(b) return b.ally.status=="sleep" and b.ally.hp==b.ally.maxHp end,
    function(b) b.ally.hp=5 end},
  {156,{{208,ALLY},{184,ALLY}},nil,function(b) b.ally.hp,b.ally.status=5,"toxic" end},
  {156,{{187,ALLY}}},
  {303,{{184,ALLY}},nil,function(b) b.ally.hp=5 end},
  {234,{{184,ALLY},{808}},function(b) return b.ally.hp==5+math.floor(b.ally.maxHp*20/30) end,
    function(b) b.ally.hp,b.weather=5,"sun" end},
  {164,{{348,ALLY}},function(b) return b.ally.volatile.substitute==math.floor(b.ally.maxHp/4) end},
  {164,{{819}},nil,function(b) b.ally.hp=math.floor(b.ally.maxHp/4) end},
  {164,{{351,ALLY}},nil,function(b) b.ally.volatile.substitute=9 end},
  {220,{{820}},function(b) return b.ally.hp==b.ally.maxHp and b.foe.hp==math.floor((10+b.foe.maxHp)/2) end,
    function(b) b.ally.hp=10 end},
  {199,{{379,ALLY,FOE}},function(b) return b.ally.volatile.aim.at==b.foe end},
  {194,{{388,ALLY}}},
  {288,{{565,ALLY}}},
  {215,{{821}},function(b) return not b.ally.status and not b.player.party[2].status end,
    function(b) b.ally.status,b.player.party[2].status="burn","toxic" end},
  {312,{{592}}},
  {195,{{822},{439,ALLY,"3"},{440,FOE,"3"}}},
  {259,{{495,FOE}},function(b) return b.foe.volatile.tormented end},
  {269,{{501,FOE}}},
  {272,{{524,ALLY,FOE,"ability:47"}},function(b) return b.ally.ability==47 end,function(b) b.foe.ability=47 end},
  {285,{{559,ALLY}},function(b) return b.ally.ability==47 and b.foe.ability==50 end,
    function(b) b.ally.ability,b.foe.ability=50,47 end},
  {388,{{1022,FOE,"ability:15"}},function(b) return b.foe.ability==15 end},
  {380,{{1013,FOE}},function(b) return Abilities.of(b.foe)==0 end,function(b) b.foe.ability=47 end},
  {273,{{530,ALLY}}},
  {275,{{536,ALLY}}},
  {392,{{1027,ALLY}}},
  {393,{{1033,ALLY}}},
  {286,{{562,ALLY}},function(b) return b.sides[2].state.sealed[1]==b.ally end,function(b) teach(b.foe,SPLASH) teach(b.ally,286,SPLASH) end},
  {286,{{796}},nil,function(b) teach(b.foe,TACKLE) end},
  {287,{{491,ALLY}},function(b) return not b.ally.status end,function(b) b.ally.status="toxic" end},
  {357,{{433,ALLY,FOE}}},
  {375,{{86,FOE},{96,FOE}},function(b) return not b.ally.status and b.foe.status=="burn" end,
    function(b) b.ally.status="burn" end},
  {377,{{1052,FOE}},function(b) return b.foe.volatile.healBlock==4 end},
  {379,{{1009,ALLY}},function(b) return b.ally.attack==1 and b.ally.defense==9 end,
    function(b) b.ally.attack,b.ally.defense=9,1 end},
  {254,{{317,ALLY,"1"},{750,ALLY,"defense"},{750,ALLY,"specialDefense"}}},
  {256,{{815}}},
  {256,{{184,ALLY},{994,ALLY}},function(b) return b.ally.stages.defense==0 and b.ally.hp==1+math.floor(b.ally.maxHp/2) end,
    function(b) b.ally.hp=1 b.ally.stages={defense=2,specialDefense=2} b.ally.volatile.stock={count=2,defense=2,specialDefense=2} end},
  {255,{{814}}},
  {255,{{994,ALLY}},function(b) return b.foe.hp<b.foe.maxHp and b.ally.stages.defense==0 end,
    function(b) b.ally.stages={defense=2,specialDefense=2} b.ally.volatile.stock={count=2,defense=2,specialDefense=2} end},
  {115,{{194,"move:115"}},function(b) return b.sides[1].state.reflect==4 end},
  {113,{{190,"move:113"}}},
  {115,{{796}},nil,function(b) b.sides[1].state.reflect=3 end},
  {54,{{271}}},
  {219,{{198}}},
  {366,{{1230}},function(b) return b.sides[1].state.tailwind==2 end},
  {381,{{1241}}},
  {191,{{428}}},
  {390,{{1064}},function(b) return b.sides[2].state.toxicSpikes==1 end},
  {390,{{796}},nil,function(b) b.sides[2].state.toxicSpikes=2 end},
  {446,{{1078}}},
  {446,{{796}},nil,function(b) b.sides[2].state.stealthRock=1 end},
  {432,{{763,FOE,"evasion"},{1042,ALLY,"move:115"},{1042,ALLY,"move:219"},{1042,ALLY,"move:446"},{1045,ALLY,"move:432"}},
    function(b) return not b.weather and not b.sides[2].state.reflect end,
    function(b) b.weather=nil b.sides[2].state={spikes=0,reflect=3,safeguard=2,stealthRock=1} b.weather="fog" end},
  {240,{{799},{801}},function(b) return b.weather=="rain" and b.field.weatherTurns==4 end},
  {241,{{807},{808}},function(b) return b.weather=="sun" end},
  {201,{{804},{805},{285,"move:201",ALLY},{286,"move:201",FOE}},function(b) return b.weather=="sand" end},
  {258,{{810},{811},{285,"move:258",ALLY},{286,"move:258",FOE}},function(b) return b.weather=="hail" end},
  {240,{{796},{801}},nil,function(b) b.weather="rain" end},
  {356,{{997}},function(b) return b.field.gravity==4 end},
  {356,{{997},{999,FOE}},function(b) return Field.grounded(b.foe) end,function(b) b.foe.ability=26 end},
  {433,{{1070,ALLY}},function(b) return b.field.trickRoom==4 end},
  {433,{{1073,ALLY}},function(b) return not b.field.trickRoom end,function(b) b.field.trickRoom=3 end},
}
local function expand(b,list)
  local out={}
  for i,row in ipairs(list) do
    local names={}
    for j=2,#row do
      local n=row[j]
      if n==ALLY or n==FOE then n=b[n].name
      elseif n:match("^move:") then n=Rules.message(cart,750,tonumber(n:match("%d+")))
      elseif n:match("^ability:") then n=Rules.message(cart,720,tonumber(n:match("%d+")))
      elseif not n:match("^%d") then n=Rules.statName(cart,n) end
      names[j-1]=n
    end
    out[i]=text(b,row[1],unpack(names))
  end
  return (table.concat(out," "):gsub(" / "," "))
end
for _,row in ipairs(rows) do
  local b=wild({row[1]})
  -- The slow foe goes second, so that it can't hide anything.
  b.ally.speed,b.foe.speed=200,50
  teach(b.foe,SPLASH)
  if row[4] then row[4](b) end
  local move=b.ally.moves[1]
  local names,lines=expand(b,row[2]),turn(b)
  -- Splash, what it says and whatever forbids it stand between the move and the end of the turn.
  local quiet,mine={},squeeze(Rules.message(cart,3,3*move.id,b.ally.name,true))
  for _,line in ipairs(lines) do
    if line~=mine and not line:find("used ",1,true) and not line:find("Splash",1,true) and line~=text(b,795) and not line:find("fast asleep",1,true)
        and not line:find("is confused",1,true) and not line:find("hurt itself",1,true) then quiet[#quiet+1]=line end
  end
  T.eq((table.concat(quiet," "):gsub(" / "," ")),names,move.name..": what it says")
  if row[3] then T.check(row[3](b),move.name..": what it does") end
end

-- ------- the end of a turn

local function at(lines,line)
  for i,l in ipairs(lines) do if l==line then return i end end
  return 0
end
-- Two against two. Speeds are 200, 150, 100 and 50.
local function doubles(hp,prepare)
  local p=party({19,50},{16,50},{17,50})
  local b=Battle.trainer(cart,p,10) -- the twins
  shown(b)
  b.random=function(n) return n end
  local list={b.allies[1],b.foes[1],b.allies[2],b.foes[2]}
  for i,mon in ipairs(list) do
    mon.speed,mon.ability,mon.item,mon.hp,mon.name=250-50*i,0,nil,hp or mon.maxHp,"MON"..i
    teach(mon,SPLASH)
  end
  prepare(b,list)
  b.pendingCommands={}
  for slot=1,2 do b.pendingCommands[slot]={kind="move",slot=slot,user=b.allies[slot],move=b.allies[slot].moves[1]} end
  b:_save()
  b:_resolveDoubleTurn()
  return shown(b),b,list
end
do
  local lines=doubles(1,function(_,list)
    list[1].volatile.cursed=true     -- the last of its steps
    list[2].status="burn"
    list[3].volatile.cursed=true
    list[4].status="poison"          -- one of the first
  end)
  local order={}
  for _,line in ipairs(lines) do
    local name=line:match("(MON%d) fainted")
    if name then order[#order+1]=name end
  end
  T.eq(table.concat(order," "),"MON1 MON2 MON3 MON4","whoever is fastest has all of its steps, and faints, first")
end
do
  local lines=doubles(nil,function(b,list)
    b.field.trickRoom=3
    for _,mon in ipairs(list) do mon.status="poison" end
  end)
  local order={}
  for _,line in ipairs(lines) do order[#order+1]=line:match("(MON%d) is hurt by poison") end
  T.eq(table.concat(order," "),"MON4 MON3 MON2 MON1","Trick Room turns that around too")
  T.eq(at(lines,squeeze(Rules.message(cart,197,1076))),0,"with two turns to go it doesn't end")
end
do
  local lines,b=doubles(nil,function(b,list)
    b.weather="sand"
    list[4].hp=1
    list[1].status="burn"
    b.sides[1].state.reflect=1
  end)
  local off,sand,buffet,faint,burn=at(lines,text(b,288,Rules.message(cart,750,115))),at(lines,text(b,805)),
    at(lines,text(b,285,Rules.message(cart,750,201),"MON1")),at(lines,text(b,32,"MON4")),at(lines,text(b,95,"MON1"))
  T.check(off>0 and off<sand and sand<buffet and buffet<faint and faint<burn,
    "a screen ends, then the sand hurts everyone, one is counted out, and then come the conditions ("
    ..table.concat({off,sand,buffet,faint,burn}," ")..")")
  T.check(lines[faint+1]:find("Exp",1,true),"EXP comes right after a foe is counted out")
end
-- Both of the last ones faint: the player has lost.
do
  local b=wild({SPLASH})
  b.player.party[2].hp=0
  b.ally.speed,b.foe.speed=50,200
  b.ally.hp,b.foe.hp,b.weather=1,1,"hail"
  local lines=turn(b)
  T.eq(b.result,"won","the hail reaches a faster foe first")
  b=wild({SPLASH})
  b.player.party[2].hp=0
  b.ally.speed,b.foe.speed=200,50
  b.ally.hp,b.foe.hp,b.weather=1,1,"hail"
  lines=turn(b)
  T.eq(b.result,"lost","who runs out first has lost")
  local down=at(lines,text(b,30,b.ally.name))
  T.eq(lines[down+1],text(b,36,b.player.name or "Trainer"),"and nobody else is hurt after that")
end
-- A replacement comes at the end, when the other one has moved.
do
  local b=wild({SPLASH},TACKLE)
  b.ally.speed,b.foe.speed=50,200
  b.ally.hp=1 b:_save()
  b.foe.status="poison"
  local lines=turn(b)
  T.eq(lines[#lines],text(b,74,b.foe.name),"the end of the turn goes on without the one that fainted")
  T.check(b.panel and b.panel.forced,"and then the next one is picked")
end

-- ------- Focus Punch

do
  local PUNCH=264
  local b=wild({PUNCH},TACKLE)
  b.ally.speed,b.foe.speed=50,200
  local lines=turn(b)
  T.eq(lines[1],text(b,497,b.ally.name),"it tightens its focus before anything else")
  T.eq(lines[#lines],text(b,600,b.ally.name),"and loses it when it is hit")
  T.check(not table.concat(lines," "):find("used Focus Punch",1,true),"the punch is not announced then")
  T.eq(b.ally.pp[tostring(PUNCH)],19,"but it is spent")
  b=wild({PUNCH})
  lines=turn(b)
  T.check(b.foe.hp<b.foe.maxHp and #after(lines,b,b.ally,PUNCH)>0,"left alone it hits")
  b=wild({PUNCH},TACKLE)
  b.ally.status,b.ally.sleep="sleep",3
  T.check(turn(b)[1]~=text(b,497,b.ally.name),"nobody tightens their focus asleep")
end

-- ------- things that wait

do
  local b=wild({273,SPLASH}) -- Wish
  b.ally.hp=10
  turn(b)
  local lines=turn(b,2)
  T.check(at(lines,text(b,533,b.ally.name))>0 and b.ally.hp==10+math.floor(b.ally.maxHp/2),"a wish comes true a turn later")
  b=wild({361,SPLASH}) -- Healing Wish
  b.player.party[2].hp,b.player.party[2].status=3,"toxic"
  b.ally.speed,b.foe.speed=200,50
  lines=turn(b)
  T.check(b.panel and b.panel.forced and #b.actions>0,"the next one is picked in the middle of the turn")
  b:switch(2,true)
  b.panel=nil
  lines=shown(b)
  T.check(at(lines,text(b,1005))>0 and b.ally.hp==b.ally.maxHp and not b.ally.status,"and is healed")
  T.check(at(lines,squeeze(Rules.message(cart,3,3*SPLASH+1,b.foe.name,true)))>0,"before the foe moves")
end
do
  local b=wild({195,SPLASH}) -- Perish Song
  turn(b) turn(b,2) turn(b,2)
  T.check(b.ally.hp>0 and b.foe.hp>0,"three turns after Perish Song everyone still stands")
  local lines=turn(b,2)
  T.check(at(lines,text(b,439,b.ally.name,"0"))>0 and (b.ally.hp==0 or b.foe.hp==0),"at zero they don't")
end
do
  local b=wild({TACKLE},194) -- Destiny Bond
  b.ally.speed,b.foe.speed=50,200
  b.foe.hp=1
  local lines=turn(b)
  local took,mine,theirs=at(lines,text(b,394,b.foe.name,b.ally.name)),at(lines,text(b,30,b.ally.name)),at(lines,text(b,31,b.foe.name))
  T.check(took>0 and took<mine and mine<theirs,"Destiny Bond: the one that hit faints first ("..table.concat({took,mine,theirs}," ")..")")
  b=wild({TACKLE},288) -- Grudge
  b.ally.speed,b.foe.speed=50,200
  b.foe.hp=1
  turn(b)
  T.eq(b.ally.pp["33"],0,"Grudge empties the move")
end
do
  local b=wild({182},SPLASH) -- Protect
  b.ally.speed,b.foe.speed=1,200
  b.ally.moves[1].priority=0
  T.eq(after(turn(b),b,b.ally,182)[1],text(b,796),"Protect fails for the last one to act")
  b=wild({203},TACKLE) -- Endure (the hit itself needs piece damage's Rules)
  T.eq(after(turn(b),b,b.ally,203)[1],text(b,442,b.ally.name),"Endure braces")
end

-- ------- order

do
  local b=wild({SPLASH})
  b.ally.speed,b.foe.speed=100,150
  T.check(not b:_faster(b.ally,b.foe),"150 goes before 100")
  b.sides[1].state.tailwind=3
  T.check(b:_faster(b.ally,b.foe),"Tailwind doubles it")
  b.field.trickRoom=5
  T.check(not b:_faster(b.ally,b.foe),"Trick Room makes the faster one wait")
  b.field.trickRoom,b.sides[1].state.tailwind=nil,nil
  b.ally.ability,b.weather=34,"sun"
  T.check(b:_faster(b.ally,b.foe),"Chlorophyll doubles it in the sun")
  b.foe.ability=13
  T.check(not b:_faster(b.ally,b.foe),"but not while Cloud Nine hides the sun")
end

-- ------- weather in and out

do
  local b=wild({SPLASH})
  local world={tile=function() return 0 end,weather=function() return 5 end}
  b:start({player=b.player,world=world,followerVisible=function() return false end,encounters={},audio={},hud={}})
  b.transition,b.phase=nil,"choose"
  T.eq(b.weather,"hail","header weather 5 is hail in battle")
  b:_ready()
  T.eq(squeeze(b.message),text(b,810),"it is announced once both are out")
  shown(b)
  local lines=turn(b)
  T.check(at(lines,text(b,811))>0 and at(lines,text(b,286,Rules.message(cart,750,258),b.foe.name))>0,"and goes on")
  T.eq(b.field.weatherTurns,nil,"without an end")
end
do
  local b=wild({SPLASH,240},nil,nil,{19,ability=45})
  b.ally.ability=45 -- Sand Stream
  b:_ready()
  T.eq(squeeze(b.message),text(b,695,b.ally.name,Rules.message(cart,720,45)),"Sand Stream is announced")
  shown(b)
  T.check(b.weather=="sand" and not b.field.weatherTurns,"and lasts")
  b=wild({240,SPLASH})
  for i=1,4 do turn(b,i==1 and 1 or 2) end
  T.eq(b.weather,"rain","Rain Dance: still raining after four turns")
  T.check(at(turn(b,2),text(b,803))>0 and not b.weather,"it stops at the end of the fifth")
  b=wild({SPLASH})
  b.weather,b.foe.ability="sand",76
  local lines=turn(b)
  T.check(at(lines,text(b,805))>0 and b.ally.hp==b.ally.maxHp,"Air Lock: the sand rages but hurts nobody")
end

-- ------- damage

do
  local function dealt(move,prepare,mine)
    local b=wild({move},nil,nil,mine)
    -- The highest roll, but everything hits.
    b.random=function(n) return n==100 and 1 or n end
    b.foe.defense,b.foe.specialDefense=60,60
    prepare(b)
    local old=b.foe.hp
    Rules.attack(b.ally,b.foe,b.ally.moves[1],b.random,{cart=cart,battle=b,weather=Field.weather(b)})
    return old-b.foe.hp
  end
  local none=function() end
  local plain,burn=dealt(TACKLE,none),dealt(52,none)
  local function near(a,b) return math.abs(a-b)<=2 end
  T.check(near(dealt(TACKLE,function(b) b.sides[2].state.reflect=5 end),plain/2),"Reflect halves")
  T.eq(dealt(TACKLE,function(b) b.sides[2].state.lightScreen=5 end),plain,"Light Screen doesn't stop Tackle")
  T.eq(dealt(TACKLE,function(b) b.sides[1].state.reflect=5 end),plain,"nor does the user's own Reflect")
  T.check(near(dealt(52,function(b) b.weather="sun" end),burn*1.5),"Fire is stronger in the sun")
  T.check(near(dealt(52,function(b) b.weather="rain" end),burn/2),"and weaker in the rain")
  T.eq(dealt(52,function(b) b.weather="sun" b.foe.ability=13 end),burn,"unless Cloud Nine is out")
  local ball=dealt(311,none)
  T.check(near(dealt(311,function(b) b.weather="fog" end),ball*2),"Weather Ball doubles in the fog")
  T.eq(dealt(311,function(b) b.weather="hail" b.foe.primary,b.foe.secondary=7,7 end)>0,true,"in hail it is Ice and hits a Ghost")
  T.eq(dealt(311,function(b) b.foe.primary,b.foe.secondary=7,7 end),0,"which it can't without weather")
  -- Earthquake
  T.check(dealt(89,none)>0 and dealt(89,function(b) b.foe.ability=26 end)==0,"Levitate keeps the ground away")
  T.check(dealt(89,function(b) b.foe.ability,b.field.gravity=26,3 end)>0,"not under Gravity")
  T.check(dealt(89,function(b) b.foe.ability,b.foe.volatile.rooted=26,true end)>0,"nor with roots")
  T.eq(dealt(89,function(b) b.foe.volatile.risen=3 end),0,"Magnet Rise works like Levitate")
  local risen=wild({89})
  risen.foe.volatile.risen=3
  T.eq(after(turn(risen),risen,risen.ally,89)[1],text(risen,1037,risen.foe.name,Rules.message(cart,750,393)),"and says so")
  local b=wild({280})
  b.sides[2].state.reflect,b.sides[2].state.lightScreen=3,3
  local lines=turn(b)
  T.check(not b.sides[2].state.reflect and not b.sides[2].state.lightScreen
    and table.concat(lines," "):find(text(b,606),1,true),"Brick Break shatters both")
end
do
  -- 100 is the roll; it misses unless something makes it certain.
  local function lands(move,prepare)
    local b=wild({move})
    b.random=function(n) return n end
    prepare(b)
    local _,id=Rules.attack(b.ally,b.foe,b.ally.moves[1],b.random,{cart=cart,battle=b,weather=Field.weather(b)})
    return id~=12
  end
  T.check(not lands(87,function() end),"Thunder misses")
  T.check(lands(87,function(b) b.weather="rain" end),"but not in the rain")
  T.check(lands(87,function(b) b.ally.volatile.aim={at=b.foe,turns=1} end),"nor after Lock-On")
  T.check(lands(POUND,function() end),"Pound hits")
  T.check(not lands(POUND,function(b) b.weather="fog" end),"fog makes anything miss")
  T.check(not lands(POUND,function(b) b.weather,b.foe.ability="sand",8 end),"Sand Veil hides in the sand")
  T.check(not lands(POUND,function(b) b.foe.stages.evasion=1 end),"a raised evasion counts")
  T.check(lands(POUND,function(b) b.foe.stages.evasion,b.foe.volatile.eyed=1,true end),"until it is seen through")
end

-- ------- bad poison everywhere else

do
  local Inventory=require("src.core.game4.Inventory")
  local record={species=19,level=20,hp=20,maxHp=50,status="toxic",pp={}}
  T.check(Inventory.use({inventory={["18"]=1}},18,record,cart) and not record.status,"an Antidote cures it")
  record.status,record.item="toxic",151
  T.check(Inventory.held(record,cart)==151 and not record.status,"so does a held Pecha Berry")
  local Widgets=require("src.core.game4.battle.Widgets")
  local first
  local Art=require("src.core.game4.UiArt")
  local tiles=Art.tiles
  Art.tiles=function(_,_,_,_,_,_,o) first=o.first return {} end
  local graphics=rawget(_G,"love")
  love={graphics={draw=function() end}}
  Widgets.status({cart=cart,statuses={}},{hp=1,status="toxic"},0,0)
  Art.tiles,love=tiles,graphics
  T.eq(first,12,"its icon is the poison one")
  local b=wild({SPLASH,92},SPLASH)
  b.foe.status,b.foe.volatile.toxic="toxic",4
  b.ally.status,b.ally.volatile.toxic="toxic",7
  b:_save()
  T.eq(b.player.party[1].status,"toxic","it is saved")
  b:_leave(b.ally)
  T.eq(b.ally.volatile.toxic,nil,"the count starts again after a switch")
end

-- ------- in the way of an attack

do
  local b=wild({POUND},SPLASH)
  b.foe.volatile.substitute=200
  local lines=after(turn(b),b,b.ally,POUND)
  T.eq(lines[1],text(b,355,b.foe.name),"a substitute takes the damage")
  T.check(#lines==1 and b.foe.hp==b.foe.maxHp and b.foe.volatile.substitute<200 and not b.foe.volatile.hurt,"all of it")
  b=wild({POUND},SPLASH)
  b.foe.volatile.substitute=1
  lines=after(turn(b),b,b.ally,POUND)
  T.eq(squeeze(table.concat(lines," ")),text(b,355,b.foe.name).." "..text(b,358,b.foe.name),"and is gone when it is used up")
  T.check(b.foe.hp==b.foe.maxHp and not b.foe.volatile.substitute,"without letting anything through")
  local function hit(move,prepare)
    b=wild({move},SPLASH)
    b.random=function() return 1 end
    prepare(b)
    Rules.attack(b.ally,b.foe,b.ally.moves[1],b.random,{cart=cart,battle=b})
    return b
  end
  b=hit(52,function(x) x.foe.volatile.substitute=200 end)
  T.eq(b.foe.status,nil,"Ember can't burn through it")
  b=hit(202,function(x) x.foe.volatile.substitute,x.ally.hp=200,5 end)
  T.check(b.ally.hp>5,"Giga Drain drains it")
  b=hit(38,function(x) x.foe.hp,x.foe.volatile.enduring=5,true end)
  T.eq(b.foe.hp,1,"Endure leaves one HP")
  b=wild({POUND},203)
  b.ally.speed,b.foe.speed,b.foe.hp=200,50,1
  T.eq(after(turn(b),b,b.ally,POUND)[1],text(b,446,b.foe.name),"and says so")
  -- Rolls of 1 are critical.
  local plain=hit(POUND,function() end)
  local lucky=hit(POUND,function(x) x.sides[2].state.luckyChant=3 end)
  T.check(lucky.foe.hp>plain.foe.hp,"Lucky Chant keeps critical hits off")
end
do
  local function chart(kind,fields)
    local foe=bare(fields)
    return require("src.core.game4.battle.Types").multiplier(kind,foe,bare())
  end
  T.eq(chart(4,{primary=2,secondary=2}),0,"Ground can't reach a Flying type")
  T.eq(chart(4,{primary=2,secondary=2,volatile={rooted=true}}),1,"but one with roots")
  T.eq(chart(4,{primary=2,secondary=2,side={state={},field={gravity=2}}}),1,"and anyone under Gravity")
  T.eq(chart(4,{volatile={risen=2}}),0,"nor one that rose with Magnet Rise")
  T.eq(chart(14,{primary=17,secondary=17}),0,"Psychic can't reach a Dark type")
  T.eq(chart(14,{primary=17,secondary=17,volatile={eyed=true}}),1,"unless Miracle Eye saw it")
end

-- ------- moves that can't be used

do
  local function refused(move,prepare)
    local b=wild({move,TACKLE})
    prepare(b)
    return Rules.moveBlocked(b.ally,b.ally.moves[1]),b
  end
  T.eq((refused(150,function(b) b.field.gravity=3 end)),1001,"no Splash under Gravity")
  T.eq((refused(105,function(b) b.ally.volatile.healBlock=3 end)),1057,"no Recover with Heal Block")
  T.eq((refused(POUND,function(b) b.ally.volatile.tormented,b.ally.volatile.lastMove=true,"1" end)),612,"nothing twice with Torment")
  T.eq((refused(POUND,function(b)
    teach(b.foe,POUND)
    b.foe.volatile.imprisoning,b.sides[1].state.sealed=true,{b.foe}
  end)),616,"nothing the one that used Imprison knows")
  T.eq((refused(POUND,function() end)),nil,"and otherwise anything")
  local Report=require("src.core.game4.battle.Report")
  local b=wild({105})
  T.eq(squeeze(Report.refusal(b,b.ally,"",1057,"Recover")),text(b,1057,b.ally.name,Rules.message(cart,750,377),"Recover"),"Heal Block's refusal")
  T.check(Rules.trappedBy(bare({volatile={rooted=true}}),{},false),"roots hold their owner")
end

-- ------- coming in

do
  local function comes(prepare)
    local b=wild({SPLASH,POUND},SPLASH,nil,nil)
    b.player.party[2].species=19 -- walks
    b:_ready()
    shown(b)
    b.sides[1].state.spikes,b.sides[1].state.toxicSpikes,b.sides[1].state.stealthRock=1,2,1
    prepare(b)
    b:switch(2,false)
    local lines=shown(b)
    return lines,b
  end
  local lines,b=comes(function() end)
  local toxic,spikes,rock=at(lines,text(b,79,b.ally.name)),at(lines,text(b,429,b.ally.name)),at(lines,text(b,1079,b.ally.name))
  T.check(toxic>0 and toxic<spikes and spikes<rock,"Toxic Spikes, Spikes, Stealth Rock ("..table.concat({toxic,spikes,rock}," ")..")")
  lines,b=comes(function(x) x.player.party[2].ability=98 end)
  T.check(at(lines,text(b,429,b.ally.name))==0 and not b.ally.status,"Magic Guard minds none of them")
  b=wild({SPLASH},264)
  b:switch(2,false)
  T.eq(shown(b)[1],text(b,498,b.foe.name),"Focus Punch starts before a switch")
end
do
  -- Transform, Worry Seed and Power Trick are all undone, in any order.
  local Status=require("src.core.game4.battle.effects.Status")
  local Misc=require("src.core.game4.battle.effects.Misc")
  local Switching=require("src.core.game4.battle.Switching")
  local field=setmetatable({places=function() return {} end,position=function() end},{__index=Switching})
  local acts={
    transform=function(mon,other) Misc[57].status({user=mon,target=other}) end,
    seed=function(mon) Abilities.change(mon,Abilities.INSOMNIA) end,
    trick=function(mon) Status[238].status({user=mon}) end,
  }
  for _,order in ipairs({"transform seed","seed transform","seed transform seed","transform trick","trick transform",
      "trick transform trick","trick seed transform seed trick","seed trick"}) do
    local mon=bare({species=132,ability=7,attack=40,defense=60})
    local other=bare({species=213,ability=5,attack=10,defense=230})
    for name in order:gmatch("%a+") do acts[name](mon,other) end
    field:_leave(mon)
    T.same({mon.species,mon.ability,mon.attack,mon.defense},{132,7,40,60},order.." is undone on leaving")
    T.check(not mon.bornAbility and not mon.tricked,"nothing is left of "..order)
  end
  for _,row in ipairs({{"its own",30,nil,true},{"a borrowed one",7,30,true},{"one it gave away",30,7,true},{"no Natural Cure",7,5,false}}) do
    local mon=bare({ability=row[2],status="burn"})
    if row[3] then Abilities.change(mon,row[3]) end
    field:_leave(mon)
    T.eq(mon.status==nil,row[4],"Natural Cure: "..row[1])
  end
  -- Mira (669) has no title in the cartridge.
  local said={}
  local mira=setmetatable({cart=cart,trainer={name="Mira",party={}},position=function() return 2,1 end,trainerAt=function(self) return self.trainer end,_hasReserve=function() return true end,
    _text=function(_,id,names) said[id]=names end,_display=function() end},{__index=Switching})
  mira:_pivot(bare())
  T.eq(said[1069][2],"Mira","a trainer without a title calls back with the name alone")
end
do
  -- Guard Spec.
  local b=wild({SPLASH})
  b.player.inventory["55"]=1
  T.check(b:useItem(55),"Guard Spec. can be used")
  T.eq(b.sides[1].state.mist,5,"and is Mist")
end
T.finish()
