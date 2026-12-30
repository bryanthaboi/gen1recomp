-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/day_care_test.lua
-- The Route 34 Day Care: boarding, growth, prices, breeding and hatching,
-- with the real scripts and data. Continue is checked at every stage.
local T=require("tests.harness").suite("HeartGold Day Care")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local route33=require("tests.gen4.support.route33_save")
local DayCare=require("src.core.game4.field.DayCare")
local Identity=require("src.core.game4.Identity")
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local check,eq,same=T.check,T.eq,T.same

-- r.no lists the questions to answer with no, r.slot is the party choice.
local function start(party,change)
  local p=route33(0,155)
  p.map,p.x,p.z,p.dir,p.party=38,372,440,"up",party
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(self,b,i)
    local key=b.."/"..i
    self.heard=self.heard or {}
    self.heard[#self.heard+1]=key
    local no=self.no and self.no[key]
    self.refuse[9500],self.refuse[9501]=no,no
  end})
  r.menu=function(self,menu)
    if self.slot then menu.cursor=self.slot;menu:keypressed("z") else menu:keypressed("x") end
  end
  return r
end
local function heard(r,key)
  for _,k in ipairs(r.heard or {}) do if k==key then return true end end
  return false
end
local function lady(r,opts)
  opts=opts or {}
  r.no,r.slot,r.heard,r.choose={},opts.slot,{},opts.choose
  for _,k in ipairs(opts.no or {}) do r.no[k]=true end
  if not r:at(331,3,7) then r:walk(331,3,7) end
  r:talk("up")
  check(not r.game.showMoney and not r.game.menu,"the lady's windows close")
end
local function man(r,no)
  r.no,r.heard={},{}
  for _,k in ipairs(no or {}) do r.no[k]=true end
  if not r:at(38,365,411) then r:walk(38,365,411) end
  r:talk("up")
end
local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end
local function board(...) return {species=155,isStarter=true,level=18},... end

-- Older saves get an identity once.
do
  local r=start({board({species=16,level=9},{species=95,level=9,pid=1234567,nature=3},
    {species=175,level=1,egg=true})},function(p) p.box={{species=132,level=10,hp=12,moves={144},pp={}}} end)
  local before={}
  for i,m in ipairs(r.p.party) do
    check(m.pid and m.pid>=0 and m.pid<2^32 and m.gender==Identity.gender(cart,m.species,m.pid),"party "..i.." has a gender from its personality")
    check(m.ivs==nil or m.egg,"stats of party "..i.." are as before")
    before[i]=m.pid
  end
  eq(r.p.party[3].pid,1234567,"a known personality is kept")
  check(r.p.box[1].pid and r.p.box[1].gender==2,"Ditto in the Box has no gender")
  saved(r,"after the upgrade")
  for i,m in ipairs(r.p.party) do eq(m.pid,before[i],"party "..i.." keeps its personality") end
  same(r.p.daycare,{mons={}},"the Day Care of an old save is empty")
  local natured={species=16,level=9,nature=7,gender="female"}
  Identity.prepare(cart,natured)
  check(natured.pid%25==7 and natured.gender==1 and natured.pid%256<cart:member("a/0/0/2",16):byte(17),
    "an identity agrees with what was known")
end

-- Violet City's trade hands over its Pokémon with all of its own data.
do
  local r=start({board({species=69,level=12})},function(p) p.map,p.x,p.z=162,3,5 end)
  r.slot=2
  r:talk("left")
  local rocky=r.p.party[2]
  check(rocky.species==95 and rocky.level==12 and rocky.nickname and rocky.ot and rocky.otId==48926,"Bellsprout becomes Onix")
  eq(rocky.otGender,0,"from a boy")
  same(rocky.ivs,{25,20,25,15,15,15},"six stats of its own")
  check(rocky.pid==9711 and rocky.gender==Identity.gender(cart,95,9711),"and its personality")
  check(not Profile.owns(r.p,rocky),"the player isn't its Trainer")
  check(rocky.maxHp==Rules.mon(cart,95,12,nil,nil,rocky.ivs).maxHp,"its health follows from them")
  saved(r,"traded")
end

