-- Medicine, battle items and escape items in Black's battles, with the Bag's pages.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then
  print("Black battle items skipped (set BLACK_ROM)")
  return
end
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local b=require("src.core.game5.Battle").new(cart)
b.data.game={battle=b}
b.game=b.data.game
local Items=require("src.core.game5.battle.Items")
local BattleBag=require("src.core.game5.battle.BattleBag")
local p={name="Test",stage=0,gender="boy",seen={},caught={},party={},inventory={},balls=2,potions=0}
local log={}
local say=b.say
b.say=function(self,line,...) log[#log+1]=line:gsub("\n"," ") return say(self,line,...) end

local function settle()
  for _=1,100 do
    if b.mode~="message" then return end
    b:press("start")
  end
  error("the battle did not return to a choice")
end
local function moves(mon,...)
  mon.moves={}
  for _,id in ipairs({...}) do mon.moves[#mon.moves+1]={id=id,pp=b:move(id).pp} end
end
local hero,bench=b:mon(501,40,31),b:mon(506,25)
p.party={hero,bench}
local function begin(kind,options)
  hero.friendship,bench.friendship=70,70
  b:heal(p)
  moves(hero,150,33)
  moves(bench,33)
  assert(b:begin(p,kind or "wild",options or {species=504,level=2}))
  settle()
  for _,mon in ipairs(b.foes) do moves(mon,150) end
end
-- Opens the Bag, takes the item and answers with the slot and the move.
local function use(id,slot,move)
  p.inventory[id]=id~=17 and id~=4 and 1 or nil
  log={}
  b.cursor=2
  b:press("a")
  BattleBag.show(b,id)
  b:press("a")
  if slot then b.cursor=slot b:press("a") end
  if move then b.cursor=move b:press("a") end
  if b.roster and b.roster.line then log[#log+1]=b.roster.line:gsub("\n"," ") end
  settle()
end
local function said(line) return table.concat(log,"|"):find(line,1,true)~=nil end
local function spent(id,label) T.eq(p.inventory[id],nil,label.." is used up") end
local function back()
  for _=1,8 do
    settle()
    if b.mode=="commands" then return end
    b:press("b")
  end
  error("no way back")
end

begin()
p.potions=1
p.inventory={[2]=3,[57]=1,[27]=1,[23]=1,[63]=1,[38]=1,[155]=2}
T.same(Items.lists(cart,p),{{17,23,38,155},{23,27},{2,4},{57,63}},"the four pockets")
b.cursor=2
b:press("a")
T.eq(b.mode..b.sack.page,"bagpockets","the pockets")
b:press("a")
T.same({b.sack.page,b.sack.pocket},{"items",1},"HP and PP")
b:press("right") b:press("a")
T.same({b.sack.page,b.sack.item},{"details",23},"the second item")
b:press("b") b:press("b")
T.same({b.sack.page,b.sack.cursor},{"pockets",1},"and back")
b:press("b")
T.eq(b.mode,"commands","out of the Bag")
for id=17,40 do if id~=17 then p.inventory[id]=1 end end
b.cursor=2 b:press("a") b:press("a")
b.sack.sheet,b.sack.cursor=1,2
b:press("right")
T.eq(b.sack.sheet,2,"the second page")
b:tap(20,170)
T.eq(b.sack.sheet,1,"touching the arrow goes back")
b:tap(236,170) b:tap(236,170)
T.eq(b.mode,"commands","touching the way out")
p.inventory={}

begin()
hero.hp=10
use(26,1)
T.check(said("Test used the Super Potion."),"who used it")
T.eq(hero.hp,60,"fifty HP")
spent(26,"the Super Potion")
settle()
T.eq(b.turn,2,"for the turn")
hero.hp=hero.maxHp
use(26,1)
T.check(said("It won't have any effect."),"nothing to heal")
T.eq(p.inventory[26],1,"it stays in the Bag")
back()

bench.hp=5
use(25,2)
T.eq(bench.hp,bench.maxHp,"one on the bench")
bench.hp=0
use(28,2)
T.eq(bench.hp,math.floor(bench.maxHp/2),"a Revive gives half")
T.check(said("recovered from fainting!"),"and says so")
T.eq(b.hero,hero,"without joining the battle")
use(28,2)
T.check(said("It won't have any effect."),"not for one that is up")
back()

hero.status=1
use(18,1)
T.eq(hero.status,1,"an Antidote doesn't cure paralysis")
back()
use(22,1)
T.eq(hero.status,nil,"a Parlyz Heal does")
hero.status,hero.hp,b.stages[hero].confused=6,1,3
use(23,1)
T.same({hero.status,hero.hp,b.stages[hero].confused},{nil,hero.maxHp,nil},"a Full Restore does it all")
hero.status,hero.sleepTurns=2,3
use(156,1)
T.eq(hero.status,2,"a Persim Berry is for its own problem")
back()

hero.moves[2].pp=1
use(38,1,1)
T.check(said("It won't have any effect."),"a move that is full")
T.eq(p.inventory[38],1,"keeps the Ether")
back()
hero.status=nil
use(38,1)
T.eq(b.mode,"restore","an Ether asks for the move")
b.cursor=2 b:press("a")
settle()
T.eq(hero.moves[2].pp,11,"ten PP")
hero.moves[2].pp,hero.moves[1].pp=1,1
use(41,1)
T.same({hero.moves[1].pp,hero.moves[2].pp},{b.data:pp(hero.moves[1]),b.data:pp(hero.moves[2])},"a Max Elixir fills all")

local stages=b.stages[hero]
for id,stat in pairs({[57]=2,[58]=3,[61]=5,[62]=6,[59]=4,[60]=7}) do
  local friendship=hero.friendship
  use(id,1)
  T.eq(b.stages[hero][stat],1,"one stage from "..id)
  T.eq(hero.friendship,friendship+(id==62 and 0 or 1),"and how it feels about it")
  settle()
end
stages[2]=6
use(57,1)
T.check(said("It won't have any effect."),"no more than six")
back()
use(57,2)
T.eq(p.inventory[57],1,"not for the bench")
back()
use(56,1)
T.eq(stages.focus,true,"a Dire Hit")
use(56,1)
T.eq(p.inventory[56],1,"only once")
back()
use(55,1)
T.check(b.sides[1].mist and said("shrouded in mist"),"Guard Spec.")
local Rules=require("src.core.game5.battle.Rules")
local defense=stages[3]
local held=b.say
b.say=function(_,line) log[#log+1]=line end
Rules.change(b,b.foe,hero,2,-1)
T.eq(stages[3],defense,"keeps stats from falling")
Rules.change(b,hero,hero,2,-1)
T.eq(stages[3],defense-1,"but not by its own doing")
b.say=held

b.cursor=2 b:press("a")
T.eq(b.lastItem,55,"the last item")
b:press("down") b:press("down")
T.eq(b.sack.cursor,6,"is gone when it runs out")
b:press("b")
use(63)
T.eq(p.inventory[63],nil,"the Poké Doll")
T.same({b.mode,b.result},{"done","run"},"ends the battle")

begin("trainer",{trainerId=1})
use(64)
T.eq(p.inventory[64],1,"but not against a Trainer")
T.check(b.sack.line and b.sack.line:find("Juniper",1,true),"the professor's words")
b:press("a")
back()

begin("trainer",{trainerId=1,format=1})
hero.hp,bench.hp=10,5
use(25,2)
T.same({b.mode,bench.hp,p.inventory[25]},{"commands",5,1},"in a double battle it waits for the turn")
b.cursor=2 b:press("a")
BattleBag.show(b,25)
b:press("a")
T.eq(b.mode,"bag","one Hyper Potion can't be promised twice")
for _=1,4 do if b.mode=="bag" then b:press("b") end end
b:press("b")
T.eq(b.hero,hero,"back to the first Pokémon")
use(25,1)
b.cursor=1 b:press("a") b:press("a")
if b.mode=="target" then b:press("a") end
settle()
T.check(said("HP was restored."),"and is used in it")
T.eq(p.inventory[25],nil,"and gone")
T.check(bench.hp<=5,"the choice that was taken back does nothing")

T.finish("Black battle items")
