-- Every ability with something to do in a battle, one case for each, from the
-- numbers of the cartridge's own rules.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/abilities_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold abilities")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then print("SKIP abilities_test (set HEARTGOLD_ROM)") return end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local A=require("src.core.game4.battle.Abilities")
local Bout=require("tests.gen4.support.bout")(cart)
local Order=require("src.core.game4.battle.Order")
local Rules=require("src.core.game4.battle.Rules")
local Words=require("src.core.game4.battle.Words")
local damage,pair,use=Bout.damage,Bout.pair,Bout.use
local floor=math.floor
local covered={}
local function case(ability,...) covered[ability]=true T.check(...) end
local function same(ability,...) covered[ability]=true T.same(...) end
local TACKLE,EMBER,WATER_GUN,THUNDERBOLT,VINE_WHIP,ICE_BEAM,EARTHQUAKE,SCRATCH=33,52,55,85,22,58,89,10
local SWIFT,POUND,SPLASH=129,1,150

-- What a move with this power takes off when nothing else counts. factor is
-- for the power, then for the attack, then for the defense.
local function plain(power,attack,defense) return floor((attack or 50)*power*14/(50*(defense or 50)))+2 end

-- ------- strength

local function strength(ability,id,want,mine,theirs,opts,what)
  same(ability,(damage(id,mine,theirs,opts)),want,what)
end
T.eq((damage(TACKLE)),plain(35),"Tackle on its own")
for ability,row in pairs({[A.OVERGROW]={VINE_WHIP,35},[A.BLAZE]={EMBER,40},[A.TORRENT]={WATER_GUN,40},
    [A.SWARM]={141,20}}) do
  strength(ability,row[1],plain(floor(row[2]*1.5)),{ability=ability,hp=133},nil,nil,"stronger with a third of its HP")
  strength(ability,row[1],plain(row[2]),{ability=ability,hp=134},nil,nil,"but not with more")
end
strength(A.HUGE_POWER,TACKLE,plain(35,100),{ability=A.HUGE_POWER},nil,nil,"Huge Power doubles Attack")
strength(A.HUGE_POWER,EMBER,plain(40),{ability=A.HUGE_POWER},nil,nil,"and leaves Special Attack")
strength(A.PURE_POWER,TACKLE,plain(35,100),{ability=A.PURE_POWER},nil,nil,"so does Pure Power")
strength(A.HUSTLE,TACKLE,plain(35,75),{ability=A.HUSTLE},nil,nil,"Hustle")
strength(A.GUTS,TACKLE,plain(35,75),{ability=A.GUTS,status="burn"},nil,nil,"Guts takes no notice of a burn")
strength(A.GUTS,TACKLE,plain(35),{ability=A.GUTS},nil,nil,"and needs a condition")
strength(A.MARVEL_SCALE,TACKLE,plain(35,50,75),nil,{ability=A.MARVEL_SCALE,status="poison"},nil,"Marvel Scale")
strength(A.THICK_FAT,EMBER,plain(20),nil,{ability=A.THICK_FAT},nil,"Thick Fat against Fire")
strength(A.THICK_FAT,ICE_BEAM,plain(47),nil,{ability=A.THICK_FAT},nil,"and Ice")
strength(A.HEATPROOF,EMBER,plain(20),nil,{ability=A.HEATPROOF},nil,"Heatproof")
strength(A.DRY_SKIN,EMBER,plain(50),nil,{ability=A.DRY_SKIN},nil,"Dry Skin burns well")
strength(A.TECHNICIAN,TACKLE,plain(52),{ability=A.TECHNICIAN},nil,nil,"Technician")
strength(A.TECHNICIAN,163,plain(70),{ability=A.TECHNICIAN},nil,{},"leaves strong moves")
strength(A.IRON_FIST,418,plain(48),{ability=A.IRON_FIST},nil,nil,"Iron Fist with Bullet Punch")
strength(A.IRON_FIST,TACKLE,plain(35),{ability=A.IRON_FIST},nil,nil,"and nothing without a fist")
strength(A.RECKLESS,36,plain(108),{ability=A.RECKLESS},nil,nil,"Reckless with Take Down")
strength(A.RIVALRY,TACKLE,plain(43),{ability=A.RIVALRY,gender=0},{gender=0},nil,"Rivalry among males")
strength(A.RIVALRY,TACKLE,plain(26),{ability=A.RIVALRY,gender=0},{gender=1},nil,"with a female")
strength(A.RIVALRY,TACKLE,plain(35),{ability=A.RIVALRY,gender=2},{gender=1},nil,"and without gender")
strength(A.ADAPTABILITY,TACKLE,2*plain(35),{ability=A.ADAPTABILITY,primary=0},nil,nil,"Adaptability")
strength(A.TINTED_LENS,TACKLE,2*floor(plain(35)/2),{ability=A.TINTED_LENS},{primary=5,secondary=5},nil,"Tinted Lens")
strength(A.FILTER,EMBER,floor(2*plain(40)*3/4),nil,{ability=A.FILTER,primary=12,secondary=12},nil,"Filter")
strength(A.SOLID_ROCK,EMBER,floor(2*plain(40)*3/4),nil,{ability=A.SOLID_ROCK,primary=12,secondary=12},nil,"Solid Rock")
strength(A.SOLID_ROCK,EMBER,2*plain(40),{ability=A.MOLD_BREAKER},{ability=A.SOLID_ROCK,primary=12,secondary=12},nil,
  "Mold Breaker goes through it")
