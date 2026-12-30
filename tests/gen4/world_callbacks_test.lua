-- Mod hooks on real US maps and scripts. The listeners stand in for a mod.
local T=require("tests.harness").suite("HeartGold world callbacks")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="icepath" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local Game=require("src.core.Game4")
local Follower=require("src.core.game4.field.Follower")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Runtime=require("src.mods.Runtime")
local Loader=require("src.mods.Loader")
local oldEvents,oldHooks,oldErrors=Runtime.events,Runtime.hooks,Runtime.errors
local bus=Loader.new({fs={},generation=4,version="heartgold"})
Runtime.install(bus.events,bus.hooks,bus.errors)
local seen={}
for _,name in ipairs({"world.npc_spawned","world.trainer_engaged","world.boulder_moved","world.blacked_out",
    "script.started","script.ended"}) do
  seen[name]={}
  bus.events:on(name,function(ev) table.insert(seen[name],ev) end)
end
local function last(name) return seen[name][#seen[name]] end
local function start(map,x,z,dir)
  local p=goldenrod(0,155)
  p.map,p.x,p.z,p.dir=map,x,z,dir or "up"
  local r=Run.new(cart,p)
  r.game.mods,r.game.data,bus.game=bus,{},r.game
  return r
end
local function with(name,fn,body)
  local off=bus.hooks:wrap(name,fn)
  body()
  off()
end

local r=start(185,8,13)
r.ev:enter("boot") r:drain()
T.check(#seen["world.npc_spawned"]>0 and last("world.npc_spawned").mapId=="GOLDENROD_POKECENTER_1F",
  "the people of a map are announced")
with("movement.collision",function(nextLink,allowed,ctx)
  T.check(allowed==false and ctx.toX==8 and ctx.toY==12,"the counter blocks")
  return true
end,function() T.check(r:press("up") and r:at(185,8,12),"a mod walks through the counter") end)
with("movement.collision",function() return false end,function()
  T.check(not r:press("down") and r:at(185,8,12),"and closes a free tile")
end)
with("movement.speed",function(_,frames) return frames*2 end,function()
  r.game:walk("down")
  if not r.game.motion then r.game:walk("down") end
  local plain=r.game.motion.ticks/30
  T.eq(r.game.motion.duration,plain*2,"half the speed")
  r.game:updateMotion(5) r:drain()
end)
r=start(185,8,19)
with("warp.destination",function(_,map,x,y)
  T.eq(map,"GOLDENROD","the door leads to the city")
  return "GOLDENROD_POKECENTER_1F",8,14
end,function()
  r:press("down")
  T.check(r:at(185,8,14),"a mod sends the player elsewhere")
end)
r=start(185,8,19)
with("warp.destination",function(_,map) return map,0,0 end,function()
  r:press("down")
  T.check(r:at(76,352,369),"a blocked destination keeps the door")
end)

r=start(185,8,13)
seen["script.started"],seen["script.ended"]={}, {}
local names={}
with("script.command",function(nextLink,ctx,name,args)
  names[#names+1]=name
  return nextLink(ctx,name,args)
end,function() r:talk("up") end)
T.check(#names>3 and names[#names]=="End","script.command sees the nurse's script: "..#names)
T.check(#seen["script.started"]==1 and #seen["script.ended"]==1 and last("script.ended").completed,
  "script.started and script.ended")
with("world.talk",function() end,function()
  local before=#seen["script.started"]
  r:talk("up")
  T.eq(#seen["script.started"],before,"a claimed talk runs no script")
end)

local World=require("src.core.game4.World")
local map,who
for id,row in pairs(Maps) do
  if type(id)=="number" and row.events and not who then
    for _,o in ipairs(World.new(cart):allObjects(id)) do
      if o.trainer and o.type==1 and not o.partner and World.new(cart):canStand(id,o.x,o.z+1) then map,who=id,o break end
    end
  end
end
assert(who,"no trainer")
r=start(map,who.x,who.z+1,"up")
r.p.trainers[tostring(who.trainer)]=nil
r.game.challenge=Game.challenge
local fights=0
r.game.contest=function(_,_,_,after) fights=fights+1 after("won") end
r.ev.thread=nil
local held
with("trainer.before_battle",function(_,_,ctx,continue)
  T.check(ctx.trainerId==who.trainer and ctx.npcId==who.id and type(ctx.trainerClass)=="number","trainer.before_battle context")
  held=continue
  return true
end,function()
  r.game:talk()
  for _=1,400 do
    if held then break end
    if r.game.dialog then r.game.textTime=1e7 r.game:advance("z") else r.ev:update(1) end
  end
  T.check(held and fights==0 and r.game.deferred,"the battle waits for the mod")
  for _=1,20 do r.ev:update(1) end
  T.check(fights==0 and r.ev.thread,"the script waits too")
  T.eq(last("world.trainer_engaged").trainerId,who.trainer,"world.trainer_engaged on talking")
  held({cancel=true})
  T.check(not r.game.deferred and not r.ev.thread and fights==0,"a mod calls it off")
  T.eq(last("script.ended").completed,false,"which ends the script early")
  held=nil
  r.game:talk()
  for _=1,400 do
    if held then break end
    if r.game.dialog then r.game.textTime=1e7 r.game:advance("z") else r.ev:update(1) end
  end
  held()
  r:drain()
  T.eq(fights,1,"or lets it start")
  T.check(r.p.trainers[tostring(who.trainer)],"and the script goes on")
end)

r=start(237,10,14)
r.p.flags["2402"]=true
r.p.dir="up"
r:press("up")
local moved=last("world.boulder_moved")
T.check(moved and moved.x==10 and moved.y==12,"world.boulder_moved")
r=start(185,8,13)
r.p.starter=155
local asked=0
with("world.follower.spawn",function() asked=asked+1 return false end,function()
  if Follower.allowed(r.game,76) then T.check(false,"a mod hides the partner") end
  local count=asked
  Follower.allowed(r.game,76)
  T.eq(asked,count,"world.follower.spawn is asked once a tile")
end)
r.game:whiteOut()
T.eq(last("world.blacked_out") and last("world.blacked_out").healTarget.map,"GOLDENROD_POKECENTER_1F","world.blacked_out")
Runtime.install(oldEvents,oldHooks,oldErrors)
T.finish()
