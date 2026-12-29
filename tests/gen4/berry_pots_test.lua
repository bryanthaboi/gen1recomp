-- The Berry Pots: growing by the clock, drying out, mulch, and their screen,
-- played by key and touch frame by frame. Needs HEARTGOLD_ROM.
local T=require("tests.harness").suite("HeartGold Berry Pots")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then return T.finish() end
love=setmetatable({},{__index=require("tests.love_stub")})
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
require("src.core.Input"):init()
local BerryPots=require("src.core.game4.BerryPots")
local Inventory=require("src.core.game4.Inventory")
local Pots=require("src.core.game4.mail.Pots")
local Profile=require("src.core.game4.Profile")
local Records=require("src.core.game4.Records")
local check,eq=T.check,T.eq
local ORAN,GROWTH,DAMP,STABLE,GOOEY=155,95,96,97,98

local now=1800000000
BerryPots.clock=function() return now end
local function player()
  local p=Profile.new(0,"Ethan")
  p.party={{species=155,level=20,moves={33}}}
  return p
end
local function pass(p,minutes) now=now+60*minutes; return BerryPots.pass(cart,p) end
local data=cart:member("a/0/6/6",ORAN-149)
local hours,drain,factor=data:byte(5),data:byte(6),data:byte(4)
check(hours>0 and drain>0 and factor>0,"the cartridge says how an Oran Berry grows")

-- ------- growing
do
  local p=player()
  check(not BerryPots.pass(cart,p),"the first look starts the count")
  BerryPots.plant(cart,p,1,ORAN)
  local pot=BerryPots.pot(p,1)
  eq(pot.minutes,60*hours,"the time for a stage")
  eq(Records.get(p,5),1,"planting is counted")
  now=now+59
  check(not BerryPots.pass(cart,p),"less than a minute is nothing")
  now=now-59
  pass(p,60*hours-1)
  eq(pot.stage,1,"a minute short")
  pass(p,1)
  eq(pot.stage,2,"a sprout")
  for stage=3,5 do
    BerryPots.water(p,1)
    pass(p,60*hours)
    eq(pot.stage,stage,"stage "..stage)
  end
  eq(pot.yield,math.max(2,pot.health*factor),"what it bears")
  check(BerryPots.soil(pot)<=2,"soil")
  local water,health=pot.water,pot.health
  pass(p,60*hours*4-1)
  check(pot.stage==5 and pot.water==water and pot.health==health,"ripe Berries wait, and need no water")
  pass(p,1)
  check(pot.stage==2 and pot.yield==0 and pot.regrown==1 and pot.health==5,"nobody came: they grow again")
end
do
  -- Looking often or once comes to the same but for the watering.
  local a,b=player(),player()
  for _,p in ipairs({a,b}) do BerryPots.pass(cart,p); BerryPots.plant(cart,p,2,ORAN) end
  for _=1,37 do BerryPots.grow(cart,a,60) end
  BerryPots.grow(cart,b,37*60)
  T.same(BerryPots.pot(a,2),BerryPots.pot(b,2),"37 hours at once or one by one")
  -- Water by the hour, then health.
  local p=player()
  BerryPots.pass(cart,p)
  BerryPots.plant(cart,p,1,ORAN)
  local pot=BerryPots.pot(p,1)
  local wet=math.floor(100/drain)
  local late
  for hour=1,60 do
    if pot.stage==5 then break end
    pass(p,60)
    if hour<=wet then
      check(pot.water==100-drain*hour and pot.health==5,"water after "..hour.." hours")
    elseif pot.stage<5 then late=true; check(pot.water==0,"dry after "..hour) end
  end
  check(late and pot.health<5,"without water it suffers")
  eq(pot.yield,math.max(2,pot.health*factor),"and bears less")
end

-- ------- the clock is set back, or far ahead
do
  local p=player()
  BerryPots.pass(cart,p)
  BerryPots.plant(cart,p,1,ORAN)
  pass(p,90)
  local before=BerryPots.pot(p,1).minutes
  now=now-86400
  check(not BerryPots.pass(cart,p),"a clock set back")
  eq(BerryPots.pot(p,1).minutes,before,"undoes nothing")
  pass(p,10)
  eq(BerryPots.pot(p,1).minutes,before-10,"and time goes on from there")
  now=now+86400*3
  check(BerryPots.pass(cart,p),"three days ahead")
  check(BerryPots.pot(p,1).stage~=1,"it has grown")
  now=now+86400*3650
  BerryPots.pass(cart,p)
  eq(BerryPots.pot(p,1),nil,"in ten years nothing is left")