covered[A.MOLD_BREAKER]=true
strength(A.SOLAR_POWER,SWIFT,plain(60,75),{ability=A.SOLAR_POWER},nil,{weather="sun"},"Solar Power in the sun")
strength(A.FLOWER_GIFT,TACKLE,plain(35,75),{ability=A.FLOWER_GIFT},nil,{weather="sun"},"Flower Gift")
strength(A.FLOWER_GIFT,SWIFT,plain(60,50,75),nil,{ability=A.FLOWER_GIFT},{weather="sun"},"for both of its stats")
strength(A.NORMALIZE,EMBER,floor(plain(40)*1.5),{ability=A.NORMALIZE,primary=0},{ability=A.FLASH_FIRE},nil,
  "Normalize makes Ember a Normal move")
strength(A.SCRAPPY,TACKLE,plain(35),{ability=A.SCRAPPY},{primary=7,secondary=7},nil,"Scrappy hits a Ghost")
strength(A.SIMPLE,TACKLE,plain(35,100),{ability=A.SIMPLE,stages={attack=1}},nil,nil,"Simple counts a stage twice")
strength(A.UNAWARE,TACKLE,plain(35),{stages={attack=6}},{ability=A.UNAWARE},nil,"Unaware sees no stage")
strength(A.UNAWARE,TACKLE,plain(35),{ability=A.UNAWARE},{stages={defense=6}},nil,"on either side")
do
  -- The first roll out of 16 is for the critical hit.
  local first=true
  local function once(n) if n==16 and first then first=false return 1 end return Bout.sure(n) end
  same(A.SNIPER,(damage(TACKLE,{ability=A.SNIPER},nil,nil,once)),3*plain(35),"Sniper trebles a critical hit")
  for _,ability in ipairs({A.SHELL_ARMOR,A.BATTLE_ARMOR}) do
    first=true
    same(ability,(damage(TACKLE,nil,{ability=ability},nil,once)),plain(35),"no critical hits on "..ability)
  end
  local asked
  damage(TACKLE,{ability=A.SUPER_LUCK},nil,nil,function(n) asked=asked or n==8 return Bout.sure(n) end)
  case(A.SUPER_LUCK,asked,"Super Luck makes it one in eight")
end
same(A.SKILL_LINK,(damage(3,{ability=A.SKILL_LINK})),5*plain(15),"Skill Link always hits five times")