-- Too few Pokémon, then the questions and the choice.
do
  local r=start({board({species=175,level=1,egg=true})})
  r:walk(38,362,404)
  lady(r,{slot=1})
  check(heard(r,"439/36") and #r.p.daycare.mons==0,"the only Pokémon can't stay")
  r=start({board({species=16,level=9})})
  lady(r,{slot=2})
  check(heard(r,"439/39") and #r.p.party==2,"nor can one of two")
  r=start({board({species=16,level=9,hp=0},{species=175,level=1,egg=true},{species=19,level=6,hp=0})},
    function(p) p.box={{species=21,level=5,hp=10,moves={64},pp={}},{species=21,level=5,hp=10,moves={64},pp={}}} end)
  lady(r,{slot=1})
  check(heard(r,"439/38") and #r.p.party==4,"the last healthy one can't stay")
  lady(r,{slot=3})
  check(heard(r,"439/40") and #r.p.party==4,"an Egg can't stay")
  lady(r)
  check(heard(r,"439/29") and #r.p.party==4,"leaving the party screen changes nothing")
  lady(r,{slot=2,no={"439/21"}})
  check(heard(r,"439/26") and #r.p.party==4,"nor does declining")
  lady(r,{slot=2,no={"439/24"}})
  eq(#r.p.daycare.mons,1,"a fainted one may stay while another is healthy")
end

-- One boarder, then two, with their things. Growth, price and moves.
do
  local r=start({board({species=16,level=9,gender=1,item=217,nickname="Pip",friendship=99,ball=4},
    {species=16,level=9,gender=0,status="poison"},{species=19,level=6})})
  local pid=r.p.party[2].pid
  lady(r,{slot=2,no={"439/24"}})
  eq(DayCare.state(r.p),2,"one boarder")
  eq(#r.p.party,3,"and three in the party")
  local mon=r.p.daycare.mons[1]
  check(mon.pid==pid and mon.item==217 and mon.nickname=="Pip" and mon.gender==1 and mon.friendship==99 and mon.ball==4,
    "it keeps its identity, item, name, friendship and ball")
  local function penned()
    local list={}
    for _,o in ipairs(r.w:objects(331)) do if o.id==250 or o.id==251 then list[#list+1]=o end end
    return list
  end
  eq(#penned(),1,"it can be seen in the pen")
  check(require("src.core.game4.Actors").new(cart):frame(penned()[1].sprite,"down",0),"with a sprite of its own")
  saved(r,"one boarder")
  eq(#penned(),1,"it is still there after Continue")
  man(r)
  check(heard(r,"439/2"),"the man mentions the one")
  saved(r,"one boarder, outside")

  lady(r,{slot=2})
  eq(DayCare.state(r.p),3,"two boarders")
  eq(#r.p.party,2,"and two in the party")
  eq(r.p.daycare.mons[2].status,nil,"poison is not kept")
  eq(#penned(),2,"both are in the pen")
  saved(r,"two boarders")
  man(r)
  check(heard(r,"439/18"),"the pair gets on")

  -- Steps are experience. Money is short, then the offer is declined.
  local first=r.p.daycare.mons[1]
  local growth=Roster.mon(cart,first).growth
  first.boarded=growth.u32(13*4)-first.experience
  eq(DayCare.growth(cart,r.p,1),4,"four levels gained")
  eq(DayCare.price(cart,r.p,1),500,"at 100 for each and 100 more")
  first.boarded=first.boarded-1
  eq(DayCare.growth(cart,r.p,1),3,"one step short is three")
  first.boarded=first.boarded+1
  local function pick(n) return function(_,list) return #list.items==3 and n or 3 end end
  r.p.money=499
  lady(r,{no={},choose=pick(1)})
  check(heard(r,"439/31") and heard(r,"439/27") and #r.p.daycare.mons==2 and r.p.money==499,"500 is more than 499")
  r.p.money=5000
  lady(r,{no={"439/33"},choose=pick(1)})
  check(#r.p.daycare.mons==2 and r.p.money==5000,"declining the price changes nothing")
  lady(r,{choose=pick(3)})
  check(heard(r,"439/29") and #r.p.daycare.mons==2,"nor does Cancel")
  local due=r.p.daycare.mons[1].experience+r.p.daycare.mons[1].boarded
  lady(r,{no={"439/28"},choose=pick(1)})
  eq(r.p.money,4500,"the price is paid once")
  eq(#r.p.daycare.mons,1,"one is taken home")
  local home=r.p.party[3]
  check(home.pid==pid and home.item==217 and home.nickname=="Pip" and home.level==13 and home.experience==due,
    "the same one, at level 13")
  eq(home.boarded,nil,"its steps are settled")
  check(home.hp==home.maxHp and home.hp>0 and Profile.valid(r.w,r.p),"rested, and a valid save")
  for _,id in ipairs(home.moves) do check(home.pp[tostring(id)]>0,"move "..id.." has PP") end
  same(home.moves,Rules.learnset(cart,16,13),"with the moves of its level")
  eq(#penned(),1,"the pen has one left")
  saved(r,"one taken home")
  lady(r,{no={"439/24"}})
  eq(#r.p.daycare.mons,0,"the other goes home for 100")
  eq(r.p.money,4400,"with nothing gained")
  eq(DayCare.state(r.p),0,"the Day Care is empty")
  saved(r,"empty again")
end

-- Levelling drops the oldest moves, and level 100 is the end.
do
  local p={party={},box={},seen={},caught={},contacts={},flags={},calls={},trainerId=1,name="T"}
  DayCare.prepare(cart,p)
  p.party={{species=155,level=10},{species=16,level=100}}
  Roster.prepare(cart,p)
  local mon=p.party[1]
  mon.moves,mon.pp={15,249,33,43},{["15"]=3,["249"]=1,["33"]=2,["43"]=5}
  local growth=Roster.mon(cart,mon).growth
  DayCare.put(cart,p,1)
  eq(require("src.core.game4.Records").get(p,41),1,"leaving one is counted")
  p.daycare.mons[1].boarded=growth.u32(20*4)-mon.experience
  local expected={15,249,33,43}
  for level=11,20 do for _,id in ipairs(Rules.learnset(cart,155,level,level-1)) do Rules.learn(expected,id) end end
  local back=DayCare.take(cart,p,1)
  eq(back.level,20,"to level 20")
  same(back.moves,expected,"new moves push out the first, even Cut")
  eq(back.pp["43"],5,"a kept move keeps its PP")
  check(back.pp["15"]==nil and back.pp["249"]==nil,"a lost one is forgotten")
  local champ=p.party[1]
  local top=champ.experience
  DayCare.put(cart,p,1)
  p.daycare.mons[1].boarded=100000
  eq(DayCare.growth(cart,p,1),0,"level 100 stays")
  eq(DayCare.take(cart,p,1).experience,top,"with no more experience")
  for _=1,4 do p.party[#p.party+1]={species=16,level=5} end
  Roster.prepare(cart,p)
  p.daycare.mons={{species=16,level=5,moves={33},pp={},boarded=0,experience=125}}
  check(DayCare.take(cart,p,1)==nil and #p.daycare.mons==1 and #p.party==6,"a full party takes nobody back")
end

-- Breeding rules on two parents.
local function couple(a,b,egg)
  local p={party={{species=155,level=18}},box={},seen={},caught={},contacts={},flags={},calls={},
    trainerId=1,name="T",map=38}
  a.level,b.level=a.level or 10,b.level or 10
  for _,m in ipairs({a,b}) do
    m.moves=m.moves or Rules.learnset(cart,m.species,m.level)
    m.pp={}
  end
  p.daycare={mons={a,b}}
  DayCare.prepare(cart,p)
  Roster.prepare(cart,p)
  p.daycare.egg=egg
  return p
end
do
  local function chance(a,b) return DayCare.compatibility(cart,couple(a,b)) end
  eq(chance({species=16,gender=0},{species=16,gender=1}),50,"one species, one Trainer")
  eq(chance({species=16,gender=0,ot="X",otId=9},{species=16,gender=1}),70,"one species, two Trainers")
  eq(chance({species=16,gender=0},{species=21,gender=1}),20,"two species of one group")
  eq(chance({species=16,gender=0,ot="X",otId=9},{species=21,gender=1}),50,"and two Trainers")
  eq(chance({species=16,gender=0},{species=16,gender=0}),0,"two males")
  eq(chance({species=16,gender=0},{species=155,gender=1}),0,"no common group")
  eq(chance({species=16,gender=0},{species=132}),20,"Ditto")
  eq(chance({species=132},{species=81,ot="X",otId=9}),50,"Ditto and a stranger's Magnemite")
  eq(chance({species=132},{species=132}),0,"two Ditto")
  eq(chance({species=81},{species=81}),0,"two without gender")
  eq(chance({species=175,gender=0},{species=132}),0,"a baby")
  eq(chance({species=175,gender=0},{species=175,gender=1}),0,"two babies")
end

local function dice(...)
  local list,at={...},0
  return function(a,b)
    at=at+1
    local v=list[at] or list[#list]
    return math.max(a,math.min(b,v))
  end
end
do
  -- 255 steps after the second arrives, then every 256.
  local p=couple({species=16,gender=0},{species=16,gender=1})
  local found
  for step=1,600 do if DayCare.step(cart,p,dice(65535)) then found=step end end
  eq(found,nil,"bad luck lays no Egg")
  p=couple({species=16,gender=0},{species=16,gender=1})
  p.contacts["6"]=true
  local days={}
  for step=1,600 do
    if DayCare.step(cart,p,dice(0,7,9)) then days[#days+1]=step;p.daycare.egg=nil end
  end
  same(days,{255,511},"an Egg may come at step 255 and every 256 after")
  eq(p.calls["5"],1,"the man wants to ring")
  p.calls,p.flags[tostring(0x992)]={},true
  p.daycare.mons[2].boarded=254
  check(DayCare.step(cart,p,dice(0,7,9)),"later Eggs come too")
  eq(p.calls["5"],nil,"without a call unless asked for")
  p.daycare.mons[2].boarded=254
  check(not DayCare.step(cart,p,dice(0)),"one Egg at a time")
  check(p.daycare.mons[1].boarded>600,"and the parents still grow")
  p=couple({species=16,gender=0},{species=16,gender=0})
  p.daycare.mons[2].boarded=254
  check(not DayCare.step(cart,p,dice(0)),"two males find nothing")
end
do
  -- Everstone, about half of the time.
  local function nature(a,b,...)
    local p=couple(a,b)
    p.daycare.mons[2].boarded=254
    assert(DayCare.step(cart,p,...))
    return p.daycare.egg%25
  end
  local seed=0
  local function lucky(low)
    local n=0
    return function(a,b)
      n=n+1
      if n==1 then return 0 end
      if n==2 then return low end
      seed=(seed*1103515245+12345)%2^31
      return a+math.floor(seed/65536)%(b-a+1)
    end
  end
  eq(nature({species=16,gender=0,pid=1025*256+200,item=229},{species=16,gender=1},lucky(32766)),(1025*256+200)%25,
    "an Everstone passes on the nature")
  local other=0
  for _=1,40 do
    if nature({species=16,gender=0,pid=1025*256+200,item=229},{species=16,gender=1},lucky(32767))~=(1025*256+200)%25 then other=other+1 end
  end
  check(other>20,"or it does not")
end
do
  local function baby(a,b,pid)
    local p=couple(a,b,pid or 1)
    local egg=assert(DayCare.give(cart,p))
    check(egg==p.party[2] and egg.egg and egg.level==1 and egg.pid==(pid or 1) and p.daycare.egg==nil
      and egg.eggCycles==cart:member("a/0/0/2",egg.species):byte(18) and not egg.isStarter,"an ordinary Egg")
    return egg.species,egg
  end
  eq(baby({species=17,gender=0},{species=18,gender=1}),16,"the first stage hatches")
  eq(baby({species=16,gender=0},{species=22,gender=1}),21,"of the mother's species")
  eq(baby({species=57,gender=0},{species=132}),56,"or the partner of Ditto")
  eq(baby({species=132},{species=82}),81,"even without gender")
  eq(baby({species=32,gender=0},{species=29,gender=1},0x8001),32,"Nidoran's personality decides:")
  eq(baby({species=32,gender=0},{species=29,gender=1},0x7fff),29,"male or female")
  eq(baby({species=313,gender=0},{species=314,gender=1},0x8000),313,"as with Volbeat")
  eq(baby({species=184,gender=1},{species=183,gender=0}),183,"Marill without Sea Incense")
  eq(baby({species=184,gender=1,item=254},{species=183,gender=0}),298,"Azurill with it")
  eq(baby({species=143,gender=1},{species=132,item=316}),446,"Munchlax with Full Incense")
  eq(baby({species=25,gender=1},{species=25,gender=0}),172,"Pichu needs none")
  local _,pichu=baby({species=25,gender=1},{species=25,gender=0,item=236})
  local volt
  for _,id in ipairs(pichu.moves) do volt=volt or id==344 end
  check(volt,"a Light Ball teaches Volt Tackle")
  eq(baby({species=490,moves={33}},{species=132}),489,"Manaphy's Egg holds Phione")

  -- Stats: a Power Weight, two more from either parent, the rest random.
  local a={species=16,gender=0,ivs={1,2,3,4,5,6},item=294}
  local b={species=16,gender=1,ivs={11,12,13,14,15,16}}
  for _=1,30 do
    local _,egg=baby({species=16,gender=0,ivs=a.ivs,item=294},{species=16,gender=1,ivs=b.ivs})
    eq(egg.ivs[1],1,"Power Weight passes on HP")
    local same_=0
    for i=1,6 do if egg.ivs[i]==a.ivs[i] or egg.ivs[i]==b.ivs[i] then same_=same_+1 end end
    check(same_>=3 and #egg.ivs==6,"three stats are inherited")
  end
  local _,plain=baby({species=16,gender=0},{species=16,gender=1})
  local fifteen=0
  for i=1,6 do if plain.ivs[i]==15 then fifteen=fifteen+1 end end
  check(fifteen>=3,"parents from older saves pass on their even stats")

  -- Moves: the father's Egg moves, then machines, then what both know.
  local special=cart:eggMoves(16)
  check(#special>0,"Pidgey has Egg moves")
  local _,egg=baby({species=16,gender=0,moves={special[1],19,15,98}},{species=16,gender=1,moves={98,special[2]}})
  local set={}
  for _,id in ipairs(egg.moves) do set[id]=true end
  check(set[special[1]] and not set[special[2]],"an Egg move comes from the father only")
  check(set[19] and not set[15],"Fly fits a Pidgey, Cut does not")
  check(set[98]==true,"a level-up move both parents know is passed on")
  local _,none=baby({species=16,gender=0,moves={98}},{species=16,gender=1,moves={33}})
  for _,id in ipairs(none.moves) do check(id~=98,"one that only one knows is not") end
  -- With Ditto the male still counts as the father, a female does not.
  _,egg=baby({species=132},{species=16,gender=0,moves={special[1]}})
  eq(egg.moves[#egg.moves],special[1],"a male passes moves on with Ditto")
  _,egg=baby({species=132},{species=16,gender=1,moves={special[1]}})
  for _,id in ipairs(egg.moves) do check(id~=special[1],"a female with Ditto passes on none") end
end

-- From the first Egg to hatching, with the man.
do
  local r=start({board({species=16,level=9,gender=1},{species=16,level=9,gender=0},{species=19,level=6},
    {species=21,level=6},{species=161,level=6})})
  r:walk(38,362,404)
  eq(r:var(0x408E),3,"the Day Care couple introduced themselves")
  lady(r,{slot=2})
  eq(#r.p.daycare.mons,2,"both parents board")
  r:walk(38,365,411)
  local care=r.p.daycare
  care.mons[2].boarded=254
  local random=math.random
  math.random=function(a,b) if a==0 and b==65535 then return 1 end return random(a,b) end
  repeat r:press("left") until care.egg or care.mons[2].boarded>300
  math.random=random
  eq(care.egg,65537,"the couple finds an Egg on the next step")
  eq(DayCare.state(r.p),1,"it waits with the man")
  saved(r,"an Egg waiting")
  eq(r.p.daycare.egg,65537,"the Egg is still waiting")
  lady(r)
  check(heard(r,"439/25") and #r.p.daycare.mons==2,"the lady sends the player to him")
  r:walk(38,362,404)
  eq(r.w:object(38,10).dir,"left","he looks the other way while he has one")
  local party=#r.p.party
  for _=1,2 do
    r.p.party[#r.p.party+1]={species=16,level=2}
    Identity.prepare(cart,r.p.party[#r.p.party])
  end
  Roster.prepare(cart,r.p)
  eq(#r.p.party,party+2,"a full party")
  man(r)
  check(heard(r,"439/4") and r.p.daycare.egg and #r.p.party==6,"no room, and he keeps the Egg")
  saved(r,"still waiting")
  r.p.party[#r.p.party]=nil
  man(r)
  check(heard(r,"439/11") and r.p.daycare.egg==nil,"the Egg is handed over")
  local egg=r.p.party[6]
  check(egg.egg and egg.species==16 and #egg.ivs==6,"a Pidgey Egg with its own stats")
  eq(DayCare.state(r.p),3,"the parents stay")
  eq(r:var(0x408E),4,"the first Egg is remembered")
  check(r:flag(0x992) and r:flag(0x99E),"and calls are asked for")
  saved(r,"carrying the Egg")
  man(r)
  eq(#r.p.party,6,"there is no second one")
  r:walk(38,362,404)
  eq(r.w:object(38,10).dir,"down","he looks ahead again")

  egg=r.p.party[6]
  local pid,ivs,moves=egg.pid,{unpack(egg.ivs)},{unpack(egg.moves)}
  egg.eggCycles=0
  r.p.eggSteps=253
  saved(r,"about to hatch")
  r:walk(38,365,411)
  local mon=r.p.party[6]
  check(not mon.egg and mon.species==16 and mon.level==1,"it hatches")
  eq(mon.pid,pid,"with the personality it was found with")
  same(mon.ivs,ivs,"its stats")
  same(mon.moves,moves,"and its moves")
  eq(mon.gender,Identity.gender(cart,16,pid),"and its gender")
  check(Profile.owns(r.p,mon),"the player is its Trainer")
  saved(r,"hatched")

  -- Refused twice, an Egg is gone.
  r.p.daycare.egg=5
  man(r,{"439/1"})
  check(r.p.daycare.egg==5 or #r.p.party==6,"a first no is questioned")
  r.p.party[6]=nil
  r.p.daycare.egg=5
  man(r,{"439/1","439/10"})
  check(heard(r,"439/3") and r.p.daycare.egg==nil and #r.p.party==5,"a second no gives it up")
  saved(r,"Egg refused")
end

-- The starter can board, and its Egg is not another starter.
do
  local r=start({board({species=132,level=9},{species=19,level=6},{species=21,level=6})})
  lady(r,{slot=1,no={"439/24"}})
  check(r.p.daycare.mons[1].isStarter,"the starter boards")
  saved(r,"starter boarding")
  lady(r,{slot=1})
  r.p.daycare.egg=77
  man(r)
  local egg=r.p.party[#r.p.party]
  check(egg.egg and egg.species==155 and not egg.isStarter,"its Egg is an ordinary Egg")
  saved(r,"the starter's Egg")
  check(not r.p.party[#r.p.party].isStarter,"also after Continue")
  egg=r.p.party[#r.p.party]
  egg.eggCycles,r.p.eggSteps=0,254
  r:press("left")
  check(not r.p.party[#r.p.party].egg and not r.p.party[#r.p.party].isStarter,"and hatched")
end

-- Damaged Day Care data never stops a save from loading.
do
  local empty={party={},box={},trainerId=1}
  DayCare.command({p=empty,cart=cart,set=function(_,id,value) eq(id..value,"x0","nobody is boarding") end},313,"x")
  same(empty.daycare,{mons={}},"a player with no Day Care yet gets an empty one")
  local good={species=16,level=5,moves={33},pp={},boarded=3,experience=125}
  local function repaired(value)
    local p={party={},box={},trainerId=1,daycare=value}
    DayCare.prepare(cart,p)
    return p.daycare
  end
  for _,v in ipairs({false,7,"x",{},{mons=3},{egg=5},{mons={false}},{mons={{species=999,level=5,moves={}}}}}) do
    same(repaired(v),{mons={}},"unreadable data is emptied")
  end
  local r=repaired({mons={good},egg=5})
  check(#r.mons==1 and r.egg==nil,"one parent has no Egg")
  local bad={species=16,level=5,moves={33},boarded=-4,gender=1}
  r=repaired({mons={bad,{species=16,level=5,moves={33},pp={},boarded=1.5,gender=0},good},egg=5})
  check(#r.mons==2 and r.mons[1].boarded==0 and r.mons[2].boarded==0 and r.mons[1].pp and r.egg==5,
    "readable Pokémon are kept with their Egg")
  r=repaired({mons={{species=16,level=5,moves={33},gender=1},{species=16,level=5,moves={33},gender=1}},egg=5})
  eq(r.egg,nil,"two females have none")
end

-- Calling the couple. The list of messages follows both phone scripts.
do
  local Gear=require("src.core.game4.Gear")
  local p={name="T",sprite=0,map=38,x=365,z=411,party={},box={},trainerId=1,contacts={["6"]=true,["7"]=true},
    daycare={mons={}}}
  local function mon(species,gender,boarded)
    return {species=species,level=5,moves={33},pp={},experience=125,gender=gender,pid=1,boarded=boarded}
  end
  local function said(contact,mons,egg)
    p.daycare={mons=mons,egg=egg}
    local out={}
    for _,line in ipairs(DayCare.phone(cart,p,contact,p.sprite==97,p.map==331)) do out[#out+1]=line[1] end
    return out
  end
  same(said(6,{}),{2,4,11},"the man, with nobody there")
  same(said(6,{mon(16,0,0)}),{2,5,11},"with one Pokémon")
  same(said(6,{mon(16,0,0),mon(16,1,0)}),{2,6,8,11},"with two of a kind")
  same(said(6,{mon(16,0,0),mon(16,0,0)}),{2,6,10,11},"with two males")
  same(said(6,{mon(16,0,0),mon(16,1,0)},5),{2,3},"with an Egg")
  same(said(7,{}),{3,10},"the lady, with nobody there")
  same(said(7,{mon(16,0,0)}),{3,5,9},"with one that has not grown")
  same(said(7,{mon(16,0,500)}),{3,5,6,8},"with one that has")
  same(said(7,{mon(16,0,0),mon(16,1,500)}),{3,5,6,9},"with two, one grown")
  same(said(7,{mon(16,0,500),mon(16,1,500)}),{3,5,6,6,9},"with two grown")
  p.sprite,p.map=97,331
  same(said(7,{}),{2},"standing beside her")
  p.sprite,p.map=0,38
  local gear=Gear.new(cart,p,function() end)
  same(gear.contacts,{6,7},"both are in the phone book")
  local grown=mon(16,0,500)
  grown.nickname="PIP"
  -- No call may lose a sentence, and the man names everyone he looks after.
  local other=mon(19,1,0)
  local otherName=gear.text:message(237,19)
  for _,case in ipairs({{{}},{{grown},"PIP"},{{other},otherName},{{grown,other},"PIP",otherName},
      {{other,grown},otherName,"PIP"},{{grown,other},egg=5}}) do
    p.daycare={mons=case[1],egg=case.egg}
    gear.cursor=1
    if not gear.tuning then gear:keypressed("z") end
    gear:keypressed("z");gear:keypressed("z")
    local text=table.concat(gear.lines,"\n")
    for _,line in ipairs(DayCare.phone(cart,p,6,false,false)) do
      local whole=gear.text:message(661,line[1],{[11]=line[2],[12]=line[3]},true)
      check(whole,"message "..line[1].." has every word")
      check(whole and text:find(whole:match("[^\r\f\n]+"),1,true),"message "..line[1].." is said")
    end
    local first=case[2] and text:find(case[2],1,true)
    if case[2] then check(first,"the man names "..case[2]) end
    if case[3] then check(first and text:find(case[3],first+1,true),"and then "..case[3]) end
    gear.lines,gear.dial=nil,nil
  end
  p.daycare={mons={grown,mon(19,1,0)}}
  for i,name in ipairs({"the man","the lady"}) do
    gear.cursor=i
    gear:keypressed("z");gear:keypressed("z")
    check(gear.lines and #gear.lines>0,name.." answers")
    local text=table.concat(gear.lines,"|")
    check(not text:find("nil",1,true) and not text:find("{",1,true),name.." has every word filled in")
    if i==2 then
      check(text:find("PIP",1,true) and text:find(tostring(DayCare.growth(cart,p,1)),1,true),"with the name and levels")
    end
    gear:keypressed("x")
  end
end
T.finish()
