local T=require("tests.harness").suite("HeartGold inventory and shops")
local Inventory=require("src.core.game4.Inventory")
local Mart=require("src.core.game4.Mart")
local p={map=68}
T.same(Inventory.list(p),{},"new inventory")
for _,id in ipairs({-1,0,113,134,428,537,4.1,"17"}) do
  T.check(not Inventory.add(p,id),"invalid item "..id)
end
T.check(not Inventory.add(p,17,0),"no empty grants")
T.check(Inventory.add(p,17,999),"medicine stack")
T.check(not Inventory.add(p,17),"full pocket stack")
T.check(not Inventory.remove(p,17,1000),"cannot overdraw")
T.check(not Inventory.remove(p,17,-1),"cannot grant by negative removal")
T.eq(Inventory.count(p,17),999,"failed operations are atomic")
T.check(Inventory.add(p,484),"Mystery Egg")
T.check(not Inventory.add(p,484),"no duplicate key items")
T.check(Inventory.add(p,4,5),"Poké Balls")
T.same(Inventory.list(p),{17,484,4},"the last one found comes last")
Inventory.place(p,4,1)
T.same(Inventory.list(p,Inventory.pocket(17)),{17},"a pocket of its own")
T.same(Inventory.list({inventory={["17"]=1,["4"]=2,["484"]=1}}),{4,17,484},"an older save is sorted by ID")
T.same(Inventory.list(p,3),{4},"field ball pocket")
T.eq(Inventory.battlePocket(4),2,"battle ball pocket")
T.eq(Inventory.battlePocket(17),1,"medicine pocket")
T.eq(Inventory.battlePocket(18),3,"status pocket")
T.eq(Inventory.battlePocket(59),4,"battle items pocket")
T.eq(Inventory.boostStat(59),"speed","X Speed")
T.eq(Inventory.battlePocket(484),nil,"hide key items in battle")
local mon={hp=0,maxHp=41}
T.check(not Inventory.use(p,17,mon),"Potion cannot revive")
Inventory.add(p,28)
T.check(Inventory.use(p,28,mon),"Revive")
T.eq(mon.hp,20,"round half HP down")
T.check(Inventory.use(p,17,mon),"heal 20 HP")
T.eq(mon.hp,40,"exact amount")
T.check(Inventory.use(p,17,mon),"top off")
T.eq(mon.hp,41,"cap at max HP")
T.check(not Inventory.use(p,17,mon),"full HP")
T.eq(Inventory.count(p,17),997,"only effective uses consume an item")
mon.status="poison"
Inventory.add(p,18)
Inventory.add(p,22)
T.check(not Inventory.use(p,22,mon),"wrong ailment")
T.check(Inventory.use(p,18,mon),"Antidote")
T.eq(mon.status,nil,"clear poison")
mon.item=155
T.eq(Inventory.held(mon),nil,"Oran Berry waits for half health")
mon.hp=20
T.eq(Inventory.held(mon),155,"consume held Oran Berry")
T.eq(mon.hp,30,"held recovery")
T.eq(mon.item,nil,"held item cleared")
Inventory.add(p,79,2)
T.check(Inventory.use(p,79),"use Repel")
T.eq(p.repel,100,"step duration")
T.check(not Inventory.use(p,79),"cannot stack effects")
Inventory.add(p,78)
T.check(not Inventory.use(p,78),"no Escape Rope in Mart")
p.map=156
T.check(Inventory.use(p,78) and p.escapeRope,"Escape Rope from Sprout Tower")
p.map=68
T.same(Mart.stock(p),{17,18,22},"early Cherrygrove")
p.eggReturned=true
T.same(Mart.stock(p),{4,17,18,22},"ball delivery")
T.same(Mart.stock(p,0),{146,14},"secondary Cherrygrove clerk")
p.map=157
T.same(Mart.stock(p,1),{141,14,6},"secondary Violet clerk")
T.same(Mart.stock(p,2),{140,14,6},"secondary Azalea clerk")
T.check(not pcall(Mart.stock,p,30),"no counter 30")
p.badges=1
T.same(Mart.stock(p),{4,17,26,18,22,21,19,20,78,79},"Zephyr Badge stock")

local rom=os.getenv("HEARTGOLD_ROM")
if rom and rom~="" then
  local f=assert(io.open(rom,"rb"))
  local cart=require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  T.eq(Inventory.price(cart,4),200,"ROM price")
  T.eq(Inventory.price(cart,26),700,"Super Potion")
  T.eq(Inventory.price(cart,141),50,"Tunnel Mail")
  T.eq(Inventory.price(cart,484),0,"key item unsellable")
  local shopper={map=157,money=2000}
  local function closed() end
  local shop=Mart.new(cart,shopper,closed)
  shop:mousepressed(250,144,1)
  shop:mousepressed(50,90,1)
  shop:keypressed("down")
  T.eq(shop.quantity,10,"wrap to affordable count")
  shop:keypressed("z")
  shop:keypressed("x")
  T.eq(shopper.money,2000,"decline purchase")
  for _,key in ipairs({"z","down","z","z"}) do shop:keypressed(key) end
  T.eq(shopper.money,0,"debit once")
  T.eq(Inventory.count(shopper,4),10,"add purchased quantity")
  T.eq(Inventory.count(shopper,12),0,"thanks first")
  shop:keypressed("z")
  T.eq(Inventory.count(shopper,12),1,"single Premier Ball bonus")
  T.check(shop.notice==shop.text:message(435,20),"with words of its own")
  for _,key in ipairs({"z","z"}) do shop:keypressed(key) end
  T.check(shop.notice and shop.page=="list","reject unaffordable purchase")
  local display=love
  love=require("tests.gen4.support.screens").love()
  for _,key in ipairs({"z","x","down","z"}) do shop:keypressed(key) end
  local bag=shop.bag
  T.check(bag and bag.selling,"SELL opens the Bag")
  bag:select(3)
  for _,key in ipairs({"z","up","z"}) do shop:keypressed(key) end
  T.eq(bag.question,shop.text:message(10,78,{"200"}),"half the price for two")
  for _,key in ipairs({"z","z"}) do shop:keypressed(key) end
  T.eq(bag.items[1],4,"the list again")
  shop:keypressed("x")
  love=display
  T.check(not shop.bag and shop.page=="welcome","B leads back to the clerk")
  T.eq(shopper.money,200,"two sold at half price")
  T.eq(Inventory.count(shopper,4),8,"remove sold quantity")
  local Roster=require("src.core.game4.battle.Roster")
  local trainer={starter=155,party={{species=155,level=5},{species=16,level=5}}}
  Roster.prepare(cart,trainer)
  local bird=trainer.party[2]
  Inventory.add(trainer,378)
  T.check(not Inventory.use(trainer,378,trainer.party[1],cart),"incompatible TM")
  T.check(Inventory.use(trainer,378,bird,cart),"teach Roost")
  T.eq(bird.moves[#bird.moves],355,"move added")
  T.eq(bird.pp["355"],10,"Roost starts at full PP")
  Inventory.add(trainer,51)
  T.check(Inventory.use(trainer,51,bird,cart,355),"PP Up")
  T.eq(Roster.mon(cart,bird).pp["355"],12,"PP bonus persists")
  bird.pp["355"]=1
  Inventory.add(trainer,38)
  T.check(Inventory.use(trainer,38,bird,cart,355),"Ether")
  T.eq(bird.pp["355"],11,"restores ten PP")
  Inventory.add(trainer,50)
  T.check(Inventory.use(trainer,50,bird,cart),"Rare Candy")
  T.eq(bird.level,6,"advance one level")
end
T.finish()