end

-- ------- mulch
do
  local p=player()
  BerryPots.pass(cart,p)
  for i,mulch in ipairs({GROWTH,DAMP,STABLE,GOOEY}) do
    BerryPots.spread(p,i,mulch)
    eq(BerryPots.stage(BerryPots.pot(p,i)),0,"mulch alone")
    eq(BerryPots.mulched(BerryPots.pot(p,i)),mulch,"which one")
  end
  pass(p,600)
  check(Profile.fields.berryPots.valid(p.berryPots),"a pot with mulch alone can be saved")
  for i=1,4 do BerryPots.plant(cart,p,i,ORAN) end
  local full=60*hours
  eq(BerryPots.pot(p,1).minutes,math.floor(full*3/4),"Growth Mulch is quick")
  eq(BerryPots.pot(p,2).minutes,full+math.floor(full/2),"Damp Mulch is slow")
  eq(BerryPots.pot(p,3).minutes,full,"Stable Mulch is neither")
  pass(p,60)
  eq(BerryPots.pot(p,1).water,100-drain-math.floor(drain/2),"Growth Mulch dries out")
  eq(BerryPots.pot(p,2).water,100-math.floor(drain/2),"Damp Mulch stays wet")
  pass(p,full*4-60+full*4)
  eq(BerryPots.pot(p,3).stage,5,"Stable Mulch keeps Berries longer")
  eq(BerryPots.pot(p,4).stage,2,"the others have fallen")
  -- Ten lives, or fifteen.
  p=player()
  BerryPots.pass(cart,p)
  BerryPots.plant(cart,p,1,ORAN)
  BerryPots.spread(p,2,GOOEY)
  BerryPots.plant(cart,p,2,ORAN)
  for _=1,10 do pass(p,full*7) end
  check(BerryPots.pot(p,1)~=nil,"nine times over")
  pass(p,full)
  eq(BerryPots.pot(p,1),nil,"the tenth is the end")
  check(BerryPots.pot(p,2)~=nil,"but not with Gooey Mulch")
end

-- ------- the screen
local g,bag
package.loaded["src.core.game4.Bag"]={new=function(_,_,onClose)
  bag={onClose=onClose,update=function() end}
  function bag:pick(pocket,picked) self.pocket,self.picked=pocket,picked end
  return bag
end}
local function open(p)
  g={cart=cart,player=p,sounds={},audio={}}
  function g.audio:effect(id) g.sounds[id]=(g.sounds[id] or 0)+1 end
  function g.audio:stopEffect(id) g.stopped=id end
  function g.audio:fanfare(id) g.sounds[id]=1; self.left=3 end
  function g.audio:fanfarePlaying() self.left=self.left-1; return self.left>0 end
  Pots.open(g,function() g.done=true end)
end
local function run(count) for _=1,count or 1 do if g.pc then g.pc:update(1/30) end end end
local function key(k,count) g.pc:action(k); run(count or 20) end
local function touch(x,y,count) g.pc:pointer(x,y); run(count or 20) end
local Dialogue=require("src.core.game4.Dialogue").new(cart)
local wide=require("src.core.game4.Font").new(cart,1)
local function says(id,vars)
  return table.concat(wide:wrap(Dialogue:message(248,6+id,vars,true),(id==0 and 19 or 27)*8),"\n")
end
local function shows(id,vars,label) eq(g.pc.message and g.pc.message.text,says(id,vars),label) end

