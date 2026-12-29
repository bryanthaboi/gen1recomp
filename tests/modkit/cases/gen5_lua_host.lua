-- Real Lua host, mod loader and persistence. No cartridge or device needed.
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.modkit")
T.sdk.captureRuntime()
local Version=require("src.core.GameVersion")
local previous=Version.get()
Version.set("black")
local fs=love.filesystem
local oldAudio=love.audio
love.audio=nil
local client="src.core.game5.native.Client"
local preload,loaded=package.preload[client],package.loaded[client]
local attempts=0
package.loaded[client]=nil
package.preload[client]=function() attempts=attempts+1 error("unexpected client load") end

local Game=require("src.core.Game5")
local Field=require("src.core.game5.Field")
local Font=require("src.core.game5.Font")
local Session=require("src.core.SessionLifecycle")
local Loader=require("src.mods.Loader")
local Serializer=require("src.core.SaveSerializer")
local field,font=Field.new,Font.new
Field.new=function()
  return {zone=function(_,map) return {id=map=="bedroom" and 391 or 392} end,
    tile=function() return "floor" end,clearAnimation=function() end}
end
Font.new=function() return {} end

local function boot()
  local g=Game.new()
  g:load()
  g.text={get=function(_,bank,id) return "Test"..id end}
  return g
end
local function close(g)
  Session.endGameSession(g)
  Loader.endSession()
end

local vanilla=boot()
T.eq(vanilla.mods,nil,"ordinary play has no loader")
vanilla:scene("field")
T.eq(vanilla.player.modData,nil,"ordinary play adds no mod buckets")
close(vanilla)

fs.write("mods/probe/manifest.json",[[{"id":"probe","name":"Lua probe","version":"2.0.0",
  "entry":"main.lua","api":3,"games":["black"]}]])
