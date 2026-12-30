-- What going through every move, ability and held item found: which message a
-- move ends with when it can't do anything, and what it uses up on the way.
-- The scripts of the cartridge (subscript_*.s, effect_script_*.s) say how.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/battle_audit_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold battle audit")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then print("SKIP battle_audit_test (set HEARTGOLD_ROM)") return end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local Battle=require("src.core.game4.battle.Battle")
local Rules=require("src.core.game4.battle.Rules")
local Trainer=require("src.core.game4.battle.Trainer")
local Bout=require("tests.gen4.support.bout")(cart)
local check,eq,same=T.check,T.eq,T.same

local twins
for id=1,400 do
  if not twins and Trainer.isDouble(cart,id) then twins=id end
end

-- Every roll for a hit is the worst one.
local function never(n) return n end
local function side(state,field) return {state=state or {},field=field or {}} end
-- What move says, by whom on whom.
local function says(id,mine,theirs,random,opts)
  local user,target=Bout.pair(mine,theirs)
  for _,mon in ipairs({user,target}) do mon.side=mon.side or side() end
  Bout.teach(user,{id}) -- as one of its own
  if opts then opts.cart=cart end
  local ids=Bout.use(user,target,id,opts,random)
  return ids,user,target
end
local doll={volatile={substitute=50}}
local function away() return {volatile={rolling={kind="charge",away="air",move={}}}} end
local function with(volatile,fields)
  fields=fields or {}
  fields.volatile=volatile
  return fields
end

-- ------- how a move fails
for _,row in ipairs({
  {116,{796},with({focus=true}),nil,"Focus Energy twice"},
  {116,{276},nil,nil,"Focus Energy"},
  {156,{329},{ability=15,hp=100},nil,"Rest with Insomnia"},
  {156,{205,184},{ability=102,hp=100},nil,"Rest with Leaf Guard, which has no say",{weather="sun"}},
  {73,{293},nil,with({seeded={}}),"Leech Seed on one that has it"},
  {73,{796},nil,with({substitute=50},{primary=12}),"Leech Seed on a substitute"},
  {73,{27},nil,{primary=12},"Leech Seed on a Grass type",nil,never},
  {73,{293},nil,nil,"Leech Seed that misses",nil,never},
  {47,{12},nil,nil,"Sing that misses",nil,never},
  {47,{796},nil,doll,"Sing on a substitute"},
  {464,{24},nil,doll,"Dark Void on a substitute"},
  {298,{24},nil,doll,"Teeter Dance on a substitute"},
  {212,{796},nil,away(),"Mean Look at someone in the air"},
  {212,{15},nil,with({protected=true}),"Mean Look at someone who protects itself"},
  {170,{796},nil,away(),"Mind Reader at someone in the air"},
  {285,{796},nil,away(),"Skill Swap with someone in the air"},
  {391,{796},nil,away(),"Heart Swap with someone in the air"},
  {144,{796},nil,away(),"Transform into someone in the air"},
  {281,{734},nil,with(away().volatile,{ability=15}),"Yawn at an awake one in the air"},
  {321,{771},nil,with(away().volatile,{stages={attack=-6,defense=-6}}),"Tickle where nothing is left to lower"},
  {321,{796},nil,away(),"Tickle at someone in the air"},
  {171,{796},nil,with({protected=true}),"Nightmare fails before Protect"},
  {171,{15},nil,with({protected=true},{status="sleep",sleep=3}),"and only then is kept off"},
  {375,{796},nil,with({protected=true}),"Psycho Shift with nothing to give"},
  {259,{494},nil,doll,"Torment goes through a substitute"},
  {373,{796},nil,doll,"Embargo doesn't"},
  {373,{796},nil,with({hurried="claw"}),"nor does it get one whose Quick Claw showed"},
  {377,{1235},nil,doll,"Heal Block on a substitute"},
  {102,{796},nil,with({substitute=50,lastMove="33"}),"Mimic of one behind a substitute"},
  {300,{796},with({mud=true}),nil,"Mud Sport twice"},
  {346,{588},nil,nil,"Water Sport"},
  {271,{796},{item=155},with({hurried="berry"},{item=155}),"Trick with one whose Berry hurried it"},
  -- One thing after the other: Soundproof, Protect, the type, the miss.
  {304,{689},nil,with({protected=true},{ability=43}),"Hyper Voice at a protected Soundproof one"},
  {85,{27},nil,{primary=4},"Thunderbolt that misses a Ground type"},
  {87,{27},nil,{primary=4},"Thunder that misses a Ground type",nil,never},
  {89,{21},nil,{ability=26},"Earthquake at one that levitates",nil,never},
  {59,{18},nil,{ability=25},"Blizzard at Wonder Guard",nil,never},
  {280,{606,27},nil,{primary=7},"Brick Break at a Ghost behind a screen",{wall=true}},
  {280,{606},nil,nil,"Brick Break at a screen",{wall=true}},
  {280,{15},nil,with({protected=true}),"Brick Break at Protect",{wall=true}},
}) do
  do
    local theirs=row[4] or {}
    local mine=row[3] or {}
    local opts=row[6]
    local wall
    if opts and opts.wall then
      wall=side({reflect=3})
      theirs.side=wall
      opts={battle={sideOf=function() return wall end,field={},actions={},mons=function() return {} end}}
      opts.battle._partner=function() end
      opts.battle.isAlly=function() return true end
      opts.battle.position=function() return 1,1 end
    end
    local ids=says(row[1],mine,theirs,row[7],opts)
    same(ids,row[2],row[5])
    if wall then eq(wall.state.reflect==nil,row[2][1]==606,row[5]..": the screen") end
  end
