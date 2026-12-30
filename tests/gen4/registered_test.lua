-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/registered_test.lua
local T=require("tests.harness").suite("HeartGold registered items")
local Screens=require("tests.gen4.support.screens")
local Registered=require("src.core.game4.field.Registered")

local p={}
T.check(Registered.add(p,450) and Registered.add(p,445),"two items can be registered")
T.check(not Registered.add(p,471),"a third can't")
T.eq(Registered.slot(p,445),2,"the second button")
T.eq(Registered.hit(p,229,20),1,"the upper button")
T.eq(Registered.hit(p,229,60),2,"the lower button")
T.eq(Registered.hit(p,202,20),nil,"left of them")
Registered.remove(p,450)
T.eq(Registered.slot(p,445),1,"the second moves up when the first goes")
T.eq(Registered.hit(p,229,60),nil,"an empty slot is no button")

local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love=Screens.love()
local Bag=require("src.core.game4.Bag")
local Inventory=require("src.core.game4.Inventory")
local Roster=require("src.core.game4.battle.Roster")
local dialogue=require("src.core.game4.Dialogue").new(cart)
local function player(items)
  local q={name="ETHAN",sprite=0,trainerId=1,flags={},map=60,x=1,z=1,starter=155,level=5,bag=true,
    settings={1,0,0,0,0,0},party={{species=155,level=5}}}
  Roster.prepare(cart,q)
  for _,id in ipairs(items or {}) do Inventory.add(q,id) end
  return q
end

for id,can in pairs({[450]=true,[445]=true,[444]=true,[468]=true,[17]=false,[420]=false}) do
  T.eq(Registered.can(cart,id),can,"item "..id.." can have a button")
end

-- In the Bag: Register, then Deselect in its place.
local q=player({444,445,450})
local function choose(id,label)
  local bag=Bag.new(cart,q,function() end)
  bag.game={player=q,dialogue=dialogue}
  bag:select(8)
  for i,item in ipairs(bag.items) do if item==id then bag.selection=i end end
  bag:keypressed("z")
  local at
  for i,action in ipairs(bag.actions or {}) do if action==label then at=i end end
  return bag,at
end
local function run(id,label)
  local bag,at=choose(id,label)
  T.check(at,"item "..id.." offers "..label)
  if not at then return bag end
  bag:keypressed("right")
  T.eq(bag.choice,at,"it is where TRASH would be")
  bag:keypressed("z")
  return bag
end
run(450,2)
T.same(Registered.list(q),{450},"registered from the Bag")
local _,again=choose(450,2)
T.check(not again,"not twice")
run(445,2)
run(444,2)
T.same(Registered.list(q),{450,445},"the third is turned away")
run(450,18)
T.same(Registered.list(q),{445},"deselected")

-- From the field.
local said
local function field(r)
  local game={player=r,cart=cart,dialogue=dialogue,time=5,world={},events={}}
  function game:say(text) said=text end
  return game
end
local r=player({444})
r.registered={}
local game=field(r)
T.check(Registered.use(game,1),"the first button explains itself")
T.eq(said,dialogue:message(10,102),"in the words of the cartridge")
T.check(game.loose,"which any direction puts away")
said=nil
T.check(not Registered.use(game,2) and not said,"an empty second one does nothing")
r.registered={444}
r.coins=77
T.check(Registered.use(game,1) and said:find("77",1,true),"the Coin Case counts the Coins")
T.same(game.itemHop,{slot=1,start=5},"and hops")
for _,flag in ipairs({"2417","2454"}) do
  r.flags[flag]=true
  T.check(not Registered.use(game,1),"no items with flag "..flag)
  r.flags[flag]=nil
end
game.cart=cart
r.registered={465}
T.check(Registered.use(game,1) and game.pc and game.pc.scheme,"the Vs. Recorder opens")
game.pc=nil
r.registered={468}
require("src.core.Input"):init(true)
T.check(Registered.use(game,1) and game.pc and game.pc.mode=="view","the Apricorn Box opens")
for _=1,10 do game.pc:update(1/30) end
game.pc:action("x")
for _=1,40 do if game.pc then game.pc:update(1/30) end end
T.check(not game.pc and not game.menu,"and closes to the field, not the Bag")

local Profile=require("src.core.game4.Profile")
T.same(Profile.get({},"registered"),{},"an older save has none")
T.finish()
