-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/frontier_castle_shop_test.lua
-- What Castle Points buy: healing, Berries and items, what is known of the
-- next opponent and their level, and better ranks, by pad and by touch, and
-- what of it reaches the battle.
local T=require("tests.harness").suite("HeartGold Battle Castle points")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local F=require("tests.gen4.support.frontier")
local S=require("tests.gen4.support.castle")
local Castle=require("src.core.game4.frontier.Castle")
local Commands=require("src.core.game4.frontier.Commands")
local Foes=require("src.core.game4.frontier.CastleFoes")
local Party=require("src.core.game4.frontier.CastleParty")
local Roster=require("src.core.game4.battle.Roster")
local Save=require("src.core.game4.frontier.Save")
local Script=require("src.core.game4.frontier.Script")
local Text=require("src.core.game4.Dialogue").new(cart)
local eq,check=T.eq,T.check

for name in pairs(Script.commands(cart,0)) do check(Commands[name],"the Castle's script can do "..name) end

-- A challenge without the scripts. Points are what is there to spend.
local sounds
local function challenge(points,dual)
  sounds={}
  local seed=7
  local app={cart=cart,p=F.player(cart),game={dualScreen=dual,audio={effect=function(_,id) sounds[#sounds+1]=id end}},
    roll=function() seed=(seed*1103515245+12345)%2147483648 return math.floor(seed/65536) end}
  local c=Castle.new(app,false,0,{0,1,2})
  c:begin()
  Save.setStat(app.p,72,points)
  return c,app
end
-- Goes through a screen. Answers with it and all that it said.
local function visit(class,name,c,app,plan)
  S[name]=plan
  local screen=class.new(app,c)
  local said,last={},nil
  repeat
    local over=screen:frame({})
    if screen.message and screen.message~=last then said[#said+1]=screen.message:gsub("\n"," ") end
    last=screen.message
  until over
  eq(#screen.plan,0,"every step was taken")
  return screen,table.concat(said,"|")
end
local function party(...) return visit(Party,"party",...) end
local function foes(...) return visit(Foes,"foes",...) end
local function left(c) return c:points() end
local function rows(...)
  local wanted=table.concat({...},"|")
  return function(self) eq(table.concat(self.list and self.list.items or {},"|"),wanted,"the menu") end
end

-- ------- healing
local c,app=challenge(400)
eq(c:rank(0)..c:rank(1)..c:rank(2),"111","all ranks are 1 at first")
local mon=c:fighter(1)
c.party[1].hp,c.party[1].pp=5,{[mon.moves[1].key]=1}
local _,said=party(c,app,{"a",rows("HEAL","RENTAL","CANCEL"),"a",rows("RESTORE HP","RANK UP","CANCEL"),"a","a","a"})
eq(c:fighter(1).hp,mon.maxHp,"all HP")
eq(c.party[1].pp[mon.moves[1].key],1,"but no PP")
eq(left(c),390,"for 10")
check(said:find("It will cost 10 CP. Is that OK?|TYPHLOSION’s HP will be restored.",1,true),"with the words for it")
-- Nothing to restore.
_,said=party(c,app,{"a","a","a","a","a","b","b"})
check(said:find("There is no benefit",1,true),"not for those who have all")
eq(left(c),390,"and nothing is paid")
-- Two ranks up, then PP and both.
_,said=party(c,app,{"a","a","down","a","a","a",rows("RESTORE HP","RESTORE PP","RANK UP","CANCEL"),"down","down","a","a","a",
  rows("RESTORE HP","RESTORE PP","RESTORE ALL","CANCEL"),"down","a","a","a"})
eq(c:rank(0),3,"the best rank")
eq(left(c),390-200-8,"for 100 each, and 8 for PP")
eq(c:fighter(1).pp[mon.moves[1].key],mon.moves[1].maxPP,"all PP")
check(said:find("Ethan gained the ability to restore PP!",1,true)
  and said:find("Ethan gained the ability to restore both HP and PP!",1,true),"both ranks are announced")
c.party[3].hp,c.party[3].pp=1,{[c:fighter(3).moves[1].key]=0}
party(c,app,{2,"a","a","down","down","a","a","a"})
local third=c:fighter(3)
check(third.hp==third.maxHp and third.pp[third.moves[1].key]==third.moves[1].maxPP,"all at once")
eq(left(c),170,"for 12")
eq(Save.stat(app.p,73),230,"what was spent is on record")
-- NO and too few points.
Save.setStat(app.p,72,9)
c.party[1].hp=5
_,said=party(c,app,{"a","a","a","down","a","a","a","a","b","b"})
eq(c.party[1].hp,5,"neither NO nor 9 points heal")
check(said:find("You don’t have enough CP.",1,true),"as one is told")
eq(left(c),9,"and nothing is paid")

-- ------- Berries and items
c,app=challenge(1000)
local function page(first,last,count)
  return function(self)
    eq(self.shop.page+1,first,"the page")
    eq(math.floor((self.shop.count-1)/6)+1,last,"of so many")
    eq(self.shop.count,count,"with so much in all")
  end
end
_,said=party(c,app,{"a","down","a",rows("BERRIES","RANK UP","CANCEL"),"a",page(1,2,8),"right","a","a","a"})
eq(c.party[1].item,150,"a Chesto Berry")
eq(left(c),998,"for 2")
check(said:find("TYPHLOSION was given the Chesto Berry to hold.",1,true),"which it was given")
-- Another in its place: the player is asked, and can say NO.
party(c,app,{"a","down","a","a","left",page(2,2,8),"right","right",page(1,2,8),"b","b","b"})
local function item(steps) return visit(Party,"party",c,app,steps) end
_,said=item({"a","down","a","a","a","a","a","down","a","b","b","b"})
eq(c.party[1].item,150,"NO leaves the old one")
eq(left(c),998,"and costs nothing")
check(said:find("TYPHLOSION is already holding a Chesto Berry.",1,true),"it is said what there is")
item({"a","down","a","a","a","a","a","a","a"})
eq(c.party[1].item,149,"YES swaps them")
eq(left(c),996,"for the price")
-- Ranks: items come with the second, more of all with the third.
_,said=item({"a","down","a","down","a","a","a",rows("BERRIES","ITEMS","RANK UP","CANCEL"),"down","a",page(1,2,12),
  "left","down","down","right","a","a","a","a","a"})
eq(c.party[1].item,Party.offer(setmetatable({cart=cart,shop={page=1,count=12}},Party),5),"the last item of that rank")
check(said:find("Ethan gained the ability to rent items!",1,true),"the rank is announced")
eq(left(c),996-100-15,"for its price")
item({1,"a","down","a","down","down","a","a","a",rows("BERRIES","ITEMS","CANCEL"),"down","a",page(1,5,27),"left",page(5,5,27),
  "down","right","a",function(self) check(not self.ask,"an empty place can't be had") end,"left","a","a","a"})
eq(c.party[2].item,270,"the third on the last page of all")
eq(left(c),996-115-150-20,"for 20")
item({2,"a","down","a","a",page(1,6,32),"b","b","b"})
check(not c.party[3].item,"RETURN buys nothing")
-- What is rented goes into the battle.
check(Roster.mon(cart,c.party[2]).holds,"who holds it fights with it")
eq(c:fighter(2).item,270,"and the screen shows it")

-- ------- the opponent
c,app=challenge(200)
local screen
screen,said=foes(c,app,{"a",rows("CHECK","LEVEL","SUMMARY","CANCEL"),"a","a","a"})
check(c.known[1].checked,"who it is")
eq(left(c),199,"for 1")
check(said:find("The Pokémon’s identity is "..Text:message(237,c.foes[1].species)..".",1,true),"by name")
foes(c,app,{"a",rows("LEVEL","SUMMARY","CANCEL"),"down","a",rows("SUMMARY","RANK UP","CANCEL"),"a","a","a",
  rows("LEVEL","SUMMARY","CANCEL"),"down","a",rows("RANK UP","CANCEL"),"a","a","a",rows("MOVES","CANCEL"),"a","a","a",
  rows("LEVEL","CANCEL"),"b"})
check(c.known[1].stats and c.known[1].moves,"stats and moves")
eq(c:rank(2),2,"after a rank up")
eq(left(c),199-2-50-5,"for 2, 50 and 5")
-- Levels.
_,said=foes(c,app,{1,"a","down","a",rows("LEVEL +5","LEVEL -5","CANCEL"),"a","a","a",
  "a","down","a","a","a",2,"a","down","a","down","a","a","a"})
eq(c:foe(2).level..c:foe(3).level,"5545","five up and five down")
check(said:find("level can’t be raised higher",1,true),"not twice")
eq(left(c),142-1-15,"for 1 and 15")
check(c:foe(3).maxHp<c:foe(1).maxHp or c:foe(3).species~=c:foe(1).species,"with the stats that belong to it")
foes(c,app,{1,"a","down","a","down","a","a","a"})
eq(c:foe(2).level,50,"down from 55 is 50 again")
Save.setStat(app.p,72,14)
_,said=foes(c,app,{1,"a","down","a","down","a","a","a"})
check(said:find("You don’t have enough CP...",1,true),"14 are too few")
eq(c:foe(2).level,50,"so it stays")

-- ------- by touch, on one screen and on two
for _,dual in ipairs({false,true}) do
  c,app=challenge(400,dual)
  c.party[2].hp=1
  local function other(is) return function(self) eq(self.other or false,is and not dual,"which screen is seen") end end
  party(c,app,{{4,4},other(true),{4,4},other(false),{128,60},rows("HEAL","RENTAL","CANCEL"),{200,82},
    rows("RESTORE HP","RANK UP","CANCEL"),{200,82},{220,95},{10,10},
    {40,50},{200,106},{200,82},{150,60},{220,95},{10,10},
    {190,60},{200,106},{200,82},{60,170},page(2,2,8),{20,170},page(1,2,8),{230,170},{200,130},{200,130},{220,165}})
  eq(c:fighter(2).hp,c:fighter(2).maxHp,"healed by touch")
  eq(c.party[1].item,150,"and rented a Berry")
  eq(left(c),388,"for the same price")
  foes(c,app,{{190,60},{200,58},{220,95},{10,10},{230,165}})
  check(c.known[3].checked,"the opponent's side takes touch too")
  party(c,app,{"select",other(true),"select",other(false),"select",other(true),"down",other(false)})
end

-- ------- in a whole challenge
local run=S.run(cart,F.player(cart))
local turn=0
S.pick=function(_,lines)
  if lines[1]~="SELF" then return end
  turn=turn+1
  if turn==1 then
    S.foes={"a","a","a","a",1,"a","down","a","a","a","a"}
    return "OPPONENT"
  elseif turn==2 then
    S.party={"a","down","a","a","a","a","a"}
    return "SELF"
  end
end
run:desk()
eq(F.fights[1].trainer.party[2].level,55,"the level holds in the battle")
eq(F.fights[1].trainer.party[1].level,50,"for that one alone")
eq(F.fights[1].party[1].item,149,"with the rented Berry")
eq(F.fights[2].trainer.party[2].level,50,"and for that battle alone")
eq(Save.stat(run.p,72),10+7*29+7-2-1-1,"7 points more for beating it")
eq(run.p.party[1].item,234,"their own item comes back")
T.finish()