-- ------- accuracy: the highest number of 100 that still hits
local function reach(id,mine,theirs,opts)
  local function hits(value)
    local lost=damage(id,mine,theirs,opts,function(n) return n==100 and value or n end)
    return lost>0
  end
  for value=100,1,-1 do if hits(value) then return value end end
  return 0
end
same(A.COMPOUND_EYES,reach(TACKLE),95,"Tackle hits 95 times in 100")
same(A.COMPOUND_EYES,reach(21,{ability=A.COMPOUND_EYES}),97,"Compound Eyes with Slam")
same(A.SAND_VEIL,reach(SCRATCH,nil,{ability=A.SAND_VEIL},{weather="sand"}),80,"Sand Veil in a sandstorm")
same(A.SNOW_CLOAK,reach(SCRATCH,nil,{ability=A.SNOW_CLOAK},{weather="hail"}),80,"Snow Cloak in hail")
same(A.TANGLED_FEET,reach(SCRATCH,nil,{ability=A.TANGLED_FEET,volatile={confused=3}}),50,"Tangled Feet in confusion")
same(A.HUSTLE,reach(SCRATCH,{ability=A.HUSTLE}),80,"Hustle aims badly")
same(A.NO_GUARD,reach(21,{ability=A.NO_GUARD,stages={accuracy=-6}}),100,"No Guard never misses")
same(A.KEEN_EYE,use(select(1,pair()),select(2,pair(nil,{ability=A.KEEN_EYE})),28),{704},"Keen Eye against Sand-Attack")

-- ------- what doesn't get through
local function refused(ability,id,want,theirs,mine,opts,what)
  theirs=theirs or {}
  theirs.ability=ability
  local lost,ids,_,target=damage(id,mine,theirs,opts)
  same(ability,{ids[1],lost<=0},{want,true},what or "ability "..ability.." against move "..id)
  return target
end
do
  local target=refused(A.VOLT_ABSORB,THUNDERBOLT,635,{hp=100})
  T.eq(target.hp,200,"and gets a fourth back")
  refused(A.VOLT_ABSORB,86,638,nil,nil,nil,"Thunder Wave with full HP")
  T.eq(refused(A.WATER_ABSORB,WATER_GUN,635,{hp=100}).hp,200,"Water Absorb too")
  T.eq(refused(A.DRY_SKIN,WATER_GUN,635,{hp=100}).hp,200,"and Dry Skin")
  T.eq(refused(A.MOTOR_DRIVE,THUNDERBOLT,622).stages.speed,1,"Motor Drive gets faster")
  T.eq(refused(A.FLASH_FIRE,EMBER,656).volatile.kindled,true,"Flash Fire remembers")
  refused(A.FLASH_FIRE,261,656,nil,nil,nil,"Will-O-Wisp feeds it too")
  local user=pair({ability=A.FLASH_FIRE,volatile={kindled=true}})
  local _,other=pair()
  use(user,other,EMBER)
  T.eq(400-other.hp,floor(floor(50*40*14/2500)*1.5)+2,"and is half as strong again")
end
refused(A.LEVITATE,EARTHQUAKE,21)
refused(A.WONDER_GUARD,TACKLE,18)
T.check((damage(EMBER,nil,{ability=A.WONDER_GUARD,primary=12,secondary=12}))>0,"but Fire burns Grass")
refused(A.SOUNDPROOF,48,689)
refused(A.STURDY,12,625,nil,nil,nil,"Sturdy")
do
  local user,target=pair({level=30},{ability=A.DAMP})
  same(A.DAMP,use(user,target,120),{628},"Damp keeps Self-Destruct from going off")
  T.eq(user.hp,400,"at no cost")
