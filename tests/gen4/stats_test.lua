-- Natures, what battles teach, friendship, and what an older save gets.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/stats_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold stats")
local Stats=require("src.core.game4.battle.Stats")
local names={"maxHp","attack","defense","speed","specialAttack","specialDefense"}
local function species(...)
  local base={...}
  return {u8=function(i) return base[i+1] end}
end
local function list(values)
  local out={}
  for i,name in ipairs(names) do out[i]=values[name] end
  return out
end

-- Worked out by hand. The first: HP floor((2*108+24+floor(74/4))*78/100)+78+10
-- is 289, and Adamant makes 253 Attack 278 and 151 Sp. Atk 135.
local dragon=species(108,130,95,102,80,85)
T.same(list(Stats.values(dragon,78,{24,12,30,5,16,23},{74,190,91,23,48,84},3)),{289,278,193,171,135,171},"Adamant, level 78")
T.same(list(Stats.values(dragon,78,{24,12,30,5,16,23},{74,190,91,23,48,84},0)),{289,253,193,171,151,171},"Hardy changes nothing")
T.same(list(Stats.values(species(35,55,30,90,50,40),5,0,nil,10)),{18,9,8,15,10,9},"Timid at level 5: 14 Speed is 15, 10 Attack is 9")
local up={"attack","defense","speed","specialAttack","specialDefense"}
for nature=0,24 do
  local plain=Stats.values(dragon,50,31,nil,0)
  local got=Stats.values(dragon,50,31,nil,nature)
  local raised,lowered=up[math.floor(nature/5)+1],up[nature%5+1]
  for _,name in ipairs(names) do
    local want=plain[name]
    if raised~=lowered then
      if name==raised then want=math.floor(want*110/100) elseif name==lowered then want=math.floor(want*90/100) end
    end
    T.eq(got[name],want,"nature "..nature.." on "..name)
  end
end
T.same({Stats.values(dragon,50,31,{0,3,0,0,0,0}).attack,Stats.values(dragon,50,31,{0,8,0,0,0,0}).attack},
  {150,Stats.values(dragon,50,31).attack+1},"four of them make a point, two points at level 50 one")
-- 230 Defense at level 100: 460+31+63+5 is 559. The product still fits. At
-- 596 it doesn't any more.
T.eq(Stats.values(species(1,1,230,1,1,1),100,31,{0,0,252,0,0,0},5).defense,614,"a high stat")
T.eq(Stats.values(species(1,1,249,1,1,1),100,31,{0,0,252,0,0,0},5).defense,math.floor((597*110-65536)/100),
  "the product has 16 bits")

local path=os.getenv("HEARTGOLD_ROM")
if not path or path=="" then return T.finish() end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Identity=require("src.core.game4.Identity")
local Inventory=require("src.core.game4.Inventory")
local Maps=require("src.core.game4.Maps")
local Roster=require("src.core.game4.battle.Roster")
local SaveCheck=require("src.core.game4.SaveCheck")
local Trainer=require("src.core.game4.battle.Trainer")

local function record(id,level,extra)
  local r={species=id,level=level,moves={33},pid=0,ivs={10,10,10,10,10,10},pp={},ot="Ethan",otId=1}
  for k,v in pairs(extra or {}) do r[k]=v end
  Identity.prepare(cart,r)
  Roster.store(r,Roster.mon(cart,r))
  return r
end
local function sum(evs) local n=0 for _,v in ipairs(evs or {}) do n=n+v end return n end

-- ------- what a battle teaches
do
  local r=record(155,20)
  local before=Roster.mon(cart,r)
  -- Geodude leaves one point of Defense.
  for _=1,40 do Roster.train(cart,r,74) end
  T.same(r.evs,{0,0,40,0,0,0},"forty Geodude")
  T.eq(Roster.mon(cart,r).defense,before.defense,"it doesn't show before the next level")
  local new=Roster.recount(cart,r)
  T.eq(new.defense,before.defense+2,"then it does: ten points, two at level 20")
  T.eq(r.counted,nil,"and there is nothing left to count")
  r.item=290 -- Power Belt
  Roster.train(cart,r,74)
  T.eq(r.evs[3],45,"the Power Belt adds four")
  r.item=294 -- Power Weight
  Roster.train(cart,r,74)
  T.same(r.evs,{4,0,46,0,0,0},"the Power Weight adds four to HP")
  r.item=215 -- Macho Brace
  Roster.train(cart,r,74)
  T.eq(r.evs[3],48,"the Macho Brace doubles them")
  r.evs={0,0,254,0,0,0}
  Roster.train(cart,r,74)
  T.eq(r.evs[3],255,"255 is the most for one")
  r.evs={255,0,254,0,0,0}
  Roster.train(cart,r,74)
  T.eq(sum(r.evs),510,"510 is the most for all")
  Roster.train(cart,r,155)
  T.eq(sum(r.evs),510,"and nothing gets past it")
