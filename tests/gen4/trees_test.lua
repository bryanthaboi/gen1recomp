-- The Apricorn trees: what grows on them, and the shake tick by tick. Needs
-- HEARTGOLD_ROM.
local T=require("tests.harness").suite("HeartGold Apricorn trees")
local cart=require("tests.gen4.support.pokeathlon").cart()
if not cart then return T.finish() end
local Actors=require("src.core.game4.Actors")
local Days=require("src.core.game4.field.Days")
local Maps=require("src.core.game4.Maps")
local Profile=require("src.core.game4.Profile")
local Run=require("tests.gen4.support.field_run")
local Trees=require("src.core.game4.field.Trees")
local World=require("src.core.game4.World")
local check,eq=T.check,T.eq
local actors=Actors.new(cart)

-- Every tree has a kind of its own number, and a picture for it.
local world,count,trees=World.new(cart),0,{}
local p=Profile.new(0,"Ethan")
p.day,p.flags,p.vars="20260101",{},{}
for id in pairs(Maps) do
  if type(id)=="number" then
    for _,o in ipairs(world:allObjects(id)) do
      if o.sprite==Trees.bare then
        count=count+1
        local sprite=Trees.sprite(p,id,o)
        eq(sprite,263+Trees.color(o),"its Apricorn shows on map "..id)
        check(actors:frame(sprite,"down",0) and actors:frame(sprite,"down",1,7),"at rest and shaken")
        trees[#trees+1]={id,o}
      end
    end
  end
end
check(count>=20,count.." trees")
local map,tree=unpack(trees[1])
Trees.pick(p,map,tree)
eq(Trees.sprite(p,map,tree),Trees.bare,"a picked one is bare")
check(actors:frame(Trees.bare,"down",2,9),"which can still drop one")
for _,change in ipairs(Days.passed) do change(p,1) end
eq(Trees.sprite(p,map,tree),263+Trees.color(tree),"until tomorrow")

-- One on Route 42, from below.
do
  local q=Profile.new(97,"Lyra")
  q.starter,q.party,q.box,q.level=155,{{species=155,level=20,isStarter=true}},{},20
  q.inventory,q.day={["468"]=1},"20260101"
  require("src.core.game4.battle.Roster").prepare(cart,q)
  q.map,q.x,q.z,q.dir=map,tree.x,tree.z+1,"up"
  local run=Run.new(cart,q)
  local game=run.game
  local own=run.w:object(map,tree.id)
  local people=#run.w:allObjects(map)
  local heard={}
  game.effect=function(_,id) heard[#heard+1]=id end
  local task=Trees.shake(game,own)
  local tick,log=0,{}
  local function to(n) while tick<n do tick=tick+1;log.over=task:update(1/30+1e-9) end end
  to(1)
  eq(run.w.pose.sprite,424,"her arms go up")
  to(25)
  check(run.w.pose and not heard[1],"for 25 ticks")
  to(27)
  check(not run.w.pose and heard[1]==2303 and own.frame==1,"then the tree shakes")
  to(57) eq(own.frame,1,"for 32")
  to(63)
  check(own.frame==2 and Trees.picked(q,map,own),"it lets go")
  local fallen=run.w:allObjects(map)[people+1]
  check(fallen and fallen.hidden and fallen.sprite==270+Trees.color(own),"of its own kind")
  to(71)
  check(not fallen.hidden and heard[2]==2277,"which jumps out")
  local high=fallen.y
  to(75)
  check(fallen.y>high and fallen.shiftZ==5 and fallen.shiftX==0,"towards her")
  to(100)
  check(log.over and #run.w:allObjects(map)==people and not own.frame,"and is gone")
end
T.finish()
