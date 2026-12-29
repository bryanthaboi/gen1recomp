-- Every effect a held item can have in a battle, one case for each, from the
-- numbers of the cartridge's own rules. The items trainers hold all have one.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/held_items_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold held items")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then print("SKIP held_items_test (set HEARTGOLD_ROM)") return end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local A=require("src.core.game4.battle.Abilities")
local Bout=require("tests.gen4.support.bout")(cart)
local HeldItems=require("src.core.game4.battle.HeldItems")
local Holding=require("src.core.game4.battle.Holding")
local Order=require("src.core.game4.battle.Order")
local Rules=require("src.core.game4.battle.Rules")
local Trainer=require("src.core.game4.battle.Trainer")
local Words=require("src.core.game4.battle.Words")
local damage,pair,use=Bout.damage,Bout.pair,Bout.use
local floor=math.floor
local covered={}
local function effect(item) return Holding.data(cart,item).effect end
local function same(item,...) covered[effect(item)]=true T.same(...) end
local function case(item,...) covered[effect(item)]=true T.check(...) end
local TACKLE,EMBER,THUNDERBOLT,SWIFT,SPLASH,WATER_GUN=33,52,85,129,150,55
local function plain(power,attack,defense) return floor((attack or 50)*power*14/(50*(defense or 50)))+2 end

-- ------- strength

-- An attack of each type, and its power.
local attacks={[0]={33,35},[1]={2,50},[2]={17,60},[3]={40,15},[4]={189,20},[5]={88,50},[6]={141,20},[7]={122,20},
  [8]={232,50},[10]={52,40},[11]={55,40},[12]={22,35},[13]={84,40},[14]={93,50},[15]={181,40},[16]={239,40},[17]={44,60}}
-- By item: Silk Scarf to Metal Coat, the incenses and the plates.
local strengthens={[251]=0,[241]=1,[244]=2,[245]=3,[237]=4,[238]=5,[222]=6,[247]=7,[233]=8,[249]=10,[243]=11,[239]=12,
  [242]=13,[248]=14,[246]=15,[250]=16,[240]=17,[254]=11,[314]=14,[315]=5,[317]=11,[318]=12,
  [298]=10,[299]=11,[300]=13,[301]=12,[302]=15,[303]=1,[304]=3,[305]=4,[306]=2,[307]=14,[308]=6,[309]=5,[310]=7,[311]=16,
  [312]=17,[313]=8}
for item,kind in pairs(strengthens) do
  local id,power=attacks[kind][1],attacks[kind][2]
  local amount=Holding.data(cart,item).amount
  same(item,(damage(id,{item=item})),plain(floor(power*(100+amount)/100)),Holding.name(cart,item).." with a move of type "..kind)
  T.eq((damage(id,{item=item,volatile={embargo=3}})),plain(power),"but not under an embargo")
  local other=attacks[kind==0 and 10 or 0]
  T.eq((damage(other[1],{item=item})),plain(other[2]),"and not another type")
end
local function strength(item,id,want,mine,theirs,what,opts)
  same(item,(damage(id,mine,theirs,opts)),want,what)