do
  local p=player()
  open(p)
  run(10)
  shows(0,nil,"which pot?")
  key("left") eq(g.pc.at,4,"around to the last pot")
  key("right") key("right") eq(g.pc.at,2,"and to the second")
  key("z")
  shows(4,nil,"soft soil")
  eq(#g.pc.list.items,3,"mulch, a Berry or nothing")
  key("z")
  shows(2,nil,"there is no mulch")
  run(70)
  shows(0,nil,"it goes by itself")
  touch(50,100)
  key("down") key("z")
  shows(1,nil,"there are no Berries")
  touch(5,5)
  key("z") key("x")
  shows(0,nil,"B closes the menu")
  Inventory.add(p,DAMP) Inventory.add(p,ORAN,2)
  touch(20,100,30)
  eq(g.pc.at,1,"a touch chooses")
  key("z",30)
  check(bag and g.pc.bag==bag and bag.pocket==1,"the Bag opens at the items")
  bag.picked(DAMP)
  run(20)
  check(not g.pc.bag,"and closes again")
  shows(11,{"","",Inventory.name(cart,DAMP)},"mulch is laid")
  eq(Inventory.count(p,DAMP),0,"it is used up")
  eq(g.sounds[2184],1,"with a sound")
  key("z") key("z")
  shows(5,{"","",Inventory.name(cart,DAMP)},"the pot has mulch")
  eq(#g.pc.list.items,2,"only a Berry can follow")
  key("z",30)
  eq(bag.pocket,5,"the Bag opens at the Berries")
  bag.onClose()
  run(20)
  shows(0,nil,"nothing chosen")
  key("z") key("z",30)
  bag.picked(ORAN)
  run(20)
  local pot=BerryPots.pot(p,1)
  check(pot and pot.stage==1 and pot.mulch==2,"it is planted")
  shows(12,{Dialogue:message(251,ORAN-149)},"which the screen says")
  key("z")
  eq(g.pc.plants[1].stage,1,"and shows")
  key("x",30)
  check(g.done and not g.pc,"out")
end
do
  -- Watering, by key and by touch, passes over what lies between.
  local p=player()
  BerryPots.pass(cart,p)
  for i=1,4 do BerryPots.plant(cart,p,i,ORAN); BerryPots.pot(p,i).water=0 end
  open(p)
  run(10)
  eq(g.pc.plants[1].soil,0,"dry soil")
  key("z")
  shows(6,{Dialogue:message(251,ORAN-149)},"only planted")
  key("z",10)
  shows(3,nil,"how to water")
  run(20)
  eq(g.sounds[2185],1,"water runs")
  eq(BerryPots.pot(p,1).water,100,"the first pot")
  touch(28*3-6,100,60)
  eq(g.pc.at,3,"on to the third")
  check(BerryPots.pot(p,2).water==100 and BerryPots.pot(p,3).water==100,"and the second on the way")
  eq(BerryPots.pot(p,4).water,0,"not the last")
  key("right",60)
  eq(BerryPots.pot(p,4).water,100,"until the next key")
  run(60)
  shows(13,nil,"all is watered")
  eq(g.stopped,2185,"the water stops")
  eq(g.pc.plants[4].soil,2,"wet soil")
  key("z")
  -- A stage reached while the player looks on.
  now=now+60*60*hours
  run(5)
  eq(g.pc.plants[1].stage,1,"it sparkles first")
  eq(g.sounds[1385],4,"all four")
  key("z",5)
  check(not g.pc.list,"no menu meanwhile")
  run(40)
  eq(g.pc.plants[1].stage,2,"then there is a sprout")
  key("z")
  check(g.pc.list,"and the menu opens again")
end
do
  -- Picking.
  local p=player()
  BerryPots.pass(cart,p)
  BerryPots.plant(cart,p,1,ORAN)
  local pot=BerryPots.pot(p,1)
  pot.stage,pot.yield,pot.minutes=5,12,500
  Inventory.add(p,ORAN,990)
  open(p)
  run(10)
  local name=Dialogue:message(251,ORAN-149)
  key("z")
  shows(10,{name,"12"},"ripe Berries")
  key("z")
  shows(16,{name},"no room for them")
  key("z")
  Inventory.remove(p,ORAN,989)
  key("z") key("z",30)
  check(g.pc.picking and #g.pc.icons>0,"they fly up")
  run(90)
  eq(g.sounds[1193],1,"a fanfare")
  shows(15,{name},"put away")
  key("z")
  eq(Inventory.count(p,ORAN),13,"twelve more")
  eq(BerryPots.pot(p,1),nil,"the pot is empty")
  eq(g.pc.plants[1].stage,0,"to be seen")
  touch(220,175,30)
  check(g.done,"the way out by touch")
end
T.finish()