end

-- ------- what is used up or handed over
do
  local ids,user=says(255,with({stock={count=2,defense=1,specialDefense=2}},{stages={defense=3,specialDefense=2}}),
    with({protected=true}))
  same(ids,{15,994},"Spit Up against Protect still lets go")
  check(not user.volatile.stock and user.stages.defense==2 and user.stages.specialDefense==0,"and it is gone")
  local _,one,other=says(114,with({focus=true}),with({focus=true}))
  check(not one.volatile.focus and not other.volatile.focus,"Haze ends Focus Energy")
  _,one,other=says(391,nil,with({focus=true},{stages={speed=2}}))
  check(one.volatile.focus and not other.volatile.focus and one.stages.speed==2,"Heart Swap hands it over")
  ids,one,other=says(207,nil,{stages={attack=6}})
  same(ids,{156},"Swagger where Attack can't rise only confuses")
  same(says(207,nil,with({confused=3},{stages={attack=6}})),{796},"or fails")
  same(says(262,nil,{stages={attack=-6}}),{765},"Memento passes over an Attack that is as low as can be")
  same(says(262,nil,{stages={specialAttack=-6}}),{765},"or a Special Attack")
  _,one,other=says(144,{ivs={1,1,1,1,1,1},weight=35},{ivs={31,30,31,30,31,30},weight=4600})
  same({one.ivs,one.weight},{other.ivs,4600},"Transform takes over what Hidden Power and Grass Knot go by")
  local Hidden=require("src.core.game4.battle.effects.Variable")[135]
  local a={user={iv=30},move={power=1,type=0}}
  Hidden.before(a)
  eq(a.move.type,1,"a trainer's Hidden Power goes by its own values")
end

-- ------- in a battle
do -- Imprison looks at both opponents, and both of a side can use it
  local b,m=Bout.battle({{moves={286,33}},{moves={150}},{moves={286,98}},{moves={33,98}}},twins)
  Bout.turn(b)
  check(m[1].volatile.imprisoning and m[3].volatile.imprisoning,"one opponent that knows a move is enough")
  same({Rules.moveBlocked(m[4],m[4].moves[1]),Rules.moveBlocked(m[4],m[4].moves[2])},{616,616},"and each seals its own")
end
do -- Helping Hand
  local function helps(rows)
    local b,m=Bout.battle(rows,twins)
    b._decide=function(_,mon) return {user=mon,move=mon.moves[1],target=m[1],meant=true} end
    return b,Bout.turn(b),m
  end
  local b,lines,m=helps({{moves={270}},{},{moves={33}},{}})
  check(Bout.says(b,lines,{id=503,names={"ONE","THREE"},of=m[1]}),"Helping Hand for one that has yet to move")
  b,lines=helps({{moves={270}},{},{moves={270}},{}})
  local failed=0
  for _,line in ipairs(lines) do if line==Bout.squeeze(b:_text(796)) then failed=failed+1 end end
  eq(failed,1,"two can't help each other")
