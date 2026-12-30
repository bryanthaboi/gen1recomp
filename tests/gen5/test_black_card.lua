-- The Trainer Card and the Badge case, overlay 111.
local Unova=require("tests.gen5._unova")
local T=require("tests.harness")
love=require("tests.love_stub")
local CardData=require("src.core.game5.CardData")
local Profile=require("src.core.game5.Profile")
local Serializer=require("src.core.SaveSerializer")

local p=Profile.new(Unova.version)
CardData.begin(p)
CardData.badge(p,3)
local c=CardData.state(p)
T.check(CardData.valid(c) and c.shine[3]==240 and c.dates[3].hour==nil,"a new Badge has a date and its shine")
c.seen=CardData.now(p)-7200
T.eq(CardData.fade(p)[3],236,"a Badge loses two points an hour")
CardData.sign(p,{[0]=true,[191]=true,[63*192+8]=true})
T.check(CardData.valid(c),"a signature can be saved")
local ink=CardData.ink(Serializer.decode(Serializer.encode(c)))
local n=0
for _ in pairs(ink) do n=n+1 end
T.check(n==3 and ink[0] and ink[191] and ink[63*192+8],"a signature comes back from a save")
CardData.sign(p,{})
T.eq(c.signature,nil,"an empty signature leaves the save")
for name,bad in pairs({class={class=9},nature={nature=25},shine={shine={[1]=576}},dates={dates={[9]=c.began}},
  signature={signature="AAAA"},began={began={year=2026}}}) do
  T.check(not CardData.valid(bad),"a damaged card is refused: "..name)
end

local cart=Unova.cart()
if not cart then
  print("Trainer Card screens skipped (set BLACK_ROM)")
  T.finish(Unova.label.." Trainer Card")
  return
end
local Card=require("src.core.game5.menu.TrainerCard")
local Case=require("src.core.game5.menu.BadgeCase")
local g={player=p,cart=cart,time=0,version=Unova.version,dualScreen=true,played={},
  field=require("src.core.game5.Field").new(cart),battle=require("src.core.game5.Battle").new(cart),
  text=require("src.core.game5.Text").new(cart)}
g.audio={effect=function(_,id) g.played[#g.played+1]=id end}
p.name,p.stage,p.starter="Metro",5,498
p.party={g.battle:mon(498,20)}
p.map,p.x,p.y,p.dir="town",782,750,"down"
p.badges[3]=true
local result
local function open(page)
  g.script=coroutine.create(function() result=Card.open(g,page) end)
  assert(coroutine.resume(g.script))
end
function g:resume(value) assert(coroutine.resume(self.script,value)) end
local function wait(screen,ticks)
  for _=1,ticks do
    g.time=g.time+1/60
    screen.update(g,1/60)
  end
end

open()
T.eq(g.service.screen,Case,"the Badges come first before the Hall of Fame")
T.eq(Case.lines(g,{id=8})[1]:match("\n(.*)"),Unova.version=="white" and "Iris" or "Drayden","the last leader")
Case.tap(g,80,130)
Case.lift(g)
wait(Case,200)
T.eq(g.service.at,0x40000,"the ring turns to the leader of the Badge")
T.check(Case.lines(g,g.service.text)[1]:find("Received: "..c.dates[3].month.."/",1,true),"the Badge's date")
local shine=g.service.shine[3]
for i=1,12 do Case.drag(g,76+i%2*8,130) wait(Case,1) end
T.eq(g.service.shine[3],shine+11,"rubbing a Badge polishes it")
Case.lift(g)
Case.press(g,"a")
T.eq(g.service.screen,Card,"A turns to the card")
T.eq(c.shine[3],shine+11,"the shine is kept")
Card.tap(g,80,56)
Card.tap(g,80,72)
T.eq(c.class..","..c.nature,"1,1","the class and the Nature change")
Card.press(g,"right")
wait(Card,40)
T.eq(g.service.page,"back","the card turns over")
Card.tap(g,60,100)
Card.drag(g,80,110)
Card.lift(g)
Card.press(g,"b")
T.check(result=="back" and c.signature and Profile.valid(p,g.field,g.battle),"the signed card can be saved")
local before=CardData.records(p)
local Tally=require("src.online.global.Tally")
Tally.battle(5,p,"near","won")
Tally.trade(5,p,"talk")
local after=CardData.records(p)
T.same({after.battles-before.battles,after.wins-before.wins,after.trades-before.trades,after.linked-before.linked},{1,1,1,2},
  "online battles and trades count on the card")
CardData.famed(p)
open()
T.check(g.service.screen==Card and g.service.page=="front","the card comes first after the Hall of Fame")
Card.press(g,"x")
T.eq(result,"close","X closes the menu")
T.finish(Unova.label.." Trainer Card")