end
for ability,row in pairs({[A.LIMBER]={86,644},[A.OBLIVIOUS]={213,647},[A.INSOMNIA]={79,0},[A.VITAL_SPIRIT]={79,0},
    [A.IMMUNITY]={77,650},[A.OWN_TEMPO]={109,653},[A.WATER_VEIL]={261,686},[A.CLEAR_BODY]={45,669},[A.WHITE_SMOKE]={45,669},
    [A.HYPER_CUTTER]={45,704},[A.SUCTION_CUPS]={18,659}}) do
  local user,target=pair({gender=0},{gender=1,ability=ability})
  local ids=use(user,target,row[1])
  case(ability,(row[2]==0 or ids[1]==row[2]) and not target.status and not target.volatile.confused
    and not target.volatile.infatuated and not next(target.stages),"ability "..ability.." keeps off move "..row[1]..": "..tostring(ids[1]))
end
do
  local user,target=pair(nil,{ability=A.MAGMA_ARMOR})
  use(user,target,ICE_BEAM)
  same(A.MAGMA_ARMOR,target.status,nil,"Magma Armor doesn't freeze")
  user,target=pair(nil,{ability=A.SHIELD_DUST})
  use(user,target,EMBER)
  same(A.SHIELD_DUST,target.status,nil,"Shield Dust keeps the burn off")
  user,target=pair(nil,{ability=A.INNER_FOCUS})
  use(user,target,44)
  same(A.INNER_FOCUS,target.volatile.flinch,nil,"Inner Focus doesn't flinch")
  user,target=pair(nil,{ability=A.LEAF_GUARD})
  use(user,target,77,{cart=cart,weather="sun"})
  same(A.LEAF_GUARD,target.status,nil,"Leaf Guard in the sun")
  -- One chance in ten, doubled.
  local limits={}
  for _,ability in ipairs({0,A.SERENE_GRACE}) do
    for value=1,100 do
      user,target=pair({ability=ability})
      use(user,target,EMBER,nil,function(n) return n==100 and value or n end)
      if target.status=="burn" then limits[ability]=value end
    end
  end
  same(A.SERENE_GRACE,{limits[0],limits[A.SERENE_GRACE]},{10,20},"Serene Grace doubles the chance")
end
do
  local user,target=pair(nil,{ability=A.STICKY_HOLD,item=234})
  same(A.STICKY_HOLD,{use(user,target,168)[1]~=402,target.item},{true,234},"Sticky Hold keeps its item")
end

