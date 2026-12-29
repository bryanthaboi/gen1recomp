-- Transactions never write outside the in-memory filesystem. BLACK_ROM
-- enables cartridge-backed evolution, teaching, item and save checks.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black party, storage and inventory")
local Profile=require("src.core.game5.Profile")
local Inventory=require("src.core.game5.Inventory")
local Party=require("src.core.game5.Party")
local Storage=require("src.core.game5.Storage")
local Apps=require("src.core.game5.Apps")
local Progression=require("src.core.game5.Progression")
local p=Profile.new()
p.stage,p.starter=5,495
local a,b={id=495,hp=1},{id=498,hp=0}
T.check(Storage.receive(p,a),"first party slot")
T.check(Storage.receive(p,b),"second party slot")
T.check(not Storage.move(p,0,1,1,1),"cannot deposit last healthy member")
T.check(not p.boxes[1] and p.party[1]==a,"failed deposit has no effects")
b.hp=1
T.check(Party.swap(p,1,2) and p.party[1]==b,"switch lead")
T.check(Storage.move(p,0,1,24,30) and p.party[1]==a,"deposit packs party")
T.check(Storage.move(p,24,30,0,1) and p.party[1]==b and p.boxes[24][30]==a,"exchange")
T.check(Storage.move(p,24,30,0,2) and p.party[2]==a,"withdraw")
for i=3,6 do assert(Storage.receive(p,{id=501,hp=1})) end
local ok,box,slot=Storage.receive(p,{id=502,hp=1})
T.check(ok and box==1 and slot==1 and p.caught["502"],"new catches overflow to PC")
T.check(not Storage.move(p,1,1,0,7) and p.boxes[1][1],"cannot overfill party")
T.check(not Storage.move(p,1,1,25,1) and not Storage.move(p,1,1,24,31),"reject out of range slots")
for i=1,24 do
  p.boxes[i]={}
  for j=1,30 do p.boxes[i][j]={id=495,hp=1} end
end
T.check(not Storage.receive(p,{id=503,hp=1}) and not p.caught["503"],"full PC rejects gift atomically")
for _,id in ipairs({4,17,26}) do
  T.check(Inventory.add(p,id,999),"stack to cap")
  T.check(not Inventory.add(p,id,1) and not Inventory.remove(p,id,1000),"reject overflows")
  T.check(not Inventory.remove(p,id,-1) and not Inventory.add(p,id,0.5),"reject malformed amount")
  T.eq(Inventory.count(p,id),999,"stack unchanged")
  T.check(Inventory.remove(p,id,999) and Inventory.count(p,id)==0,"remove full stack")