end
strength(236,TACKLE,plain(70),{item=236,species=25},nil,"Light Ball for Pikachu")
strength(236,THUNDERBOLT,plain(190),{item=236,species=25},nil,"both ways")
strength(236,TACKLE,plain(35),{item=236},nil,"and nobody else")
strength(135,232,plain(60),{item=135,species=483},nil,"Adamant Orb")
strength(136,WATER_GUN,plain(48),{item=136,species=484},nil,"Lustrous Orb")
strength(112,122,plain(24),{item=112,species=487},nil,"Griseous Orb")
strength(220,TACKLE,plain(35,75),{item=220},nil,"Choice Band")
strength(297,EMBER,plain(40,75),{item=297},nil,"Choice Specs")
strength(225,SWIFT,plain(60,75),{item=225,species=380},nil,"Soul Dew")
strength(225,SWIFT,plain(60,50,75),nil,{item=225,species=381},"for both of its stats")
strength(226,SWIFT,plain(60,100),{item=226,species=366},nil,"DeepSeaTooth")
strength(227,SWIFT,plain(60,50,100),nil,{item=227,species=366},"DeepSeaScale")
strength(258,TACKLE,plain(35,100),{item=258,species=104},nil,"Thick Club")
strength(257,TACKLE,plain(35,50,100),nil,{item=257,species=132},"Metal Powder")
strength(266,TACKLE,plain(38),{item=266},nil,"Muscle Band")
strength(267,EMBER,plain(44),{item=267},nil,"Wise Glasses")
strength(268,EMBER,floor(2*plain(40)*1.2),{item=268},{primary=12,secondary=12},"Expert Belt")
strength(268,EMBER,plain(40),{item=268},nil,"only when it is super effective")
do
  local lost,ids,user=damage(TACKLE,{item=270})
  same(270,{lost,user.hp,ids[1]},{floor(plain(35)*1.3),360},"Life Orb costs a tenth")
  _,_,user=damage(TACKLE,{item=270,ability=A.MAGIC_GUARD})
  T.eq(user.hp,400,"but not with Magic Guard")
  lost,ids,user=damage(TACKLE,{item=253,hp=100})
  same(253,{user.hp,ids[#ids]},{100+math.max(1,floor(lost/8)),908},"Shell Bell")
  -- Metronome grows by a tenth each time.
  local mine,theirs=pair({item=277},{maxHp=4000,hp=4000})
  local seen,base={},plain(35)
  for i=1,12 do local before=theirs.hp use(mine,theirs,TACKLE) seen[i]=before-theirs.hp end
  same(277,{seen[1],seen[2],seen[11],seen[12]},{base,floor(base*1.1),2*base,2*base},"Metronome")
  use(mine,theirs,EMBER)
  local before=theirs.hp
  use(mine,theirs,TACKLE)
  T.eq(before-theirs.hp,base,"and starts over with another move")
end
-- Critical hits: how many there have to be.
for item,row in pairs({[232]={8},[326]={8},[256]={4,113},[259]={4,83}}) do
  local first
  damage(TACKLE,{item=item,species=row[2]},nil,nil,function(n) if n~=100 then first=first or n end return Bout.sure(n) end)
  same(item,first,row[1],Holding.name(cart,item).." makes it one in "..row[1])
end

-- ------- accuracy
local function reach(id,mine,theirs,opts)
  for value=100,1,-1 do
    local user,target=pair(mine,theirs)
    if opts and opts.ready then opts.ready(user,target) end
    if (use(user,target,id,opts,function(n) return n==100 and value or n end))[1]~=12 then return value end
  end
end
same(213,reach(1,nil,{item=213}),90,"BrightPowder")
same(255,reach(1,nil,{item=255}),effect(255)==48 and 90 or 0,"Lax Incense")
same(265,reach(21,{item=265}),82,"Wide Lens with Slam")
do
  local field={field={},mons=function() return {} end,isAlly=function() return true end,_partner=function() end,
    position=function() end}
  same(276,{reach(21,{item=276},nil,{cart=cart,battle=field}),
    reach(21,{item=276},nil,{cart=cart,battle=field,ready=function(_,target) target.volatile.pending=true end})},{90,75},
    "Zoom Lens after the target's turn")
  T.eq(reach(21,{volatile={focused=true}}),75,"a Micle Berry's effect")
end

-- ------- Berries that weaken an attack
do
  local against={[10]=12,[11]=10,[13]=11,[12]=11,[15]=12,[1]=0,[3]=12,[4]=10,[2]=12,[14]=1,[6]=12,[5]=10,[7]=14,[16]=16,
    [17]=14,[8]=5,[0]=9}
  for item,kind in pairs({[184]=10,[185]=11,[186]=13,[187]=12,[188]=15,[189]=1,[190]=3,[191]=4,[192]=2,[193]=14,[194]=6,[195]=5,
      [196]=7,[197]=16,[198]=17,[199]=8,[200]=0}) do
    local id,power=attacks[kind][1],attacks[kind][2]
    local whole=(kind==0 and 1 or 2)*plain(power)
    local lost,ids,_,target=damage(id,nil,{item=item,primary=against[kind],secondary=against[kind]})
    same(item,{lost,ids[1],target.item},{floor(whole/2),1131},Holding.name(cart,item))
    if kind~=0 then T.eq(({damage(id,nil,{item=item})})[4].item,item,"which it keeps otherwise") end
  end
end

-- ------- what it does for whoever is hit
do
  local _,ids,user,target=damage(TACKLE,nil,{item=275,maxHp=10,hp=10})
  same(275,{target.hp,ids[#ids],target.item},{1,912},"Focus Sash")
  _,_,_,target=damage(TACKLE,nil,{item=275,maxHp=10,hp=9})
  T.eq(target.hp,0,"which needs full HP")
  _,ids,_,target=damage(TACKLE,nil,{item=230,maxHp=20,hp=5})
  same(230,{target.hp,ids[#ids],target.item},{1,912,230},"Focus Band")
  _,_,_,target=damage(TACKLE,nil,{item=230,maxHp=20,hp=5},nil,function(n) return n==100 and 11 or n end)
  T.eq(target.hp,0,"one time in ten")
  _,ids,user,target=damage(TACKLE,nil,{item=211})
  same(211,{user.hp,ids[#ids],target.item},{350,1160},"Jaboca Berry")
  _,ids,user=damage(EMBER,nil,{item=211})
  T.eq(user.hp,400,"against physical attacks")
  _,ids,user,target=damage(EMBER,nil,{item=212})
  same(212,{user.hp,ids[#ids],target.item},{350,1160},"Rowap Berry")
  _,ids,_,target=damage(EMBER,nil,{item=208,primary=12,secondary=12,hp=200})
  same(208,{target.hp,ids[#ids]},{200-2*plain(40)+100,899},"Enigma Berry")
  _,_,user,target=damage(TACKLE,nil,{item=288})
  same(288,{user.item,target.item},{288},"Sticky Barb sticks to whoever touches it")
  for _,item in ipairs({221,327}) do
    _,_,_,target=damage(EMBER,{item=item})
    local flinch=target.volatile.flinch
    _,_,_,target=damage(TACKLE,{item=item})
    same(item,{target.volatile.flinch},{true},Holding.name(cart,item).." makes it flinch")
    T.eq(flinch,nil,"with the moves that say so")
  end
  local mine,theirs=pair({gender=0},{gender=1,item=280})
  same(280,{use(mine,theirs,213),theirs.volatile.infatuated==mine,mine.volatile.infatuated==theirs},
    {{162,1150},true,true},"Destiny Knot")
end

-- ------- how fast
do
  local battle={field={},turns=1,random=Bout.sure}
  local function speed(fields)
    local mon=pair(fields)
    mon.side={state={},field=battle.field}
    function battle.mons() return {mon} end
    return Order.speed(battle,mon),Order.key(battle,mon)
  end
  same(287,(speed({item=287})),75,"Choice Scarf")
  same(274,(speed({item=274,species=132})),100,"Quick Powder for Ditto")
  for _,item in ipairs({215,278,289,290,291,292,293,294}) do
    same(item,(speed({item=item})),25,Holding.name(cart,item).." weighs")
  end
  for _,item in ipairs({279,316}) do
    local _,key=speed({item=item,speed=999})
    case(item,key<-1e6,Holding.name(cart,item).." makes it the last")
  end
  battle.random=function(n) return n==5 and 1 or n end
  local _,key=speed({item=217})
  case(217,key>1e5,"Quick Claw one time in five")
  battle.random=Bout.sure
  _,key=speed({item=217})
  T.eq(key,50,"and not else")
  _,key=speed({item=210,hp=100})
  case(210,key>1e5,"Custap Berry with little HP")
end

-- ------- battles
local function item(id) return Holding.name(cart,id) end
local function says(b,lines,id,message,what)
  local at,want=Bout.says(b,lines,message)
  case(id,at~=nil,what..": "..tostring(want).." in: "..table.concat(lines," / "))
  return at
end
-- One turn with the item: what is said, and how its holder is after it.
local function turn(id,fields,number,want,what,...)
  fields.item=id
  local b,l=Bout.battle({fields})
  local lines=Bout.turn(b)
  if number then says(b,lines,id,{id=number,of=l[1],names={"ONE",item(id),...}},what) end
  same(id,want(l[1],b),true,what)
  return b,l,lines
end
local function used(b) return b.player.party[1].item==nil end
local function heals(id,hp,want)
  turn(id,{hp=hp},899,function(mon,b) return mon.hp==want and used(b) end,item(id))
end
heals(155,200,210)
heals(43,200,220)
heals(158,200,200+floor(400*Holding.data(cart,158).amount/100))
for id=159,163 do heals(id,200,250) end
turn(155,{hp=201},nil,function(mon,b) return mon.hp==201 and not used(b) end,"above half it waits")
for id,row in pairs({[149]={"paralyze",875},[150]={"sleep",887},[151]={"toxic",878},[152]={"burn",881},[153]={"freeze",884},
    [157]={"burn",881}}) do
  turn(id,{status=row[1],sleep=row[1]=="sleep" and 5 or nil},row[2],function(mon,b) return not mon.status and used(b) end,item(id))
end
turn(156,{volatile={}},nil,function() return true end,"")
do
  local function ready(id,fields,change,number,want,...)
    fields.item=id
    local b,l=Bout.battle({fields})
    change(l[1],l[2])
    local lines=Bout.turn(b)
    says(b,lines,id,{id=number,of=l[1],names={"ONE",item(id),...}},item(id))
    same(id,want(l[1],b),true,item(id).." does it")
  end
  ready(156,{},function(mon) mon.volatile.confused=4 end,890,function(mon) return not mon.volatile.confused end)
  ready(154,{},function(mon) mon.pp[tostring(SPLASH)]=1 end,902,
    function(mon) return mon.pp[tostring(SPLASH)]==10 end,Rules.message(cart,750,SPLASH))
  ready(214,{},function(mon) mon.stages.attack=-2 end,905,function(mon) return mon.stages.attack==0 end)
  ready(219,{},function(mon,foe) mon.volatile.infatuated=foe end,893,function(mon) return not mon.volatile.infatuated end,
    Words.condition(cart,"love"))
  for id,stat in pairs({[201]="attack",[202]="defense",[203]="speed",[204]="specialAttack",[205]="specialDefense"}) do
    ready(id,{hp=100},function() end,756,function(mon,b) return mon.stages[stat]==1 and used(b) end,Rules.statName(cart,stat))
  end
  ready(206,{hp=100},function() end,597,function(mon) return mon.volatile.focus==true end)
  ready(207,{hp=100},function() end,759,function(mon) return mon.stages.specialDefense==2 end,Rules.statName(cart,"specialDefense"))
  ready(209,{hp=100},function() end,1157,function(mon) return mon.volatile.focused==true end)
end
turn(234,{hp=200},908,function(mon) return mon.hp==225 end,"Leftovers")
turn(281,{hp=200,primary=3},908,function(mon) return mon.hp==225 end,"Black Sludge")
turn(281,{hp=200},1132,function(mon) return mon.hp==150 end,"Black Sludge harms the others")
turn(288,{hp=200},1132,function(mon) return mon.hp==150 end,"Sticky Barb")
do
  local b,l,lines=turn(272,{},1168,function(mon) return mon.status=="toxic" and mon.hp==400 end,"Toxic Orb")
  T.check(not used(b) and lines[1]~=nil and l[1].hp==400,"which stays, and hurts from the next turn on")
  turn(273,{},1171,function(mon) return mon.status=="burn" end,"Flame Orb")
  turn(273,{primary=10},nil,function(mon) return not mon.status end,"no Fire type burns")
  -- Looking at it once after every action.
  b,l=Bout.battle({{hp=210,item=155},{moves={TACKLE}}})
  l[2].speed=500
  lines=Bout.turn(b)
  local ate=says(b,lines,155,{id=899,of=l[1],names={"ONE",item(155)}},"an Oran Berry after a hit")
  local mine=Bout.says(b,lines,{id=795})
  T.check(ate and mine and ate<mine,"comes before the next move")
end
do -- what runs longer
  local function counts(id,move,read)
    local b,l=Bout.battle({{item=id,moves={move}}})
    Bout.turn(b)
    return read(b,l)
  end
  for id,row in pairs({[282]={258,"hail"},[283]={201,"sand"},[284]={241,"sun"},[285]={240,"rain"}}) do
    local function left(b) return b.weather==row[2] and b.field.weatherTurns end
    same(id,counts(id,row[1],left)-counts(nil,row[1],left),3,item(id).." makes it eight turns")
  end
  same(269,counts(269,115,function(b) return b.sides[1].state.reflect end)
    -counts(nil,115,function(b) return b.sides[1].state.reflect end),3,"Light Clay")
  same(286,counts(286,20,function(_,l) return l[2].volatile.wrap end),5,"Grip Claw holds on for five more turns")
  local function drained(id) return counts(id,202,function(_,l) return l[1].hp end) end
  local b,l=Bout.battle({{hp=100,moves={202}}})
  Bout.turn(b)
  local gain=l[1].hp-100
  b,l=Bout.battle({{hp=100,moves={202},item=296}})
  Bout.turn(b)
  same(296,l[1].hp-100,floor(gain*1.3),"Big Root")
  T.eq(drained(296),400,"and no more than there is room for")
  b,l=Bout.battle({{item=271,moves={76}}})
  local lines=Bout.turn(b)
  says(b,lines,271,{id=1251,of=l[1],names={"ONE",item(271)}},"Power Herb")
  T.check(l[2].hp<400,"strikes at once")
end
do -- Choice items hold their owner to one move
  for _,id in ipairs({220,287,297}) do
    local b,l=Bout.battle({{item=id,moves={SPLASH,TACKLE}}})
    T.eq(Rules.moveBlocked(l[1],l[1].moves[2]),nil,"any move at first")
    Bout.turn(b)
    same(id,{Rules.moveBlocked(l[1],l[1].moves[1]),Rules.moveBlocked(l[1],l[1].moves[2])},{nil,911},item(id).." allows only one")
    b.menu,b.cursor,b.moves="moves",2,l[1].moves
    b:_select()
    T.eq(b.blockedNotice and Bout.squeeze(b.blockedNotice.text),
      Bout.squeeze(b:_text(911,{item(id),Rules.message(cart,750,SPLASH)})),"and the menu says so")
    Holding.take(cart,b,l[1])
    T.eq(Rules.moveBlocked(l[1],l[1].moves[2]),nil,"without the item it is free")
  end
end
do -- going away
  local b,l=Bout.battle({{item=228,speed=1},{speed=999,ability=A.SHADOW_TAG}})
  b:_act()
  says(b,Bout.shown(b),228,{id=782,of=l[1],names={"ONE",item(228)}},"Smoke Ball")
  T.eq(b.result,"fled","always gets away")
  b,l=Bout.battle({{item=295},{ability=A.SHADOW_TAG}})
  same(295,{(Rules.trappedBy(l[1],l[2])),(Rules.trappedBy(l[1],l[2],true))},{false,true},"Shed Shell lets it change places only")
  b,l=Bout.battle({{item=278,primary=2,secondary=2},{ability=A.ARENA_TRAP}})
  same(278,(Rules.trappedBy(l[1],l[2])),true,"Iron Ball holds down a bird")
  T.check(Rules.multiplier(4,l[1],l[2])>0,"which the ground can reach")
end
do -- first to move
  local b,l=Bout.battle({{speed=1,item=210,hp=100}})
  local lines=Bout.turn(b)
  local told=says(b,lines,210,{id=1254,of=l[1],names={"ONE",item(210)}},"Custap Berry")
  T.check(told==1 and used(b),"is eaten before anyone moves")
end
do -- money
  for _,id in ipairs({223,319}) do
    local b=Bout.battle({{item=id}})
    Bout.enter(b)
    same(id,b.lucky,true,item(id).." counts for the whole battle")
    b=Bout.battle({{},{item=id}})
    Bout.enter(b)
    same(id,b.lucky,true,"even when the other side has it")
  end
  local function prize(id)
    local p={name="Ethan",trainerId=1,sprite=0,map=33,money=0,box={},seen={},caught={},flags={},settings={1,1,1},inventory={},
      badges=8,badgeSet={},party={{species=150,level=100,moves={33},pid=0,item=id,ivs={31,31,31,31,31,31}}}}
    local b=require("src.core.game4.battle.Battle").trainer(cart,p,2)
    b.random=Bout.sure
    for _=1,40 do
      if b.phase=="done" or b.phase=="result" then break end
      if b.phase=="choose" then b:_act(b.ally.moves[1]) end
      Bout.shown(b)
    end
    return p.money,b.trainer.prize
  end
  local usual,due=prize()
  T.eq(usual,due,"the usual prize")
  same(223,(prize(223)),2*usual,"twice as much with an Amulet Coin")
end

-- ------- what is left, and who holds it

-- Exp. Share, Soothe Bell, Cleanse Tag, Everstone, Lucky Egg and those that
-- only make somebody evolve have their tests elsewhere.
local outside={[0]=true,[51]=true,[53]=true,[59]=true,[64]=true,[66]=true,[70]=true,[87]=true,[142]=true,[143]=true,[144]=true,
  [145]=true,[146]=true}
for id=1,536 do
  if not (id>=113 and id<=134) then
    local kind=effect(id)
    if not outside[kind] then T.check(covered[kind],item(id).." (effect "..kind..") has a case") end
  end
end
local held,trainers={},0
for id=1,737 do
  local ok,trainer=pcall(Trainer.load,cart,{starter=155},id)
  for _,mon in ipairs(ok and trainer and trainer.party or {}) do
    if (mon.item or 0)>0 then
      if not held[mon.item] then held[mon.item]=true trainers=trainers+1 end
      -- A Nugget, a Pinap Berry and a Kelpsy Berry are only held.
      T.check(covered[effect(mon.item)] or effect(mon.item)==0,"trainer "..id.."'s "..item(mon.item).." does something")
      T.eq(mon.holds and mon.holds.id,mon.item,"and is known in battle")
    end
  end
end
T.check(trainers>=10,"trainers hold "..trainers.." different items")
T.check(HeldItems.hold==Holding.hold,"one way to hold something")
T.finish()