-- ------- what touching does
for ability,row in pairs({[A.STATIC]={"paralyze",123},[A.POISON_POINT]={"poison",66},[A.FLAME_BODY]={"burn",88},
    [A.EFFECT_SPORE]={"sleep",50}}) do
  local _,ids,user=damage(TACKLE,nil,{ability=ability})
  same(ability,{user.status,ids[#ids]},{row[1],row[2]},"touching ability "..ability)
  _,_,user=damage(EMBER,nil,{ability=ability})
  T.eq(user.status,nil,"but not from afar")
end
do
  local _,ids,user=damage(TACKLE,nil,{ability=A.ROUGH_SKIN})
  same(A.ROUGH_SKIN,{ids[#ids],user.hp},{672,350},"Rough Skin takes an eighth")
  _,_,user=damage(TACKLE,{ability=A.MAGIC_GUARD},{ability=A.ROUGH_SKIN})
  same(A.MAGIC_GUARD,user.hp,400,"but not from Magic Guard")
  _,ids,user=damage(TACKLE,nil,{ability=A.AFTERMATH,hp=1})
  same(A.AFTERMATH,{ids[#ids],user.hp},{1099,300},"Aftermath takes a fourth")
  local _,said,mine,theirs=damage(TACKLE,{gender=0},{ability=A.CUTE_CHARM,gender=1})
  same(A.CUTE_CHARM,{said[#said],mine.volatile.infatuated==theirs},{707,true},"Cute Charm")
  _,said,_,theirs=damage(EMBER,nil,{ability=A.COLOR_CHANGE})
  same(A.COLOR_CHANGE,{said[#said],theirs.primary},{641,10},"Color Change")
  _,said,mine=damage(202,{hp=200},{ability=A.LIQUID_OOZE})
  same(A.LIQUID_OOZE,{said[#said],mine.hp<200},{720,true},"Liquid Ooze")
  local user2,target=pair(nil,{ability=A.SYNCHRONIZE})
  local got=use(user2,target,86)
  same(A.SYNCHRONIZE,{got,user2.status},{{120,123},"paralyze"},"Synchronize hands it back")
  user2,target=pair(nil,{ability=A.SYNCHRONIZE})
  use(user2,target,92)
  T.eq(user2.status,"poison","bad poison as the ordinary one")
  _,_,mine=damage(36,{ability=A.ROCK_HEAD})
  same(A.ROCK_HEAD,mine.hp,400,"Rock Head feels no recoil")
  user2,target=pair(nil,{ability=A.ANGER_POINT})
  local first=true
  use(user2,target,TACKLE,nil,function(n) if n==16 and first then first=false return 1 end return Bout.sure(n) end)
  same(A.ANGER_POINT,target.stages.attack,6,"Anger Point after a critical hit")
end

-- ------- how fast
do
  local battle={field={},turns=1,random=Bout.sure}
  local function speed(fields,weather)
    battle.weather=weather
    local mon=pair(fields)
    mon.side={state={},field=battle.field}
    function battle.mons() return {mon} end
    return Order.speed(battle,mon),Order.key(battle,mon)
  end
  same(A.SWIFT_SWIM,{speed({ability=A.SWIFT_SWIM},"rain")},{100,100},"Swift Swim")
  same(A.CHLOROPHYLL,{speed({ability=A.CHLOROPHYLL},"sun")},{100,100},"Chlorophyll")
  same(A.QUICK_FEET,(speed({ability=A.QUICK_FEET,status="paralyze"})),75,"Quick Feet")
  same(A.UNBURDEN,(speed({ability=A.UNBURDEN,volatile={laden=true}})),100,"Unburden without its item")
  T.eq((speed({ability=A.UNBURDEN,item=234,volatile={laden=true}})),50,"and with it")
  same(A.SLOW_START,(speed({ability=A.SLOW_START,volatile={paced={slow=0}}})),25,"Slow Start")
  local _,late=speed({ability=A.STALL,speed=999})
  case(A.STALL,late<-1e6,"Stall is always late")
end

-- ------- battles: what is said, and in which order
local function name(ability) return Rules.message(cart,720,ability) end
local function says(b,lines,ability,message,what)
  local at,want=Bout.says(b,lines,message)
  case(ability,at~=nil,what..": "..tostring(want).." in: "..table.concat(lines," / "))
  return at
end
for ability,row in pairs({[A.DRIZZLE]={"rain",619},[A.SAND_STREAM]={"sand",695},[A.DROUGHT]={"sun",698},
    [A.SNOW_WARNING]={"hail",701}}) do
  local b,l=Bout.battle({{},{ability=ability}})
  says(b,Bout.enter(b),ability,Words.ability(cart,row[2],l[2]),"brings the weather")
  T.eq(b.weather,row[1],"and there it is")
  T.eq(#Bout.enter(b),0,"which it says once")
end
for ability,number in pairs({[A.MOLD_BREAKER]=1087,[A.PRESSURE]=1238,[A.SLOW_START]=1112}) do
  local b,l=Bout.battle({{ability=ability}})
  says(b,Bout.enter(b),ability,Words.ability(cart,number,l[1]),"is announced")
end
do
  local b,l=Bout.battle({{ability=A.INTIMIDATE}})
  says(b,Bout.enter(b),A.INTIMIDATE,{id=662,of={l[1],l[2]},names={"ONE",name(22),"TWO",Rules.statName(cart,"attack")}},"Intimidate")
  T.eq(l[2].stages.attack,-1,"cuts Attack")
  b,l=Bout.battle({{ability=A.INTIMIDATE},{ability=A.CLEAR_BODY}})
  says(b,Bout.enter(b),A.CLEAR_BODY,{id=727,of={l[2],l[1]},names={"TWO",name(29),"ONE",name(22)}},"unless Clear Body suppresses it")
  T.eq(l[2].stages.attack,nil,"which leaves it")
  b,l=Bout.battle({{ability=A.TRACE},{ability=A.LEVITATE}})
  says(b,Bout.enter(b),A.TRACE,{id=679,of={l[1],l[2]},names={"ONE","TWO",name(26)}},"Trace")
  T.eq(l[1].ability,A.LEVITATE,"copies it")
  b,l=Bout.battle({{ability=A.DOWNLOAD},{defense=40}})
  says(b,Bout.enter(b),A.DOWNLOAD,Words.ability(cart,622,l[1],Rules.statName(cart,"attack")),"Download")
  T.eq(l[1].stages.attack,1,"goes for the lower defense")
  b,l=Bout.battle({{ability=A.ANTICIPATION,primary=12,secondary=12},{moves={EMBER}}})
  says(b,Bout.enter(b),A.ANTICIPATION,{id=1106,of=l[1],names={name(107),"ONE"}},"Anticipation")
  b,l=Bout.battle({{ability=A.FOREWARN},{moves={TACKLE,126,EMBER}}})
  says(b,Bout.enter(b),A.FOREWARN,Words.ability(cart,1109,l[1],Rules.message(cart,750,126)),"Forewarn")
  b,l=Bout.battle({{ability=A.FRISK},{item=234}})
  says(b,Bout.enter(b),A.FRISK,{id=1118,of=l[1],names={"ONE",require("src.core.game4.Inventory").name(cart,234)}},"Frisk")
  b,l=Bout.battle({{ability=A.FORECAST},weather="rain"})
  l[1].species=351
  says(b,Bout.enter(b),A.FORECAST,{id=721,of=l[1],names={"ONE"}},"Castform changes with the weather")
  T.eq(l[1].primary,11,"and is a Water type")
  b,l=Bout.battle({{ability=A.CLOUD_NINE},weather="rain"})
  same(A.CLOUD_NINE,require("src.core.game4.battle.Field").weather(b),nil,"Cloud Nine")
  l[1].ability=A.AIR_LOCK
  same(A.AIR_LOCK,require("src.core.game4.battle.Field").weather(b),nil,"and Air Lock")
end
-- The end of the turn.
local function lasting(ability,fields,weather,number,change,what,more)
  fields.ability=ability
  fields.hp=fields.hp or 200
  local b,l=Bout.battle({fields,more,weather=weather})
  local lines=Bout.turn(b)
  if number then says(b,lines,ability,Words.ability(cart,number,l[1]),what) end
  same(ability,l[1].hp-200,change,what)
end
lasting(A.RAIN_DISH,{},"rain",635,25,"Rain Dish")
lasting(A.ICE_BODY,{},"hail",635,25,"Ice Body")
lasting(A.DRY_SKIN,{},"rain",635,50,"Dry Skin in the rain")
lasting(A.SOLAR_POWER,{},"sun",1096,-50,"Solar Power costs an eighth")
lasting(A.POISON_HEAL,{status="poison"},nil,635,50,"Poison Heal")
lasting(A.HEATPROOF,{status="burn"},nil,nil,-25,"Heatproof halves a burn")
lasting(A.MAGIC_GUARD,{status="burn"},nil,nil,0,"Magic Guard takes nothing")
lasting(A.BAD_DREAMS,{status="sleep",sleep=5},nil,nil,-50,"Bad Dreams",{ability=A.BAD_DREAMS})
do
  covered[A.BAD_DREAMS]=true
  local b,l=Bout.battle({{ability=A.SPEED_BOOST}})
  Bout.turn(b)
  local lines=Bout.turn(b)
  says(b,lines,A.SPEED_BOOST,Words.ability(cart,622,l[1],Rules.statName(cart,"speed")),"Speed Boost")
  b,l=Bout.battle({{ability=A.SHED_SKIN,status="poison"}})
  b.random=function(n) return n==10 and 3 or Bout.sure(n) end
  Bout.turn(b)
  same(A.SHED_SKIN,l[1].status,nil,"Shed Skin")
  b,l=Bout.battle({{ability=A.HYDRATION,status="poison"},weather="rain"})
  Bout.turn(b)
  same(A.HYDRATION,l[1].status,nil,"Hydration in the rain")
  b,l=Bout.battle({{ability=A.TRUANT,moves={TACKLE}}})
  Bout.enter(b)
  Bout.turn(b)
  local once=l[2].hp
  lines=Bout.turn(b)
  T.check(once<400 and l[2].hp==once,"Truant strikes every second turn")
  says(b,lines,A.TRUANT,{id=832,of=l[1],names={"ONE"}},"Truant")
  Bout.turn(b)
  T.check(l[2].hp<once,"and strikes again")
  b,l=Bout.battle({{speed=100},{speed=50,ability=A.STEADFAST}})
  Bout.teach(l[1],{44})
  lines=Bout.turn(b)
  local flinched=Bout.says(b,lines,{id=181,of=l[2],names={"TWO"}})
  local faster=says(b,lines,A.STEADFAST,Words.ability(cart,622,l[2],Rules.statName(cart,"speed")),"Steadfast")
  T.check(flinched and faster and faster==flinched+1,"right after it flinched")
  b,l=Bout.battle({{ability=A.EARLY_BIRD,status="sleep",sleep=5}})
  Bout.turn(b)
  same(A.EARLY_BIRD,l[1].sleep,3,"Early Bird sleeps twice as fast")
  b,l=Bout.battle({{moves={TACKLE}},{ability=A.PRESSURE}})
  local before=l[1].pp[tostring(TACKLE)]
  Bout.turn(b)
  same(A.PRESSURE,before-l[1].pp[tostring(TACKLE)],2,"Pressure costs two PP")
  b,l=Bout.battle({{ability=A.GLUTTONY,hp=200,item=201}})
  Bout.turn(b)
  same(A.GLUTTONY,l[1].stages.attack,1,"Gluttony eats at half its HP")
  b,l=Bout.battle({{ability=A.KLUTZ,hp=200,item=234}})
  Bout.turn(b)
  same(A.KLUTZ,l[1].hp,200,"Klutz has nothing from its Leftovers")
end
-- Leaving.
do
  local function held(ability,fields,mine)
    local b,l=Bout.battle({mine or {},{ability=ability}})
    for key,value in pairs(fields or {}) do l[1][key]=value end
    return Rules.trappedBy(l[1],l[2]),Rules.trappedBy(l[1],l[2],true),b
  end
  same(A.SHADOW_TAG,{(held(A.SHADOW_TAG))},{true},"Shadow Tag")
  T.eq((held(A.SHADOW_TAG,nil,{ability=A.SHADOW_TAG})),false,"but not another one")
  same(A.ARENA_TRAP,{(held(A.ARENA_TRAP)),(held(A.ARENA_TRAP,{primary=2}))},{true,false},"Arena Trap holds who stands")
  same(A.MAGNET_PULL,{(held(A.MAGNET_PULL)),(held(A.MAGNET_PULL,{primary=8}))},{false,true},"Magnet Pull holds Steel")
  local b,l=Bout.battle({{},{ability=A.SHADOW_TAG}})
  local turns=b.turns
  b:_act()
  local lines=Bout.shown(b)
  says(b,lines,A.SHADOW_TAG,Words.ability(cart,39,l[2]),"is told")
  T.same({b.phase,b.turns},{"choose",turns},"and costs no turn")
  b,l=Bout.battle({{ability=A.RUN_AWAY,speed=1},{speed=999,ability=A.SHADOW_TAG}})
  b:_act()
  says(b,Bout.shown(b),A.RUN_AWAY,Words.ability(cart,783,l[1]),"Run Away")
  T.eq(b.result,"fled","always gets away")
  local mon=pair({ability=A.NATURAL_CURE,status="poison"})
  A.left(mon)
  same(A.NATURAL_CURE,mon.status,nil,"Natural Cure")
end
-- Two against two.
do
  local twins=10
  local b,l=Bout.battle({{moves={THUNDERBOLT}},{},{},{ability=A.LIGHTNINGROD}},twins)
  local lines=Bout.turn(b,l[2])
  says(b,lines,A.LIGHTNINGROD,Words.ability(cart,724,l[4]),"Lightningrod")
  T.check(l[2].hp==400 and l[4].hp<400,"takes it")
  b,l=Bout.battle({{moves={WATER_GUN}},{},{},{ability=A.STORM_DRAIN}},twins)
  Bout.turn(b,l[2])
  same(A.STORM_DRAIN,{l[2].hp,l[4].hp<400},{400,true},"Storm Drain")
  b,l=Bout.battle({{moves={SWIFT}},{},{},{}},twins)
  Bout.turn(b,l[2])
  local usual=400-l[2].hp
  b,l=Bout.battle({{moves={SWIFT},ability=A.PLUS},{},{ability=A.MINUS},{}},twins)
  Bout.turn(b,l[2])
  same(A.PLUS,(400-l[2].hp)>usual*1.4,true,"Plus with Minus")
  b,l=Bout.battle({{moves={SWIFT},ability=A.MINUS},{},{ability=A.PLUS},{}},twins)
  Bout.turn(b,l[2])
  same(A.MINUS,(400-l[2].hp)>usual*1.4,true,"and the other way around")
end
-- Outside: whom they meet and what they find.
do
  local Shiny=require("src.core.game4.battle.Shiny")
  local function meets(ability,fields)
    local lead={species=19,level=30,moves={33},pid=7,gender=0,ability=ability}
    -- Every number in turn, so that anything can come up.
    local n=0
    return Shiny.identity(cart,{trainerId=1,party={lead}},19,function(low,high)
      if high<=2 then return fields end
      n=n+4099
      return low+n%(high-low+1)
    end,true)
  end
  same(A.CUTE_CHARM,meets(A.CUTE_CHARM,1).gender,1,"Cute Charm meets the other gender")
  same(A.SYNCHRONIZE,meets(A.SYNCHRONIZE,0).pid%25,7,"Synchronize its own nature")
  T.check(meets(A.SYNCHRONIZE,1).pid%25~=7,"every second time")
  local pickup=require("src.core.game4.battle.Pickup")
  local function found(ability,level,chance,roll,item)
    local p={party={{species=19,level=level,moves={33},pid=0,ability=ability,item=item}}}
    pickup(cart,p,function(n) return n==10 and chance or roll end)
    return p.party[1].item
  end
  same(A.PICKUP,{found(A.PICKUP,1,1,1),found(A.PICKUP,1,1,99),found(A.PICKUP,1,1,100),found(A.PICKUP,100,1,98)},
    {17,92,25,41},"Pickup")
  T.same({found(A.PICKUP,1,2,1),(found(A.PICKUP,1,1,1,234))},{nil,234},"one time in ten, with free hands")
  same(A.HONEY_GATHER,{found(A.HONEY_GATHER,100,1,50),found(A.HONEY_GATHER,11,1,10)},{94,94},"Honey Gather")
  T.eq(found(A.HONEY_GATHER,10,1,6),nil,"rarely at a low level")
end
-- Multitype is Arceus's plate, Illuminate and Stench only count on the field.
do
  local mon=Rules.mon(cart,493,50)
  Rules.hold(cart,mon,298)
  same(A.MULTITYPE,mon.primary,10,"Multitype goes by the plate")
end
local outside={[1]=true,[35]=true}
for ability=1,123 do
  if not outside[ability] then T.check(covered[ability],"ability "..ability.." ("..tostring(name(ability))..") has a case") end
end
T.finish()