end
local file=os.getenv("BLACK_ROM")
if not file or file=="" then return T.finish() end
local f=assert(io.open(file,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Battle=require("src.core.game5.Battle")
local Persistence=require("src.core.game5.Persistence")
local g={cart=cart,battle=Battle.new(cart),player=Profile.new(),field=require("src.core.game5.Field").new(cart)}
local data=g.battle.data
g.text=data.text
p=g.player
p.name,p.stage,p.starter="Test",5,495
local machines=0
for id=1,626 do
  local info=Inventory.info(cart,id)
  local tile,pal=Inventory.icon(cart,id)
  T.check(info.pocket>=0 and info.pocket<=4 and cart:member("a/0/2/5",tile):sub(1,4)=="RGCN"
    and cart:member("a/0/2/5",pal):sub(1,4)=="RLCN","pocket and artwork "..id)
  if info.machine then machines=machines+1 assert(data:move(info.machine).pp>0) end
end
T.eq(machines,101,"all machines")
data.game={player=p,battle={data=data}}
local mon=data:mon(495,16)
assert(Storage.receive(p,mon))
T.check(Inventory.buy(cart,p,17,2) and p.money==2400 and p.potions==2,"buy at cartridge price")
T.check(not Inventory.buy(cart,p,17,9) and p.money==2400 and p.potions==2,"insufficient funds")
T.check(not Inventory.sell(cart,p,17,3) and p.money==2400,"insufficient quantity")
T.check(Inventory.sell(cart,p,17,1) and p.money==2550 and p.potions==1,"sell at half price")
T.check(not Inventory.use(data,p,17,1) and p.potions==1,"no effect preserves item")
mon.hp=1
T.check(Inventory.use(data,p,17,1) and mon.hp==21 and p.potions==0,"heal 20")
mon.hp=0
assert(Inventory.add(p,29))
T.check(Inventory.use(data,p,29,1) and mon.hp==mon.maxHp,"max revive")
mon.status=6
assert(Inventory.add(p,18))
T.check(Inventory.use(data,p,18,1) and not mon.status,"cure poison")
mon.moves[1].pp=0
assert(Inventory.add(p,38))
T.check(not Inventory.use(data,p,38,1,5) and Inventory.count(p,38)==1,"invalid move slot")
T.check(Inventory.use(data,p,38,1,1) and mon.moves[1].pp==10,"restore single move")
assert(Inventory.add(p,50))
T.check(Inventory.use(data,p,50,1) and mon.id==496 and mon.level==17 and p.caught["496"],"level evolution")
T.check(data:valid(mon),"updated stats and experience")
assert(Inventory.add(p,420))
T.check(Inventory.use(data,p,420,1,1) and Inventory.count(p,420)==1,"compatible machine retained")
T.check(not Inventory.use(data,p,420,1,2),"duplicate move rejected")
assert(Inventory.add(p,421))
T.check(not Inventory.use(data,p,421,1,2),"incompatible machine")
T.check(not Progression.learn(data,mon,1,1),"protect HM when choosing a replacement")
assert(Inventory.add(p,149))
T.check(Inventory.hold(cart,p,1,149) and mon.item==149 and Inventory.count(p,149)==0,"give a held berry")
assert(Inventory.add(p,149,999))
assert(Inventory.add(p,155))
T.check(not Inventory.hold(cart,p,1,155) and mon.item==149 and Inventory.count(p,155)==1,"failed exchange is atomic")
assert(Inventory.remove(p,149,999))
T.check(Inventory.hold(cart,p,1,155) and Inventory.count(p,149)==1 and mon.item==155,"exchange held items")
T.check(Inventory.hold(cart,p,1,nil) and not mon.item and Inventory.count(p,155)==1,"take held berry")
T.check(not Inventory.hold(cart,p,1,420),"cannot give a machine")
T.check(not Inventory.use(data,p,78,1),"Escape Rope must use field services")
local other=data:mon(25,15)
assert(Storage.receive(p,other))
assert(Inventory.add(p,83))
T.check(not Inventory.use(data,p,83,1) and Inventory.count(p,83)==1,"incompatible stone retained")
T.check(Inventory.use(data,p,83,2) and other.id==26 and Inventory.count(p,83)==0,"stone evolution")
T.check(not Progression.learn(data,other,0,1),"invalid move rejected")
Party.heal(data,p)
T.eq(mon.moves[1].pp,data:move(mon.moves[1].id).pp,"recover PP")
assert(Storage.move(p,0,2,24,30))
T.check(Persistence.write(g,"slot1"),"save evolved team and sparse storage")
T.same(Persistence.read(g,"slot1"),p,"reload party, inventory and boxes")
function g:resume(...) assert(coroutine.resume(self.script,...)) end
function g:press(key) Apps.press(self,key) end
function g:say(text) self.message=text end
function g:ask() return self.buy end
g.audio={effect=function() end}
local function run(fn,...)
  g.script=coroutine.create(fn)
  assert(coroutine.resume(g.script,g,...))
end
local trade=require("src.core.game5.menu.Services").trade
run(trade,{items={17}})
for _=1,2 do g:press("a") end
T.eq(p.money,2550,"cancel before purchase")
g.buy=true
for _=1,2 do g:press("a") end
T.check(p.money==2250 and p.potions==1,"shop confirms one purchase")
g:press("b")
run(function(self) require("src.core.game5.menu.Boxes").open(self,"withdraw") end)
for _,key in ipairs({"up","left","up","left","a","a"}) do g:press(key) end
T.eq(p.party[2],other,"withdraw through the PC interface")
g:press("b")
g:press("down")
g:press("a")
p.party[1].moves={}
run(Apps.open,1,function() end)
for _,key in ipairs({"a","down","a","right","a"}) do g:press(key) end
T.eq(p.party[1],other,"party action changes the lead")
T.eq(package.loaded["src.core.game5.native.Client"],nil,"no worker")
T.finish()