end

-- ------- HP across a new count
do
  local r=record(155,20)
  r.hp=10
  r.evs={252,0,0,0,0,0}
  local old=r.maxHp
  Roster.recount(cart,r)
  T.eq(r.maxHp,old+13,"63 more points of HP make 30.2 of 17.6 at level 20")
  T.eq(r.hp,23,"and it has them at once")
  r.hp=0
  r.evs=nil
  Roster.recount(cart,r)
  T.eq(r.hp,0,"a fainted one stays that way")
  local shed=record(292,40,{evs={252,0,0,0,0,0}})
  T.same({shed.maxHp,shed.hp},{1,1},"Shedinja has 1 HP")
end

-- ------- a save from before all this
do
  local r=record(155,50,{pid=3,evs={252,252,0,0,0,0}})
  local want=r.maxHp
  local boxed=record(16,30,{evs={100,0,0,0,0,0}})
  local kept=record(19,30)
  local full=boxed.maxHp
  -- What the older version stored: no EVs in it.
  r.maxHp,r.hp=want-31,math.floor((want-31)/2)
  boxed.maxHp,boxed.hp=full-7,full-7
  local moves,p={33,45,52},{name="Ethan",trainerId=1,map=33,seen={},caught={},flags={}}
  r.moves=moves
  p.party,p.box={r},{boxed,kept}
  local hp=kept.hp
  Roster.prepare(cart,p)
  T.same({r.level,r.maxHp,r.moves},{50,want,{33,45,52}},"level and moves stay")
  local share=math.floor((want-31)/2)/(want-31)
  T.eq(r.hp,math.ceil(share*want),"and so does its share of HP")
  T.same({boxed.maxHp,boxed.hp},{full,full},"a full one in the Box is still full")
  T.same({kept.maxHp,kept.hp},{hp,hp},"others aren't touched")
  local again=r.hp
  Roster.prepare(cart,p)
  T.eq(r.hp,again,"a second time changes nothing")
end

-- ------- friendship
do
  local p={map=33,party={}}
  local r=record(155,20,{friendship=99})
  Roster.befriend(cart,p,r,"level")
  T.same({r.friendship,r.mood},{104,40},"a level below 100 points")
  Roster.befriend(cart,p,r,"level")
  T.eq(r.friendship,107,"from 100 on it is less")
  r.friendship=200
  Roster.befriend(cart,p,r,"level")
  T.eq(r.friendship,202,"and least from 200 on")
  r.friendship,r.ball,r.item=50,11,218
  Roster.befriend(cart,p,r,"level")
  T.eq(r.friendship,59,"Luxury Ball first, then the Soothe Bell: (5+1)*1.5")
  r.eggLocation=Maps[33].section
  Roster.befriend(cart,p,r,"level")
  T.eq(r.friendship,69,"and where it hatched: (5+1+1)*1.5")
  Roster.befriend(cart,p,r,"faint")
  T.eq(r.friendship,68,"none of it matters when it is sad")
  r.friendship=3
  Roster.befriend(cart,p,r,"outclassed")
  T.eq(r.friendship,0,"never below 0")
  r.friendship=254
  Roster.befriend(cart,p,r,"level")
  T.eq(r.friendship,255,"never above 255")
  T.eq(Roster.friendship(cart,{species=113}),140,"Chansey starts with 140")
  local egg={species=155,egg=true}
  Roster.befriend(cart,p,egg,"level")
  T.eq(egg.friendship,nil,"an Egg has no feelings yet")
end

