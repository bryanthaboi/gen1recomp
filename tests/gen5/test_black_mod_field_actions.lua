-- Field actions a mod can list and use in the real Black game.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black field actions skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Actions","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  mod.exports.world=mod.world
  mod.hooks:wrap("fieldmove.eligibility",function(nextLink,move,ctx)
    if mod.exports.anyone then return ctx.party[1] end
    return nextLink(move,ctx)
  end)
]])
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.opening=nil
g:scene("field")
local p=g.player
p.stage,p.starter,p.name,p.season,g.season=5,495,"Test",1,1
p.services={visited={},claimed={},care={},objects={}}
local mon,other=g.battle:mon(497,50,20),g.battle:mon(506,20,20)
p.party={mon,other}
if not g.mods then require("src.mods.DSHost").start(g,"black") end
local Lifecycle=require("src.core.game5.Lifecycle")
local function knows(...)
  mon.moves={}
  for i,id in ipairs({...}) do mon.moves[i]={id=id,pp=1} end
end
local function at(map,x,y,dir,surf)
  p.services.surf=surf and map or nil
  g:place({map=map,x=x,y=y,dir=dir})
  Lifecycle.enter(g,true)
end
knows(33)
at("town",782,750,"down")
local w=assert(g.mods and g.mods.exports.probe,"the mod did not load").world
local function listed()
  local rows,by=assert(w:availableFieldActions()),{}
  for _,row in ipairs(rows) do by[row.id]=row end
  return by,#rows
end
local by,count=listed()
T.eq(count,0,"nothing without a move")
knows(91,100,230,135)
other.hp=1
by=listed()
T.check(by.teleport and by.sweet_scent and not by.dig,"Teleport and Sweet Scent in town, not Dig")
T.eq(by.sweet_scent.label,"SWEET SCENT","with a label")
local source=by.softboiled.sources[1]
T.same({source.slot,source.hp,source.cost,source.targets[1].slot,source.targets[1].hp},
  {1,mon.maxHp,math.floor(mon.maxHp/5),2,1},"Softboiled lists who can heal whom")
T.check(w:useFieldAction("softboiled",{sourceSlot=1,targetSlot=2}),"and heals")
local gain=math.min(math.floor(mon.maxHp/5),other.maxHp-1)
T.same({mon.hp,other.hp},{mon.maxHp-gain,1+gain},"with the user's HP")
T.eq(select(2,w:useFieldAction("softboiled",{sourceSlot=2,targetSlot=1})),"softboiled target unavailable","only from a listed one")
knows(33)
require("src.core.game5.Inventory").add(p,450,1)
by=listed()
T.eq(by.bicycle and by.bicycle.label,"BICYCLE","the Bicycle")
T.check(w:useFieldAction("bicycle") and p.cycling,"gets out")
T.eq(listed().bicycle.label,"BIKE OFF","and goes away again")
w:useFieldAction("bicycle")
at("zone:331",128,356,"down")
at("zone:334",5,20,"down")
p.services.escape={zone=331,anchor=0}
knows(91,100)
by=listed()
T.check(by.dig and not by.teleport,"Dig in a cave, not Teleport")
knows(33)
T.eq(listed().dig,nil,"nobody knows it")
g.mods.exports.probe.anyone=true
T.check(listed().dig,"unless fieldmove.eligibility names someone")
T.check(w:useFieldAction("dig"),"Dig is used")
T.eq(select(2,w:availableFieldActions()),"world is busy","while it runs")
for _=1,4000 do
  if not g.script then break end
  if g.mode=="dialogue" then g.printTime=1e3 g:press("a") end
  g:step(1/60)
end
T.eq(p.map,"zone:331","and leaves the cave")
T.finish("Black field actions")