fs.write("mods/probe/main.lua",[[
  local mod=...
  local out=mod.exports
  out.log={}
  out.world=function() return mod.world:current() end
  out.party=function() return mod.world:party() end
  out.read=function() return mod.battle:snapshot() end
  out.context=function() return mod.storage:context(mod.game) end
  out.set=function(n) mod.save:set("counter",n) end
  out.get=function() return mod.save:get("counter") end
  out.set(3)
  mod.migrations:add("2.0.0",function(bucket,draft)
    bucket.counter=bucket.counter+1
    if out.bad then draft.meta.playthroughId="wrong" end
  end)
  for _,event in ipairs({"game.ready","map.entered","map.exited","world.stepped",
        "battle.started","battle.turn_started","battle.ended","session.ending",
        "save.created","save.loaded","save.writing"}) do
    mod.events:on(event,function(ev)
      out.log[#out.log+1]=event
      if event=="save.created" then out.id=out.context().playthroughId end
      if event=="save.writing" then ev.meta.playthroughId="wrong" end
      if event=="battle.started" then out.foe=out.read().enemy.speciesId end
      if event=="map.entered" then out.zone=out.world().zone end
    end)
  end
]])
local g=boot()
local probe=assert(g.mods.exports.probe)
T.eq(probe.world(),nil,"no world at title")
T.eq(probe.context(),nil,"no storage at title")
T.eq(probe.read(),nil,"no battle at title")
g.player.name,g.fresh="Test",true
g:scene("field")
g:scene("field")
T.same(probe.log,{"game.ready","save.created","map.entered"},"one adoption and map entry")
T.eq(probe.zone,391,"map visible during announcement")
local id=assert(probe.id)
probe.set(8)
g:quickSave()
T.eq(g.hint,"Game saved","profile saved")
T.eq(g.player.meta.playthroughId,id,"callback cannot replace save identity")
local path="saves/black/slot1.lua"
local body=assert(fs.read(path))
probe.set(20)
g:quickLoad()
T.eq(probe.get(),8,"reload discards unsaved bucket edits")
T.eq(probe.context().playthroughId,id,"same identity on reload")
T.same(probe.log,{"game.ready","save.created","map.entered","save.writing",
  "save.loaded","map.entered"},"save before load and one entry on reload")

local old=Serializer.decode(body)
old.meta.mods[1].version="1.0.0"
fs.write(path,Serializer.encode(old))
probe.bad=true
g:quickLoad()
T.eq(probe.get(),8,"invalid migration rejected")
g:quickSave()
T.eq(g.player.meta.mods[1].version,"1.0.0","failed migration retries")
probe.bad=false
g:quickLoad()
T.eq(probe.get(),9,"accepted migration applied")
g:quickSave()
T.eq(g.player.meta.mods[1].version,"2.0.0","successful migration recorded")
local saved=assert(fs.read(path))
probe.log={}
g:walk("right")
T.eq(#probe.log,0,"motion is pending")
for _=1,12 do g:update(1/60) end
g:place{map="home",x=3,y=2,dir="up"}
T.same(probe.log,{"world.stepped","map.exited","map.entered"},"land once then change zones")
T.eq(probe.world().mapId,"ZONE_392","destination")
local b=g.battle
local mon={id=495,level=5,hp=17,maxHp=20,moves={{id=33,pp=5}}}
g.player.party[1]=mon
b.data.stat=function(_,_,index) return index end
b.move=function() return {pp=35} end
local party=assert(probe.party())
party[1].moves[1].pp=1
T.eq(probe.party()[1].moves[1].pp,5,"party moves copied")
T.eq(party[1].stats.specialDefense,6,"party stats")
b.begin=function(self)
  self.hero,self.foe=mon,{id=504,level=3,hp=12,maxHp=13}
  self.turn,self.mode=1,"commands"
  return true
end
probe.log={}
g:event(function(s) s:fight("wild") end)
g:press("start")
T.eq(probe.foe,504,"snapshot visible at battle start")
T.eq(probe.world(),nil,"no stale field in battle")
g:checkBattle()
g:checkBattle()
local snap=assert(probe.read())
T.eq(snap.prompt,"menu","command selector")
T.eq(snap.enemy.moves,nil,"foe moves private")
snap.moves[1].pp=0
T.eq(probe.read().moves[1].pp,5,"battle moves detached")
T.eq(probe.read().revision,snap.revision,"stable view revision")
b.foe.hp=4
T.check(probe.read().revision>snap.revision,"damage updates revision")
b.format=1
b.allies={mon,{id=498,level=5,hp=15,maxHp=18,moves={{id=45,pp=12}}}}
b.enemies={b.foe,{id=506,level=3,hp=10,maxHp=14}}
b.hero=b.allies[2]
local double=assert(probe.read())
T.check(double.double and #double.battlers==4 and double.active==2,"second ally choosing in doubles")
T.eq(double.moves[1].pp,12,"choosing ally moves")
T.eq(double.battlers[4].moves,nil,"second foe moves private")
b.result="win"
g:checkBattle()
g:press("start")
T.eq(probe.read(),nil,"no snapshot after battle")
T.same(probe.log,{"battle.started","battle.turn_started","battle.ended"},"no duplicate turns or map entry")
close(g)
T.eq(probe.log[4],"session.ending","session ending delivered")
T.eq(probe.get(),nil,"old loader drops profile buckets")
Version.set("heartgold")
T.eq(probe.context(),nil,"no stale storage in another game")
T.eq(probe.world(),nil,"no stale world in another game")
Version.set("black")
local other=boot()
local fresh=assert(other.mods.exports.probe)
other.fresh=true
other:scene("field")
T.check(fresh.id~=id,"new profile gets its own identity")
T.eq(fresh.get(),3,"new profile starts with loader defaults")
T.eq(fs.read(path),saved,"starting over preserves the prior profile")
T.eq(#probe.log,4,"old callbacks not invoked")
close(other)
T.eq(attempts,0,"no client dependency")
Field.new,Font.new=field,font
package.preload[client],package.loaded[client]=preload,loaded
love.audio=oldAudio
Version.set(previous)
T.sdk.restoreRuntime()
T.finish("gen5_lua_host")