-- ------- trainers
do
  -- CreateNPCTrainerParty makes the personality from the trainer, so a nature
  -- is the same in every game.
  local natures={}
  for id=1,60 do
    local ok,one=pcall(Trainer.load,cart,{},id)
    if ok then
      local two=Trainer.load(cart,{},id)
      for i,mon in ipairs(one.party) do
        natures[mon.pid%25]=true
        T.eq(two.party[i].pid,mon.pid,"trainer "..id.."'s Pokémon "..i.." is always the same")
        local want=Stats.values(require("src.import.gen5.Binary").reader(cart:member("a/0/0/2",mon.species)),
          mon.level,mon.iv,nil,mon.pid%25)
        T.eq(mon.attack,want.attack,"and its nature counts")
      end
    end
  end
  local n=0
  for _ in pairs(natures) do n=n+1 end
  T.check(n>8,"they don't all have the same nature")
  for _,class in ipairs({66,67,70,72,73,74,75,76,86,87,88,89,98,103,104,105,106,107,108,110,112}) do
    T.check(Trainer.league(class),"class "..class.." is a Leader or of the League")
  end
  T.check(not Trainer.league(2) and not Trainer.league(23),"a Youngster and the rival aren't")
end

-- ------- vitamins and Berries
do
  local p={map=33,inventory={["46"]=30,["170"]=9,["45"]=2,["50"]=3},party={}}
  local r=record(155,50,{friendship=50})
  p.party[1]=r
  local attack=Roster.mon(cart,r).attack
  local stat,changed,kinder=Inventory.train(cart,p,46,r)
  T.same({stat,changed,kinder,r.evs[2],r.friendship,r.mood},{2,true,true,10,55,8},"Protein")
  T.check(Roster.mon(cart,r).attack>attack,"shows at once")
  for _=1,9 do Inventory.train(cart,p,46,r) end
  T.eq(r.evs[2],100,"ten of them make 100")
  local left=Inventory.count(p,46)
  T.eq(Inventory.train(cart,p,46,r),nil,"an eleventh does nothing")
  T.check(not Inventory.use(p,46,r,cart),"nor from the Bag")
  T.eq(Inventory.count(p,46),left,"and isn't used up")
  r.evs={0,0,255,0,250,0}
  Inventory.train(cart,p,46,r)
  T.eq(r.evs[2],5,"510 for all")
  r.evs={0,100,0,0,0,0}
  r.friendship=80
  stat,changed,kinder=Inventory.train(cart,p,170,r)
  T.same({stat,changed,kinder,r.evs[2],r.friendship},{2,true,true,90,90},"a Kelpsy Berry takes ten")
  r.friendship=255
  stat,changed,kinder=Inventory.train(cart,p,170,r)
  T.same({stat,changed,kinder,r.evs[2]},{2,true,false,80},"also from one that can't like you more")
  r.evs,r.friendship={0,0,0,0,0,0},80
  stat,changed,kinder=Inventory.train(cart,p,170,r)
  T.same({stat,changed,kinder},{2,false,true},"one with nothing to lose eats it for you")
  r.friendship=255
  T.eq(Inventory.train(cart,p,170,r),nil,"but not when there is nothing to gain either")
  local shed=record(292,40)
  T.eq(Inventory.train(cart,p,45,shed),nil,"Shedinja takes no HP Up")

  -- A Rare Candy.
  r=record(155,13,{friendship=50})
  p.party[1]=r
  r.hp=0
  local old,new=Inventory.candy(cart,p,50,r)
  T.same({r.level,r.experience},{14,new.growth.u32(4*14)},"the EXP of the next level")
  T.same({r.hp,old.level,new.level},{new.maxHp-old.maxHp,13,14},"a fainted one gets up with what it gained")
  T.eq(r.friendship,55,"it likes candy")
  r=record(155,100)
  T.eq(Inventory.candy(cart,p,50,r),nil,"not at level 100")
  p.party[1]=r
  r.friendship=100
  p.inventory["34"]=1
  r.hp=1
  Inventory.use(p,34,r,cart)
  T.eq(r.friendship,95,"EnergyPowder is bitter")
  local ok,why=SaveCheck.check(cart,{party={r},box={}})
  T.check(ok or not tostring(why):find("maxHp",1,true),"the save repeats the HP of its stats: "..tostring(why))
end
T.finish()