end
do -- Sucker Punch goes by the encored move
  local b,m=Bout.battle({{moves={389}},{moves={150,33}}})
  b._enemyTurn=nil
  m[2].volatile.encore,m[2].volatile.encoreTurns="33",3
  m[2].volatile.pending=m[2].moves[1]
  same(Bout.use(m[1],m[2],389,{cart=cart}),{nil},"Sucker Punch at one that has to attack")
  m[2].volatile.encore="150"
  m[2].volatile.pending=m[2].moves[2]
  same(Bout.use(m[1],m[2],389,{cart=cart}),{796},"and at one that can't")
  m[2].volatile={pending={name="Struggle",power=50,type=-1,category=0}}
  same(Bout.use(m[1],m[2],389,{cart=cart}),{nil},"and at one that struggles")
end
do -- Teleport
  local function away(row,foe)
    local b=Bout.battle({row,foe})
    b:_act(b.ally.moves[1])
    Bout.shown(b)
    return b.result or b.phase
  end

  eq(away({moves={100}},{ability=23})=="fled",false,"no Teleport out of a Shadow Tag")
  eq(away({moves={100},ability=50},{ability=23}),"fled","but with Run Away")
  eq(away({moves={100}},{}),"fled","and from anyone else")
end
do -- Hail goes over Snow Warning's
  local b,m=Bout.battle({{moves={258}},{},weather="hail"})
  Bout.turn(b)
  check(b.weather=="hail" and b.field.weatherTurns,"Hail makes endless hail end")
  local lines
  b,m=Bout.battle({{moves={240}},{},weather="rain"})
  lines=Bout.turn(b)
  check(Bout.says(b,lines,796) and not b.field.weatherTurns,"Rain Dance doesn't do that to rain")
end
do -- Leech Seed and what the sower can't take in
  local function drain(sower,mon)
    local b,m=Bout.battle({sower,mon})
    m[2].volatile.seeded={1,1}
    m[1].hp=200
    for key,value in pairs(sower.volatile or {}) do m[1].volatile[key]=value end
    return b,Bout.turn(b),m
  end
  local b,lines,m=drain({},{})
  check(Bout.says(b,lines,{id=296,names={"TWO"},of=m[2]}) and m[1].hp==250,"Leech Seed")
  b,lines,m=drain({volatile={healBlock=3}},{})
  check(not Bout.says(b,lines,{id=296,names={"TWO"},of=m[2]}) and m[1].hp==200 and m[2].hp==350,"Heal Block has the only word")
  b,lines,m=drain({ability=98},{ability=64})
  local at=Bout.says(b,lines,720)
  check(at and m[1].hp==200 and m[2].hp==350,"Liquid Ooze doesn't hurt Magic Guard")
  check(lines[at+1]:find("ONE",1,true) and not Bout.says(b,lines,{id=296,names={"TWO"},of=m[2]}),"which says so")
end
do -- Heal Block doesn't keep off what the weather gives
  local b,m=Bout.battle({{ability=44},{},weather="rain"})
  m[1].hp,m[1].volatile.healBlock=200,5
  Bout.turn(b)
  eq(m[1].hp,225,"Rain Dish with Heal Block")
end
do -- Gravity names those who float by nature, even with an Iron Ball
  local b,m=Bout.battle({{moves={356}},{primary=2,item=278}})
  check(Bout.says(b,Bout.turn(b),{id=998,names={"TWO"},of=m[2]}),"Gravity and a bird with an Iron Ball")
end
do -- Metronome keeps to what the field allows
  local b,m=Bout.battle({{moves={118}},{}})
  b.field.gravity=5
  local Moves=require("src.core.game4.battle.Moves")
  local n=0
  local pick=Moves.metronome(m[1],function() n=n+1 return n==1 and 19 or 33 end,function(id)
    return require("src.core.game4.battle.Wards").refuses(m[1],{id=id})==1001
  end)
  eq(pick,33,"no Fly under Gravity")
end

T.finish()
