-- Mod hooks on the supplied maps and scripts, through the real Game5.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black world callbacks skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local DSHost=require("src.mods.DSHost")
local Lifecycle=require("src.core.game5.Lifecycle")
local Story=require("src.core.game5.Story")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"World","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  local out=mod.exports
  out.force,out.count={}, {}
  for _,name in ipairs({"world.npc_spawned","world.trainer_engaged","world.blacked_out","script.started","script.ended"}) do
    out.count[name]=0
    mod.events:on(name,function(ev) out.count[name]=out.count[name]+1 out[name]=ev end)
  end
  for _,name in ipairs({"movement.collision","movement.speed","warp.destination","world.talk","trainer.before_battle"}) do
    mod.hooks:wrap(name,function(nextLink,...)
      if out.force[name] then return out.force[name](nextLink,...) end
      return nextLink(...)
    end)
  end
]])
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not g.mods then DSHost.start(g,"black") end
local probe=assert(g.mods and g.mods.exports.probe)
local p=g.player
p.stage,p.starter,p.name,p.season,p.townMap=5,495,"Test",1,true
p.party[1]=g.battle:mon(497,50,20)
g:scene("field")
g:place({map="zone:319",x=754,y=634,dir="up"})
Lifecycle.enter(g,true)
T.check(probe.count["world.npc_spawned"]>0 and probe["world.npc_spawned"].mapId=="ZONE_319","world.npc_spawned")

local force=probe.force
local function settle(stop)
  for _=1,4000 do
    if stop and stop() then return true end
    if g.mode=="dialogue" then g:keypressed("z") g:keyreleased("z") end
    g:step(1/60)
    if not g.script and g.mode=="field" and not stop then return true end
  end
end
local continue
force["trainer.before_battle"]=function(_,_,ctx,go) probe.ctx,continue=ctx,go return true end
g:interact()
T.check(settle(function() return continue end),"the trainer speaks first")
T.check(probe.ctx.trainerId==1 and probe.ctx.mapId=="ZONE_319" and probe.ctx.npcId~=nil,"trainer.before_battle context")
T.eq(probe["world.trainer_engaged"].trainerId,1,"world.trainer_engaged")
for _=1,30 do g:step(1/60) end
T.check(g.mode=="held" and not g.encounter,"the battle waits for the mod")
continue({cancel=true})
T.check(settle(),"control returns after a cancel")
T.check(not (p.defeatedTrainers and p.defeatedTrainers[1]) and not g.scriptError and g.mode=="field","nobody was beaten")
T.eq(probe["script.ended"].completed,false,"script.ended after a cancel")
continue=nil
g:interact()
settle(function() return continue end)
continue()
T.check(settle(function() return g.encounter or g.mode=="battle" end),"the battle starts when the mod says so")
g.script,g.encounter,g.motion=nil,nil,nil
g:scene("field")

local started=probe.count["script.started"]
force["world.talk"]=function() end
g:interact()
T.check(not g.script and probe.count["script.started"]==started,"a claimed talk runs no script")

local function free()
  g:place({map="route",x=789,y=673,dir="up"})
  g.mode,g.motion="field",nil
end
free()
force["movement.speed"]=function(_,frames) return frames*2 end
for _,dir in ipairs({"up","down","left","right"}) do
  if not g.motion then g:walk(dir) end
end
T.check(g.motion and math.abs(g.motion.duration-32/60)<1e-6,"movement.speed doubles a walk")
settle()
free()
force["movement.collision"]=function() return false end
for _,dir in ipairs({"up","down","left","right"}) do g:walk(dir) end
T.check(not g.motion and p.x==789 and p.y==673,"movement.collision closes every side")
force["movement.collision"]=nil

force["warp.destination"]=function(_,map) probe.map=map return "ZONE_319",754,634 end
g:event(Story.warp,{map="town",x=782,y=750,dir="down"})
settle()
T.eq(probe.map,"ZONE_389","warp.destination names the map")
T.check(p.map=="zone:319" and p.x==754 and p.y==634,"warp.destination moves the player: "..p.map.." "..p.x..","..p.y)
force["warp.destination"]=nil
for _,mon in ipairs(p.party) do mon.hp=0 end
g:event(Story.blackout)
settle()
T.check(probe["world.blacked_out"] and probe["world.blacked_out"].healTarget.map:match("^ZONE_"),"world.blacked_out")
T.finish("Black world callbacks")
