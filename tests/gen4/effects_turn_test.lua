-- What every one of the 467 moves does at least: none says that nothing
-- happened unless the original does. Then the numbers behind the attacks whose
-- power, type or damage depends on something.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/effects_turn_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold moves, all of them")
local Battle=require("src.core.game4.battle.Battle")
local Effects=require("src.core.game4.battle.Effects")
local Holding=require("src.core.game4.battle.Holding")
local Rules=require("src.core.game4.battle.Rules")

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
  b.foe.ability,b.foe.item,b.foe.gender,b.foe.nature=0,nil,1,nil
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


-- ------- all of them

-- Effects that only are damage: a sure hit, one that comes first or last, and
-- one that reaches the sky.
local plain={[0]=true,[17]=true,[78]=true,[103]=true,[207]=true}
do
  local missing,nothing,broken={},{},{}
  for id=1,467 do
    local move=Rules.move(cart,id,{})
    if not plain[move.effect] and not Effects.of(move) then missing[#missing+1]=move.name end
    -- Once from each side, two turns long.
    for side=1,2 do
      local ok,lines=pcall(function()
        local b=wild(side==1 and {id} or {33},side==2 and id or 33)
        b.ally.hp,b.ally.maxHp,b.foe.hp,b.foe.maxHp=300,300,300,300
        b.player.party[1].hp=300
        local list=turn(b)
        if b.phase=="choose" and not b.panel then
          for _,line in ipairs(turn(b)) do list[#list+1]=line end
        end
        return {list,text(b,795)}
      end)
      if not ok then broken[#broken+1]=move.name.." "..tostring(lines)
      else
        for _,line in ipairs(lines[1]) do
          if line==lines[2] and id~=SPLASH and not table.concat(lines[1]):find("Splash",1,true) then
            nothing[#nothing+1]=move.name
            break
          end
        end
      end
    end
  end
  T.eq(table.concat(missing,", "),"","moves whose effect is not written")
  T.eq(table.concat(nothing,", "),"","moves that say nothing happened, besides Splash")
  T.eq(table.concat(broken,"; "),"","moves that break the battle")
end

-- ------- power

-- The power of a move, or its damage if that is fixed.
local function bare(fields)
  local mon={name="A",hp=160,maxHp=160,level=20,ability=0,primary=0,secondary=0,stages={},volatile={},moves={},pp={},
    attack=50,defense=50,speed=50,specialAttack=50,specialDefense=50,weight=100,species=19}
  for k,v in pairs(fields or {}) do mon[k]=v end
  return mon
end
local function strength(id,mine,theirs,opts)
  local move=Rules.move(cart,id,{})
  local a={user=bare(mine),target=bare(theirs),move=move,random=opts and opts.random or function(n) return n end,
    opts={cart=cart},battle=opts and opts.battle,say=function() end}
  local effect=Effects.of(move)
  if effect.before then
    local words,why=effect.before(a)
    if words then return why end
  end
  if effect.damage then return effect.damage(a) end
  return effect.power and effect.power(a,a.move.power) or a.move.power,a.move.type
end
for _,row in ipairs({ -- Flail by HP out of 160
    {1,200},{4,200},{5,150},{14,150},{15,100},{32,100},{33,80},{54,80},{55,40},{107,40},{108,20},{160,20}}) do
  T.eq(strength(175,{hp=row[1]}),row[2],"Flail with "..row[1].." of 160 HP")
end
T.eq(strength(179,{hp=1}),200,"and so does Reversal")
for left,power in pairs({[0]=200,80,60,50,40,40}) do
  T.eq(strength(376,{pp={["376"]=left}}),power,"Trump Card with "..left.." PP left")
end
T.eq(strength(216),math.floor(cart:member("a/0/0/2",19):byte(19)*10/25),"Return goes by the friendship of its species")
T.eq(strength(218),math.floor((255-cart:member("a/0/0/2",19):byte(19))*10/25),"and Frustration by what is missing")
for _,row in ipairs({{{31,31,31,31,31,31},70,17},{{30,30,30,30,30,30},70,1},{{0,0,0,0,0,0},30,1},{{31,0,0,0,0,0},30,1},
    {{0,0,0,0,0,31},50,8},{{30,31,31,31,31,31},70,16}}) do
  local power,kind=strength(237,{ivs=row[1]})
  T.same({power,kind},{row[2],row[3]},"Hidden Power with "..table.concat(row[1]," "))
end
T.eq(strength(149,{level=40}),40*15/10,"Psywave at its most")
T.eq(strength(149,{level=40},nil,{random=function() return 1 end}),20,"and at its least")
T.eq(strength(162,nil,{hp=101}),50,"Super Fang takes half")
T.eq(strength(162,nil,{hp=1}),1,"but always something")
T.eq(strength(284,{hp=80}),75,"Eruption at half HP")
T.eq(strength(323,{hp=1}),1,"Water Spout close to fainting")
T.eq(strength(360,{speed=10},{speed=100}),150,"Gyro Ball at its most")
T.eq(strength(360,{speed=100},{speed=50}),13,"and from someone fast")
T.eq(strength(362,nil,{hp=80}),130,"Brine at half HP")
T.eq(strength(362,nil,{hp=81}),65,"and above it")
T.eq(strength(378,nil,{hp=80}),61,"Wring Out at half HP")
T.eq(strength(386,nil,{stages={attack=2,speed=1,defense=-3}}),120,"Punishment counts what was raised")
T.eq(strength(386,nil,{stages={attack=6,speed=6}}),200,"up to 200")
T.eq(strength(263,{status="burn"}),140,"Facade with a burn")
T.eq(strength(263,{status="sleep"}),70,"but not asleep")
T.eq(strength(265,nil,{status="paralyze"}),120,"SmellingSalt")
T.eq(strength(265,nil,{status="paralyze",volatile={substitute=9}}),60,"not through a substitute")
T.eq(strength(358,nil,{status="sleep"}),120,"Wake-Up Slap")
T.eq(strength(283,{hp=30},{hp=100}),70,"Endeavor evens it out")
T.eq(strength(283,{hp=100},{hp=100}),796,"or fails")
for roll,want in pairs({[1]=40,[102]=40,[103]=80,[178]=80,[179]=120,[204]=120}) do
  T.eq(strength(217,nil,nil,{random=function() return roll end}),want,"Present with "..roll)
end
for item,kind in pairs({[298]=10,[299]=11,[300]=13,[301]=12,[302]=15,[303]=1,[304]=3,[305]=4,[306]=2,[307]=14,[308]=6,
    [309]=5,[310]=7,[311]=16,[312]=17,[313]=8}) do
  local _,got=strength(449,{item=item})
  T.eq(got,kind,"Judgment with "..Holding.name(cart,item))
end
T.eq(select(2,strength(449)),0,"and without a plate")
do
  local mon=bare({item=149})
  local power,kind=strength(363,{item=149})
  T.same({power,kind},{60,10},"Natural Gift with a Cheri Berry")
  T.eq(strength(363),796,"and with nothing")
  T.eq(strength(374,{item=273}),30,"Fling with a Flame Orb")
  T.eq(strength(374),796,"and with nothing")
  T.eq(strength(374,{item=149,volatile={embargo=3}}),796,"or under an embargo")
  T.check(Holding.fixed(mon,137) and Holding.fixed(mon,112) and not Holding.fixed(mon,149),"letters stay with their owner")
end
for away,ids in pairs({air={[16]=80,[239]=80},ground={[89]=200},water={[57]=190,[250]=30}}) do
  for id,power in pairs(ids) do
    T.eq(strength(id,nil,{volatile={rolling={away=away}}}),power,"move "..id.." against someone hidden: "..away)
    T.eq(strength(id),power/2,"and against someone who isn't")
  end
end

-- One-hit moves by level.
local function floored(mine,theirs,roll)
  local a={user=bare(mine),target=bare(theirs),move=Rules.move(cart,12,{}),random=function() return roll end,opts={cart=cart}}
  local value,_,id=Effects.of(a.move).accuracy(a,30)
  return value or type(id)=="table" and id.id or id
end
T.eq(floored({level=30},{level=20},40),0,"ten levels more make it 40 in 100")
T.eq(floored({level=30},{level=20},41),12,"and no more")
T.eq(floored({level=20},{level=21},1),342,"never against a higher level")
T.eq(floored({level=30},{ability=5},1),625,"nor against Sturdy")
T.eq(floored({level=20},{level=20,ability=99},100),0,"No Guard makes it sure")

T.finish()
